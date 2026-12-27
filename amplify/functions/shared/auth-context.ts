/**
 * File: amplify/functions/shared/auth-context.ts
 * Purpose: Shared server-side authentication, clinic-isolation, input validation,
 * and audit logging helpers for all Amplify Lambda resolvers.
 * Used by: amplify/functions/api-handler/* and amplify/functions/photo-presign/*.
 * Security note:
 * - Always reads clinicId and role from the verified Cognito JWT (event.identity),
 *   NEVER from client-supplied arguments.
 * - AuditLog records never store names, phone numbers, diagnoses, tokens, or photo URLs.
 */

import {
  AdminGetUserCommand,
  CognitoIdentityProviderClient,
} from '@aws-sdk/client-cognito-identity-provider';
import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DynamoDBDocumentClient, PutCommand } from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'node:crypto';

/** Allowed staff roles in VEAYOS Derma ClinicalOS. */
export type StaffRole = 'Doctor' | 'Reception' | 'Assistant' | 'Billing' | 'Admin';

/** Validated caller identity extracted from Cognito JWT claims. */
export interface CallerContext {
  sub: string;
  clinicId: string;
  role: StaffRole;
}

const VALID_ROLES: ReadonlySet<string> = new Set([
  'Doctor',
  'Reception',
  'Assistant',
  'Billing',
  'Admin',
]);

// Reuse a single DynamoDB DocumentClient and Cognito client across warm Lambda invocations.
const rawClient = new DynamoDBClient({});
export const ddb = DynamoDBDocumentClient.from(rawClient, {
  marshallOptions: { removeUndefinedValues: true },
});
const cognitoClient = new CognitoIdentityProviderClient({});

// Cache immutable sub -> clinicId lookups in memory for warm Lambda invocations.
const clinicIdCache = new Map<string, string>();

/**
 * Extracts and validates the caller's Cognito identity, role, and clinicId.
 * Supports both Cognito ID tokens (which include custom:clinicId) and
 * Cognito Access tokens (used by Amplify Flutter, falling back to Cognito AdminGetUser).
 *
 * @param identity - The AppSync event.identity object from Cognito User Pools.
 * @returns Validated CallerContext with sub, clinicId, and role.
 * @throws Error('Unauthorized: ...') or Error('Forbidden: ...') on invalid auth.
 */
export async function getCallerContext(identity: unknown): Promise<CallerContext> {
  if (!identity || typeof identity !== 'object') {
    throw new Error('Unauthorized: Authentication is required.');
  }

  const idObj = identity as {
    sub?: string;
    username?: string;
    groups?: string[];
    claims?: Record<string, unknown>;
  };

  const sub = idObj.sub ?? (idObj.claims?.sub as string | undefined);
  if (!sub) {
    throw new Error('Unauthorized: Missing user subject.');
  }

  // Read Cognito groups from identity.groups or JWT claims['cognito:groups'].
  const rawGroups =
    idObj.groups ??
    (Array.isArray(idObj.claims?.['cognito:groups'])
      ? (idObj.claims['cognito:groups'] as string[])
      : []);

  const role = rawGroups.find((g): g is StaffRole => VALID_ROLES.has(g));
  if (!role) {
    throw new Error('Forbidden: No valid clinic or admin role assigned.');
  }

  // Read clinicId from JWT claim first (present in ID tokens).
  let clinicId = (idObj.claims?.['custom:clinicId'] as string | undefined) ?? '';

  // If missing (e.g., Amplify Flutter sent an Access Token), look up immutable
  // custom:clinicId from Cognito User Pool using the verified username/sub.
  if (!clinicId && role !== 'Admin') {
    clinicId = clinicIdCache.get(sub) ?? '';
    if (!clinicId && process.env.USER_POOL_ID) {
      const username = idObj.username ?? (idObj.claims?.username as string | undefined) ?? sub;
      const userRes = await cognitoClient.send(
        new AdminGetUserCommand({
          UserPoolId: process.env.USER_POOL_ID,
          Username: username,
        })
      );
      clinicId =
        userRes.UserAttributes?.find((a) => a.Name === 'custom:clinicId')?.Value ?? '';
      if (clinicId) {
        clinicIdCache.set(sub, clinicId);
      }
    }
  }

  // Every clinic role (Doctor, Reception, Assistant, Billing) MUST belong to a clinic.
  if (role !== 'Admin' && !clinicId) {
    throw new Error('Forbidden: User is not assigned to any clinic.');
  }

  return { sub, clinicId: clinicId || 'PLATFORM', role };
}

/**
 * Asserts that the caller's role is included in the allowed roles list.
 *
 * @param caller - Validated CallerContext.
 * @param allowed - Array of permitted StaffRole values for the operation.
 * @throws Error('Forbidden: ...') if the caller's role is not permitted.
 */
export function requireRole(caller: CallerContext, allowed: readonly StaffRole[]): void {
  if (!allowed.includes(caller.role)) {
    throw new Error(`Forbidden: Role ${caller.role} is not allowed to perform this action.`);
  }
}

/**
 * Enforces clinic isolation by verifying that a target record belongs to the caller's clinic.
 *
 * @param caller - Validated CallerContext.
 * @param recordClinicId - The clinicId stored on the DynamoDB record.
 * @throws Error('Forbidden: ...') if recordClinicId does not match caller.clinicId.
 */
export function assertSameClinic(caller: CallerContext, recordClinicId: string): void {
  if (caller.role === 'Admin') {
    throw new Error('Forbidden: Platform Admin cannot access clinic patient/clinical records.');
  }
  if (recordClinicId !== caller.clinicId) {
    throw new Error('Forbidden: Cross-clinic access is denied.');
  }
}

/**
 * Validates that a string is non-empty after trimming.
 *
 * @param value - Input string to validate.
 * @param fieldName - Field name for error messages (never include sensitive values).
 * @returns Trimmed string.
 * @throws Error('ValidationError: ...') if empty or not a string.
 */
export function assertNonEmptyString(value: unknown, fieldName: string): string {
  if (typeof value !== 'string' || value.trim().length === 0) {
    throw new Error(`ValidationError: ${fieldName} is required.`);
  }
  return value.trim();
}

/**
 * Validates that a number is a positive integer (> 0), used for integer paise amounts.
 *
 * @param value - Input number to validate.
 * @param fieldName - Field name for error messages.
 * @returns Validated positive integer.
 * @throws Error('ValidationError: ...') if not a finite integer > 0.
 */
export function assertPositiveInt(value: unknown, fieldName: string): number {
  if (typeof value !== 'number' || !Number.isInteger(value) || value <= 0) {
    throw new Error(`ValidationError: ${fieldName} must be a positive integer.`);
  }
  return value;
}

/**
 * Validates that a coordinate (x or y on a lesion pin) is between 0 and 1 inclusive.
 *
 * @param value - Coordinate number to validate.
 * @param fieldName - Field name ('x' or 'y').
 * @returns Validated number in [0, 1].
 * @throws Error('ValidationError: ...') if out of range or not a finite number.
 */
export function assertRange01(value: unknown, fieldName: string): number {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0 || value > 1) {
    throw new Error(`ValidationError: ${fieldName} must be between 0 and 1.`);
  }
  return value;
}

/**
 * Writes an immutable AuditLog entry to DynamoDB.
 *
 * @param auditTable - DynamoDB table name for AuditLog.
 * @param caller - Validated CallerContext.
 * @param action - Short action code (e.g. 'CREATE_PATIENT', 'PRINT_RX_VIEW').
 * @param targetType - Entity type (e.g. 'Patient', 'Visit', 'Photo').
 * @param targetId - Record ID (never a name, phone, diagnosis, or URL).
 */
export async function writeAuditLog(
  auditTable: string,
  caller: CallerContext,
  action: string,
  targetType: string,
  targetId: string
): Promise<void> {
  const now = new Date().toISOString();
  await ddb.send(
    new PutCommand({
      TableName: auditTable,
      Item: {
        id: randomUUID(),
        clinicId: caller.clinicId,
        actorStaffId: caller.sub,
        actorRole: caller.role,
        action,
        targetType,
        targetId,
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      },
    })
  );
}

/**
 * Returns today's calendar date (YYYY-MM-DD) in Indian Standard Time (IST, UTC+05:30).
 * Used so the daily clinic queue resets at midnight IST rather than UTC.
 */
export function todayIst(): string {
  const istMs = Date.now() + 5.5 * 60 * 60 * 1000;
  return new Date(istMs).toISOString().slice(0, 10);
}
