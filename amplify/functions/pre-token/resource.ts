/**
 * File: amplify/functions/pre-token/resource.ts
 * Purpose: Defines the Cognito Pre-Token Generation Lambda function resource.
 * Used by: amplify/auth/resource.ts (Cognito trigger) and amplify/backend.ts.
 * Security note: This function only reads user attributes from Cognito and copies
 * custom:clinicId into JWT claims. It has no DynamoDB or S3 permissions (least privilege).
 */

import { defineFunction } from '@aws-amplify/backend';

/**
 * Amplify Gen 2 function definition for the Cognito Pre-Token Generation trigger.
 */
export const preTokenGeneration = defineFunction({
  name: 'pre-token-generation',
  entry: './handler.ts',
  resourceGroupName: 'auth',
});
