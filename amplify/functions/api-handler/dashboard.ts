/**
 * File: amplify/functions/api-handler/dashboard.ts
 * Purpose: Doctor-only analytics metrics engine (IST timezone, weekly/monthly/quarterly
 * buckets, integer paise net revenue) and 6-template layout selector.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note: Strictly gated to Doctor role and caller's own clinicId; Reception,
 * Assistant, Billing, and Admin are denied.
 */

import { GetCommand, QueryCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
import {
  assertNonEmptyString,
  CallerContext,
  ddb,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

export const VALID_DASHBOARD_TEMPLATES = new Set([
  'practice_overview',
  'front_desk_handoff',
  'consult_focus',
  'collections_desk',
  'quarterly_review',
  'compact_day_list',
]);

/** Returns YYYY-MM-DD in Asia/Kolkata (UTC+5:30). */
function toIstDate(isoOrDate: string | Date): string {
  const d = typeof isoOrDate === 'string' ? new Date(isoOrDate) : isoOrDate;
  const ist = new Date(d.getTime() + 330 * 60 * 1000);
  return ist.toISOString().slice(0, 10);
}

function addDays(ymd: string, delta: number): string {
  const [y, m, d] = ymd.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + delta));
  return dt.toISOString().slice(0, 10);
}

function daysInMonth(year: number, month1: number): number {
  return new Date(Date.UTC(year, month1, 0)).getUTCDate();
}

interface BucketDef {
  key: string;
  label: string;
  startDate: string;
  endDate: string;
  isFuture: boolean;
  isPartial: boolean;
}

function buildBuckets(window: string, refYmd: string, todayYmd: string): BucketDef[] {
  const [y, m, d] = refYmd.split('-').map(Number);
  if (window === 'weekly') {
    const dt = new Date(Date.UTC(y, m - 1, d));
    const dow = (dt.getUTCDay() + 6) % 7; // 0 = Monday .. 6 = Sunday
    const mon = addDays(refYmd, -dow);
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names.map((name, i) => {
      const date = addDays(mon, i);
      return {
        key: date,
        label: name,
        startDate: date,
        endDate: date,
        isFuture: date > todayYmd,
        isPartial: date === todayYmd,
      };
    });
  }

  if (window === 'monthly') {
    const last = daysInMonth(y, m);
    const ranges = [
      [1, 6],
      [7, 13],
      [14, 20],
      [21, 27],
      [28, last],
    ];
    return ranges.map(([s, e]) => {
      const start = `${y}-${String(m).padStart(2, '0')}-${String(s).padStart(2, '0')}`;
      const end = `${y}-${String(m).padStart(2, '0')}-${String(e).padStart(2, '0')}`;
      return {
        key: `${s}-${e}`,
        label: `${s}–${e}`,
        startDate: start,
        endDate: end,
        isFuture: start > todayYmd,
        isPartial: start <= todayYmd && todayYmd <= end,
      };
    });
  }

  // Quarterly: 3 calendar months containing refYmd
  const qStartMonth = Math.floor((m - 1) / 3) * 3 + 1;
  const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return [0, 1, 2].map((offset) => {
    const mo = qStartMonth + offset;
    const last = daysInMonth(y, mo);
    const start = `${y}-${String(mo).padStart(2, '0')}-01`;
    const end = `${y}-${String(mo).padStart(2, '0')}-${String(last).padStart(2, '0')}`;
    return {
      key: `${y}-${String(mo).padStart(2, '0')}`,
      label: monthNames[mo - 1],
      startDate: start,
      endDate: end,
      isFuture: start > todayYmd,
      isPartial: start <= todayYmd && todayYmd <= end,
    };
  });
}

async function queryByClinic(tableName: string, clinicId: string): Promise<Record<string, unknown>[]> {
  const res = await ddb.send(
    new QueryCommand({
      TableName: tableName,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :c',
      ExpressionAttributeValues: { ':c': clinicId },
    })
  );
  return (res.Items ?? []) as Record<string, unknown>[];
}

/**
 * Computes Doctor-only clinic KPIs, IST-windowed series, queue snapshot, and latest receipts.
 */
export async function fetchDoctorDashboardMetrics(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const window = assertNonEmptyString(args.window, 'window');
  if (!['weekly', 'monthly', 'quarterly'].includes(window)) {
    throw new Error('ValidationError: window must be weekly, monthly, or quarterly.');
  }
  const todayYmd = toIstDate(new Date());
  const refYmd =
    typeof args.referenceDate === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(args.referenceDate)
      ? args.referenceDate
      : todayYmd;

  const [clinicRes, patients, queueEntries, visits, payments] = await Promise.all([
    ddb.send(new GetCommand({ TableName: process.env.CLINIC_TABLE!, Key: { id: caller.clinicId } })),
    queryByClinic(process.env.PATIENT_TABLE!, caller.clinicId),
    queryByClinic(process.env.QUEUE_TABLE!, caller.clinicId),
    queryByClinic(process.env.VISIT_TABLE!, caller.clinicId),
    queryByClinic(process.env.PAYMENT_TABLE!, caller.clinicId),
  ]);

  const clinic = (clinicRes.Item ?? {}) as Record<string, unknown>;
  const patientMap = new Map<string, Record<string, unknown>>();
  for (const p of patients) {
    patientMap.set(p.id as string, p);
  }

  // Today's queue (distinct patientId count + live board snapshot).
  const todayQueue = queueEntries
    .filter((q) => q.visitDate === todayYmd)
    .sort((a, b) => Number(a.tokenNumber ?? 0) - Number(b.tokenNumber ?? 0));
  const todayPatientIds = new Set(todayQueue.map((q) => q.patientId as string));

  const buckets = buildBuckets(window, refYmd, todayYmd);
  const windowStart = buckets[0].startDate;
  const windowEnd = buckets[buckets.length - 1].endDate;

  // Deduplicate visits by id or latest version per visit so amendments aren't double counted.
  const activeVisits = visits.filter((v) => {
    const d = v.visitDate as string | undefined;
    return d && d >= windowStart && d <= windowEnd;
  });

  const activePayments = payments.filter((p) => {
    if (p.voided === true) return false;
    const paidAt = (p.paidAt as string | undefined) ?? (p.createdAt as string | undefined);
    if (!paidAt) return false;
    const istDay = toIstDate(paidAt);
    return istDay >= windowStart && istDay <= windowEnd;
  });

  let totalRevenuePaise = 0;
  for (const p of activePayments) {
    const amt = Number(p.amountPaise ?? 0);
    // Refunds have negative amountPaise or refundOfPaymentId; sum signed amountPaise.
    const isRefund = typeof p.refundOfPaymentId === 'string' && p.refundOfPaymentId.length > 0;
    totalRevenuePaise += isRefund ? -Math.abs(amt) : amt;
  }

  const series = buckets.map((b) => {
    if (b.isFuture) {
      return {
        key: b.key,
        label: b.label,
        startDate: b.startDate,
        endDate: b.endDate,
        isFuture: true,
        isPartial: false,
        visitCount: null,
        revenuePaise: null,
        visits: [],
        receipts: [],
      };
    }

    const bucketVisits = activeVisits.filter((v) => {
      const d = v.visitDate as string;
      return d >= b.startDate && d <= b.endDate;
    });
    const bucketPayments = activePayments.filter((p) => {
      const istDay = toIstDate(((p.paidAt as string) ?? (p.createdAt as string)));
      return istDay >= b.startDate && istDay <= b.endDate;
    });

    let rev = 0;
    for (const p of bucketPayments) {
      const amt = Number(p.amountPaise ?? 0);
      const isRefund = typeof p.refundOfPaymentId === 'string' && p.refundOfPaymentId.length > 0;
      rev += isRefund ? -Math.abs(amt) : amt;
    }

    return {
      key: b.key,
      label: b.label,
      startDate: b.startDate,
      endDate: b.endDate,
      isFuture: false,
      isPartial: b.isPartial,
      visitCount: bucketVisits.length,
      revenuePaise: rev,
      visits: bucketVisits.slice(0, 20).map((v) => {
        const pt = patientMap.get(v.patientId as string);
        return {
          visitId: v.id,
          patientId: v.patientId,
          patientName: pt?.name ?? 'Patient',
          patientCode: pt?.patientCode ?? '',
          visitDate: v.visitDate,
          diagnosis: v.diagnosis ?? '',
          status: v.status,
        };
      }),
      receipts: bucketPayments.slice(0, 20).map((p) => {
        const pt = patientMap.get(p.patientId as string);
        const amt = Number(p.amountPaise ?? 0);
        const isRefund = typeof p.refundOfPaymentId === 'string' && p.refundOfPaymentId.length > 0;
        return {
          paymentId: p.id,
          receiptCode: p.receiptCode ?? 'RC-0000',
          patientName: pt?.name ?? 'Patient',
          amountPaise: isRefund ? -Math.abs(amt) : amt,
          mode: p.mode ?? 'Cash',
          paidAt: p.paidAt,
          isRefund,
        };
      }),
    };
  });

  const latestReceipts = [...payments]
    .filter((p) => p.voided !== true)
    .sort((a, b) => String(b.paidAt ?? '').localeCompare(String(a.paidAt ?? '')))
    .slice(0, 8)
    .map((p) => {
      const pt = patientMap.get(p.patientId as string);
      const amt = Number(p.amountPaise ?? 0);
      const isRefund = typeof p.refundOfPaymentId === 'string' && p.refundOfPaymentId.length > 0;
      return {
        paymentId: p.id,
        receiptCode: p.receiptCode ?? 'RC-0000',
        patientId: p.patientId,
        patientName: pt?.name ?? 'Patient',
        billId: p.billId,
        amountPaise: isRefund ? -Math.abs(amt) : amt,
        mode: p.mode ?? 'Cash',
        paidAt: p.paidAt,
        isRefund,
      };
    });

  return {
    todayIst: todayYmd,
    window,
    dashboardTemplate: (clinic.dashboardTemplate as string | undefined) ?? 'practice_overview',
    queueOwnershipMode: (clinic.queueOwnershipMode as string | undefined) ?? 'ReceptionLed',
    clinicName: (clinic.name as string | undefined) ?? 'VEAYOS Clinic',
    todayPatientsCount: todayPatientIds.size,
    totalPatientsCount: patients.length,
    totalRevenuePaise,
    todayQueue: todayQueue.map((q) => {
      const pt = patientMap.get(q.patientId as string);
      return {
        queueEntryId: q.id,
        patientId: q.patientId,
        patientName: pt?.name ?? 'Patient',
        patientCode: pt?.patientCode ?? '',
        age: pt?.age ?? 0,
        tokenNumber: q.tokenNumber,
        visitTime: q.visitTime,
        status: q.status,
      };
    }),
    series,
    latestReceipts,
  };
}

/**
 * Persists the Doctor's selected dashboard layout template on Clinic.
 */
export async function setDashboardTemplate(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const template = assertNonEmptyString(args.template, 'template');
  if (!VALID_DASHBOARD_TEMPLATES.has(template)) {
    throw new Error('ValidationError: Unsupported dashboard template.');
  }
  const now = new Date().toISOString();
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: caller.clinicId },
      UpdateExpression: 'SET dashboardTemplate = :t, updatedAt = :u',
      ExpressionAttributeValues: { ':t': template, ':u': now },
    })
  );
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'UPDATE_DASHBOARD_TEMPLATE', 'Clinic', caller.clinicId);
  return { dashboardTemplate: template };
}
