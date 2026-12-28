/**
 * File: amplify/functions/api-handler/printing.ts
 * Purpose: Manages separated S3 print PDF prefixes (withoutPhotos vs Doctor-only
 * withPhotos), immutable reprint URLs, and 7-day patient links with stub sender.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Billing has zero access to any prescription PDF or 7-day link.
 * - Reception can access ONLY withoutPhotos (prints/) and never withPhotos (prints_clinical/).
 * - 7-day links are strictly scoped to withoutPhotos (never photo PDFs).
 */

import {
  GetObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { GetCommand, PutCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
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

const s3 = new S3Client({});
const SEVEN_DAYS_SECONDS = 7 * 24 * 60 * 60;

/**
 * Resolves the latest Finalised visit version for [visitId] in the caller's clinic.
 */
async function resolveLatestFinalised(caller: CallerContext, visitId: string) {
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.VISIT_TABLE!, Key: { id: visitId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Visit not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  const rootVisitId = (res.Item.rootVisitId as string | undefined) ?? visitId;
  const versions = await listVisitVersions(caller.clinicId, rootVisitId);
  const finalised = versions.filter((v) => v.status === 'Finalised');
  if (finalised.length === 0) {
    throw new Error('Forbidden: Only Finalised visits have printable PDFs.');
  }
  return finalised[finalised.length - 1];
}

/**
 * Returns an immutable reprint GET URL if the stored PDF already exists in S3,
 * or a 5-minute PUT URL to store it once under the separated variant prefix.
 */
export async function getPrintPdfUrl(caller: CallerContext, args: Record<string, unknown>) {
  const visitId = assertNonEmptyString(args.visitId, 'visitId');
  const variant = assertNonEmptyString(args.variant, 'variant');

  if (variant !== 'withoutPhotos' && variant !== 'withPhotos') {
    throw new Error('ValidationError: variant must be withoutPhotos or withPhotos.');
  }

  // Enforce strict role separation: Billing denied all; Reception denied withPhotos.
  if (variant === 'withPhotos') {
    requireRole(caller, ['Doctor']);
  } else {
    requireRole(caller, ['Doctor', 'Reception']);
  }

  const latest = await resolveLatestFinalised(caller, visitId);
  const version = Number(latest.version ?? 1);
  const printVisitId = latest.id as string;
  const prefix = variant === 'withPhotos' ? 'prints_clinical' : 'prints';
  const s3Key = `clinics/${caller.clinicId}/${prefix}/rx_${printVisitId}_v${version}_${variant}.pdf`;

  let exists = false;
  try {
    await s3.send(new HeadObjectCommand({ Bucket: process.env.PHOTO_BUCKET!, Key: s3Key }));
    exists = true;
  } catch {
    exists = false;
  }

  if (exists) {
    const url = await getSignedUrl(
      s3,
      new GetObjectCommand({ Bucket: process.env.PHOTO_BUCKET!, Key: s3Key }),
      { expiresIn: 300 }
    );
    await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'REPRINT_PDF', 'Visit', printVisitId);
    return { mode: 'get', url, s3Key, version, expiresInSeconds: 300 };
  }

  const now = new Date().toISOString();
  const field = variant === 'withPhotos' ? 'printWithPhotosS3Key' : 'printWithoutPhotosS3Key';
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.VISIT_TABLE!,
      Key: { id: printVisitId },
      UpdateExpression: `SET ${field} = :k, updatedAt = :u`,
      ExpressionAttributeValues: { ':k': s3Key, ':u': now },
    })
  );

  const url = await getSignedUrl(
    s3,
    new PutObjectCommand({
      Bucket: process.env.PHOTO_BUCKET!,
      Key: s3Key,
      ContentType: 'application/pdf',
    }),
    { expiresIn: 300 }
  );
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'STORE_PRINT_PDF', 'Visit', printVisitId);
  return { mode: 'put', url, s3Key, version, expiresInSeconds: 300 };
}

/**
 * Stub outbound sender (zero client secrets; real WhatsApp/DLT SMS is Later).
 */
async function dispatchPatientDocumentLinkStub(channel: string): Promise<'sent' | 'failed'> {
  if (!['WhatsApp', 'SMS'].includes(channel)) return 'failed';
  return 'sent';
}

/**
 * Mints a 7-day presigned GET URL strictly for the withoutPhotos S3 prefix and
 * records a MessageLog entry via the stub sender (Doctor & Reception; Billing denied).
 */
export async function sendPatientRxLink(caller: CallerContext, args: Record<string, unknown>) {
  requireRole(caller, ['Doctor', 'Reception']);
  const visitId = assertNonEmptyString(args.visitId, 'visitId');
  const channel = assertNonEmptyString(args.channel, 'channel');
  if (!['WhatsApp', 'SMS'].includes(channel)) {
    throw new Error('ValidationError: channel must be WhatsApp or SMS.');
  }

  const latest = await resolveLatestFinalised(caller, visitId);
  const printVisitId = latest.id as string;
  const version = Number(latest.version ?? 1);
  // Strictly withoutPhotos prefix — never prints_clinical / withPhotos!
  const s3Key = `clinics/${caller.clinicId}/prints/rx_${printVisitId}_v${version}_withoutPhotos.pdf`;

  const pRes = await ddb.send(
    new GetCommand({
      TableName: process.env.PATIENT_TABLE!,
      Key: { id: latest.patientId as string },
    })
  );
  const phone = String(pRes.Item?.phone ?? '').trim();
  if (!phone) {
    throw new Error('ValidationError: Patient mobile number is required to send link.');
  }

  // Mint 7-day signed URL strictly for withoutPhotos.
  await getSignedUrl(
    s3,
    new GetObjectCommand({ Bucket: process.env.PHOTO_BUCKET!, Key: s3Key }),
    { expiresIn: SEVEN_DAYS_SECONDS }
  );

  const status = await dispatchPatientDocumentLinkStub(channel);
  const now = new Date().toISOString();
  const expiresAt = new Date(Date.now() + SEVEN_DAYS_SECONDS * 1000).toISOString();
  const msgId = randomUUID();

  const logItem = {
    id: msgId,
    clinicId: caller.clinicId,
    patientId: latest.patientId,
    visitId: printVisitId,
    channel,
    status,
    expiresAt,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.MESSAGE_LOG_TABLE!, Item: logItem }));
  await writeAuditLog(process.env.AUDIT_LOG_TABLE!, caller, 'SEND_RX_LINK_STUB', 'MessageLog', msgId);
  return { messageLog: logItem, s3KeyPrefix: 'prints/', expiresInSeconds: SEVEN_DAYS_SECONDS };
}
