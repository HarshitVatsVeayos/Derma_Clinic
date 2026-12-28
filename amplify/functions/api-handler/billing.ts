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

/**
 * Refunds part or all of an existing Payment receipt (integer paise).
 * Enforces that total refunds against a receipt never exceed the original receipt amount,
 * and recomputes the parent Bill's paidAmountPaise, balancePaise, and status on the server.
 */
export async function refundPayment(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);
  const paymentId = assertNonEmptyString(args.paymentId, 'paymentId');
  const amountPaise = assertPositiveInt(args.amountPaise, 'amountPaise');

  const origRes = await ddb.send(
    new GetCommand({ TableName: process.env.PAYMENT_TABLE!, Key: { id: paymentId } })
  );
  if (!origRes.Item) {
    throw new Error('NotFound: Receipt not found.');
  }
  assertSameClinic(caller, origRes.Item.clinicId as string);

  const origAmount = origRes.Item.amountPaise as number;
  if (origAmount <= 0) {
    throw new Error('ValidationError: Cannot refund a refund entry.');
  }

  // Sum prior refunds for this receipt in the same clinic.
  const allPayRes = await ddb.send(
    new QueryCommand({
      TableName: process.env.PAYMENT_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'refundOfPaymentId = :pid',
      ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': paymentId },
    })
  );
  const alreadyRefunded = (allPayRes.Items ?? []).reduce(
    (sum, p) => sum + Math.abs((p.amountPaise as number) ?? 0),
    0
  );
  const remaining = origAmount - alreadyRefunded;
  if (amountPaise > remaining) {
    throw new Error('ValidationError: Refund cannot exceed remaining receipt amount.');
  }

  const billRes = await ddb.send(
    new GetCommand({ TableName: process.env.BILL_TABLE!, Key: { id: origRes.Item.billId as string } })
  );
  if (!billRes.Item) {
    throw new Error('NotFound: Parent bill not found.');
  }

  const refundId = randomUUID();
  const now = new Date().toISOString();
  const refundItem = {
    id: refundId,
    clinicId: caller.clinicId,
    billId: origRes.Item.billId,
    patientId: origRes.Item.patientId,
    receiptCode: `RF-${refundId.slice(0, 6).toUpperCase()}`,
    amountPaise: -amountPaise,
    mode: origRes.Item.mode,
    paidAt: now,
    refundOfPaymentId: paymentId,
    recordedByStaffId: caller.sub,
    voided: false,
    createdAt: now,
    updatedAt: now,
  };

  const billTotal = billRes.Item.amountPaise as number;
  const newPaid = Math.max(0, (billRes.Item.paidAmountPaise as number) - amountPaise);
  const newBalance = billTotal - newPaid;
  const newStatus = newBalance === 0 ? 'Paid' : newPaid > 0 ? 'Partial' : 'Unpaid';

  const updatedBill = {
    ...billRes.Item,
    paidAmountPaise: newPaid,
    balancePaise: newBalance,
    status: newStatus,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.PAYMENT_TABLE!, Item: refundItem }));
  await ddb.send(new PutCommand({ TableName: process.env.BILL_TABLE!, Item: updatedBill }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'REFUND_PAYMENT', 'Payment', refundId);

  return { refund: refundItem, bill: updatedBill };
}

/**
 * Returns a patient's financial ledger (bills, payments, refunds, and server-computed totals in paise).
 * Never includes clinical diagnosis.
 */
export async function fetchPatientLedger(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);
  const patientId = assertNonEmptyString(args.patientId, 'patientId');

  const [billsRes, payRes] = await Promise.all([
    ddb.send(
      new QueryCommand({
        TableName: process.env.BILL_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'patientId = :pid',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': patientId },
      })
    ),
    ddb.send(
      new QueryCommand({
        TableName: process.env.PAYMENT_TABLE!,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'patientId = :pid',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': patientId },
      })
    ),
  ]);

  const bills = billsRes.Items ?? [];
  const payments = payRes.Items ?? [];
  const totalBilledPaise = bills.reduce((s, b) => s + ((b.amountPaise as number) ?? 0), 0);
  const netPaidPaise = payments.reduce((s, p) => s + ((p.amountPaise as number) ?? 0), 0);
  const balancePaise = totalBilledPaise - netPaidPaise;

  return {
    bills,
    payments,
    totalBilledPaise,
    netPaidPaise,
    balancePaise,
  };
}

/**
 * Returns clinic GST/UPI/letterhead settings (defaults gstPercent to 0).
 */
export async function getClinicBillingSettings(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })
  );
  const c = res.Item ?? {};
  return {
    clinicId: caller.clinicId,
    name: c.name ?? '',
    address: c.address ?? '',
    gstin: c.gstin ?? '',
    gstPercent: typeof c.gstPercent === 'number' ? c.gstPercent : 0,
    upiId: c.upiId ?? '',
  };
}

/**
 * Updates clinic GSTIN, GST %, UPI ID, name, or address (Doctor only).
 */
export async function updateClinicBillingSettings(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor']);
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Clinic not found.');
  }

  const gstPercent =
    typeof args.gstPercent === 'number' && Number.isInteger(args.gstPercent) && args.gstPercent >= 0 && args.gstPercent <= 100
      ? args.gstPercent
      : (res.Item.gstPercent ?? 0);

  const now = new Date().toISOString();
  const updated = {
    ...res.Item,
    gstin: typeof args.gstin === 'string' ? args.gstin.trim() : (res.Item.gstin ?? ''),
    gstPercent,
    upiId: typeof args.upiId === 'string' ? args.upiId.trim() : (res.Item.upiId ?? ''),
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.CLINIC_TABLE!, Item: updated }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_CLINIC_SETTINGS', 'Clinic', caller.clinicId);
  return updated;
}
