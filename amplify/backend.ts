/**
 * File: amplify/backend.ts
 * Purpose: Root AWS Amplify Gen 2 backend definition for VEAYOS Derma ClinicalOS.
 * Used by: Amplify CLI (`npx ampx sandbox` / CI deployments) in region ap-south-1.
 * Security note:
 * - Disables Cognito self sign-up and enforces strong password policy (12+ chars).
 * - Creates a private S3 bucket (BLOCK_ALL public access, SSE-S3 encryption, SSL enforced).
 * - Enables DynamoDB encryption at rest and Point-in-Time Recovery (PITR) on all tables.
 * - Grants least-privilege IAM permissions to apiHandler and photoPresign Lambdas.
 */

import { defineBackend } from '@aws-amplify/backend';
import { RemovalPolicy } from 'aws-cdk-lib';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as s3 from 'aws-cdk-lib/aws-s3';
import { auth } from './auth/resource';
import { data } from './data/resource';
import { apiHandler } from './functions/api-handler/resource';
import { photoPresign } from './functions/photo-presign/resource';

const backend = defineBackend({
  auth,
  data,
  apiHandler,
  photoPresign,
});

// -----------------------------------------------------------------------------
// 1. Cognito Hardening: Self sign-up OFF + Strong Password Policy
// -----------------------------------------------------------------------------
const { cfnUserPool, cfnUserPoolClient } = backend.auth.resources.cfnResources;
cfnUserPoolClient.explicitAuthFlows = [
  'ALLOW_USER_SRP_AUTH',
  'ALLOW_USER_PASSWORD_AUTH',
  'ALLOW_ADMIN_USER_PASSWORD_AUTH',
  'ALLOW_REFRESH_TOKEN_AUTH',
];
cfnUserPool.adminCreateUserConfig = {
  // Only Admin / Doctor server functions can create staff accounts.
  allowAdminCreateUserOnly: true,
};
cfnUserPool.policies = {
  passwordPolicy: {
    minimumLength: 12,
    requireLowercase: true,
    requireUppercase: true,
    requireNumbers: true,
    requireSymbols: true,
    temporaryPasswordValidityDays: 7,
  },
};

// -----------------------------------------------------------------------------
// 2. DynamoDB Hardening: Encryption at Rest + Point-in-Time Recovery (PITR)
// -----------------------------------------------------------------------------
const cfnTables = backend.data.resources.cfnResources.cfnTables;
for (const table of Object.values(cfnTables)) {
  table.pointInTimeRecoverySpecification = {
    pointInTimeRecoveryEnabled: true,
  };
  table.sseSpecification = {
    sseEnabled: true,
  };
}

// -----------------------------------------------------------------------------
// 3. Private S3 Bucket for Clinical Photos (No Public Access, Encrypted, SSL)
// -----------------------------------------------------------------------------
const storageStack = backend.createStack('PhotoStorageStack');
const allowedWebOrigins = (process.env.ALLOWED_WEB_ORIGINS ?? '')
  .split(',')
  .map((o) => o.trim())
  .filter(Boolean);

const photoBucket = new s3.Bucket(storageStack, 'ClinicalPhotoBucket', {
  blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
  encryption: s3.BucketEncryption.S3_MANAGED,
  enforceSSL: true,
  versioned: true,
  removalPolicy: RemovalPolicy.RETAIN,
  cors: [
    {
      allowedMethods: [s3.HttpMethods.GET, s3.HttpMethods.PUT, s3.HttpMethods.HEAD],
      allowedOrigins: allowedWebOrigins.length > 0 ? allowedWebOrigins : ['*'],
      allowedHeaders: ['*'],
      maxAge: 300,
    },
  ],
});

// -----------------------------------------------------------------------------
// 4. Least-Privilege IAM & Environment Variables for Lambdas
// -----------------------------------------------------------------------------
const tables = backend.data.resources.tables;
const apiLambda = backend.apiHandler.resources.lambda;
const photoLambda = backend.photoPresign.resources.lambda;

// Grant apiHandler read/write on all 12 tables and their GSIs (byClinic), plus Cognito user creation.
for (const table of Object.values(tables)) {
  table.grantReadWriteData(apiLambda);
}
apiLambda.addToRolePolicy(
  new iam.PolicyStatement({
    actions: ['dynamodb:Query'],
    resources: Object.values(tables).map((t) => `${t.tableArn}/index/*`),
  })
);

backend.apiHandler.addEnvironment('USER_POOL_ID', backend.auth.resources.userPool.userPoolId);
backend.apiHandler.addEnvironment('CLINIC_TABLE', tables.Clinic.tableName);
backend.apiHandler.addEnvironment('STAFF_TABLE', tables.Staff.tableName);
backend.apiHandler.addEnvironment('PATIENT_TABLE', tables.Patient.tableName);
backend.apiHandler.addEnvironment('APPOINTMENT_TABLE', tables.Appointment.tableName);
backend.apiHandler.addEnvironment('QUEUE_TABLE', tables.QueueEntry.tableName);
backend.apiHandler.addEnvironment('VISIT_TABLE', tables.Visit.tableName);
backend.apiHandler.addEnvironment('LESION_PIN_TABLE', tables.LesionPin.tableName);
backend.apiHandler.addEnvironment('PRESCRIPTION_TABLE', tables.Prescription.tableName);
backend.apiHandler.addEnvironment('CONSENT_TABLE', tables.Consent.tableName);
backend.apiHandler.addEnvironment('BILL_TABLE', tables.Bill.tableName);
backend.apiHandler.addEnvironment('PAYMENT_TABLE', tables.Payment.tableName);
backend.apiHandler.addEnvironment('AUDIT_LOG_TABLE', tables.AuditLog.tableName);
backend.apiHandler.addEnvironment('LETTERHEAD_TABLE', tables.LetterheadTemplate.tableName);
backend.apiHandler.addEnvironment('MESSAGE_LOG_TABLE', tables.MessageLog.tableName);
backend.apiHandler.addEnvironment('DOCTOR_PERMIT_TABLE', tables.DoctorPermit.tableName);
backend.apiHandler.addEnvironment('DOCTOR_CHANGE_LOG_TABLE', tables.DoctorChangeLog.tableName);
backend.apiHandler.addEnvironment('PRESET_ITEM_TABLE', tables.PresetItem.tableName);
backend.apiHandler.addEnvironment('ADMIN_AUDIT_LOG_TABLE', tables.AdminAuditLog.tableName);
backend.apiHandler.addEnvironment('PHOTO_BUCKET', photoBucket.bucketName);

photoBucket.grantPut(apiLambda);
photoBucket.grantRead(apiLambda);

apiLambda.addToRolePolicy(
  new iam.PolicyStatement({
    actions: [
      'cognito-idp:AdminCreateUser',
      'cognito-idp:AdminAddUserToGroup',
      'cognito-idp:AdminDisableUser',
      'cognito-idp:AdminEnableUser',
      'cognito-idp:AdminUserGlobalSignOut',
      'cognito-idp:AdminUpdateUserAttributes',
      'cognito-idp:AdminGetUser',
    ],
    resources: [backend.auth.resources.userPool.userPoolArn],
  })
);

// Grant photoPresign ONLY S3 Put/Get on the private bucket and minimal DynamoDB access.
photoBucket.grantPut(photoLambda);
photoBucket.grantRead(photoLambda);
tables.Patient.grantReadData(photoLambda);
tables.Consent.grantReadData(photoLambda);
photoLambda.addToRolePolicy(
  new iam.PolicyStatement({
    actions: ['dynamodb:Query'],
    resources: [
      `${tables.Consent.tableArn}/index/*`,
      `${tables.Photo.tableArn}/index/*`,
    ],
  })
);
tables.Photo.grantReadWriteData(photoLambda);
tables.AuditLog.grantWriteData(photoLambda);

backend.photoPresign.addEnvironment('USER_POOL_ID', backend.auth.resources.userPool.userPoolId);
backend.photoPresign.addEnvironment('PHOTO_BUCKET', photoBucket.bucketName);
photoLambda.addToRolePolicy(
  new iam.PolicyStatement({
    actions: ['cognito-idp:AdminGetUser'],
    resources: [backend.auth.resources.userPool.userPoolArn],
  })
);
backend.photoPresign.addEnvironment('PATIENT_TABLE', tables.Patient.tableName);
backend.photoPresign.addEnvironment('CONSENT_TABLE', tables.Consent.tableName);
backend.photoPresign.addEnvironment('PHOTO_TABLE', tables.Photo.tableName);
backend.photoPresign.addEnvironment('AUDIT_LOG_TABLE', tables.AuditLog.tableName);
