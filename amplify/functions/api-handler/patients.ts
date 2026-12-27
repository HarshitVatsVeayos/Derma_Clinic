/**
 * File: amplify/functions/api-handler/patients.ts
 * Purpose: Handles Patient registration/profile/billing projection, Today's Queue,
 * and Patient Consent records with strict clinic isolation.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Admin is denied all access to Patient, QueueEntry, and Consent PHI.
 * - Billing reads patients only via listBillingPatients (projects id, patientCode, name, phone).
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
  writeAuditLog,
} from '../shared/auth-context';

/**
 * Registers a new patient in the caller's clinic and optionally adds them to today's queue.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { name, age, sex, fitzpatrickSkinType, allergies?, phone?, visitTime? }.
 * @returns { patient, queueEntry? }.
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
  if (!Number.isInteger(age) || age < 0 || age > 120) {
    throw new Error('ValidationError: age must be an integer between 0 and 120.');
  }

  const phone = typeof args.phone === 'string' ? args.phone.trim() : '';
  if (phone && !/^\d{10}$/.test(phone)) {
    throw new Error('ValidationError: phone must be 10 digits.');
  }

  const patientId = randomUUID();
  const now = new Date().toISOString();
  const patientCode = `P-${patientId.slice(0, 6).toUpperCase()}`;

  const patient = {
    id: patientId,
    clinicId: caller.clinicId,
    patientCode,
    name,
    phone,
    age,
    sex,
    fitzpatrickSkinType: skin,
    allergies: typeof args.allergies === 'string' && args.allergies.trim() ? args.allergies.trim() : 'None',
    medicalHistory: typeof args.medicalHistory === 'string' ? args.medicalHistory.trim() : '',
    currentMedicines: typeof args.currentMedicines === 'string' ? args.currentMedicines.trim() : '',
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
 * Updates patient demographics (and clinical history for Doctor/Assistant only).
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { patientId, name?, age?, phone?, allergies?, medicalHistory?, currentMedicines? }.
 * @returns Updated Patient record.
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

  const now = new Date().toISOString();
  const updated = {
    ...existing.Item,
    name: typeof args.name === 'string' && args.name.trim() ? args.name.trim() : existing.Item.name,
    phone: typeof args.phone === 'string' ? args.phone.trim() : existing.Item.phone,
    age: typeof args.age === 'number' && Number.isInteger(args.age) ? args.age : existing.Item.age,
    allergies:
      typeof args.allergies === 'string' && args.allergies.trim()
        ? args.allergies.trim()
        : existing.Item.allergies,
    // Reception cannot overwrite clinical medicalHistory or currentMedicines.
    medicalHistory:
      caller.role !== 'Reception' && typeof args.medicalHistory === 'string'
        ? args.medicalHistory.trim()
        : existing.Item.medicalHistory,
    currentMedicines:
      caller.role !== 'Reception' && typeof args.currentMedicines === 'string'
        ? args.currentMedicines.trim()
        : existing.Item.currentMedicines,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.PATIENT_TABLE!, Item: updated }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_PATIENT', 'Patient', patientId);
  return updated;
}

/**
 * Lists patients in the caller's clinic (Doctor, Reception, Assistant).
 *
 * @param caller - Verified CallerContext.
 * @returns Array of Patient records scoped to caller.clinicId.
 */
export async function listPatients(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.PATIENT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  const items = res.Items ?? [];
  // Strip clinical history fields for Reception.
  if (caller.role === 'Reception') {
    return items.map(({ medicalHistory: _m, currentMedicines: _c, ...rest }) => rest);
  }
  return items;
}

/**
 * Returns minimal patient identity fields for Billing (only id, patientCode, name, phone).
 *
 * @param caller - Verified CallerContext (Billing, Doctor, Reception).
 * @returns Array of projected patient records without clinical PHI.
 */
export async function listBillingPatients(caller: CallerContext) {
  requireRole(caller, ['Billing', 'Doctor', 'Reception']);

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.PATIENT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ProjectionExpression: 'id, clinicId, patientCode, #n, phone',
      ExpressionAttributeNames: { '#n': 'name' },
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  return res.Items ?? [];
}

/**
 * Adds a patient in the caller's clinic to today's visit queue.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { patientId, visitTime, ownershipMode? }.
 * @returns Created QueueEntry record.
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
  const visitDate = now.slice(0, 10);

  // Count existing entries today in this clinic to assign next tokenNumber.
  const existingQ = await ddb.send(
    new QueryCommand({
      TableName: process.env.QUEUE_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'visitDate = :vd',
      ExpressionAttributeValues: { ':cid': caller.clinicId, ':vd': visitDate },
    })
  );

  const entryId = randomUUID();
  const entry = {
    id: entryId,
    clinicId: caller.clinicId,
    patientId,
    tokenNumber: (existingQ.Items?.length ?? 0) + 1,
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
 * Lists queue entries for the caller's clinic.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant, Billing).
 * @returns Array of QueueEntry records.
 */
export async function listQueue(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant', 'Billing']);
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.QUEUE_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  return res.Items ?? [];
}

/**
 * Updates QueueEntry status (Waiting -> InConsultation -> Done, or Reopen).
 * Note: Reopening a QueueEntry NEVER unlocks a Finalised Visit.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { queueEntryId, status }.
 * @returns Updated QueueEntry.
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

  const now = new Date().toISOString();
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
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { patientId, type, granted }.
 * @returns Created/updated Consent record.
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
