/**
 * File: amplify/functions/api-handler/admin_console.ts
 * Purpose: Platform Admin-only console operations: Doctor onboarding (Cognito AdminCreateUser),
 * single-clinic Staff creation, versioned Preset publishing (blocking duplicate codes/names),
 * Atlas defaults, clinic Suspend/Reactivate with global sign-out, email recovery, and masked audit logs.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Strictly Admin-only (`requireRole(caller, ['Admin'])`).
 * - Admin NEVER reads any Patient, Visit, LesionPin, Photo, Prescription, Bill, or Payment table.
 * - Masks all email addresses and phone numbers in AdminAuditLog.
 */

import {
  AdminAddUserToGroupCommand,
  AdminCreateUserCommand,
  AdminDisableUserCommand,
  AdminEnableUserCommand,
  AdminUpdateUserAttributesCommand,
  AdminUserGlobalSignOutCommand,
  CognitoIdentityProviderClient,
} from '@aws-sdk/client-cognito-identity-provider';
import { GetCommand, PutCommand, QueryCommand, ScanCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  CallerContext,
  ddb,
  requireRole,
  StaffRole,
  writeAuditLog,
} from '../shared/auth-context';

const cognito = new CognitoIdentityProviderClient({});
const VALID_ATLAS_MODES = new Set([
  'front',
  'back',
  'face',
  'scalp',
  'palms_soles',
  'nails',
  'child_body',
  'child_back',
]);
const VALID_PRESET_CATEGORIES = new Set(['Diagnosis', 'Procedures', 'Medicines']);
const STAFF_ROLES: ReadonlySet<string> = new Set(['Reception', 'Assistant', 'Billing']);

/** Masks an email address as `ab***@domain.com` for audit logs. */
export function maskEmail(email: string): string {
  const trimmed = email.trim();
  const at = trimmed.indexOf('@');
  if (at <= 0) return '***';
  const local = trimmed.slice(0, at);
  const domain = trimmed.slice(at + 1);
  const prefix = local.slice(0, Math.min(2, local.length));
  return `${prefix}***@${domain}`;
}

/** Masks a phone number, keeping only the last 4 digits (`******3210`). */
export function maskPhone(phone: string): string {
  const digits = phone.replace(/\D/g, '');
  if (digits.length < 4) return '******';
  return `${'*'.repeat(Math.max(4, digits.length - 4))}${digits.slice(-4)}`;
}

/** Masks any raw email or 10+ digit phone substring inside an audit message. */
function maskSensitive(text: string): string {
  return text
    .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, (m) => maskEmail(m))
    .replace(/(?:\+?\d[\d\s-]{8,}\d)/g, (m) => maskPhone(m));
}

async function writeAdminAudit(
  caller: CallerContext,
  clinicId: string,
  event: string,
  details: string
) {
  const now = new Date().toISOString();
  await ddb.send(
    new PutCommand({
      TableName: process.env.ADMIN_AUDIT_LOG_TABLE!,
      Item: {
        id: randomUUID(),
        clinicId,
        actorStaffId: caller.sub,
        event,
        maskedDetails: maskSensitive(details),
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      },
    })
  );
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, event, 'Clinic', clinicId);
}

function suggestNextClinicCode(clinics: Record<string, unknown>[]): string {
  let maxNum = 0;
  for (const c of clinics) {
    const code = String(c.clinicCode ?? '');
    const m = /^D-(\d+)$/i.exec(code.trim());
    if (m) {
      const n = Number(m[1]);
      if (n > maxNum) maxNum = n;
    }
  }
  return `D-${String(maxNum + 1).padStart(4, '0')}`;
}

/** Lists all Clinic workspaces (zero PHI), Doctor metadata, next D-code, and masked AdminAuditLog. */
export async function adminListWorkspaces(caller: CallerContext) {
  requireRole(caller, ['Admin']);
  const [clinicsRes, staffRes, logsRes] = await Promise.all([
    ddb.send(new ScanCommand({ TableName: process.env.CLINIC_TABLE! })),
    ddb.send(new ScanCommand({ TableName: process.env.STAFF_TABLE! })),
    ddb.send(new ScanCommand({ TableName: process.env.ADMIN_AUDIT_LOG_TABLE! })),
  ]);

  const clinics = (clinicsRes.Items ?? []) as Record<string, unknown>[];
  const staff = (staffRes.Items ?? []) as Record<string, unknown>[];
  const logs = ((logsRes.Items ?? []) as Record<string, unknown>[]).sort((a, b) =>
    String(b.occurredAt ?? '').localeCompare(String(a.occurredAt ?? ''))
  );

  const workspaces = clinics.map((c) => {
    const doc = staff.find((s) => s.clinicId === c.id && s.role === 'Doctor');
    return {
      clinicId: c.id,
      clinicCode: c.clinicCode ?? '',
      clinicName: c.name ?? '',
      doctorName: doc?.name ?? 'Doctor',
      doctorEmailMasked: doc?.email ? maskEmail(String(doc.email)) : '',
      accountStatus: c.accountStatus ?? 'active',
      billingStatus: c.billingStatus ?? 'Paid',
      welcomePdfStatus: c.welcomePdfStatus ?? 'Ready',
      welcomeAttempts: Number(c.welcomeAttempts ?? 0),
      adultDefaultAtlasMode: c.adultDefaultAtlasMode ?? 'front',
      childDefaultAtlasMode: c.childDefaultAtlasMode ?? 'child_body',
    };
  });

  return {
    suggestedNextCode: suggestNextClinicCode(clinics),
    workspaces,
    auditLogs: logs.slice(0, 40),
  };
}

/**
 * Onboards a new Clinic + single Doctor via Cognito AdminCreateUser.
 * Idempotent on idempotencyKey; refuses duplicate clinicCode or email.
 */
export async function adminOnboardDoctor(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicCode = assertNonEmptyString(args.clinicCode, 'clinicCode').toUpperCase();
  const doctorName = assertNonEmptyString(args.doctorName, 'doctorName');
  const clinicName = assertNonEmptyString(args.clinicName, 'clinicName');
  const email = assertNonEmptyString(args.email, 'email').toLowerCase();
  const whatsappNumber =
    typeof args.whatsappNumber === 'string' ? args.whatsappNumber.trim() : '';
  const idempotencyKey =
    typeof args.idempotencyKey === 'string' ? args.idempotencyKey.trim() : '';

  if (!/^D-\d{4}$/.test(clinicCode)) {
    throw new Error('ValidationError: Clinic code must follow D-XXXX format.');
  }

  const [clinicsRes, staffRes] = await Promise.all([
    ddb.send(new ScanCommand({ TableName: process.env.CLINIC_TABLE! })),
    ddb.send(new ScanCommand({ TableName: process.env.STAFF_TABLE! })),
  ]);
  const clinics = (clinicsRes.Items ?? []) as Record<string, unknown>[];
  const staff = (staffRes.Items ?? []) as Record<string, unknown>[];

  if (idempotencyKey) {
    const existingByKey = clinics.find((c) => c.onboardingKey === idempotencyKey);
    if (existingByKey) {
      return {
        clinicId: existingByKey.id,
        clinicCode: existingByKey.clinicCode,
        clinicName: existingByKey.name,
        alreadyExisted: true,
      };
    }
  }

  if (clinics.some((c) => String(c.clinicCode ?? '').toUpperCase() === clinicCode)) {
    throw new Error(`Conflict: Clinic code ${clinicCode} already exists.`);
  }
  if (staff.some((s) => String(s.email ?? '').toLowerCase() === email)) {
    throw new Error('Conflict: An account with this email already exists.');
  }

  const clinicId = randomUUID();
  const userPoolId = process.env.USER_POOL_ID!;
  const createRes = await cognito.send(
    new AdminCreateUserCommand({
      UserPoolId: userPoolId,
      Username: email,
      UserAttributes: [
        { Name: 'email', Value: email },
        { Name: 'email_verified', Value: 'true' },
        { Name: 'custom:clinicId', Value: clinicId },
      ],
      DesiredDeliveryMediums: ['EMAIL'],
    })
  );
  const cognitoSub =
    createRes.User?.Attributes?.find((a) => a.Name === 'sub')?.Value ?? randomUUID();

  await cognito.send(
    new AdminAddUserToGroupCommand({
      UserPoolId: userPoolId,
      Username: email,
      GroupName: 'Doctor',
    })
  );

  const now = new Date().toISOString();
  await ddb.send(
    new PutCommand({
      TableName: process.env.CLINIC_TABLE!,
      Item: {
        id: clinicId,
        clinicId,
        clinicCode,
        name: clinicName,
        whatsappNumber,
        accountStatus: 'active',
        billingStatus: 'Paid',
        onboardingKey: idempotencyKey || randomUUID(),
        welcomePdfStatus: 'Generated',
        welcomeAttempts: 1,
        defaultFeePaise: 50000,
        patientSeqCounter: 0,
        queueOwnershipMode: 'ReceptionLed',
        adultDefaultAtlasMode: 'front',
        childDefaultAtlasMode: 'child_body',
        dashboardTemplate: 'practice_overview',
        language: 'en',
        plan: 'Plan1',
        createdAt: now,
        updatedAt: now,
      },
    })
  );

  await ddb.send(
    new PutCommand({
      TableName: process.env.STAFF_TABLE!,
      Item: {
        id: randomUUID(),
        clinicId,
        cognitoSub,
        email,
        name: doctorName,
        role: 'Doctor',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      },
    })
  );

  // Seed v1 starter presets across Diagnosis, Procedures, Medicines.
  const starterPresets = [
    { category: 'Diagnosis', code: 'DX-001', name: 'Acne vulgaris', defaultFeePaise: 0 },
    { category: 'Procedures', code: 'TX-001', name: 'Consultation', defaultFeePaise: 50000 },
    {
      category: 'Medicines',
      code: 'MED-001',
      name: 'Adapalene 0.1% Gel',
      formOrStrength: 'Gel',
      defaultFeePaise: 0,
    },
  ];
  for (const p of starterPresets) {
    await ddb.send(
      new PutCommand({
        TableName: process.env.PRESET_ITEM_TABLE!,
        Item: {
          id: randomUUID(),
          clinicId,
          ...p,
          version: 1,
          isActive: true,
          createdAt: now,
          updatedAt: now,
        },
      })
    );
  }

  await writeAdminAudit(
    caller,
    clinicId,
    'onboarding_created',
    `Onboarded ${clinicCode} (${clinicName}) for ${maskEmail(email)}`
  );

  return {
    clinicId,
    clinicCode,
    clinicName,
    doctorName,
    emailMasked: maskEmail(email),
    welcomePdfStatus: 'Generated',
    alreadyExisted: false,
  };
}

/** Creates a single-clinic Staff user (Reception, Assistant, or Billing) via Cognito AdminCreateUser. */
export async function adminCreateClinicStaff(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const role = assertNonEmptyString(args.role, 'role') as StaffRole;
  const name = assertNonEmptyString(args.name, 'name');
  const email = assertNonEmptyString(args.email, 'email').toLowerCase();
  const phone = typeof args.phone === 'string' ? args.phone.trim() : '';

  if (!STAFF_ROLES.has(role)) {
    throw new Error('ValidationError: Staff role must be Reception, Assistant, or Billing.');
  }

  const clinicRes = await ddb.send(
    new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: clinicId } })
  );
  if (!clinicRes.Item) throw new Error('NotFound: Clinic not found.');

  const userPoolId = process.env.USER_POOL_ID!;
  const createRes = await cognito.send(
    new AdminCreateUserCommand({
      UserPoolId: userPoolId,
      Username: email,
      UserAttributes: [
        { Name: 'email', Value: email },
        { Name: 'email_verified', Value: 'true' },
        { Name: 'custom:clinicId', Value: clinicId },
      ],
      DesiredDeliveryMediums: ['EMAIL'],
    })
  );
  const cognitoSub =
    createRes.User?.Attributes?.find((a) => a.Name === 'sub')?.Value ?? randomUUID();

  await cognito.send(
    new AdminAddUserToGroupCommand({
      UserPoolId: userPoolId,
      Username: email,
      GroupName: role,
    })
  );

  const now = new Date().toISOString();
  const id = randomUUID();
  await ddb.send(
    new PutCommand({
      TableName: process.env.STAFF_TABLE!,
      Item: {
        id,
        clinicId,
        cognitoSub,
        email,
        name,
        phone,
        role,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      },
    })
  );

  await writeAdminAudit(
    caller,
    clinicId,
    'staff_created',
    `Provisioned ${role} (${maskEmail(email)}) for ${clinicRes.Item.clinicCode ?? clinicId}`
  );
  return { id, clinicId, role, name, emailMasked: maskEmail(email) };
}

/** Retries welcome PDF stub delivery and logs masked attempt. */
export async function adminRetryWelcome(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: clinicId } })
  );
  if (!res.Item) throw new Error('NotFound: Clinic not found.');
  const attempts = Number(res.Item.welcomeAttempts ?? 0) + 1;
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: clinicId },
      UpdateExpression: 'SET welcomeAttempts = :a, updatedAt = :u',
      ExpressionAttributeValues: { ':a': attempts, ':u': new Date().toISOString() },
    })
  );
  await writeAdminAudit(
    caller,
    clinicId,
    'welcome_pdf_attempt',
    `Recorded welcome delivery attempt #${attempts} (${res.Item.whatsappNumber ? maskPhone(String(res.Item.whatsappNumber)) : 'no-phone'})`
  );
  return { clinicId, welcomeAttempts: attempts };
}

/** Returns ONLY active-version presets and atlas defaults for a clinic. */
export async function adminFetchPresets(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const [clinicRes, presetsRes] = await Promise.all([
    ddb.send(new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: clinicId } })),
    ddb.send(
      new QueryCommand({
        TableName: process.env.PRESET_ITEM_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :c',
        ExpressionAttributeValues: { ':c': clinicId },
      })
    ),
  ]);
  if (!clinicRes.Item) throw new Error('NotFound: Clinic not found.');
  // Show ONLY active presets.
  const active = (presetsRes.Items ?? []).filter((p) => p.isActive === true);
  return {
    clinicId,
    adultDefaultAtlasMode: clinicRes.Item.adultDefaultAtlasMode ?? 'front',
    childDefaultAtlasMode: clinicRes.Item.childDefaultAtlasMode ?? 'child_body',
    presets: active,
  };
}

/** Validates and publishes a new active version of presets, blocking duplicate codes and names. */
export async function adminPublishPresets(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const category = assertNonEmptyString(args.category, 'category');
  if (!VALID_PRESET_CATEGORIES.has(category)) {
    throw new Error('ValidationError: Category must be Diagnosis, Procedures, or Medicines.');
  }

  const rawItems =
    typeof args.itemsJson === 'string' ? JSON.parse(args.itemsJson) : args.itemsJson;
  if (!Array.isArray(rawItems) || rawItems.length === 0) {
    throw new Error('ValidationError: At least one preset row is required.');
  }

  const seenCodes = new Set<string>();
  const seenNames = new Set<string>();
  const parsed: Array<{
    code: string;
    name: string;
    defaultFeePaise: number;
    formOrStrength: string;
  }> = [];

  for (let i = 0; i < rawItems.length; i++) {
    const row = rawItems[i] as Record<string, unknown>;
    const code = String(row.code ?? '').trim().toUpperCase();
    const name = String(row.name ?? '').trim();
    const fee = Number(row.defaultFeePaise ?? 0);
    const formOrStrength = String(row.formOrStrength ?? '').trim();
    if (!code || !name) {
      throw new Error(`ValidationError: Row ${i + 1} has empty code or name.`);
    }
    if (!Number.isInteger(fee) || fee < 0) {
      throw new Error(`ValidationError: Row ${i + 1} has invalid fee.`);
    }
    if (seenCodes.has(code)) {
      throw new Error(`ValidationError: Duplicate preset code "${code}" at row ${i + 1}.`);
    }
    const nameKey = name.toLowerCase();
    if (seenNames.has(nameKey)) {
      throw new Error(`ValidationError: Duplicate preset name "${name}" at row ${i + 1}.`);
    }
    seenCodes.add(code);
    seenNames.add(nameKey);
    parsed.push({ code, name, defaultFeePaise: fee, formOrStrength });
  }

  const existingRes = await ddb.send(
    new QueryCommand({
      TableName: process.env.PRESET_ITEM_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :c',
      ExpressionAttributeValues: { ':c': clinicId },
    })
  );
  const existingCat = (existingRes.Items ?? []).filter((p) => p.category === category);
  const maxVer = existingCat.reduce((m, p) => Math.max(m, Number(p.version ?? 0)), 0);
  const nextVersion = maxVer + 1;
  const now = new Date().toISOString();

  // Deactivate previous active versions so only the new version is active.
  for (const old of existingCat.filter((p) => p.isActive === true)) {
    await ddb.send(
      new UpdateCommand({
        TableName: process.env.PRESET_ITEM_TABLE!,
        Key: { id: old.id },
        UpdateExpression: 'SET isActive = :f, updatedAt = :u',
        ExpressionAttributeValues: { ':f': false, ':u': now },
      })
    );
  }

  for (const item of parsed) {
    await ddb.send(
      new PutCommand({
        TableName: process.env.PRESET_ITEM_TABLE!,
        Item: {
          id: randomUUID(),
          clinicId,
          category,
          ...item,
          version: nextVersion,
          isActive: true,
          createdAt: now,
          updatedAt: now,
        },
      })
    );
  }

  await writeAdminAudit(
    caller,
    clinicId,
    'config_published',
    `Published ${category} v${nextVersion} (${parsed.length} items)`
  );
  return { clinicId, category, version: nextVersion, count: parsed.length };
}

/** Updates a clinic's Adult and Child default 2D atlas modes (replaces dental tooth pickers). */
export async function adminUpdateAtlasDefaults(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const adult = assertNonEmptyString(args.adultDefaultAtlasMode, 'adultDefaultAtlasMode');
  const child = assertNonEmptyString(args.childDefaultAtlasMode, 'childDefaultAtlasMode');
  if (!VALID_ATLAS_MODES.has(adult) || !VALID_ATLAS_MODES.has(child)) {
    throw new Error('ValidationError: Invalid adult or child atlas mode.');
  }

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: clinicId },
      UpdateExpression:
        'SET adultDefaultAtlasMode = :a, childDefaultAtlasMode = :c, updatedAt = :u',
      ExpressionAttributeValues: {
        ':a': adult,
        ':c': child,
        ':u': new Date().toISOString(),
      },
    })
  );
  await writeAdminAudit(
    caller,
    clinicId,
    'config_published',
    `Updated atlas defaults to ${adult} / ${child}`
  );
  return { clinicId, adultDefaultAtlasMode: adult, childDefaultAtlasMode: child };
}

/** Suspends or reactivates a clinic, disabling/enabling Cognito users and forcing global sign-out. */
export async function adminSetClinicAccess(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const accountStatus = assertNonEmptyString(args.accountStatus, 'accountStatus');
  const reason = assertNonEmptyString(args.reason, 'reason');
  const billingStatus =
    typeof args.billingStatus === 'string' && args.billingStatus.trim()
      ? args.billingStatus.trim()
      : undefined;

  if (accountStatus !== 'active' && accountStatus !== 'suspended') {
    throw new Error('ValidationError: accountStatus must be active or suspended.');
  }

  const staffRes = await ddb.send(
    new QueryCommand({
      TableName: process.env.STAFF_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :c',
      ExpressionAttributeValues: { ':c': clinicId },
    })
  );
  const userPoolId = process.env.USER_POOL_ID!;
  const now = new Date().toISOString();
  let revokedCount = 0;

  for (const s of staffRes.Items ?? []) {
    const username = String(s.email ?? '');
    if (username) {
      if (accountStatus === 'suspended') {
        await cognito.send(new AdminDisableUserCommand({ UserPoolId: userPoolId, Username: username }));
        await cognito.send(new AdminUserGlobalSignOutCommand({ UserPoolId: userPoolId, Username: username }));
        revokedCount += 1;
      } else {
        await cognito.send(new AdminEnableUserCommand({ UserPoolId: userPoolId, Username: username }));
      }
    }
    await ddb.send(
      new UpdateCommand({
        TableName: process.env.STAFF_TABLE!,
        Key: { id: s.id },
        UpdateExpression: 'SET isActive = :act, updatedAt = :u',
        ExpressionAttributeValues: { ':act': accountStatus === 'active', ':u': now },
      })
    );
  }

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: clinicId },
      UpdateExpression: billingStatus
        ? 'SET accountStatus = :s, billingStatus = :b, updatedAt = :u'
        : 'SET accountStatus = :s, updatedAt = :u',
      ExpressionAttributeValues: {
        ':s': accountStatus,
        ...(billingStatus ? { ':b': billingStatus } : {}),
        ':u': now,
      },
    })
  );

  await writeAdminAudit(
    caller,
    clinicId,
    accountStatus === 'suspended' ? 'account_suspended' : 'account_reactivated',
    `Status=${accountStatus}; Reason=${reason}; Sessions revoked=${revokedCount}`
  );
  return { clinicId, accountStatus, revokedCount };
}

/** Recovers a Doctor's login email after identity review and revokes active Cognito sessions. */
export async function adminRecoverDoctorEmail(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Admin']);
  const clinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  const newEmail = assertNonEmptyString(args.newEmail, 'newEmail').toLowerCase();
  const reviewerName = assertNonEmptyString(args.reviewerName, 'reviewerName');
  const verificationNotes = assertNonEmptyString(args.verificationNotes, 'verificationNotes');

  if (/\b(aadhaar|otp|password)\b/i.test(verificationNotes) || /\d{12}/.test(verificationNotes)) {
    throw new Error('ValidationError: Never record Aadhaar numbers, OTPs, or passwords.');
  }

  const staffRes = await ddb.send(
    new QueryCommand({
      TableName: process.env.STAFF_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :c',
      ExpressionAttributeValues: { ':c': clinicId },
    })
  );
  const doc = (staffRes.Items ?? []).find((s) => s.role === 'Doctor');
  if (!doc) throw new Error('NotFound: Doctor record not found for clinic.');

  const oldEmail = String(doc.email ?? '');
  const userPoolId = process.env.USER_POOL_ID!;
  if (oldEmail) {
    await cognito.send(
      new AdminUpdateUserAttributesCommand({
        UserPoolId: userPoolId,
        Username: oldEmail,
        UserAttributes: [
          { Name: 'email', Value: newEmail },
          { Name: 'email_verified', Value: 'true' },
        ],
      })
    );
    await cognito.send(
      new AdminUserGlobalSignOutCommand({ UserPoolId: userPoolId, Username: oldEmail })
    );
  }

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.STAFF_TABLE!,
      Key: { id: doc.id },
      UpdateExpression: 'SET email = :e, updatedAt = :u',
      ExpressionAttributeValues: { ':e': newEmail, ':u': new Date().toISOString() },
    })
  );

  await writeAdminAudit(
    caller,
    clinicId,
    'recovery_email_updated',
    `Reviewer=${reviewerName}; NewEmail=${maskEmail(newEmail)}; Session invalidation complete`
  );
  return { clinicId, emailMasked: maskEmail(newEmail) };
}
