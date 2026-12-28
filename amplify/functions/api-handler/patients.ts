/**
 * File: amplify/functions/api-handler/patients.ts
 * Purpose: Handles Patient registration/editing/skin history, paginated lists,
 * Consent, and Today's IST Queue (with duplicate prevention and status transitions).
 * Used by: amplify/functions/api-handler/handler.ts and appointments.ts.
 * Security note:
 * - Admin is denied all access to Patient, QueueEntry, and Consent PHI.
 * - Billing reads patients only via listBillingPatients (id, patientCode, name, phone).
 * - Never logs patient names or phone numbers.
 */

import { GetCommand, PutCommand, QueryCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  todayIst,
  writeAuditLog,
} from '../shared/auth-context';

function decodeNextToken(token: unknown): Record<string, unknown> | undefined {
  if (typeof token !== 'string' || !token.trim()) return undefined;
  try {
    return JSON.parse(Buffer.from(token, 'base64').toString('utf8')) as Record<string, unknown>;
  } catch {
    throw new Error('ValidationError: Invalid pagination token.');
  }
}

function encodeNextToken(key: Record<string, unknown> | undefined): string | null {
  if (!key) return null;
  return Buffer.from(JSON.stringify(key), 'utf8').toString('base64');
}

function validatePhoneAndAge(phone: string, age: number): void {
  if (phone && !/^\d{10}$/.test(phone)) {
    throw new Error('ValidationError: Mobile number must be 10 digits.');
  }
  if (!Number.isInteger(age) || age < 0 || age > 120) {
    throw new Error('ValidationError: Age must be between 0 and 120.');
  }
}

/**
 * Registers a new patient in the caller's clinic and optionally adds them to today's IST queue.
 */
export async function registerPatient(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);

  const name = assertNonEmptyString(args.name, 'name');
  const sex = assertNonEmptyString(args.sex, 'sex');
  const skin = assertNonEmptyString(args.fitzpatrickSkinType, 'fitzpatrickSkinType');

  if (!['F', 'M', 'Other'].includes(sex)) {
    throw new Error('ValidationError: sex must be F, M, or Other.');
  }
  if (!['I', 'II', 'III', 'IV', 'V', 'VI'].includes(skin)) {
    throw new Error('ValidationError: fitzpatrickSkinType must be I through VI.');
  }

  const age = typeof args.age === 'number' ? args.age : Number(args.age);
  const phone = typeof args.phone === 'string' ? args.phone.trim() : '';
  validatePhoneAndAge(phone, age);

  const patientId = randomUUID();
  const now = new Date().toISOString();

  // Atomically increment Clinic.patientSeqCounter to produce sequential P-0001 codes per clinic.
  const seqRes = await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: caller.clinicId },
      UpdateExpression: 'ADD patientSeqCounter :one SET updatedAt = :u',
      ExpressionAttributeValues: { ':one': 1, ':u': now },
      ReturnValues: 'UPDATED_NEW',
    })
  );
  const seq = Number(seqRes.Attributes?.patientSeqCounter ?? 1);
  const patientCode = `P-${String(seq).padStart(4, '0')}`;

  const patient = {
    id: patientId,
    clinicId: caller.clinicId,
    patientCode,
    name,
    phone,
    age,
    sex,
    fitzpatrickSkinType: skin,
    allergies:
      typeof args.allergies === 'string' && args.allergies.trim() ? args.allergies.trim() : 'None',
    medicalHistory: typeof args.medicalHistory === 'string' ? args.medicalHistory.trim() : '',
    currentMedicines: typeof args.currentMedicines === 'string' ? args.currentMedicines.trim() : '',
    keloidHistory: typeof args.keloidHistory === 'string' ? args.keloidHistory.trim() : '',
    scars: typeof args.scars === 'string' ? args.scars.trim() : '',
    recentTanning: typeof args.recentTanning === 'string' ? args.recentTanning.trim() : '',
    photosensitisingMeds:
      typeof args.photosensitisingMeds === 'string' ? args.photosensitisingMeds.trim() : '',
    abhaId: typeof args.abhaId === 'string' ? args.abhaId.trim() : '',
    isArchived: false,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.PATIENT_TABLE!, Item: patient }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'CREATE_PATIENT', 'Patient', patientId);

  let queueEntry = null;
  if (typeof args.visitTime === 'string' && args.visitTime.trim()) {
    queueEntry = await addToQueue(caller, { patientId, visitTime: args.visitTime.trim() });
  }

  return { patient, queueEntry };
}

/**
 * Updates patient demographics, allergies, and medical/skin history.
 */
export async function updatePatient(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');

  const existing = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!existing.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, existing.Item.clinicId as string);

  const nextPhone =
    typeof args.phone === 'string' ? args.phone.trim() : ((existing.Item.phone as string) ?? '');
  const nextAge =
    args.age !== undefined
      ? typeof args.age === 'number'
        ? args.age
        : Number(args.age)
      : (existing.Item.age as number);
  validatePhoneAndAge(nextPhone, nextAge);

  const strOrKeep = (val: unknown, prev: unknown) =>
    typeof val === 'string' ? val.trim() : ((prev as string) ?? '');

  const now = new Date().toISOString();
  const updated = {
    ...existing.Item,
    name: typeof args.name === 'string' && args.name.trim() ? args.name.trim() : existing.Item.name,
    phone: nextPhone,
    age: nextAge,
    allergies:
      typeof args.allergies === 'string' && args.allergies.trim()
        ? args.allergies.trim()
        : existing.Item.allergies,
    keloidHistory: strOrKeep(args.keloidHistory, existing.Item.keloidHistory),
    scars: strOrKeep(args.scars, existing.Item.scars),
    recentTanning: strOrKeep(args.recentTanning, existing.Item.recentTanning),
    photosensitisingMeds: strOrKeep(args.photosensitisingMeds, existing.Item.photosensitisingMeds),
    abhaId: strOrKeep(args.abhaId, existing.Item.abhaId),
    // Reception cannot overwrite clinical medicalHistory or currentMedicines.
    medicalHistory:
      caller.role !== 'Reception'
        ? strOrKeep(args.medicalHistory, existing.Item.medicalHistory)
        : existing.Item.medicalHistory,
    currentMedicines:
      caller.role !== 'Reception'
        ? strOrKeep(args.currentMedicines, existing.Item.currentMedicines)
        : existing.Item.currentMedicines,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.PATIENT_TABLE!, Item: updated }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_PATIENT', 'Patient', patientId);
  return updated;
}

/**
 * Lists patients in the caller's clinic with pagination and optional search.
 */
export async function listPatients(caller: CallerContext, args: Record<string, unknown> = {}) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);
  const limit = typeof args.limit === 'number' && args.limit > 0 ? Math.min(args.limit, 50) : 20;
  const exclusiveStartKey = decodeNextToken(args.nextToken);

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.PATIENT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
      Limit: limit,
      ExclusiveStartKey: exclusiveStartKey,
    })
  );

  let items = res.Items ?? [];
  if (typeof args.search === 'string' && args.search.trim()) {
    const q = args.search.trim().toLowerCase();
    items = items.filter(
      (p) =>
        String(p.name ?? '').toLowerCase().includes(q) ||
        String(p.phone ?? '').includes(q) ||
        String(p.patientCode ?? '').toLowerCase().includes(q)
    );
  }
  if (caller.role === 'Reception') {
    items = items.map(({ medicalHistory: _m, currentMedicines: _c, ...rest }) => rest);
  }

  return { items, nextToken: encodeNextToken(res.LastEvaluatedKey) };
}

/**
 * Returns paginated minimal patient identity fields for Billing (id, patientCode, name, phone only).
 */
export async function listBillingPatients(caller: CallerContext, args: Record<string, unknown> = {}) {
  requireRole(caller, ['Billing', 'Doctor', 'Reception']);
  const limit = typeof args.limit === 'number' && args.limit > 0 ? Math.min(args.limit, 50) : 20;
  const exclusiveStartKey = decodeNextToken(args.nextToken);

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.PATIENT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ProjectionExpression: 'id, clinicId, patientCode, #n, phone',
      ExpressionAttributeNames: { '#n': 'name' },
      ExpressionAttributeValues: { ':cid': caller.clinicId },
      Limit: limit,
      ExclusiveStartKey: exclusiveStartKey,
    })
  );
  return { items: res.Items ?? [], nextToken: encodeNextToken(res.LastEvaluatedKey) };
}

/**
 * Adds a patient to today's IST queue, preventing duplicate active entries.
 */
export async function addToQueue(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');
  const visitTime = assertNonEmptyString(args.visitTime, 'visitTime');

  const pRes = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!pRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, pRes.Item.clinicId as string);

  const now = new Date().toISOString();
  const visitDate = todayIst();

  // Fetch today's IST queue entries for this clinic to check duplicates and assign tokenNumber.
  const existingQ = await ddb.send(
    new QueryCommand({
      TableName: process.env.QUEUE_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'visitDate = :vd',
      ExpressionAttributeValues: { ':cid': caller.clinicId, ':vd': visitDate },
    })
  );

  const todaysItems = existingQ.Items ?? [];
  const duplicate = todaysItems.some(
    (q) => q.patientId === patientId && q.status !== 'Done'
  );
  if (duplicate) {
    throw new Error('Conflict: Patient is already in today\'s queue.');
  }

  const entryId = randomUUID();
  const entry = {
    id: entryId,
    clinicId: caller.clinicId,
    patientId,
    tokenNumber: todaysItems.length + 1,
    visitDate,
    visitTime,
    status: 'Waiting',
    ownershipMode: args.ownershipMode === 'DoctorLed' ? 'DoctorLed' : 'ReceptionLed',
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.QUEUE_TABLE!, Item: entry }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'ADD_QUEUE', 'QueueEntry', entryId);
  return entry;
}

/**
 * Lists today's IST queue entries for the caller's clinic (resets automatically at midnight IST).
 */
export async function listQueue(caller: CallerContext, args: Record<string, unknown> = {}) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant', 'Billing']);
  const limit = typeof args.limit === 'number' && args.limit > 0 ? Math.min(args.limit, 50) : 25;
  const exclusiveStartKey = decodeNextToken(args.nextToken);
  const visitDate = todayIst();

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.QUEUE_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'visitDate = :vd',
      ExpressionAttributeValues: { ':cid': caller.clinicId, ':vd': visitDate },
      Limit: limit,
      ExclusiveStartKey: exclusiveStartKey,
    })
  );
  return { items: res.Items ?? [], nextToken: encodeNextToken(res.LastEvaluatedKey) };
}

/**
 * Updates QueueEntry status (Waiting -> InConsultation -> Done, or Reopen).
 * When moving one entry to InConsultation, any other active InConsultation entry
 * for today (IST) returns to Waiting. Reopening never unlocks a Finalised Visit.
 */
export async function updateQueueStatus(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);
  const queueEntryId = assertNonEmptyString(args.queueEntryId, 'queueEntryId');
  const status = assertNonEmptyString(args.status, 'status');

  if (!['Waiting', 'InConsultation', 'Done'].includes(status)) {
    throw new Error('ValidationError: status must be Waiting, InConsultation, or Done.');
  }

  const existing = await ddb.send(
    new GetCommand({ TableName: process.env.QUEUE_TABLE!, Key: { id: queueEntryId } })
  );
  if (!existing.Item) {
    throw new Error('NotFound: QueueEntry not found.');
  }
  assertSameClinic(caller, existing.Item.clinicId as string);

  // Enforce Clinic.queueOwnershipMode: when DoctorLed, Reception cannot advance/reopen status.
  const clinicRes = await ddb.send(
    new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })
  );
  const ownershipMode = (clinicRes.Item?.queueOwnershipMode as string | undefined) ?? 'ReceptionLed';
  if (ownershipMode === 'DoctorLed' && caller.role === 'Reception') {
    throw new Error('Forbidden: Clinic is in Doctor-led mode; Reception cannot change queue status.');
  }

  const now = new Date().toISOString();

  // Keep at most one patient InConsultation at a time per clinic (matching reference.html).
  if (status === 'InConsultation') {
    const active = await ddb.send(
      new QueryCommand({
        TableName: process.env.QUEUE_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'visitDate = :vd AND #s = :inc',
        ExpressionAttributeNames: { '#s': 'status' },
        ExpressionAttributeValues: {
          ':cid': caller.clinicId,
          ':vd': todayIst(),
          ':inc': 'InConsultation',
        },
      })
    );
    for (const other of active.Items ?? []) {
      if (other.id !== queueEntryId) {
        await ddb.send(
          new UpdateCommand({
            TableName: process.env.QUEUE_TABLE!,
            Key: { id: other.id },
            UpdateExpression: 'SET #s = :w, updatedAt = :u',
            ExpressionAttributeNames: { '#s': 'status' },
            ExpressionAttributeValues: { ':w': 'Waiting', ':u': now },
          })
        );
      }
    }
  }

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.QUEUE_TABLE!,
      Key: { id: queueEntryId },
      UpdateExpression: 'SET #s = :s, updatedAt = :u',
      ExpressionAttributeNames: { '#s': 'status' },
      ExpressionAttributeValues: { ':s': status, ':u': now },
    })
  );

  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'UPDATE_QUEUE_STATUS',
    'QueueEntry',
    queueEntryId
  );
  return { ...existing.Item, status, updatedAt: now };
}

/**
 * Records or withdraws a patient's Consent (Photo, Treatment, WhatsApp, SMS).
 */
export async function recordConsent(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');
  const type = assertNonEmptyString(args.type, 'type');
  if (!['Photo', 'Treatment', 'WhatsApp', 'SMS'].includes(type)) {
    throw new Error('ValidationError: Invalid consent type.');
  }
  if (typeof args.granted !== 'boolean') {
    throw new Error('ValidationError: granted must be a boolean.');
  }

  const pRes = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!pRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, pRes.Item.clinicId as string);

  const consentId = randomUUID();
  const now = new Date().toISOString();
  const item = {
    id: consentId,
    clinicId: caller.clinicId,
    patientId,
    type,
    granted: args.granted,
    recordedAt: args.granted ? now : undefined,
    withdrawnAt: args.granted ? undefined : now,
    recordedByStaffId: caller.sub,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.CONSENT_TABLE!, Item: item }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'RECORD_CONSENT', 'Consent', consentId);
  return item;
}
