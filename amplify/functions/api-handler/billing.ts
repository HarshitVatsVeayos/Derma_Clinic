/**
 * File: amplify/functions/api-handler/billing.ts
 * Purpose: Handles Bill creation, atomic idempotent Payment & Doctor-only Refund
 * transactions in integer paise, Patient Ledger, and Clinic GST/Queue settings.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Bills never store or return diagnosis.
 * - Refunds are strictly Doctor-only.
 * - Payments and refunds use idempotencyKey + DynamoDB TransactWriteCommand so retries
 *   never record money twice.
 */

import {
  GetCommand,
  PutCommand,
  QueryCommand,
  TransactWriteCommand,
} from '@aws-sdk/lib-dynamodb';
import { createHash, randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertPositiveInt,
  assertSameClinic,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

/** Derives a deterministic DynamoDB key from clinicId + idempotencyKey. */
function deterministicId(clinicId: string, idempotencyKey: string): string {
  return createHash('sha256').update(`${clinicId}:${idempotencyKey}`).digest('hex').slice(0, 32);
}

/**
 * Creates a Bill for a patient in the caller's clinic.
 * Optionally records an initial payment in paise atomically.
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

  const pRes = await ddb.send(
    new GetCommand({ TableName: process.env.PATIENT_TABLE!, Key: { id: patientId } })
  );
  if (!pRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  assertSameClinic(caller, pRes.Item.clinicId as string);

  const billId = randomUUID();
  const now = new Date().toISOString();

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
      idempotencyKey: `${billId}-init`,
    });
    payment = res.payment;
    return { bill: res.bill, payment };
  }

  return { bill, payment };
}

/**
 * Atomically records a payment against a Bill using idempotencyKey + TransactWriteCommand.
 * Retrying with the same idempotencyKey returns the stored receipt without charging twice.
 */
export async function recordPayment(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception', 'Billing']);

  const billId = assertNonEmptyString(args.billId, 'billId');
  const amountPaise = assertPositiveInt(args.amountPaise, 'amountPaise');
  const mode = assertNonEmptyString(args.mode, 'mode');
  const idempotencyKey = assertNonEmptyString(args.idempotencyKey, 'idempotencyKey');

  if (!['Cash', 'UPI', 'Card'].includes(mode)) {
    throw new Error('ValidationError: mode must be Cash, UPI, or Card.');
  }

  const paymentId = deterministicId(caller.clinicId, idempotencyKey);

  // Return stored receipt immediately if this idempotencyKey already succeeded.
  const existingPay = await ddb.send(
    new GetCommand({ TableName: process.env.PAYMENT_TABLE!, Key: { id: paymentId } })
  );
  if (existingPay.Item) {
    assertSameClinic(caller, existingPay.Item.clinicId as string);
    const bRes = await ddb.send(
      new GetCommand({ TableName: process.env.BILL_TABLE!, Key: { id: existingPay.Item.billId as string } })
    );
    return { bill: bRes.Item, payment: existingPay.Item, idempotentReplay: true };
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
  const currentPaid = billRes.Item.paidAmountPaise as number;
  if (amountPaise > currentBalance) {
    throw new Error('ValidationError: Payment exceeds remaining bill balance.');
  }

  const now = new Date().toISOString();
  const receiptCode = `RC-${paymentId.slice(0, 6).toUpperCase()}`;

  const payment = {
    id: paymentId,
    clinicId: caller.clinicId,
    billId,
    patientId: billRes.Item.patientId,
    receiptCode,
    idempotencyKey,
    amountPaise,
    mode,
    paidAt: now,
    recordedByStaffId: caller.sub,
    voided: false,
    createdAt: now,
    updatedAt: now,
  };

  const newPaid = currentPaid + amountPaise;
  const newBalance = (billRes.Item.amountPaise as number) - newPaid;
  const newStatus = newBalance === 0 ? 'Paid' : newPaid > 0 ? 'Partial' : 'Unpaid';

  // Atomic DynamoDB transaction: insert payment + update bill balance conditionally.
  await ddb.send(
    new TransactWriteCommand({
      TransactItems: [
        {
          Put: {
            TableName: process.env.PAYMENT_TABLE!,
            Item: payment,
            ConditionExpression: 'attribute_not_exists(id)',
          },
        },
        {
          Update: {
            TableName: process.env.BILL_TABLE!,
            Key: { id: billId },
            UpdateExpression:
              'SET paidAmountPaise = :np, balancePaise = :nb, #s = :ns, updatedAt = :u',
            ConditionExpression: 'balancePaise = :cb',
            ExpressionAttributeNames: { '#s': 'status' },
            ExpressionAttributeValues: {
              ':np': newPaid,
              ':nb': newBalance,
              ':ns': newStatus,
              ':u': now,
              ':cb': currentBalance,
            },
          },
        },
      ],
    })
  );

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'RECORD_PAYMENT', 'Payment', paymentId);

  return {
    bill: { ...billRes.Item, paidAmountPaise: newPaid, balancePaise: newBalance, status: newStatus, updatedAt: now },
    payment,
  };
}

/**
 * Lists Bills in the caller's clinic (Doctor, Reception, Billing, Assistant).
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
 * Refunds part or all of an existing Payment receipt (Doctor-only, integer paise).
 * Uses idempotencyKey + DynamoDB TransactWriteCommand so retries never refund twice.
 */
export async function refundPayment(caller: CallerContext, args: Record<string, unknown>) {
  // Refunds are strictly Doctor-only.
  requireRole(caller, ['Doctor']);

  const paymentId = assertNonEmptyString(args.paymentId, 'paymentId');
  const amountPaise = assertPositiveInt(args.amountPaise, 'amountPaise');
  const idempotencyKey = assertNonEmptyString(args.idempotencyKey, 'idempotencyKey');

  const refundId = deterministicId(caller.clinicId, idempotencyKey);

  // Return stored refund immediately if this idempotencyKey already succeeded.
  const existingRefund = await ddb.send(
    new GetCommand({ TableName: process.env.PAYMENT_TABLE!, Key: { id: refundId } })
  );
  if (existingRefund.Item) {
    assertSameClinic(caller, existingRefund.Item.clinicId as string);
    const bRes = await ddb.send(
      new GetCommand({ TableName: process.env.BILL_TABLE!, Key: { id: existingRefund.Item.billId as string } })
    );
    return { refund: existingRefund.Item, bill: bRes.Item, idempotentReplay: true };
  }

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

  const billId = origRes.Item.billId as string;
  const billRes = await ddb.send(
    new GetCommand({ TableName: process.env.BILL_TABLE!, Key: { id: billId } })
  );
  if (!billRes.Item) {
    throw new Error('NotFound: Parent bill not found.');
  }

  const now = new Date().toISOString();
  const refundItem = {
    id: refundId,
    clinicId: caller.clinicId,
    billId,
    patientId: origRes.Item.patientId,
    receiptCode: `RF-${refundId.slice(0, 6).toUpperCase()}`,
    idempotencyKey,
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
  const currentPaid = billRes.Item.paidAmountPaise as number;
  const newPaid = Math.max(0, currentPaid - amountPaise);
  const newBalance = billTotal - newPaid;
  const newStatus = newBalance === 0 ? 'Paid' : newPaid > 0 ? 'Partial' : 'Unpaid';

  // Atomic DynamoDB transaction: insert refund + update bill balance conditionally.
  await ddb.send(
    new TransactWriteCommand({
      TransactItems: [
        {
          Put: {
            TableName: process.env.PAYMENT_TABLE!,
            Item: refundItem,
            ConditionExpression: 'attribute_not_exists(id)',
          },
        },
        {
          Update: {
            TableName: process.env.BILL_TABLE!,
            Key: { id: billId },
            UpdateExpression:
              'SET paidAmountPaise = :np, balancePaise = :nb, #s = :ns, updatedAt = :u',
            ConditionExpression: 'paidAmountPaise = :cp',
            ExpressionAttributeNames: { '#s': 'status' },
            ExpressionAttributeValues: {
              ':np': newPaid,
              ':nb': newBalance,
              ':ns': newStatus,
              ':u': now,
              ':cp': currentPaid,
            },
          },
        },
      ],
    })
  );

  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'REFUND_PAYMENT', 'Payment', refundId);

  return {
    refund: refundItem,
    bill: { ...billRes.Item, paidAmountPaise: newPaid, balancePaise: newBalance, status: newStatus, updatedAt: now },
  };
}

/**
 * Returns a patient's financial ledger (bills, payments, refunds, and server-computed totals in paise).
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
 * Returns clinic GST/UPI/queueOwnershipMode settings (defaults gstPercent to 0).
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
    queueOwnershipMode: (c.queueOwnershipMode as string | undefined) ?? 'ReceptionLed',
    adultDefaultAtlasMode: (c.adultDefaultAtlasMode as string | undefined) ?? 'front',
    childDefaultAtlasMode: (c.childDefaultAtlasMode as string | undefined) ?? 'child_body',
  };
}

const VALID_ATLAS_MODES = ['front', 'back', 'face', 'scalp', 'palms_soles', 'nails', 'child_body', 'child_back'];

/**
 * Updates clinic GSTIN, GST %, UPI ID, and default adult/child atlas modes (Doctor only).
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
    typeof args.gstPercent === 'number' &&
    Number.isInteger(args.gstPercent) &&
    args.gstPercent >= 0 &&
    args.gstPercent <= 100
      ? args.gstPercent
      : (res.Item.gstPercent ?? 0);

  const adultDefaultAtlasMode =
    typeof args.adultDefaultAtlasMode === 'string' && VALID_ATLAS_MODES.includes(args.adultDefaultAtlasMode)
      ? args.adultDefaultAtlasMode
      : ((res.Item.adultDefaultAtlasMode as string | undefined) ?? 'front');
  const childDefaultAtlasMode =
    typeof args.childDefaultAtlasMode === 'string' && VALID_ATLAS_MODES.includes(args.childDefaultAtlasMode)
      ? args.childDefaultAtlasMode
      : ((res.Item.childDefaultAtlasMode as string | undefined) ?? 'child_body');

  const now = new Date().toISOString();
  const updated = {
    ...res.Item,
    gstin: typeof args.gstin === 'string' ? args.gstin.trim() : (res.Item.gstin ?? ''),
    gstPercent,
    upiId: typeof args.upiId === 'string' ? args.upiId.trim() : (res.Item.upiId ?? ''),
    adultDefaultAtlasMode,
    childDefaultAtlasMode,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.CLINIC_TABLE!, Item: updated }));
  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'UPDATE_CLINIC_SETTINGS',
    'Clinic',
    caller.clinicId
  );
  return updated;
}
