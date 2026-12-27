/**
 * File: amplify/functions/api-handler/resource.ts
 * Purpose: Defines the main server-side API Lambda function that enforces RBAC,
 * clinic isolation, field projection, visit locking, money math, and audit logs.
 * Used by: amplify/data/resource.ts and amplify/backend.ts.
 * Security note: All clinic-scoped AppSync operations route through this function
 * so no client can bypass clinicId checks or read unauthorized fields.
 */

import { defineFunction } from '@aws-amplify/backend';

/**
 * Amplify Gen 2 function definition for the main clinic API handler.
 */
export const apiHandler = defineFunction({
  name: 'api-handler',
  entry: './handler.ts',
  resourceGroupName: 'data',
});
