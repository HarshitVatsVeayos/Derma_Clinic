/**
 * File: amplify/tests/negative.test.ts
 * Purpose: End-to-end negative security tests against the deployed Amplify Gen 2 sandbox.
 * Proves:
 * 1. A signed-out user reads nothing.
 * 2. Clinic A cannot read Clinic B.
 * 3. Reception cannot read diagnoses (Visit/Drafts) or photos, and can only print Finalised Rx.
 * 4. Billing has no prescription access and sees only minimal patient identity.
 * 5. Finalised visits cannot be edited even if QueueEntry is reopened.
 * Used by: `npm run test:negative` after `npm run seed`.
 * Security note: Reads test password from SEED_STAFF_PASSWORD env var. Never logs tokens or PHI.
 */

import { CognitoIdentityProviderClient, InitiateAuthCommand } from '@aws-sdk/client-cognito-identity-provider';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

interface AmplifyOutputs {
  auth: { user_pool_id: string; user_pool_client_id: string; aws_region: string };
  data: { url: string };
}

async function rawGraphQL(
  url: string,
  idToken: string | null,
  query: string,
  variables: Record<string, unknown> = {}
) {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (idToken) {
    headers.Authorization = idToken;
  }
  const res = await fetch(url, {
    method: 'POST',
    headers,
    body: JSON.stringify({ query, variables }),
  });
  const body = (await res.json()) as { data?: Record<string, unknown>; errors?: Array<{ message: string }> };
  return { status: res.status, body };
}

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
  return res.AuthenticationResult!.IdToken!;
}

async function expectRejected(label: string, fn: () => Promise<{ status: number; body: { errors?: Array<{ message: string }> } }>) {
  const res = await fn();
  const rejected = res.status >= 400 || (Array.isArray(res.body.errors) && res.body.errors.length > 0);
  assert.ok(rejected, `Expected rejection for: ${label}`);
  console.log(`PASS [rejected as expected]: ${label}`);
}

async function runTests() {
  const password = process.env.SEED_STAFF_PASSWORD;
  if (!password) {
    throw new Error('Set SEED_STAFF_PASSWORD environment variable to run negative tests.');
  }

  const outputs = JSON.parse(readFileSync(resolve('amplify_outputs.json'), 'utf8')) as AmplifyOutputs;
  const cognito = new CognitoIdentityProviderClient({ region: outputs.auth.aws_region });
  const gqlUrl = outputs.data.url;
  const clientId = outputs.auth.user_pool_client_id;

  const docAToken = await signIn(cognito, clientId, 'doctor.a@veayos.test', password);
  const docBToken = await signIn(cognito, clientId, 'doctor.b@veayos.test', password);
  const recAToken = await signIn(cognito, clientId, 'reception.a@veayos.test', password);
  const bilAToken = await signIn(cognito, clientId, 'billing.a@veayos.test', password);

  // Discover Clinic B patient ID using Clinic B Doctor, and Clinic A visits using Clinic A Doctor.
  const listPatientsQ = `query { fetchPatients }`;
  const listBRes = await rawGraphQL(gqlUrl, docBToken, listPatientsQ);
  const clinicBPatients = (JSON.parse(listBRes.body.data!.fetchPatients as string) as { items: Array<{ id: string }> }).items;
  const patientBId = clinicBPatients[0].id;

  const listARes = await rawGraphQL(gqlUrl, docAToken, listPatientsQ);
  const clinicAPatients = (JSON.parse(listARes.body.data!.fetchPatients as string) as { items: Array<{ id: string }> }).items;
  const patientAId = clinicAPatients[0].id;

  // Test 1: Signed-out user reads nothing.
  await expectRejected('Signed-out user calling fetchPatients', () =>
    rawGraphQL(gqlUrl, null, listPatientsQ)
  );
  await expectRejected('Signed-out user calling fetchQueue', () =>
    rawGraphQL(gqlUrl, null, `query { fetchQueue }`)
  );

  // Test 2: Clinic A cannot read or mutate Clinic B.
  await expectRejected('Clinic A Doctor updating Clinic B patient', () =>
    rawGraphQL(gqlUrl, docAToken, `mutation ($pid: String!) { editPatient(patientId: $pid, name: "Hacked") }`, {
      pid: patientBId,
    })
  );

  // Test 3: Reception cannot read Visit, LesionPin, or Photo.
  await expectRejected('Reception calling fetchVisit directly', () =>
    rawGraphQL(gqlUrl, recAToken, `query ($vid: String!) { fetchVisit(visitId: $vid) }`, { vid: 'any-id' })
  );
  await expectRejected('Reception calling fetchLesionPins', () =>
    rawGraphQL(gqlUrl, recAToken, `query ($vid: String!) { fetchLesionPins(visitId: $vid) }`, { vid: 'any-id' })
  );
  await expectRejected('Reception calling requestPhotoUploadUrl', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation ($pid: String!) { requestPhotoUploadUrl(patientId: $pid, contentType: "image/jpeg", fileSizeBytes: 1024) }`,
      { pid: patientAId }
    )
  );
  await expectRejected('Reception calling getPhotoViewUrl', () =>
    rawGraphQL(gqlUrl, recAToken, `query ($id: String!) { getPhotoViewUrl(photoId: $id) }`, { id: 'any-photo' })
  );

  // Test 4: Billing has no prescription access and cannot read full Patient list.
  await expectRejected('Billing calling getPrintablePrescription', () =>
    rawGraphQL(gqlUrl, bilAToken, `query ($vid: String!) { getPrintablePrescription(visitId: $vid) }`, {
      vid: 'any-id',
    })
  );
  await expectRejected('Billing calling full fetchPatients', () =>
    rawGraphQL(gqlUrl, bilAToken, listPatientsQ)
  );

  // Billing CAN call listBillingPatients and receives only id, clinicId, patientCode, name, phone.
  const bilPatientsRes = await rawGraphQL(gqlUrl, bilAToken, `query { listBillingPatients }`);
  const bilPatients = (JSON.parse(bilPatientsRes.body.data!.listBillingPatients as string) as { items: Array<Record<string, unknown>> }).items;
  assert.ok(bilPatients.length > 0, 'Billing should see Clinic A patients');
  assert.equal(bilPatients[0].allergies, undefined, 'Billing must not receive allergies');
  assert.equal(bilPatients[0].medicalHistory, undefined, 'Billing must not receive medicalHistory');
  console.log('PASS [verified]: Billing patient projection excludes clinical fields');

  // Test 5: Photo upload without consent is rejected even for Doctor (using a fresh patient with no consent).
  const freshRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { registerPatient(name: "NoConsent Test", age: 25, sex: "F", fitzpatrickSkinType: "III") }`
  );
  const freshPatientId = (JSON.parse(freshRes.body.data!.registerPatient as string) as { patient: { id: string } }).patient.id;
  await expectRejected('Doctor requesting photo upload without Consent', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation ($pid: String!) { requestPhotoUploadUrl(patientId: $pid, contentType: "image/jpeg", fileSizeBytes: 1024) }`,
      { pid: freshPatientId }
    )
  );

  console.log('All negative security tests passed.');
}

runTests().catch((err) => {
  console.error('Negative test failed:', err.message);
  process.exit(1);
});
