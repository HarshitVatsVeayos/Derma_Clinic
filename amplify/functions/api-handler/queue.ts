/**
 * File: amplify/functions/api-handler/queue.ts
 * Purpose: Handles Today's IST Queue check-in (idempotent single conditional write),
 * paginated listing, and status transitions with server-enforced queueOwnershipMode.
 * Used by: amplify/functions/api-handler/handler.ts, patients.ts, and appointments.ts.
 * Security note:
 * - Clinic-scoped via Cognito JWT; Admin is denied all queue access.
 * - When Clinic.queueOwnershipMode is DoctorLed, Reception cannot change queue status.
 */

import { GetCommand, PutCommand, QueryCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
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

/**
 * Atomically allocates the next daily IST token number for the caller's clinic.
 * Resets dailyQueueSeq once per IST date rollover (seeded above any legacy entries
 * from the same day) and retries if two concurrent requests race on the rollover.
 */
async function nextDailyToken(clinicId: string, visitDate: string, now: string): Promise<number> {
  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      const res = await ddb.send(
        new UpdateCommand({
          TableName: process.env.CLINIC_TABLE!,
          Key: { id: clinicId },
          UpdateExpression: 'ADD dailyQueueSeq :one SET updatedAt = :u',
          ConditionExpression: 'dailyQueueDate = :vd',
          ExpressionAttributeValues: { ':one': 1, ':vd': visitDate, ':u': now },
          ReturnValues: 'UPDATED_NEW',
        })
      );
      return Number(res.Attributes?.dailyQueueSeq ?? 1);
    } catch (err: unknown) {
      const name = (err as { name?: string })?.name;
      if (name !== 'ConditionalCheckFailedException') throw err;

      // Seed above any existing entries for today's IST date on first rollover.
      const existingQ = await ddb.send(
        new QueryCommand({
          TableName: process.env.QUEUE_TABLE!,
          IndexName: 'byClinic',
          KeyConditionExpression: 'clinicId = :cid',
          FilterExpression: 'visitDate = :vd',
          ProjectionExpression: 'tokenNumber',
          ExpressionAttributeValues: { ':cid': clinicId, ':vd': visitDate },
        })
      );
      const maxExisting = (existingQ.Items ?? []).reduce(
        (m, q) => Math.max(m, Number(q.tokenNumber ?? 0)),
        0
      );
      const seedToken = maxExisting + 1;

      try {
        const resetRes = await ddb.send(
          new UpdateCommand({
            TableName: process.env.CLINIC_TABLE!,
            Key: { id: clinicId },
            UpdateExpression: 'SET dailyQueueDate = :vd, dailyQueueSeq = :init, updatedAt = :u',
            ConditionExpression: 'attribute_not_exists(dailyQueueDate) OR dailyQueueDate <> :vd',
            ExpressionAttributeValues: { ':vd': visitDate, ':init': seedToken, ':u': now },
            ReturnValues: 'UPDATED_NEW',
          })
        );
        return Number(resetRes.Attributes?.dailyQueueSeq ?? seedToken);
      } catch (resetErr: unknown) {
        const resetName = (resetErr as { name?: string })?.name;
        if (resetName !== 'ConditionalCheckFailedException') throw resetErr;
        // Another concurrent request won the date rollover; loop to ADD :one.
      }
    }
  }
  throw new Error('Conflict: Could not allocate daily queue token after retries.');
}

/**
 * Idempotently checks a patient into today's IST queue using ONE conditional write.
 * Never performs query-then-insert: deterministic key `${clinicId}_${visitDate}_${patientId}`
 * guarantees duplicate check-ins on the same IST date return the existing QueueEntry.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { patientId, visitTime, ownershipMode? }.
 * @returns Existing or newly created QueueEntry.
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
  const entryId = `${caller.clinicId}_${visitDate}_${patientId}`;

  const entry = {
    id: entryId,
    clinicId: caller.clinicId,
    patientId,
    tokenNumber: 0,
    visitDate,
    visitTime,
    status: 'Waiting',
    ownershipMode: args.ownershipMode === 'DoctorLed' ? 'DoctorLed' : 'ReceptionLed',
    createdAt: now,
    updatedAt: now,
  };

  try {
    // Single conditional write: succeeds only if not yet checked in today (IST).
    await ddb.send(
      new PutCommand({
        TableName: process.env.QUEUE_TABLE!,
        Item: entry,
        ConditionExpression: 'attribute_not_exists(id)',
      })
    );
  } catch (err: unknown) {
    const name = (err as { name?: string })?.name;
    if (name !== 'ConditionalCheckFailedException') throw err;
    // Duplicate check-in: return the existing QueueEntry without advancing token counters.
    const existing = await ddb.send(
      new GetCommand({ TableName: process.env.QUEUE_TABLE!, Key: { id: entryId } })
    );
    return existing.Item ?? entry;
  }

  // Only allocate a daily token number after the conditional insert succeeds.
  const tokenNumber = await nextDailyToken(caller.clinicId, visitDate, now);
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.QUEUE_TABLE!,
      Key: { id: entryId },
      UpdateExpression: 'SET tokenNumber = :tn, updatedAt = :u',
      ExpressionAttributeValues: { ':tn': tokenNumber, ':u': now },
    })
  );

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'ADD_QUEUE', 'QueueEntry', entryId);
  return { ...entry, tokenNumber };
}

/**
 * Lists today's IST queue entries for the caller's clinic, sorted by tokenNumber,
 * enriched ONLY with basic patient identity (patientName, patientCode).
 */
export async function listQueue(caller: CallerContext, args: Record<string, unknown> = {}) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant', 'Billing']);
  const limit = typeof args.limit === 'number' && args.limit > 0 ? Math.min(args.limit, 50) : 25;
  const decoded = decodeNextToken(args.nextToken);
  const offset = typeof decoded?.offset === 'number' ? decoded.offset : 0;
  const visitDate = todayIst();

  // Loop DynamoDB pages so previous days' entries never cause an empty page for today.
  const allToday: Record<string, unknown>[] = [];
  let lastKey: Record<string, unknown> | undefined;
  do {
    const res = await ddb.send(
      new QueryCommand({
        TableName: process.env.QUEUE_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'visitDate = :vd',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':vd': visitDate },
        ExclusiveStartKey: lastKey,
      })
    );
    allToday.push(...((res.Items ?? []) as Record<string, unknown>[]));
    lastKey = res.LastEvaluatedKey as Record<string, unknown> | undefined;
  } while (lastKey);

  allToday.sort(
    (a, b) => Number(a.tokenNumber ?? 0) - Number(b.tokenNumber ?? 0)
  );
  const rawItems = allToday.slice(offset, offset + limit);
  const nextOffset = offset + rawItems.length < allToday.length ? offset + rawItems.length : null;
  const patientIds = Array.from(new Set(rawItems.map((q) => String(q.patientId ?? '')).filter(Boolean)));
  const patientMap = new Map<string, { name: string; patientCode: string }>();

  await Promise.all(
    patientIds.map(async (pid) => {
      const pRes = await ddb.send(
        new GetCommand({
          TableName: process.env.PATIENT_TABLE!,
          Key: { id: pid },
          ProjectionExpression: 'id, #n, patientCode',
          ExpressionAttributeNames: { '#n': 'name' },
        })
      );
      if (pRes.Item) {
        patientMap.set(pid, {
          name: String(pRes.Item.name ?? ''),
          patientCode: String(pRes.Item.patientCode ?? ''),
        });
      }
    })
  );

  const items = rawItems
    .map((q) => {
      const p = patientMap.get(String(q.patientId ?? ''));
      return {
        ...q,
        patientName: p?.name ?? '',
        patientCode: p?.patientCode ?? '',
      };
    });

  return { items, nextToken: nextOffset !== null ? encodeNextToken({ offset: nextOffset }) : null };
}

/**
 * Updates QueueEntry status (Waiting -> InConsultation -> Done, or Reopen).
 * Enforces Clinic.queueOwnershipMode on the server: when DoctorLed, Reception is rejected.
 * Reopening never unlocks a Finalised Visit.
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

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_QUEUE_STATUS', 'QueueEntry', queueEntryId);
  return { ...existing.Item, status, updatedAt: now };
}
