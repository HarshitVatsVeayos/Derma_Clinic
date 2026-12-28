/**
 * File: amplify/functions/api-handler/staff.ts
 * Purpose: Handles Clinic onboarding (Admin only) and Staff user creation/management
 * (Admin creates the single Doctor per clinic; Doctor manages Reception/Assistant/Billing).
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Enforces exactly ONE active Doctor per clinic on the server.
 * - Never allows any clinic user to create or assign Admin or another Doctor.
 * - Creates Cognito users with forced first-login password change and immutable custom:clinicId.
 * - Never logs emails, phone numbers, or temporary passwords.
 */

import {
  AdminAddUserToGroupCommand,
  AdminCreateUserCommand,
  AdminDisableUserCommand,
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

/** Roles that a clinic Doctor is permitted to create and manage. */
const DOCTOR_MANAGED_ROLES: ReadonlySet<string> = new Set(['Reception', 'Assistant', 'Billing']);

/**
 * Creates a new Clinic record (Platform Admin only).
 *
 * @param caller - Verified CallerContext (must be Admin).
 * @param args - { name, address?, gstin?, upiId?, defaultFeePaise?, plan? }.
 * @returns The newly created Clinic record.
 * @throws Forbidden if caller is not Admin; ValidationError on invalid inputs.
 */
export async function createClinic(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Admin']);

  const name = assertNonEmptyString(args.name, 'name');
  const clinicId = randomUUID();
  const now = new Date().toISOString();
  const defaultFeePaise =
    typeof args.defaultFeePaise === 'number' && Number.isInteger(args.defaultFeePaise) && args.defaultFeePaise >= 0
      ? args.defaultFeePaise
      : 50000;

  const item = {
    id: clinicId,
    clinicId,
    name,
    address: typeof args.address === 'string' ? args.address.trim() : '',
    gstin: typeof args.gstin === 'string' ? args.gstin.trim() : '',
    gstPercent: 0,
    upiId: typeof args.upiId === 'string' ? args.upiId.trim() : '',
    defaultFeePaise,
    patientSeqCounter: 0,
    queueOwnershipMode: 'ReceptionLed',
    language: 'en',
    plan: typeof args.plan === 'string' ? args.plan : 'Plan1',
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.CLINIC_TABLE!, Item: item }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'CREATE_CLINIC', 'Clinic', clinicId);
  return item;
}

/**
 * Lists all Clinics (Platform Admin only) or returns the caller's own Clinic.
 *
 * @param caller - Verified CallerContext.
 * @returns Array of Clinic records.
 */
export async function listClinics(caller: CallerContext) {
  if (caller.role === 'Admin') {
    const res = await ddb.send(new ScanCommand({ TableName: process.env.CLINIC_TABLE! }));
    return res.Items ?? [];
  }

  // Non-admin clinic staff can only see their own clinic.
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })
  );
  return res.Item ? [res.Item] : [];
}

/**
 * Creates a Cognito user + Staff record.
 * - Admin can create ONLY the single Doctor for a target clinicId.
 * - Doctor can create ONLY Reception, Assistant, or Billing in their own clinicId.
 * - Refuses creating a second active Doctor in any clinic.
 *
 * @param caller - Verified CallerContext (Admin or Doctor).
 * @param args - { email, name, role, clinicId? (Admin only), phone?, qualification?, registrationNo? }.
 * @returns The newly created Staff record.
 */
export async function createStaffUser(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Admin', 'Doctor']);

  const email = assertNonEmptyString(args.email, 'email').toLowerCase();
  const name = assertNonEmptyString(args.name, 'name');
  const targetRole = assertNonEmptyString(args.role, 'role') as StaffRole;

  // Never allow creating Admin from the API.
  if (targetRole === 'Admin') {
    throw new Error('Forbidden: Cannot create Admin users via clinic/onboarding API.');
  }

  let targetClinicId: string;
  if (caller.role === 'Admin') {
    // Admin onboards the single Doctor for a clinic.
    if (targetRole !== 'Doctor') {
      throw new Error('Forbidden: Admin can only onboard a Doctor for a clinic.');
    }
    targetClinicId = assertNonEmptyString(args.clinicId, 'clinicId');
  } else {
    // Doctor can only create Reception, Assistant, or Billing in their own clinic.
    if (!DOCTOR_MANAGED_ROLES.has(targetRole)) {
      throw new Error('Forbidden: Doctor can only create Reception, Assistant, or Billing staff.');
    }
    // Always force caller.clinicId; never trust client-supplied clinicId.
    targetClinicId = caller.clinicId;
  }

  // Enforce: at most ONE active Doctor per clinic.
  if (targetRole === 'Doctor') {
    const existing = await ddb.send(
      new QueryCommand({
        TableName: process.env.STAFF_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: '#r = :doc AND isActive = :act',
        ExpressionAttributeNames: { '#r': 'role' },
        ExpressionAttributeValues: { ':cid': targetClinicId, ':doc': 'Doctor', ':act': true },
      })
    );
    if (existing.Items && existing.Items.length > 0) {
      throw new Error('Conflict: This clinic already has an active Doctor.');
    }
  }

  const userPoolId = process.env.USER_POOL_ID!;

  // Create the user in Cognito; Cognito emails a temporary password and forces
  // NEW_PASSWORD_REQUIRED on first login.
  const createRes = await cognito.send(
    new AdminCreateUserCommand({
      UserPoolId: userPoolId,
      Username: email,
      UserAttributes: [
        { Name: 'email', Value: email },
        { Name: 'email_verified', Value: 'true' },
        { Name: 'custom:clinicId', Value: targetClinicId },
      ],
      DesiredDeliveryMediums: ['EMAIL'],
    })
  );

  const cognitoSub =
    createRes.User?.Attributes?.find((a) => a.Name === 'sub')?.Value ?? randomUUID();

  // Assign the Cognito group matching the staff role.
  await cognito.send(
    new AdminAddUserToGroupCommand({
      UserPoolId: userPoolId,
      Username: email,
      GroupName: targetRole,
    })
  );

  const staffId = randomUUID();
  const now = new Date().toISOString();
  const item = {
    id: staffId,
    clinicId: targetClinicId,
    cognitoSub,
    email,
    name,
    phone: typeof args.phone === 'string' ? args.phone.trim() : '',
    role: targetRole,
    qualification: typeof args.qualification === 'string' ? args.qualification.trim() : '',
    registrationNo: typeof args.registrationNo === 'string' ? args.registrationNo.trim() : '',
    isActive: true,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.STAFF_TABLE!, Item: item }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'CREATE_STAFF', 'Staff', staffId);
  return item;
}

/**
 * Lists Staff members in the caller's clinic (Doctor) or for a specific clinic (Admin).
 *
 * @param caller - Verified CallerContext.
 * @param args - { clinicId? (Admin only) }.
 * @returns Array of Staff records.
 */
export async function listStaff(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Admin', 'Doctor']);
  const targetClinicId =
    caller.role === 'Admin' ? assertNonEmptyString(args.clinicId, 'clinicId') : caller.clinicId;

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.STAFF_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': targetClinicId },
    })
  );
  return res.Items ?? [];
}

/**
 * Deactivates a Staff user (Doctor can deactivate Reception/Assistant/Billing in own clinic).
 *
 * @param caller - Verified CallerContext (Doctor).
 * @param args - { staffId }.
 * @returns Updated Staff record.
 */
export async function deactivateStaffUser(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const staffId = assertNonEmptyString(args.staffId, 'staffId');

  const existing = await ddb.send(
    new GetCommand({ TableName: process.env.STAFF_TABLE!, Key: { id: staffId } })
  );
  if (!existing.Item) {
    throw new Error('NotFound: Staff member not found.');
  }
  if (existing.Item.clinicId !== caller.clinicId) {
    throw new Error('Forbidden: Cross-clinic access is denied.');
  }
  if (!DOCTOR_MANAGED_ROLES.has(existing.Item.role as string)) {
    throw new Error('Forbidden: Doctor can only deactivate Reception, Assistant, or Billing staff.');
  }

  await cognito.send(
    new AdminDisableUserCommand({
      UserPoolId: process.env.USER_POOL_ID!,
      Username: existing.Item.email as string,
    })
  );

  const now = new Date().toISOString();
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.STAFF_TABLE!,
      Key: { id: staffId },
      UpdateExpression: 'SET isActive = :f, updatedAt = :u',
      ExpressionAttributeValues: { ':f': false, ':u': now },
    })
  );

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'DEACTIVATE_STAFF', 'Staff', staffId);
  return { ...existing.Item, isActive: false, updatedAt: now };
}

/**
 * Updates Clinic.queueOwnershipMode ('ReceptionLed' | 'DoctorLed') — Doctor only.
 */
export async function setQueueOwnershipMode(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const mode = assertNonEmptyString(args.mode, 'mode');
  if (mode !== 'ReceptionLed' && mode !== 'DoctorLed') {
    throw new Error('ValidationError: mode must be ReceptionLed or DoctorLed.');
  }

  const now = new Date().toISOString();
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: caller.clinicId },
      UpdateExpression: 'SET queueOwnershipMode = :m, updatedAt = :u',
      ExpressionAttributeValues: { ':m': mode, ':u': now },
    })
  );

  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'SET_QUEUE_OWNERSHIP',
    'Clinic',
    caller.clinicId
  );
  return { clinicId: caller.clinicId, queueOwnershipMode: mode, updatedAt: now };
}
