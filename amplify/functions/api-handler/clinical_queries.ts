/**
 * File: amplify/functions/api-handler/clinical_queries.ts
 * Purpose: Read-only clinical queries for deduplicated patient timeline and
 * Reception/Doctor printable prescription (always latest Finalised version).
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - fetchPatientTimeline is restricted to Doctor & Assistant (no Reception/Billing).
 * - getPrintablePrescription is restricted to Doctor & Reception, prints ONLY
 *   Finalised versions with frozen snapshots, and logs every view to AuditLog.
 */

import { GetCommand, QueryCommand } from '@aws-sdk/lib-dynamodb';
import {
  assertNonEmptyString,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

/**
 * Fetches all Visit versions sharing [rootVisitId] within [clinicId], sorted by version.
 */
export async function listVisitVersions(clinicId: string, rootVisitId: string) {
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.VISIT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'rootVisitId = :rid OR id = :rid',
      ExpressionAttributeValues: { ':cid': clinicId, ':rid': rootVisitId },
    })
  );
  return (res.Items ?? []).sort(
    (a, b) => Number(a.version ?? 1) - Number(b.version ?? 1)
  );
}

/**
 * Lists a patient's clinical visit timeline, deduplicating v2+ amendments by rootVisitId
 * so amendments never duplicate visit counts or timeline entries.
 */
export async function fetchPatientTimeline(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Assistant']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');

  const [visitsRes, pinsRes] = await Promise.all([
    ddb.send(
      new QueryCommand({
        TableName: process.env.VISIT_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'patientId = :pid',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': patientId },
      })
    ),
    ddb.send(
      new QueryCommand({
        TableName: process.env.LESION_PIN_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'patientId = :pid',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': patientId },
      })
    ),
  ]);

  const byRoot = new Map<string, Record<string, unknown>[]>();
  for (const v of visitsRes.Items ?? []) {
    const rid = String(v.rootVisitId ?? v.id);
    const list = byRoot.get(rid) ?? [];
    list.push(v);
    byRoot.set(rid, list);
  }

  const visits = Array.from(byRoot.values()).map((group) => {
    const sorted = group.sort((a, b) => Number(a.version ?? 1) - Number(b.version ?? 1));
    const finalised = sorted.filter((v) => v.status === 'Finalised');
    const latest = finalised.length > 0 ? finalised[finalised.length - 1] : sorted[sorted.length - 1];
    const openDraft = sorted.find((v) => v.status === 'Draft');
    return {
      ...latest,
      versionCount: sorted.length,
      openAmendmentVisitId: openDraft?.id ?? null,
    };
  });

  return { visits, pins: pinsRes.Items ?? [] };
}

/**
 * Dedicated printable prescription query for Doctor and Reception.
 * Always prints the latest Finalised version (never a Draft) using frozen snapshots.
 */
export async function getPrintablePrescription(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');

  const visitRes = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!visitRes.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  assertSameClinic(caller, visitRes.Item.clinicId as string);

  const rootVisitId = (visitRes.Item.rootVisitId as string | undefined) ?? visitId;
  const versions = await listVisitVersions(caller.clinicId, rootVisitId);
  const finalised = versions.filter((v) => v.status === 'Finalised');
  if (finalised.length === 0) {
    throw new Error('Forbidden: Only Finalised visits can be printed.');
  }
  const latestFinalised = finalised[finalised.length - 1];
  const printVisitId = latestFinalised.id as string;

  const [clinicRes, patientRes, rxRes, staffRes] = await Promise.all([
    ddb.send(new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })),
    ddb.send(
      new GetCommand({
        TableName: process.env.PATIENT_TABLE!,
        Key: { id: latestFinalised.patientId as string },
      })
    ),
    ddb.send(new GetCommand({ TableName: process.env.PRESCRIPTION_TABLE!, Key: { id: printVisitId } })),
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

  const doctor = staffRes.Items?.[0];
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'PRINT_RX_VIEW', 'Visit', printVisitId);

  return {
    visitId: printVisitId,
    version: Number(latestFinalised.version ?? 1),
    visitDate: latestFinalised.visitDate,
    clinicName: latestFinalised.clinicNameSnapshot || clinicRes.Item?.name || '',
    clinicAddress: latestFinalised.clinicAddressSnapshot || clinicRes.Item?.address || '',
    doctorName: latestFinalised.doctorDisplayNameSnapshot || doctor?.name || '',
    doctorQualification: latestFinalised.qualificationsSnapshot || doctor?.qualification || '',
    doctorRegistrationNo: latestFinalised.registrationNumberSnapshot || doctor?.registrationNo || '',
    patientName: patientRes.Item?.name ?? '',
    patientAge: patientRes.Item?.age ?? 0,
    patientAgeMonths: patientRes.Item?.ageMonths ?? 0,
    patientSex: patientRes.Item?.sex ?? '',
    patientAllergies: patientRes.Item?.allergies ?? 'None',
    diagnosis: latestFinalised.diagnosis ?? '',
    medicines: rxRes.Item?.items ?? [],
    followUpDate: latestFinalised.noFollowUp
      ? ''
      : (rxRes.Item?.followUpDate ?? latestFinalised.followUpDate ?? ''),
    followUpReason: latestFinalised.followUpReason ?? '',
  };
}
