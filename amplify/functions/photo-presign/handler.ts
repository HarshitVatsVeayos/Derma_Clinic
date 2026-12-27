/**
 * File: amplify/functions/photo-presign/handler.ts
 * Purpose: Validates role, clinic isolation, photo consent, MIME type, and file size,
 * then returns a 5-minute S3 presigned URL for uploading or viewing a clinical photo.
 * Used by: AppSync mutations/queries (requestPhotoUploadUrl, getPhotoViewUrl).
 * Security note:
 * - Never logs patient names, tokens, or presigned URLs.
 * - Enforces JPEG/PNG only and <= 5 MB on upload.
 * - Writes an AuditLog entry on every upload URL and view URL request.
 */

import { S3Client, PutObjectCommand, GetObjectCommand } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { GetCommand, PutCommand, QueryCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';
import {
  assertNonEmptyString,
  assertPositiveInt,
  assertSameClinic,
  ddb,
  getCallerContext,
  requireRole,
  writeAuditLog,
} from '../shared/auth-context';

const s3 = new S3Client({});

/** Maximum allowed photo size: 5 MB in bytes. */
const MAX_PHOTO_BYTES = 5 * 1024 * 1024;

/** Presigned URL lifetime: 5 minutes (300 seconds). */
const PRESIGN_EXPIRY_SECONDS = 300;

/** Allowed MIME types for clinical photos. */
const ALLOWED_MIME_TYPES: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
};

interface AppSyncEvent {
  fieldName?: string;
  info?: { fieldName?: string };
  identity: unknown;
  arguments: Record<string, unknown>;
}

/**
 * Verifies that the patient exists in the caller's clinic and has active Photo consent.
 *
 * @param patientId - Target patient ID.
 * @param callerClinicId - Clinic ID from verified Cognito JWT.
 * @throws Error if patient is not found, belongs to another clinic, or lacks active Photo consent.
 */
async function assertPatientAndPhotoConsent(
  patientId: string,
  callerClinicId: string
): Promise<void> {
  const patientTable = process.env.PATIENT_TABLE!;
  const consentTable = process.env.CONSENT_TABLE!;

  // 1. Fetch patient and verify clinic isolation before checking consent.
  const patientRes = await ddb.send(
    new GetCommand({
      TableName: patientTable,
      Key: { id: patientId },
    })
  );

  if (!patientRes.Item) {
    throw new Error('NotFound: Patient not found.');
  }
  if (patientRes.Item.clinicId !== callerClinicId) {
    throw new Error('Forbidden: Cross-clinic access is denied.');
  }

  // 2. Check active Photo consent in the Consent table via clinicId index.
  const consentRes = await ddb.send(
    new QueryCommand({
      TableName: consentTable,
      IndexName: 'byClinic',
      KeyConditionExpression: 'clinicId = :cid',
      FilterExpression: 'patientId = :pid AND #t = :ptype AND granted = :g',
      ExpressionAttributeNames: { '#t': 'type' },
      ExpressionAttributeValues: {
        ':cid': callerClinicId,
        ':pid': patientId,
        ':ptype': 'Photo',
        ':g': true,
      },
    })
  );

  if (!consentRes.Items || consentRes.Items.length === 0) {
    throw new Error('Forbidden: Active photo consent is required before accessing photos.');
  }
}

/**
 * Main AppSync Lambda handler for photo presigned URLs.
 *
 * @param event - AppSync event containing fieldName, identity, and arguments.
 * @returns Presigned URL payload ({ url, photoId, expiresInSeconds }) or ({ url, expiresInSeconds }).
 * @throws Unauthorized, Forbidden, ValidationError, or NotFound errors.
 */
export const handler = async (event: AppSyncEvent) => {
  // Extract and verify caller identity from Cognito JWT (never trust client clinicId).
  const caller = await getCallerContext(event.identity);

  // Only Doctor and Assistant can upload or view clinical photos.
  // Reception, Billing, and Admin are strictly denied.
  requireRole(caller, ['Doctor', 'Assistant']);

  const bucket = process.env.PHOTO_BUCKET!;
  const photoTable = process.env.PHOTO_TABLE!;
  const auditTable = process.env.AUDIT_LOG_TABLE!;
  const args = event.arguments ?? {};
  const fieldName = event.info?.fieldName ?? event.fieldName ?? '';

  if (fieldName === 'requestPhotoUploadUrl') {
    const patientId = assertNonEmptyString(args.patientId, 'patientId');
    const contentType = assertNonEmptyString(args.contentType, 'contentType');
    const fileSizeBytes = assertPositiveInt(args.fileSizeBytes, 'fileSizeBytes');
    const category = assertNonEmptyString(args.category ?? 'General', 'category');

    // Enforce JPEG or PNG only.
    const ext = ALLOWED_MIME_TYPES[contentType];
    if (!ext) {
      throw new Error('ValidationError: Only image/jpeg and image/png are allowed.');
    }

    // Enforce 5 MB maximum file size.
    if (fileSizeBytes > MAX_PHOTO_BYTES) {
      throw new Error('ValidationError: Photo size must be under 5 MB.');
    }

    if (!['Before', 'After', 'General'].includes(category)) {
      throw new Error('ValidationError: category must be Before, After, or General.');
    }

    // Verify patient belongs to caller's clinic and has active Photo consent.
    await assertPatientAndPhotoConsent(patientId, caller.clinicId);

    const photoId = randomUUID();
    const s3Key = `clinics/${caller.clinicId}/patients/${patientId}/${photoId}.${ext}`;
    const now = new Date().toISOString();

    // Save Photo metadata record in DynamoDB.
    await ddb.send(
      new PutCommand({
        TableName: photoTable,
        Item: {
          id: photoId,
          clinicId: caller.clinicId,
          patientId,
          visitId: typeof args.visitId === 'string' ? args.visitId : undefined,
          lesionPinId: typeof args.lesionPinId === 'string' ? args.lesionPinId : undefined,
          category,
          s3Key,
          capturedDate: now.slice(0, 10),
          createdAt: now,
          updatedAt: now,
        },
      })
    );

    // Generate 5-minute S3 presigned PUT URL (bucket default S3_MANAGED encryption applies automatically).
    const command = new PutObjectCommand({
      Bucket: bucket,
      Key: s3Key,
      ContentType: contentType,
    });
    const url = await getSignedUrl(s3, command, { expiresIn: PRESIGN_EXPIRY_SECONDS });

    // Record server-side audit log (no photo URL or patient name logged).
    await writeAuditLog(auditTable, caller, 'PHOTO_UPLOAD_URL', 'Photo', photoId);

    return {
      photoId,
      url,
      expiresInSeconds: PRESIGN_EXPIRY_SECONDS,
    };
  }

  if (fieldName === 'getPhotoViewUrl') {
    const photoId = assertNonEmptyString(args.photoId, 'photoId');

    // Fetch Photo record and verify it belongs to the caller's clinic.
    const photoRes = await ddb.send(
      new GetCommand({
        TableName: photoTable,
        Key: { id: photoId },
      })
    );

    if (!photoRes.Item) {
      throw new Error('NotFound: Photo not found.');
    }

    assertSameClinic(caller, photoRes.Item.clinicId as string);

    // Re-check active Photo consent at view time (in case consent was withdrawn).
    await assertPatientAndPhotoConsent(photoRes.Item.patientId as string, caller.clinicId);

    // Generate 5-minute S3 presigned GET URL.
    const command = new GetObjectCommand({
      Bucket: bucket,
      Key: photoRes.Item.s3Key as string,
    });
    const url = await getSignedUrl(s3, command, { expiresIn: PRESIGN_EXPIRY_SECONDS });

    // Record server-side audit log for every photo view.
    await writeAuditLog(auditTable, caller, 'PHOTO_VIEW_URL', 'Photo', photoId);

    return {
      photoId,
      url,
      expiresInSeconds: PRESIGN_EXPIRY_SECONDS,
    };
  }

  if (fieldName === 'fetchPatientPhotos') {
    const patientId = assertNonEmptyString(args.patientId, 'patientId');
    await assertPatientAndPhotoConsent(patientId, caller.clinicId);

    const res = await ddb.send(
      new QueryCommand({
        TableName: photoTable,
        IndexName: 'byClinic',
        KeyConditionExpression: 'clinicId = :cid',
        FilterExpression: 'patientId = :pid',
        ExpressionAttributeValues: { ':cid': caller.clinicId, ':pid': patientId },
      })
    );
    // Return metadata only (never raw s3Key).
    return (res.Items ?? []).map(({ s3Key: _s3, ...rest }) => rest);
  }

  throw new Error(`Unsupported operation: ${fieldName}`);
};
