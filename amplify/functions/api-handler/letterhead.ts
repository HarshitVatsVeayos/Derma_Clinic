/**
 * File: amplify/functions/api-handler/letterhead.ts
 * Purpose: Manages clinic letterhead upload (PNG/JPG <= 5 MB), versioned templates,
 * A4 layout spec updates, and Doctor-only approval.
 * Used by: amplify/functions/api-handler/handler.ts.
 * Security note:
 * - Only Doctor can upload, edit layout, or approve letterhead templates.
 * - Reception can list/read approved letterheads for plain Rx printing; Billing is denied.
 */

import { GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { GetCommand, PutCommand, QueryCommand, UpdateCommand } from '@aws-sdk/lib-dynamodb';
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

const s3 = new S3Client({});
const MAX_LETTERHEAD_BYTES = 5 * 1024 * 1024;
const ALLOWED_TYPES: Record<string, string> = {
  'image/png': 'png',
  'image/jpeg': 'jpg',
};

const DEFAULT_LAYOUT_SPEC = {
  headerHeightMm: 32,
  footerHeightMm: 18,
  marginLeftMm: 14,
  marginRightMm: 14,
  marginTopMm: 12,
  marginBottomMm: 12,
};

/**
 * Mints a 5-minute presigned S3 PUT URL for uploading a new letterhead version (Doctor-only).
 */
export async function requestLetterheadUploadUrl(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const contentType = assertNonEmptyString(args.contentType, 'contentType');
  const ext = ALLOWED_TYPES[contentType];
  if (!ext) {
    throw new Error('ValidationError: Letterhead must be PNG or JPEG.');
  }
  const fileSizeBytes = assertPositiveInt(args.fileSizeBytes, 'fileSizeBytes');
  if (fileSizeBytes > MAX_LETTERHEAD_BYTES) {
    throw new Error('ValidationError: Letterhead must be 5 MB or smaller.');
  }

  const existing = await ddb.send(
    new QueryCommand({
      TableName: process.env.LETTERHEAD_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  const maxVersion = (existing.Items ?? []).reduce(
    (m, item) => Math.max(m, Number(item.version ?? 0)),
    0
  );
  const nextVersion = maxVersion + 1;
  const templateId = randomUUID();
  const s3Key = `clinics/${caller.clinicId}/letterheads/v${nextVersion}_${templateId}.${ext}`;
  const now = new Date().toISOString();

  const item = {
    id: templateId,
    clinicId: caller.clinicId,
    version: nextVersion,
    status: 'awaiting_approval',
    s3Key,
    layoutSpec: DEFAULT_LAYOUT_SPEC,
    createdAt: now,
    updatedAt: now,
  };

  await ddb.send(new PutCommand({ TableName: process.env.LETTERHEAD_TABLE!, Item: item }));
  const uploadUrl = await getSignedUrl(
    s3,
    new PutObjectCommand({
      Bucket: process.env.PHOTO_BUCKET!,
      Key: s3Key,
      ContentType: contentType,
    }),
    { expiresIn: 300 }
  );
  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'REQUEST_LETTERHEAD_UPLOAD',
    'LetterheadTemplate',
    templateId
  );
  return { template: item, uploadUrl, expiresInSeconds: 300 };
}

/**
 * Lists letterhead template versions for the caller's clinic with 5-min preview URLs.
 */
export async function listLetterheadTemplates(caller: CallerContext) {
  requireRole(caller, ['Doctor', 'Reception']);
  const res = await ddb.send(
    new QueryCommand({
      TableName: process.env.LETTERHEAD_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  const sorted = (res.Items ?? []).sort(
    (a, b) => Number(b.version ?? 0) - Number(a.version ?? 0)
  );
  return Promise.all(
    sorted.map(async (item) => {
      const viewUrl = await getSignedUrl(
        s3,
        new GetObjectCommand({
          Bucket: process.env.PHOTO_BUCKET!,
          Key: item.s3Key as string,
        }),
        { expiresIn: 300 }
      );
      return { ...item, viewUrl };
    })
  );
}

/**
 * Updates A4 margin & header/footer layoutSpec for a letterhead template (Doctor-only).
 */
export async function updateLetterheadLayout(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const templateId = assertNonEmptyString(args.templateId, 'templateId');
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.LETTERHEAD_TABLE!, Key: { id: templateId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Letterhead template not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);
  if (!args.layoutSpec || typeof args.layoutSpec !== 'object') {
    throw new Error('ValidationError: layoutSpec object is required.');
  }

  const now = new Date().toISOString();
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.LETTERHEAD_TABLE!,
      Key: { id: templateId },
      UpdateExpression: 'SET layoutSpec = :ls, updatedAt = :u',
      ExpressionAttributeValues: { ':ls': args.layoutSpec, ':u': now },
    })
  );
  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'UPDATE_LETTERHEAD_LAYOUT',
    'LetterheadTemplate',
    templateId
  );
  return { ...res.Item, layoutSpec: args.layoutSpec, updatedAt: now };
}

/**
 * Approves a letterhead template version, archiving any previous approved version (Doctor-only).
 */
export async function approveLetterheadTemplate(
  caller: CallerContext,
  args: Record<string, unknown>
) {
  requireRole(caller, ['Doctor']);
  const templateId = assertNonEmptyString(args.templateId, 'templateId');
  const res = await ddb.send(
    new GetCommand({ TableName: process.env.LETTERHEAD_TABLE!, Key: { id: templateId } })
  );
  if (!res.Item) {
    throw new Error('NotFound: Letterhead template not found.');
  }
  assertSameClinic(caller, res.Item.clinicId as string);

  const existing = await ddb.send(
    new QueryCommand({
      TableName: process.env.LETTERHEAD_TABLE!,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      ExpressionAttributeValues: { ':cid': caller.clinicId },
    })
  );
  const now = new Date().toISOString();

  for (const t of existing.Items ?? []) {
    if (t.id !== templateId && t.status === 'approved') {
      await ddb.send(
        new UpdateCommand({
          TableName: process.env.LETTERHEAD_TABLE!,
          Key: { id: t.id },
          UpdateExpression: 'SET #s = :arch, updatedAt = :u',
          ExpressionAttributeNames: { '#s': 'status' },
          ExpressionAttributeValues: { ':arch': 'archived', ':u': now },
        })
      );
    }
  }

  await ddb.send(
    new UpdateCommand({
      TableName: process.env.LETTERHEAD_TABLE!,
      Key: { id: templateId },
      UpdateExpression: 'SET #s = :app, approvedAt = :a, updatedAt = :u',
      ExpressionAttributeNames: { '#s': 'status' },
      ExpressionAttributeValues: { ':app': 'approved', ':a': now, ':u': now },
    })
  );
  await ddb.send(
    new UpdateCommand({
      TableName: process.env.CLINIC_TABLE!,
      Key: { id: caller.clinicId },
      UpdateExpression: 'SET activeLetterheadTemplateId = :tid, updatedAt = :u',
      ExpressionAttributeValues: { ':tid': templateId, ':u': now },
    })
  );

  await writeAuditLog(
    process.env.AUDIT_LOG_TABLE!,
    caller,
    'APPROVE_LETTERHEAD',
    'LetterheadTemplate',
    templateId
  );
  return { ...res.Item, status: 'approved', approvedAt: now, updatedAt: now };
}
