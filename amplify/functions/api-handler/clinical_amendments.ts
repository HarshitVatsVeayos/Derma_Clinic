/**
 * File: amplify/functions/api-handler/clinical_amendments.ts
 * Purpose: Handles Visit finalisation (with diagnosis/explicit-none validation & frozen
 * clinician snapshots), atomic v2+ amendments, deduplicated timeline, and printable Rx.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Only Doctor can finalise or amend visits.
 * - Reception prints ONLY the latest Finalised version (never drafts), with AuditLog.
 * - Amendments copy LesionPins as new records and never duplicate bills or payments.
 */

import {
  GetCommand,
  PutCommand,
  QueryCommand,
  TransactWriteCommand,
} from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';
import { listVisitVersions } from './clinical_queries';

/**
 * Finalises a Draft Visit (Doctor only), locking it and freezing 6 clinic/doctor snapshots.
 * Enforces non-empty diagnosis and explicit medicine/follow-up choices on the server.
 */
export async function finaliseVisit(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');

  const visitRes = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!visitRes.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  const existing = visitRes.Item;
  assertSameClinic(caller, existing.clinicId as string);
  if (existing.status === 'Finalised') {
    throw new Error('Forbidden: Visit is already Finalised.');
  }

  const diagnosis =
    typeof args.diagnosis === 'string' && args.diagnosis.trim()
      ? args.diagnosis.trim()
      : String(existing.diagnosis ?? '').trim();
  if (!diagnosis) {
    throw new Error('ValidationError: Diagnosis is required to finalise a visit.');
  }

  const noMedicines =
    typeof args.noMedicines === 'boolean' ? args.noMedicines : Boolean(existing.noMedicines);
  const noFollowUp =
    typeof args.noFollowUp === 'boolean' ? args.noFollowUp : Boolean(existing.noFollowUp);
  const followUpDate =
    typeof args.followUpDate === 'string'
      ? args.followUpDate.trim()
      : String(existing.followUpDate ?? '').trim();
  const followUpReason =
    typeof args.followUpReason === 'string'
      ? args.followUpReason.trim()
      : String(existing.followUpReason ?? '').trim();

  const [rxRes, clinicRes, staffRes] = await Promise.all([
    ddb.send(new GetCommand({ TableName: process.env.PRESCRIPTION_TABLE!, Key: { id: visitId } })),
    ddb.send(new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })),
    ddb.send(
      new QueryCommand({
        TableName: process.env.STAFF_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: '#r = :doc',
        ExpressionAttributeNames: { '#r': 'role' },
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':doc': 'Doctor' },
      })
    ),
  ]);

  const items = Array.isArray(rxRes.Item?.items) ? rxRes.Item.items : [];
  if (items.length === 0 && !noMedicines) {
    throw new Error('ValidationError: Add at least one medicine or select No medicines this visit.');
  }
  if (!followUpDate && !noFollowUp) {
    throw new Error('ValidationError: Choose a follow-up date or select No follow-up planned.');
  }

  const clinic = clinicRes.Item;
  const doctor = staffRes.Items?.[0];
  const now = new Date().toISOString();
  const rootVisitId = (existing.rootVisitId as string | undefined) ?? visitId;

  const updated = {
    ...existing,
    diagnosis,
    noMedicines,
    noFollowUp,
    followUpDate: noFollowUp ? '' : followUpDate,
    followUpReason: noFollowUp ? '' : followUpReason,
    status: 'Finalised',
    finalisedAt: now,
    updatedAt: now,
    doctorDisplayNameSnapshot: String(doctor?.name ?? ''),
    clinicNameSnapshot: String(clinic?.name ?? ''),
    qualificationsSnapshot: String(doctor?.qualification ?? ''),
    registrationNumberSnapshot: String(doctor?.registrationNo ?? ''),
    clinicAddressSnapshot: String(clinic?.address ?? ''),
    clinicContactPhoneSnapshot: String(doctor?.phone ?? ''),
  };

  const transactItems: NonNullable<ConstructorParameters<typeof TransactWriteCommand>[0]['TransactItems']> = [
    {
      Put: {
        TableName: process.env.VISIT_TABLE!,
        Item: updated,
        ConditionExpression: '#s = :draft',
        ExpressionAttributeNames: { '#s': 'status' },
        ExpressionAttributeValues: { ':draft': 'Draft' },
      },
    },
    {
      Update: {
        TableName: process.env.PATIENT_TABLE!,
        Key: { id: existing.patientId as string },
        UpdateExpression: 'SET lastVisitDate = :lvd, updatedAt = :u',
        ExpressionAttributeValues: { ':lvd': existing.visitDate, ':u': now },
      },
    },
  ];

  // Clear openAmendmentVisitId on root visit when finalising a v2+ amendment.
  if (rootVisitId !== visitId) {
    transactItems.push({
      Update: {
        TableName: process.env.VISIT_TABLE!,
        Key: { id: rootVisitId },
        UpdateExpression: 'REMOVE openAmendmentVisitId SET updatedAt = :u',
        ExpressionAttributeValues: { ':u': now },
      },
    });
  }

  await ddb.send(new TransactWriteCommand({ TransactItems: transactItems }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'FINALISE_VISIT', 'Visit', visitId);
  return updated;
}

/**
 * Creates a v2+ Draft amendment from a Finalised Visit (Doctor only).
 * - Atomically allows at most one open amendment draft per rootVisitId.
 * - Deterministic ID `${rootVisitId}_v${nextVersion}` prevents concurrent duplicate versions.
 * - Copies LesionPins as new records with the same lesionCode; never edits v1 pins.
 * - Never duplicates Bills or Payments.
 */
export async function amendVisit(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');

  const res = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  if (res.Item.status !== 'Finalised') {
    throw new Error('ValidationError: Only a Finalised visit can be amended.');
  }

  const rootVisitId = (res.Item.rootVisitId as string | undefined) ?? visitId;
  const versions = await listVisitVersions(caller.clinicId, rootVisitId);
  const openDraft = versions.find((v) => v.status === 'Draft');
  if (openDraft) {
    throw new Error('Conflict: An open amendment draft already exists for this visit.');
  }

  const finalisedVersions = versions.filter((v) => v.status === 'Finalised');
  const source = finalisedVersions[finalisedVersions.length - 1] ?? res.Item;
  const maxVersion = versions.reduce((m, v) => Math.max(m, Number(v.version ?? 1)), 1);
  const nextVersion = maxVersion + 1;
  const newVisitId = `${rootVisitId}_v${nextVersion}`;
  const now = new Date().toISOString();

  const [pinsRes, rxRes] = await Promise.all([
    ddb.send(
      new QueryCommand({
        TableName: process.env.LESION_PIN_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'visitId = :vid',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':vid': source.id },
      })
    ),
    ddb.send(
      new GetCommand({ TableName: process.env.PRESCRIPTION_TABLE!, Key: { id: source.id as string } })
    ),
  ]);

  const draftVisit = {
    id: newVisitId,
    clinicId: caller.clinicId,
    patientId: source.patientId,
    doctorId: caller.sub,
    queueEntryId: source.queueEntryId,
    visitDate: source.visitDate,
    status: 'Draft',
    version: nextVersion,
    rootVisitId,
    parentVisitId: source.id,
    chiefComplaint: source.chiefComplaint ?? '',
    complaintDuration: source.complaintDuration ?? '',
    diagnosis: source.diagnosis ?? '',
    clinicalNotes: source.clinicalNotes ?? '',
    followUpDate: source.followUpDate ?? '',
    followUpReason: source.followUpReason ?? '',
    noMedicines: Boolean(source.noMedicines),
    noFollowUp: Boolean(source.noFollowUp),
    bsaPercent: source.bsaPercent ?? 0,
    addenda: source.addenda ?? [],
    isArchived: false,
    createdAt: now,
    updatedAt: now,
  };

  const transactItems: NonNullable<ConstructorParameters<typeof TransactWriteCommand>[0]['TransactItems']> = [
    {
      Update: {
        TableName: process.env.VISIT_TABLE!,
        Key: { id: rootVisitId },
        UpdateExpression: 'SET openAmendmentVisitId = :nid, updatedAt = :u',
        ConditionExpression: 'attribute_not_exists(openAmendmentVisitId)',
        ExpressionAttributeValues: { ':nid': newVisitId, ':u': now },
      },
    },
    {
      Put: {
        TableName: process.env.VISIT_TABLE!,
        Item: draftVisit,
        ConditionExpression: 'attribute_not_exists(id)',
      },
    },
  ];

  if (rxRes.Item) {
    transactItems.push({
      Put: {
        TableName: process.env.PRESCRIPTION_TABLE!,
        Item: {
          ...rxRes.Item,
          id: newVisitId,
          visitId: newVisitId,
          createdAt: now,
          updatedAt: now,
        },
        ConditionExpression: 'attribute_not_exists(id)',
      },
    });
  }

  await ddb.send(new TransactWriteCommand({ TransactItems: transactItems }));

  // Copy LesionPins as brand-new records with the same lesionCode; v1 pins stay untouched.
  for (const pin of pinsRes.Items ?? []) {
    const copiedPinId = randomUUID();
    await ddb.send(
      new PutCommand({
        TableName: process.env.LESION_PIN_TABLE!,
        Item: {
          ...pin,
          id: copiedPinId,
          visitId: newVisitId,
          createdAt: now,
          updatedAt: now,
        },
      })
    );
  }

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'AMEND_VISIT', 'Visit', newVisitId);
  return draftVisit;
}
