/**
 * File: amplify/functions/api-handler/doctor_settings.ts
 * Purpose: Doctor self-service MY SETTINGS handlers for Profile & Clinic (with before/after
 * diff and DoctorChangeLog), Permits (with soft delete), and Login & Security logging.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note: Strictly Doctor-only; never logs passwords, tokens, or MFA secrets.
 */

import { GetCommand, PutCommand, QueryCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

async function getDoctorStaffRecord(caller: CallerContext): Promise<Record<string, unknown> | null> {
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.STAFF_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :c',
      ExpressionAttributeValues: { ':c': caller.clinicId },
    })
  );
  const staff = (res.Items ?? []).find(
    (s) => s.cognitoSub === caller.sub || s.role === 'Doctor'
  );
  return (staff as Record<string, unknown> | undefined) ?? null;
}

async function listChangeLogs(clinicId: string): Promise<Record<string, unknown>[]> {
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.DOCTOR_CHANGE_LOG_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :c',
      ExpressionAttributeValues: { ':c': clinicId },
    })
  );
  return ((res.Items ?? []) as Record<string, unknown>[]).sort((a, b) =>
    String(b.occurredAt ?? '').localeCompare(String(a.occurredAt ?? ''))
  );
}

async function appendChangeLog(
  caller: CallerContext,
  section: 'profile' | 'permits' | 'security',
  summary: string,
  diff: Record<string, unknown>
) {
  const now = new Date().toISOString();
  await ddb.send(
    new PutCommand({
      TableName: process.env.DOCTOR_CHANGE_LOG_TABLE!,
      Item: {
        id: randomUUID(),
        clinicId: caller.clinicId,
        actorStaffId: caller.sub,
        section,
        summary,
        diffJson: diff,
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      },
    })
  );
}

/**
 * Returns the Doctor's current Profile & Clinic settings and change log history.
 */
export async function getDoctorProfileSettings(caller: CallerContext) {
  requireRole(caller, ['Doctor']);
  const [clinicRes, staff, logs] = await Promise.all([
    ddb.send(new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })),
    getDoctorStaffRecord(caller),
    listChangeLogs(caller.clinicId),
  ]);
  const clinic = (clinicRes.Item ?? {}) as Record<string, unknown>;

  return {
    doctorName: staff?.name ?? '',
    email: staff?.email ?? '',
    qualification: staff?.qualification ?? '',
    registrationNo: staff?.registrationNo ?? '',
    clinicName: clinic.name ?? '',
    address: clinic.address ?? '',
    city: clinic.city ?? '',
    state: clinic.state ?? '',
    pincode: clinic.pincode ?? '',
    contactPhone: clinic.contactPhone ?? '',
    whatsappNumber: clinic.whatsappNumber ?? '',
    changeLogs: logs.slice(0, 30),
  };
}

/**
 * Updates only modified Profile & Clinic fields, recording a before/after diff in DoctorChangeLog.
 */
export async function updateDoctorProfileSettings(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const [clinicRes, staff] = await Promise.all([
    ddb.send(new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })),
    getDoctorStaffRecord(caller),
  ]);
  const clinic = (clinicRes.Item ?? {}) as Record<string, unknown>;

  const pincode = typeof args.pincode === 'string' ? args.pincode.trim() : undefined;
  if (pincode !== undefined && pincode.length > 0 && !/^\d{6}$/.test(pincode)) {
    throw new Error('ValidationError: Pincode must be 6 digits.');
  }

  const staffPairs: Array<[string, string, string]> = [
    ['doctorName', 'name', String(staff?.name ?? '')],
    ['qualification', 'qualification', String(staff?.qualification ?? '')],
    ['registrationNo', 'registrationNo', String(staff?.registrationNo ?? '')],
  ];
  const clinicPairs: Array<[string, string, string]> = [
    ['clinicName', 'name', String(clinic.name ?? '')],
    ['address', 'address', String(clinic.address ?? '')],
    ['city', 'city', String(clinic.city ?? '')],
    ['state', 'state', String(clinic.state ?? '')],
    ['pincode', 'pincode', String(clinic.pincode ?? '')],
    ['contactPhone', 'contactPhone', String(clinic.contactPhone ?? '')],
    ['whatsappNumber', 'whatsappNumber', String(clinic.whatsappNumber ?? '')],
  ];

  const diff: Record<string, { before: string; after: string }> = {};
  const staffUpdates: Record<string, string> = {};
  const clinicUpdates: Record<string, string> = {};

  for (const [argKey, dbKey, before] of staffPairs) {
    if (typeof args[argKey] === 'string') {
      const after = (args[argKey] as string).trim();
      if (after !== before) {
        diff[argKey] = { before, after };
        staffUpdates[dbKey] = after;
      }
    }
  }
  for (const [argKey, dbKey, before] of clinicPairs) {
    if (typeof args[argKey] === 'string') {
      const after = (args[argKey] as string).trim();
      if (after !== before) {
        diff[argKey] = { before, after };
        clinicUpdates[dbKey] = after;
      }
    }
  }

  const changedKeys = Object.keys(diff);
  if (changedKeys.length === 0) {
    return getDoctorProfileSettings(caller);
  }

  const now = new Date().toISOString();
  if (Object.keys(staffUpdates).length > 0) {
    if (staff?.id) {
      const names: Record<string, string> = {};
      const vals: Record<string, unknown> = { ':u': now };
      const sets = ['updatedAt = :u'];
      Object.entries(staffUpdates).forEach(([k, v], i) => {
        names[`#k${i}`] = k;
        vals[`:v${i}`] = v;
        sets.push(`#k${i} = :v${i}`);
      });
      await ddb.send(
        new UpdateCommand({
          TableName: process.env.STAFF_TABLE!,
          Key: { id: staff.id },
          UpdateExpression: `SET ${sets.join(', ')}`,
          ExpressionAttributeNames: names,
          ExpressionAttributeValues: vals,
        })
      );
    } else {
      await ddb.send(
        new PutCommand({
          TableName: process.env.STAFF_TABLE!,
          Item: {
            id: caller.sub,
            clinicId: caller.clinicId,
            cognitoSub: caller.sub,
            email: '',
            name: staffUpdates.name ?? 'Doctor',
            qualification: staffUpdates.qualification ?? '',
            registrationNo: staffUpdates.registrationNo ?? '',
            role: 'Doctor',
            isActive: true,
            createdAt: now,
            updatedAt: now,
          },
        })
      );
    }
  }

  if (Object.keys(clinicUpdates).length > 0) {
    const names: Record<string, string> = {};
    const vals: Record<string, unknown> = { ':u': now };
    const sets = ['updatedAt = :u'];
    Object.entries(clinicUpdates).forEach(([k, v], i) => {
      names[`#k${i}`] = k;
      vals[`:v${i}`] = v;
      sets.push(`#k${i} = :v${i}`);
    });
    await ddb.send(
      new UpdateCommand({
        TableName: process.env.CLINIC_TABLE!,
        Key: { id: caller.clinicId },
        UpdateExpression: `SET ${sets.join(', ')}`,
        ExpressionAttributeNames: names,
        ExpressionAttributeValues: vals,
      })
    );
  }

  await appendChangeLog(
    caller,
    'profile',
    `Updated ${changedKeys.join(', ')}`,
    diff
  );
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_DOCTOR_PROFILE', 'Clinic', caller.clinicId);
  return getDoctorProfileSettings(caller);
}

/** Lists all regulatory permits (active and soft-removed) and permit change logs. */
export async function listDoctorPermits(caller: CallerContext) {
  requireRole(caller, ['Doctor']);
  const [res, logs] = await Promise.all([
    ddb.send(
      new QueryCommand({
        TableName: process.env.DOCTOR_PERMIT_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :c',
        ExpressionAttributeValues: { ':c': caller.clinicId },
      })
    ),
    listChangeLogs(caller.clinicId),
  ]);
  return {
    permits: (res.Items ?? []).sort((a, b) =>
      String(b.updatedAt ?? '').localeCompare(String(a.updatedAt ?? ''))
    ),
    changeLogs: logs.filter((l) => l.section === 'permits').slice(0, 20),
  };
}

/** Creates or updates a Doctor regulatory permit and logs the change. */
export async function upsertDoctorPermit(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const permitType = assertNonEmptyString(args.permitType, 'permitType');
  const permitNumber = assertNonEmptyString(args.permitNumber, 'permitNumber');
  const issuingAuthority = assertNonEmptyString(args.issuingAuthority, 'issuingAuthority');
  const issuedDate = assertNonEmptyString(args.issuedDate, 'issuedDate');
  const expiryDate = assertNonEmptyString(args.expiryDate, 'expiryDate');
  const now = new Date().toISOString();

  const existingId = typeof args.permitId === 'string' && args.permitId.trim() ? args.permitId.trim() : null;
  if (existingId) {
    const existing = await ddb.send(
      new GetCommand({ TableName: process.env.DOCTOR_PERMIT_TABLE!, Key: { id: existingId } })
    );
    if (!existing.Item) throw new Error('NotFound: Permit not found.');
    assertSameClinic(caller, existing.Item.clinicId as string);
    await ddb.send(
      new UpdateCommand({
        TableName: process.env.DOCTOR_PERMIT_TABLE!,
        Key: { id: existingId },
        UpdateExpression:
          'SET permitType = :pt, permitNumber = :pn, issuingAuthority = :ia, issuedDate = :id, expiryDate = :ed, updatedAt = :u',
        ExpressionAttributeValues: {
          ':pt': permitType,
          ':pn': permitNumber,
          ':ia': issuingAuthority,
          ':id': issuedDate,
          ':ed': expiryDate,
          ':u': now,
        },
      })
    );
    await appendChangeLog(caller, 'permits', `Updated permit ${permitType}`, {
      permitId: existingId,
      permitType,
      expiryDate,
    });
    await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_PERMIT', 'DoctorPermit', existingId);
    return { id: existingId, permitType, permitNumber, issuingAuthority, issuedDate, expiryDate, status: 'active' };
  }

  const id = randomUUID();
  const item = {
    id,
    clinicId: caller.clinicId,
    permitType,
    permitNumber,
    issuingAuthority,
    issuedDate,
    expiryDate,
    status: 'active',
    createdAt: now,
    updatedAt: now,
  };
  await ddb.send(new PutCommand({ TableName: process.env.DOCTOR_PERMIT_TABLE!, Item: item }));
  await appendChangeLog(caller, 'permits', `Added permit ${permitType}`, {
    permitId: id,
    permitType,
    expiryDate,
  });
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'CREATE_PERMIT', 'DoctorPermit', id);
  return item;
}

/** Soft-deletes a Doctor permit (`status = 'removed'`) and writes an immutable log entry. */
export async function removeDoctorPermit(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const permitId = assertNonEmptyString(args.permitId, 'permitId');
  const existing = await ddb.send(
    new GetCommand({ TableName: process.env.DOCTOR_PERMIT_TABLE!, Key: { id: permitId } })
  );
  if (!existing.Item) throw new Error('NotFound: Permit not found.');
  assertSameClinic(caller, existing.Item.clinicId as string);
  const now = new Date().toISOString();

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.DOCTOR_PERMIT_TABLE!,
      Key: { id: permitId },
      UpdateExpression: 'SET #st = :s, updatedAt = :u',
      ExpressionAttributeNames: { '#st': 'status' },
      ExpressionAttributeValues: { ':s': 'removed', ':u': now },
    })
  );
  await appendChangeLog(caller, 'permits', `Removed permit ${existing.Item.permitType}`, {
    permitId,
    status: { before: existing.Item.status, after: 'removed' },
  });
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'REMOVE_PERMIT', 'DoctorPermit', permitId);
  return { id: permitId, status: 'removed' };
}

/** Records a Doctor Login & Security change event (never stores passwords or MFA secrets). */
export async function logSecurityChange(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const summary = assertNonEmptyString(args.summary, 'summary');
  await appendChangeLog(caller, 'security', summary, { event: summary });
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'SECURITY_CHANGE', 'Staff', caller.sub);
  return { logged: true };
}
