/**
 * File: amplify/functions/pre-token/handler.ts
 * Purpose: Copies the user's immutable custom:clinicId attribute into the Cognito
 * ID and Access tokens so AppSync and Lambda resolvers can trust it.
 * Used by: AWS Cognito User Pool Pre-Token Generation trigger.
 * Security note: Never log user emails, phone numbers, or tokens here.
 */

import type { PreTokenGenerationTriggerHandler } from 'aws-lambda';

/**
 * Cognito Pre-Token Generation trigger handler.
 *
 * @param event - The Cognito trigger event containing userAttributes and groupConfiguration.
 * @returns The modified event with custom:clinicId added to ID token claims.
 * @throws Never throws intentionally; if custom:clinicId is missing, it is omitted
 *         and downstream resolvers will reject clinic-scoped calls.
 */
export const handler: PreTokenGenerationTriggerHandler = async (event) => {
  // Read the server-assigned clinicId from the Cognito user record.
  // Because custom:clinicId is marked non-mutable for users, the client cannot forge it.
  const clinicId = event.request.userAttributes['custom:clinicId'];

  if (clinicId) {
    // Inject custom:clinicId into the token claims so AppSync identity.claims has it.
    event.response = {
      claimsOverrideDetails: {
        claimsToAddOrOverride: {
          'custom:clinicId': clinicId,
        },
      },
    };
  }

  return event;
};
