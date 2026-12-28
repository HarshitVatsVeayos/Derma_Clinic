/**
 * File: amplify/seed/seed.ts
 * Purpose: Seeds fake Clinics A & B, one Cognito + Staff user per role per clinic,
 * a platform Admin, and sample patients/visits/bills for testing.
 * Used by: `npm run seed` after `npx ampx sandbox --profile veayos` generates amplify_outputs.json.
 * Security note:
 * - Reads test passwords strictly from environment variables (SEED_ADMIN_PASSWORD, SEED_STAFF_PASSWORD).
 * - Never hardcodes passwords or logs passwords/tokens.
 * - Uses fake test data only.
 */

import {
  AdminAddUserToGroupCommand,
  AdminCreateUserCommand,
  AdminSetUserPasswordCommand,
  CognitoIdentityProviderClient,
  InitiateAuthCommand,
} from '@aws-sdk/client-cognito-identity-provider';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

interface AmplifyOutputs {
  auth: {
    user_pool_id: string;
    user_pool_client_id: string;
    aws_region: string;
  };
  data: {
    url: string;
    aws_region: string;
  };
}

/**
 * Calls the AppSync GraphQL endpoint with a Cognito ID token.
 */
async function callGraphQL(
  url: string,
  idToken: string,
  query: string,
  variables: Record<string, unknown> = {}
) {
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: idToken,
    },
    body: JSON.stringify({ query, variables }),
  });
  const json = (await res.json()) as { data?: Record<string, unknown>; errors?: Array<{ message: string }> };
  if (json.errors?.length) {
    throw new Error(json.errors.map((e) => e.message).join('; '));
  }
  return json.data;
}

/**
 * Ensures a Cognito user exists with a permanent password (from env) and group membership.
 */
async function ensureCognitoUser(
  cognito: CognitoIdentityProviderClient,
  userPoolId: string,
  email: string,
  password: string,
  role: string,
  clinicId?: string
) {
  const attrs = [
    { Name: 'email', Value: email },
    { Name: 'email_verified', Value: 'true' },
  ];
  if (clinicId) {
    attrs.push({ Name: 'custom:clinicId', Value: clinicId });
  }

  try {
    await cognito.send(
      new AdminCreateUserCommand({
        UserPoolId: userPoolId,
        Username: email,
        UserAttributes: attrs,
        MessageAction: 'SUPPRESS',
      })
    );
  } catch (err: unknown) {
    if ((err as { name?: string }).name !== 'UsernameExistsException') {
      throw err;
    }
  }

  await cognito.send(
    new AdminSetUserPasswordCommand({
      UserPoolId: userPoolId,
      Username: email,
      Password: password,
      Permanent: true,
    })
  );

  await cognito.send(
    new AdminAddUserToGroupCommand({
      UserPoolId: userPoolId,
      Username: email,
      GroupName: role,
    })
  );
}

/**
 * Signs in a Cognito user with email + password and returns the ID token.
 */
async function signIn(
  cognito: CognitoIdentityProviderClient,
  clientId: string,
  email: string,
  password: string
): Promise<string> {
  const res = await cognito.send(
    new InitiateAuthCommand({
      AuthFlow: 'USER_PASSWORD_AUTH',
      ClientId: clientId,
      AuthParameters: { USERNAME: email, PASSWORD: password },
    })
  );
  const token = res.AuthenticationResult?.IdToken;
  if (!token) {
    throw new Error('Failed to sign in seed user.');
  }
  return token;
}

/**
 * Main seed routine.
 */
async function main() {
  const adminPassword = process.env.SEED_ADMIN_PASSWORD;
  const staffPassword = process.env.SEED_STAFF_PASSWORD;
  if (!adminPassword || !staffPassword) {
    throw new Error(
      'Set SEED_ADMIN_PASSWORD and SEED_STAFF_PASSWORD environment variables before running seed.'
    );
  }

  const outputs = JSON.parse(
    readFileSync(resolve('amplify_outputs.json'), 'utf8')
  ) as AmplifyOutputs;

  const cognito = new CognitoIdentityProviderClient({ region: outputs.auth.aws_region });
  const { user_pool_id: poolId, user_pool_client_id: clientId } = outputs.auth;
  const gqlUrl = outputs.data.url;

  // 1. Create platform Admin user and sign in.
  const adminEmail = 'admin@veayos.test';
  await ensureCognitoUser(cognito, poolId, adminEmail, adminPassword, 'Admin');
  const adminToken = await signIn(cognito, clientId, adminEmail, adminPassword);

  // 2. Create fake Clinic A and Clinic B via Admin mutation.
  const createClinicMut = `mutation CreateClinic($name: String!, $address: String, $defaultFeePaise: Int) {
    adminCreateClinic(name: $name, address: $address, defaultFeePaise: $defaultFeePaise)
  }`;

  const clinicARes = await callGraphQL(gqlUrl, adminToken, createClinicMut, {
    name: 'Fake Clinic Alpha',
    address: '101 Demo Road, Mumbai',
    defaultFeePaise: 50000,
  });
  const clinicA = JSON.parse(clinicARes!.adminCreateClinic as string) as { clinicId: string };

  const clinicBRes = await callGraphQL(gqlUrl, adminToken, createClinicMut, {
    name: 'Fake Clinic Beta',
    address: '202 Sample Street, Pune',
    defaultFeePaise: 60000,
  });
  const clinicB = JSON.parse(clinicBRes!.adminCreateClinic as string) as { clinicId: string };

  // 3. Create one user per role for Clinic A and Clinic B.
  const roles = ['Doctor', 'Reception', 'Assistant', 'Billing'] as const;
  for (const [label, cid] of [
    ['a', clinicA.clinicId],
    ['b', clinicB.clinicId],
  ] as const) {
    for (const role of roles) {
      const email = `${role.toLowerCase()}.${label}@veayos.test`;
      await ensureCognitoUser(cognito, poolId, email, staffPassword, role, cid);
    }
  }

  // 4. Sign in as Clinic A Doctor and Clinic B Doctor to seed fake patients & visits.
  const docAToken = await signIn(cognito, clientId, 'doctor.a@veayos.test', staffPassword);
  const docBToken = await signIn(cognito, clientId, 'doctor.b@veayos.test', staffPassword);

  const regMut = `mutation Reg($name: String!, $age: Int!, $sex: String!, $skin: String!, $allergies: String, $phone: String, $visitTime: String) {
    registerPatient(name: $name, age: $age, sex: $sex, fitzpatrickSkinType: $skin, allergies: $allergies, phone: $phone, visitTime: $visitTime)
  }`;

  const pARes = await callGraphQL(gqlUrl, docAToken, regMut, {
    name: 'Demo Patient A',
    age: 29,
    sex: 'F',
    skin: 'IV',
    allergies: 'Sulfa drugs',
    phone: '9000000001',
    visitTime: '10:00',
  });
  const pA = JSON.parse(pARes!.registerPatient as string) as {
    patient: { id: string };
    queueEntry: { id: string };
  };

  const pBRes = await callGraphQL(gqlUrl, docBToken, regMut, {
    name: 'Demo Patient B',
    age: 35,
    sex: 'M',
    skin: 'V',
    allergies: 'None',
    phone: '9000000002',
    visitTime: '10:30',
  });
  const pB = JSON.parse(pBRes!.registerPatient as string) as {
    patient: { id: string };
    queueEntry: { id: string };
  };

  // Create a Draft visit and a Finalised visit in Clinic A, plus a Visit in Clinic B.
  const createVisitMut = `mutation CV($patientId: String!, $diagnosis: String, $clinicalNotes: String) {
    startVisit(patientId: $patientId, diagnosis: $diagnosis, clinicalNotes: $clinicalNotes)
  }`;
  const finaliseMut = `mutation FV($visitId: String!, $diagnosis: String) {
    finaliseVisit(visitId: $visitId, diagnosis: $diagnosis, noMedicines: true, noFollowUp: true)
  }`;

  const vADraftRes = await callGraphQL(gqlUrl, docAToken, createVisitMut, {
    patientId: pA.patient.id,
    diagnosis: 'Draft Acne',
    clinicalNotes: 'Private clinical note A',
  });
  const vADraft = JSON.parse(vADraftRes!.startVisit as string) as { id: string };

  const vAFinalRes = await callGraphQL(gqlUrl, docAToken, createVisitMut, {
    patientId: pA.patient.id,
    diagnosis: 'Eczema',
    clinicalNotes: 'Sensitive clinical note A',
  });
  const vAFinal = JSON.parse(vAFinalRes!.startVisit as string) as { id: string };
  await callGraphQL(gqlUrl, docAToken, finaliseMut, { visitId: vAFinal.id, diagnosis: 'Eczema' });

  const vBRes = await callGraphQL(gqlUrl, docBToken, createVisitMut, {
    patientId: pB.patient.id,
    diagnosis: 'Psoriasis',
    clinicalNotes: 'Private clinical note B',
  });
  const vB = JSON.parse(vBRes!.startVisit as string) as { id: string };
  await callGraphQL(gqlUrl, docBToken, finaliseMut, { visitId: vB.id, diagnosis: 'Psoriasis' });

  console.log(
    JSON.stringify({
      seeded: true,
      clinicAId: clinicA.clinicId,
      clinicBId: clinicB.clinicId,
      patientAId: pA.patient.id,
      patientBId: pB.patient.id,
      visitADraftId: vADraft.id,
      visitAFinalId: vAFinal.id,
      visitBFinalId: vB.id,
    })
  );
}

main().catch((err) => {
  console.error('Seed failed:', err.message);
  process.exit(1);
});
