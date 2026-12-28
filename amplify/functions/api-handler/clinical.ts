/**
 * File: amplify/functions/api-handler/clinical.ts
 * Purpose: Handles Visit, LesionPin, Prescription, Visit Finalisation/Addenda,
 * and Reception's dedicated getPrintablePrescription query.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Only Doctor can create/edit/finalise Visits, LesionPins, and Prescriptions.
 * - Finalised visits are locked; reopening QueueEntry never unlocks them.
 * - Reception has NO direct access to Visit/LesionPin/Prescription; Reception can only
 *   call getPrintablePrescription for Finalised visits in their own clinic (+ AuditLog).
 * - Billing & Admin have NO access to any clinical operations.
 */

import { DeleteCommand, GetCommand, PutCommand, QueryCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertRange01,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

/**
 * Fetches a Visit and verifies it belongs to caller's clinic and is still Draft.
 */
async function assertDraftVisit(caller: CallerContext, visitId: string) {
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  if (res.Item.status === 'Finalised') {
    throw new Error('Forbidden: Visit is Finalised and locked. Add an addendum instead.');
  }
  return res.Item;
}

/**
 * Creates a new Draft Visit for a patient in the Doctor's clinic.
 *
 * @param caller - Verified CallerContext (Doctor only).
 * @param args - { patientId, queueEntryId?, chiefComplaint?, complaintDuration? }.
 * @returns Newly created Draft Visit.
 */
export async function createVisit(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');

  const pRes = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!pRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, pRes.Item.clinicId as string);

  const visitId = randomUUID();
  const now = new Date().toISOString();
  const visit = {
    id: visitId,
    clinicId: caller.clinicId,
    patientId,
    doctorId: caller.sub,
    queueEntryId: typeof args.queueEntryId === 'string' ? args.queueEntryId : undefined,
    visitDate: now.slice(0, 10),
    status: 'Draft',
    version: 1,
    rootVisitId: visitId,
    chiefComplaint: typeof args.chiefComplaint === 'string' ? args.chiefComplaint.trim() : '',
    complaintDuration: typeof args.complaintDuration === 'string' ? args.complaintDuration.trim() : '',
    diagnosis: typeof args.diagnosis === 'string' ? args.diagnosis.trim() : '',
    clinicalNotes: typeof args.clinicalNotes === 'string' ? args.clinicalNotes.trim() : '',
    followUpDate: typeof args.followUpDate === 'string' ? args.followUpDate : '',
    followUpReason: typeof args.followUpReason === 'string' ? args.followUpReason.trim() : '',
    noMedicines: Boolean(args.noMedicines),
    noFollowUp: Boolean(args.noFollowUp),
    bsaPercent: 0,
    addenda: [],
    isArchived: false,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.VISIT_TABLE!, Item: visit }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'CREATE_VISIT', 'Visit', visitId);
  return visit;
}

/**
 * Updates a Draft Visit (Doctor only). Rejects if Visit.status === 'Finalised'.
 */
export async function updateVisit(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');
  const existing = await assertDraftVisit(caller, visitId);

  const now = new Date().toISOString();
  const updated = {
    ...existing,
    chiefComplaint:
      typeof args.chiefComplaint === 'string' ? args.chiefComplaint.trim() : existing.chiefComplaint,
    complaintDuration:
      typeof args.complaintDuration === 'string'
        ? args.complaintDuration.trim()
        : existing.complaintDuration,
    diagnosis: typeof args.diagnosis === 'string' ? args.diagnosis.trim() : existing.diagnosis,
    clinicalNotes:
      typeof args.clinicalNotes === 'string' ? args.clinicalNotes.trim() : existing.clinicalNotes,
    followUpDate:
      typeof args.followUpDate === 'string' ? args.followUpDate : existing.followUpDate,
    followUpReason:
      typeof args.followUpReason === 'string'
        ? args.followUpReason.trim()
        : existing.followUpReason,
    noMedicines:
      typeof args.noMedicines === 'boolean' ? args.noMedicines : Boolean(existing.noMedicines),
    noFollowUp:
      typeof args.noFollowUp === 'boolean' ? args.noFollowUp : Boolean(existing.noFollowUp),
    bsaPercent: typeof args.bsaPercent === 'number' ? args.bsaPercent : existing.bsaPercent,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.VISIT_TABLE!, Item: updated }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_VISIT', 'Visit', visitId);
  return updated;
}

/**
 * Appends a dated addendum to a Finalised Visit (Doctor only).
 * Never alters or unlocks the original finalised visit fields.
 */
export async function addVisitAddendum(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');
  const text = assertNonEmptyString(args.text, 'text');

  const res = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  if (res.Item.status !== 'Finalised') {
    throw new Error('ValidationError: Addenda are only for Finalised visits.');
  }

  const now = new Date().toISOString();
  const addendum = { text, addedAt: now, addedByStaffId: caller.sub };
  const addenda = [...((res.Item.addenda as unknown[]) ?? []), addendum];

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.VISIT_TABLE!,
      Key: { id: visitId },
      UpdateExpression: 'SET addenda = :a, updatedAt = :u',
      ExpressionAttributeValues: { ':a': addenda, ':u': now },
    })
  );

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'ADD_VISIT_ADDENDUM', 'Visit', visitId);
  return { ...res.Item, addenda, updatedAt: now };
}

/**
 * Gets a single Visit (Doctor and Assistant only; Reception & Billing are denied).
 */
export async function getVisit(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Assistant']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');

  const res = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  return res.Item;
}

/**
 * Creates or updates a LesionPin on a Draft Visit (Doctor only).
 * Validates side (front | back | face) and normalized x,y coordinates in [0, 1].
 */
export async function upsertLesionPin(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');
  const visit = await assertDraftVisit(caller, visitId);

  const side = assertNonEmptyString(args.side, 'side');
  if (!['front', 'back', 'face', 'scalp', 'palms_soles', 'nails', 'child_body', 'child_back'].includes(side)) {
    throw new Error('ValidationError: Invalid atlas mode side.');
  }
  const x = assertRange01(args.x, 'x');
  const y = assertRange01(args.y, 'y');
  const zoneCode = assertNonEmptyString(args.zoneCode, 'zoneCode');
  const lesionType = assertNonEmptyString(args.lesionType, 'lesionType');
  const severity = assertNonEmptyString(args.severity, 'severity');
  const symptom = assertNonEmptyString(args.symptom, 'symptom');

  const pinId = typeof args.pinId === 'string' && args.pinId ? args.pinId : randomUUID();
  const lesionCode =
    typeof args.lesionCode === 'string' && args.lesionCode.trim()
      ? args.lesionCode.trim()
      : `L-${pinId.slice(0, 4).toUpperCase()}`;
  const now = new Date().toISOString();
  const pin = {
    id: pinId,
    clinicId: caller.clinicId,
    patientId: visit.patientId,
    visitId,
    lesionCode,
    zoneCode,
    side,
    x,
    y,
    lesionType,
    severity,
    symptom,
    extentPercent: typeof args.extentPercent === 'number' ? args.extentPercent : 20,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.LESION_PIN_TABLE!, Item: pin }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPSERT_LESION_PIN', 'LesionPin', pinId);
  return pin;
}

/**
 * Deletes a LesionPin from a Draft Visit (Doctor only).
 */
export async function deleteLesionPin(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const pinId = assertNonEmptyString(args.pinId, 'pinId');

  const res = await ddb.send(
    new GetCommand({ TableName: process.env.LESION_PIN_TABLE!, Key: { id: pinId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: LesionPin not found.');
  }
  await assertDraftVisit(caller, res.Item.visitId as string);

  await ddb.send(new DeleteCommand({ TableName: process.env.LESION_PIN_TABLE!, Key: { id: pinId } }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'DELETE_LESION_PIN', 'LesionPin', pinId);
  return { deleted: true, id: pinId };
}

/**
 * Lists LesionPins for a Visit (Doctor & Assistant only).
 */
export async function listLesionPins(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Assistant']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.LESION_PIN_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'visitId = :vid',
      ExpressionAttributeValues: { ':cid': caller.clinicId, ':vid': visitId },
    })
  );
  return res.Items ?? [];
}

/**
 * Lists all LesionPins across visits for a patient in the caller's clinic
 * so persistent lesionCode IDs can be carried across follow-up visits.
 */
export async function listPatientLesions(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Assistant']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');

  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.LESION_PIN_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'patientId = :pid',
      ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': patientId },
    })
  );
  return res.Items ?? [];
}

/**
 * Creates or updates a Prescription on a Draft Visit (Doctor only).
 */
export async function upsertPrescription(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');
  const visit = await assertDraftVisit(caller, visitId);

  if (!Array.isArray(args.items)) {
    throw new Error('ValidationError: items array is required.');
  }

  const rxId = typeof args.prescriptionId === 'string' && args.prescriptionId
    ? args.prescriptionId
    : visitId; // One prescription per visit by default.
  const now = new Date().toISOString();
  const rx = {
    id: rxId,
    clinicId: caller.clinicId,
    visitId,
    patientId: visit.patientId,
    doctorId: caller.sub,
    items: args.items,
    followUpDate: typeof args.followUpDate === 'string' ? args.followUpDate : '',
    isArchived: false,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.PRESCRIPTION_TABLE!, Item: rx }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPSERT_PRESCRIPTION', 'Prescription', rxId);
  return rx;
}

