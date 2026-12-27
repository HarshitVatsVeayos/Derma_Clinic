/**
 * File: amplify/functions/api-handler/billing.ts
 * Purpose: Handles Bill creation, Payment recording, and listing bills/payments
 * using integer paise and server-calculated paidAmountPaise, balancePaise, and status.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Bills never store or return diagnosis.
 * - Client-supplied paidAmountPaise, balancePaise, or status are ignored; server computes them.
 * - Admin is denied all billing access.
 */

import { GetCommand, PutCommand, QueryCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertPositiveInt,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

/**
 * Creates a Bill for a patient in the caller's clinic.
 * Optionally records an initial payment in paise on the server.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Billing).
 * @param args - { patientId, visitId?, billType, itemDescription, amountPaise, paidNowPaise?, mode? }.
 * @returns { bill, payment? }.
 */
export async function createBill(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);

  const patientId = assertNonEmptyString(args.patientId, 'patientId');
  const billType = assertNonEmptyString(args.billType, 'billType');
  const itemDescription = assertNonEmptyString(args.itemDescription, 'itemDescription');
  const amountPaise = assertPositiveInt(args.amountPaise, 'amountPaise');

  if (!['Consultation', 'Procedure', 'Package', 'Product'].includes(billType)) {
    throw new Error('ValidationError: Invalid billType.');
  }

  // Verify patient belongs to caller's clinic.
  const pRes = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!pRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, pRes.Item.clinicId as string);

  const billId = randomUUID();
  const now = new Date().toISOString();

  // Server initializes paidAmountPaise = 0, balancePaise = amountPaise, status = 'Unpaid'.
  const bill = {
    id: billId,
    clinicId: caller.clinicId,
    patientId,
    visitId: typeof args.visitId === 'string' ? args.visitId : undefined,
    billType,
    itemDescription,
    amountPaise,
    paidAmountPaise: 0,
    balancePaise: amountPaise,
    status: 'Unpaid',
    voided: false,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.BILL_TABLE!, Item: bill }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'CREATE_BILL', 'Bill', billId);

  let payment = null;
  if (typeof args.paidNowPaise === 'number' && args.paidNowPaise > 0) {
    const res = await recordPayment(caller, {
      billId,
      amountPaise: args.paidNowPaise,
      mode: args.mode ?? 'Cash',
    });
    payment = res.payment;
    return { bill: res.bill, payment };
  }

  return { bill, payment };
}

/**
 * Records a payment against a Bill and recomputes paidAmountPaise, balancePaise, and status on the server.
 *
 * @param caller - Verified CallerContext (Doctor, Reception, Billing).
 * @param args - { billId, amountPaise, mode }.
 * @returns { bill, payment }.
 */
export async function recordPayment(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);

  const billId = assertNonEmptyString(args.billId, 'billId');
  const amountPaise = assertPositiveInt(args.amountPaise, 'amountPaise');
  const mode = assertNonEmptyString(args.mode, 'mode');

  if (!['Cash', 'UPI', 'Card'].includes(mode)) {
    throw new Error('ValidationError: mode must be Cash, UPI, or Card.');
  }

  const billRes = await ddb.send(
    new GetCommand({ TableName: process.env.BILL_TABLE!, Key: { id: billId } })
  );
  if (!billRes.Item) {
    throw new Error('NotFound: Bill not found.');
  }
  assertSameClinic(caller, billRes.Item.clinicId as string);

  if (billRes.Item.voided) {
    throw new Error('ValidationError: Cannot pay a voided bill.');
  }

  const currentBalance = billRes.Item.balancePaise as number;
  if (amountPaise > currentBalance) {
    throw new Error('ValidationError: Payment exceeds remaining bill balance.');
  }

  const paymentId = randomUUID();
  const now = new Date().toISOString();
  const receiptCode = `RC-${paymentId.slice(0, 6).toUpperCase()}`;

  const payment = {
    id: paymentId,
    clinicId: caller.clinicId,
    billId,
    patientId: billRes.Item.patientId,
    receiptCode,
    amountPaise,
    mode,
    paidAt: now,
    recordedByStaffId: caller.sub,
    voided: false,
    createdAt: now,
    updatedAt: now,
  };

  // Server computes new totals and status.
  const newPaid = (billRes.Item.paidAmountPaise as number) + amountPaise;
  const newBalance = (billRes.Item.amountPaise as number) - newPaid;
  const newStatus = newBalance === 0 ? 'Paid' : newPaid > 0 ? 'Partial' : 'Unpaid';

  const updatedBill = {
    ...billRes.Item,
    paidAmountPaise: newPaid,
    balancePaise: newBalance,
    status: newStatus,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.PAYMENT_TABLE!, Item: payment }));
  await ddb.send(new PutCommand({ TableName: process.env.BILL_TABLE!, Item: updatedBill }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'RECORD_PAYMENT', 'Payment', paymentId);

  return { bill: updatedBill, payment };
}

/**
 * Lists Bills in the caller's clinic (Doctor, Reception, Billing, Assistant).
 * Never includes diagnosis.
 */
export async function listBills(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing', 'Assistant']);
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.BILL_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  return res.Items ?? [];
}

/**
 * Lists Payments in the caller's clinic (Doctor, Reception, Billing).
 */
export async function listPayments(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.PAYMENT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  return res.Items ?? [];
}
