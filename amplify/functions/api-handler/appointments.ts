/**
 * File: amplify/functions/api-handler/appointments.ts
 * Purpose: Handles booking appointments, listing upcoming appointments, and checking
 * a patient in to today's IST queue.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note: Clinic-scoped via Cognito JWT; Admin and Billing cannot book/check-in.
 */

import { GetCommand, PutCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
import { queryAll } from '../shared/ddb-pagination';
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
import { addToQueue } from './queue';

/**
 * Books a future or today appointment (IST date) for a patient in the caller's clinic.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { patientId, appointmentDate (YYYY-MM-DD), appointmentTime }.
 * @returns Newly created Appointment record.
 */
export async function bookAppointment(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);

  const patientId = assertNonEmptyString(args.patientId, 'patientId');
  const appointmentDate = assertNonEmptyString(args.appointmentDate, 'appointmentDate');
  const appointmentTime = assertNonEmptyString(args.appointmentTime, 'appointmentTime');

  if (appointmentDate < todayIst()) {
    throw new Error('ValidationError: Choose today or a later date (IST).');
  }

  const pRes = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!pRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, pRes.Item.clinicId as string);

  const apptId = randomUUID();
  const now = new Date().toISOString();
  const item = {
    id: apptId,
    clinicId: caller.clinicId,
    patientId,
    appointmentDate,
    appointmentTime,
    status: 'Booked',
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.APPOINTMENT_TABLE!, Item: item }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'BOOK_APPOINTMENT', 'Appointment', apptId);
  return item;
}

/**
 * Lists booked appointments for the caller's clinic.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @returns Array of booked Appointment records.
 */
export async function listAppointments(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);

  const items = await queryAll(ddb, {
    TableName: process.env.APPOINTMENT_TABLE!,
    IndexName: 'byClinic',
    KeyConditionExpression: 'clinicId = :cid',
    FilterExpression: '#s = :st',
    ExpressionAttributeNames: { '#s': 'status' },
    ExpressionAttributeValues: { ':cid': caller.clinicId, ':st': 'Booked' },
  });

  // Enrich with basic patient identity (name + P-code) so Reception never sees raw UUIDs.
  const uniquePids = Array.from(
    new Set(items.map((a) => String(a.patientId ?? '')).filter(Boolean))
  );
  const patientLookup = new Map<string, { name: string; patientCode: string }>();
  await Promise.all(
    uniquePids.map(async (pid) => {
      const pRes = await ddb.send(
        new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: pid } })
      );
      if (pRes.Item) {
        patientLookup.set(pid, {
          name: String(pRes.Item.name ?? ''),
          patientCode: String(pRes.Item.patientCode ?? ''),
        });
      }
    })
  );

  return items.map((a) => {
    const p = patientLookup.get(String(a.patientId ?? ''));
    return {
      ...a,
      patientName: p?.name ?? '',
      patientCode: p?.patientCode ?? '',
    };
  });
}

/**
 * Checks in a booked appointment by adding the patient to today's IST queue
 * and marking the appointment CheckedIn.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Assistant).
 * @param args - { appointmentId }.
 * @returns { appointment, queueEntry }.
 */
export async function checkInAppointment(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Assistant']);
  const appointmentId = assertNonEmptyString(args.appointmentId, 'appointmentId');

  const res = await ddb.send(
    new GetCommand({ TableName: process.env.APPOINTMENT_TABLE!, Key: { id: appointmentId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Appointment not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  if (res.Item.status !== 'Booked') {
    throw new Error('Conflict: Appointment has already been checked in or cancelled.');
  }

  // Add to today's IST queue (throws Conflict if patient is already in today's active queue).
  const queueEntry = await addToQueue(caller, {
    patientId: res.Item.patientId,
    visitTime: res.Item.appointmentTime,
  });

  const now = new Date().toISOString();
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.APPOINTMENT_TABLE!,
      Key: { id: appointmentId },
      UpdateExpression: 'SET #s = :st, updatedAt = :u',
      ExpressionAttributeNames: { '#s': 'status' },
      ExpressionAttributeValues: { ':st': 'CheckedIn', ':u': now },
    })
  );

  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'CHECKIN_APPOINTMENT',
    'Appointment',
    appointmentId
  );
  return {
    appointment: { ...res.Item, status: 'CheckedIn', updatedAt: now },
    queueEntry,
  };
}
