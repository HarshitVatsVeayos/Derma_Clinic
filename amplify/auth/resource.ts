/**
 * File: amplify/auth/resource.ts
 * Purpose: Configures AWS Cognito User Pool for VEAYOS Derma ClinicalOS.
 * Used by: amplify/backend.ts.
 * Security note:
 * - Email + password login only (Phone OTP is Later).
 * - Self sign-up is disabled in amplify/backend.ts (only Admin / Doctor server functions create users).
 * - 5 role groups: Doctor, Reception, Assistant, Billing, Admin.
 * - Optional authenticator-app (TOTP) MFA.
 * - custom:clinicId is non-mutable so users cannot switch clinics.
 */

import { defineAuth } from '@aws-amplify/backend';
import { preTokenGeneration } from '../functions/pre-token/resource';

/**
 * Cognito authentication configuration for VEAYOS Derma ClinicalOS.
 */
export const auth = defineAuth({
  loginWith: {
    // Today's login uses Cognito email + password.
    email: true,
  },
  // Five RBAC role groups matching docs/PLAN.md.
  groups: ['Doctor', 'Reception', 'Assistant', 'Billing', 'Admin'],
  // Optional authenticator-app MFA (TOTP) for clinic staff.
  multifactor: {
    mode: 'OPTIONAL',
    totp: true,
  },
  userAttributes: {
    // Clinic tenant ID bound to the user; mutable: false prevents client tampering.
    'custom:clinicId': {
      dataType: 'String',
      mutable: false,
    },
  },
  triggers: {
    preTokenGeneration,
  },
});
