/**
 * File: amplify/functions/photo-presign/resource.ts
 * Purpose: Defines the Lambda function that issues 5-minute S3 presigned URLs
 * for clinical photo uploads and views after checking role, clinic, and consent.
 * Used by: amplify/data/resource.ts and amplify/backend.ts.
 * Security note: Only this Lambda has S3 PutObject/GetObject permissions on the
 * private photo bucket (least privilege).
 */

import { defineFunction } from '@aws-amplify/backend';

/**
 * Amplify Gen 2 function definition for clinical photo presigned URL generation.
 */
export const photoPresign = defineFunction({
  name: 'photo-presign',
  entry: './handler.ts',
  resourceGroupName: 'data',
});
