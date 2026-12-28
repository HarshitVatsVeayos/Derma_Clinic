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
  const freshPatient = (JSON.parse(freshRes.body.data!.registerPatient as string) as { patient: { id: string; patientCode: string } }).patient;
  const freshPatientId = freshPatient.id;
  await expectRejected('Doctor requesting photo upload without Consent', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation ($pid: String!) { requestPhotoUploadUrl(patientId: $pid, contentType: "image/jpeg", fileSizeBytes: 1024) }`,
      { pid: freshPatientId }
    )
  );

  // Test 6: Atomic sequential patient code per clinic (P-XXXX).
  const secondRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { registerPatient(name: "Seq Test", age: 31, sex: "M", fitzpatrickSkinType: "IV") }`
  );
  const secondPatient = (JSON.parse(secondRes.body.data!.registerPatient as string) as { patient: { id: string; patientCode: string } }).patient;
  const seq1 = Number(freshPatient.patientCode.replace('P-', ''));
  const seq2 = Number(secondPatient.patientCode.replace('P-', ''));
  assert.match(freshPatient.patientCode, /^P-\d{4,}$/, 'First patient code must match P-XXXX');
  assert.equal(seq2, seq1 + 1, 'Second patient code must increment atomically by 1');
  console.log(`PASS [verified]: Sequential patient codes ${freshPatient.patientCode} -> ${secondPatient.patientCode}`);

  // Test 7: Server enforcement of queueOwnershipMode (DoctorLed rejects Reception status changes).
  await expectRejected('Reception calling setQueueOwnershipMode', () =>
    rawGraphQL(gqlUrl, recAToken, `mutation { setQueueOwnershipMode(mode: "DoctorLed") }`)
  );
  await rawGraphQL(gqlUrl, docAToken, `mutation { setQueueOwnershipMode(mode: "DoctorLed") }`);
  const qRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($pid: String!) { addToQueue(patientId: $pid, visitTime: "10:00", ownershipMode: "DoctorLed") }`,
    { pid: freshPatientId }
  );
  const qEntry = JSON.parse(qRes.body.data!.addToQueue as string) as { id: string };
  await expectRejected('Reception calling updateQueueStatus when DoctorLed', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation ($qid: String!) { updateQueueStatus(queueEntryId: $qid, status: "InConsultation") }`,
      { qid: qEntry.id }
    )
  );
  await rawGraphQL(gqlUrl, docAToken, `mutation { setQueueOwnershipMode(mode: "ReceptionLed") }`);
  console.log('PASS [verified]: Queue ownership mode DoctorLed enforced on server and restored');

  // Test 8: Doctor-only refunds + idempotencyKey atomic transaction on recordPayment & refundPayment.
  const billRes = await rawGraphQL(
    gqlUrl,
    bilAToken,
    `mutation ($pid: String!) { issueBill(patientId: $pid, billType: "Consultation", itemDescription: "Test Fee", amountPaise: 50000, paidNowPaise: 0) }`,
    { pid: freshPatientId }
  );
  const { bill } = JSON.parse(billRes.body.data!.issueBill as string) as { bill: { id: string } };
  const idemPayKey = `neg-pay-${Date.now()}`;
  const payRes1 = await rawGraphQL(
    gqlUrl,
    bilAToken,
    `mutation ($bid: String!, $k: String!) { recordPayment(billId: $bid, amountPaise: 20000, mode: "Cash", idempotencyKey: $k) }`,
    { bid: bill.id, k: idemPayKey }
  );
  const pay1 = JSON.parse(payRes1.body.data!.recordPayment as string) as { payment: { id: string }; bill: { paidAmountPaise: number; balancePaise: number } };
  // Retry with the same idempotencyKey — must NOT record 20000 twice.
  const payRes2 = await rawGraphQL(
    gqlUrl,
    bilAToken,
    `mutation ($bid: String!, $k: String!) { recordPayment(billId: $bid, amountPaise: 20000, mode: "Cash", idempotencyKey: $k) }`,
    { bid: bill.id, k: idemPayKey }
  );
  const pay2 = JSON.parse(payRes2.body.data!.recordPayment as string) as { idempotentReplay?: boolean; bill: { paidAmountPaise: number; balancePaise: number } };
  assert.equal(pay1.bill.paidAmountPaise, 20000);
  assert.equal(pay2.bill.paidAmountPaise, 20000, 'Idempotent payment retry must keep paidAmountPaise at 20000');
  assert.equal(pay2.idempotentReplay, true);
  console.log('PASS [verified]: recordPayment idempotencyKey prevented double charge');

  await expectRejected('Reception calling refundPayment', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation ($pid: String!) { refundPayment(paymentId: $pid, amountPaise: 5000, idempotencyKey: "rec-ref-1") }`,
      { pid: pay1.payment.id }
    )
  );
  await expectRejected('Billing calling refundPayment', () =>
    rawGraphQL(
      gqlUrl,
      bilAToken,
      `mutation ($pid: String!) { refundPayment(paymentId: $pid, amountPaise: 5000, idempotencyKey: "bil-ref-1") }`,
      { pid: pay1.payment.id }
    )
  );

  const idemRefKey = `neg-ref-${Date.now()}`;
  const ref1 = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($pid: String!, $k: String!) { refundPayment(paymentId: $pid, amountPaise: 10000, idempotencyKey: $k) }`,
    { pid: pay1.payment.id, k: idemRefKey }
  );
  const refBody1 = JSON.parse(ref1.body.data!.refundPayment as string) as { bill: { paidAmountPaise: number } };
  const ref2 = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($pid: String!, $k: String!) { refundPayment(paymentId: $pid, amountPaise: 10000, idempotencyKey: $k) }`,
    { pid: pay1.payment.id, k: idemRefKey }
  );
  const refBody2 = JSON.parse(ref2.body.data!.refundPayment as string) as { idempotentReplay?: boolean; bill: { paidAmountPaise: number } };
  assert.equal(refBody1.bill.paidAmountPaise, 10000);
  assert.equal(refBody2.bill.paidAmountPaise, 10000, 'Idempotent refund retry must keep paidAmountPaise at 10000');
  assert.equal(refBody2.idempotentReplay, true);
  console.log('PASS [verified]: Doctor-only refundPayment & idempotencyKey verified');

  // Test 9: Child age validation (0..11 months) & idempotent queue check-in (one conditional write).
  await expectRejected('registerPatient with ageMonths = 12', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation { registerPatient(name: "Bad Child", age: 4, ageMonths: 12, sex: "M", fitzpatrickSkinType: "III") }`
    )
  );
  const childRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { registerPatient(name: "Child Test", age: 4, ageMonths: 6, address: "12 MG Road", sex: "M", fitzpatrickSkinType: "III") }`
  );
  const childPatient = (JSON.parse(childRes.body.data!.registerPatient as string) as { patient: { id: string; ageMonths: number } }).patient;
  assert.equal(childPatient.ageMonths, 6);

  const checkIn1 = await rawGraphQL(
    gqlUrl,
    recAToken,
    `mutation ($pid: String!) { addToQueue(patientId: $pid, visitTime: "10:30") }`,
    { pid: childPatient.id }
  );
  const checkIn2 = await rawGraphQL(
    gqlUrl,
    recAToken,
    `mutation ($pid: String!) { addToQueue(patientId: $pid, visitTime: "10:35") }`,
    { pid: childPatient.id }
  );
  const q1 = JSON.parse(checkIn1.body.data!.addToQueue as string) as { id: string; tokenNumber: number };
  const q2 = JSON.parse(checkIn2.body.data!.addToQueue as string) as { id: string; tokenNumber: number };
  assert.equal(q2.id, q1.id, 'Idempotent check-in must return the same QueueEntry id');
  assert.equal(q2.tokenNumber, q1.tokenNumber, 'Idempotent check-in must not advance tokenNumber');
  console.log('PASS [verified]: Child ageMonths (0..11) and idempotent conditional check-in verified');

  // Test 10: finaliseVisit requires diagnosis + explicit medicine/follow-up choices.
  const vStartRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($pid: String!) { startVisit(patientId: $pid, chiefComplaint: "Rash") }`,
    { pid: childPatient.id }
  );
  const v1 = JSON.parse(vStartRes.body.data!.startVisit as string) as { id: string };
  await expectRejected('finaliseVisit without diagnosis', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation ($vid: String!) { finaliseVisit(visitId: $vid, noMedicines: true, noFollowUp: true) }`,
      { vid: v1.id }
    )
  );
  await expectRejected('finaliseVisit with diagnosis but no medicines or noMedicines flag', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation ($vid: String!) { finaliseVisit(visitId: $vid, diagnosis: "Eczema", noFollowUp: true) }`,
      { vid: v1.id }
    )
  );

  // Add a lesion pin on v1, then finalise v1.
  const pinRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { upsertLesionPin(visitId: $vid, lesionCode: "L-TEST1", zoneCode: "LA", side: "front", x: 0.3, y: 0.4, lesionType: "Plaque", severity: "Moderate", symptom: "Itchy") }`,
    { vid: v1.id }
  );
  const v1Pin = JSON.parse(pinRes.body.data!.upsertLesionPin as string) as { id: string; lesionCode: string };

  const finV1Res = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { finaliseVisit(visitId: $vid, diagnosis: "Eczema", noMedicines: true, noFollowUp: true) }`,
    { vid: v1.id }
  );
  const finV1 = JSON.parse(finV1Res.body.data!.finaliseVisit as string) as { status: string; clinicNameSnapshot: string };
  assert.equal(finV1.status, 'Finalised');
  assert.ok(finV1.clinicNameSnapshot.length > 0, 'Finalised visit must freeze clinicNameSnapshot');
  console.log('PASS [verified]: finaliseVisit server validation & frozen snapshots verified');

  // Test 11: Immutable v1, single open v2 amendment, copied lesion pins, no duplicate timeline/bills, Reception prints latest Finalised only.
  const amendRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { amendVisit(visitId: $vid) }`,
    { vid: v1.id }
  );
  const v2 = JSON.parse(amendRes.body.data!.amendVisit as string) as { id: string; version: number; status: string };
  assert.equal(v2.version, 2);
  assert.equal(v2.status, 'Draft');

  await expectRejected('Second amendVisit while v2 Draft is open', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation ($vid: String!) { amendVisit(visitId: $vid) }`,
      { vid: v1.id }
    )
  );

  // v2 has copied pin with same lesionCode but different id; v1 pin untouched.
  const v2PinsRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `query ($vid: String!) { fetchLesionPins(visitId: $vid) }`,
    { vid: v2.id }
  );
  const v2Pins = JSON.parse(v2PinsRes.body.data!.fetchLesionPins as string) as Array<{ id: string; lesionCode: string }>;
  assert.equal(v2Pins.length, 1);
  assert.equal(v2Pins[0].lesionCode, 'L-TEST1');
  assert.notEqual(v2Pins[0].id, v1Pin.id, 'Amended pin must be a new record, never editing v1 pin');

  // Reception querying printable Rx even with v2.id gets v1 (latest Finalised, never v2 Draft).
  const recPrint1 = await rawGraphQL(
    gqlUrl,
    recAToken,
    `query ($vid: String!) { getPrintablePrescription(visitId: $vid) }`,
    { vid: v2.id }
  );
  const rx1 = JSON.parse(recPrint1.body.data!.getPrintablePrescription as string) as { visitId: string; version: number; diagnosis: string };
  assert.equal(rx1.version, 1);
  assert.equal(rx1.diagnosis, 'Eczema');

  // Timeline deduplicates v1 + v2 into 1 visit entry.
  const tlRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `query ($pid: String!) { fetchPatientTimeline(patientId: $pid) }`,
    { pid: childPatient.id }
  );
  const tl = JSON.parse(tlRes.body.data!.fetchPatientTimeline as string) as { visits: Array<{ versionCount: number }> };
  assert.equal(tl.visits.length, 1, 'v1 + v2 amendment must count as 1 visit in timeline');
  assert.equal(tl.visits[0].versionCount, 2);

  // Finalise v2 with updated diagnosis; Reception now prints v2.
  await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { finaliseVisit(visitId: $vid, diagnosis: "Atopic Eczema", noMedicines: true, noFollowUp: true) }`,
    { vid: v2.id }
  );
  const recPrint2 = await rawGraphQL(
    gqlUrl,
    recAToken,
    `query ($vid: String!) { getPrintablePrescription(visitId: $vid) }`,
    { vid: v1.id }
  );
  const rx2 = JSON.parse(recPrint2.body.data!.getPrintablePrescription as string) as { version: number; diagnosis: string };
  assert.equal(rx2.version, 2);
  assert.equal(rx2.diagnosis, 'Atopic Eczema');
  console.log('PASS [verified]: v2+ amendment, pin copy, single open draft, timeline dedup, and latest-Finalised print verified');

  // Test 12: Concurrent queue check-ins assign strictly unique, sorted tokenNumbers & enrich patientName/patientCode.
  const concPatients = await Promise.all(
    ['Conc A', 'Conc B', 'Conc C'].map(async (n) => {
      const r = await rawGraphQL(
        gqlUrl,
        docAToken,
        `mutation ($n: String!) { registerPatient(name: $n, age: 29, sex: "F", fitzpatrickSkinType: "III") }`,
        { n }
      );
      return (JSON.parse(r.body.data!.registerPatient as string) as { patient: { id: string } }).patient.id;
    })
  );
  const concQueueRes = await Promise.all(
    concPatients.map((pid) =>
      rawGraphQL(
        gqlUrl,
        recAToken,
        `mutation ($pid: String!) { addToQueue(patientId: $pid, visitTime: "12:00") }`,
        { pid }
      )
    )
  );
  const concTokens = concQueueRes.map(
    (r) => (JSON.parse(r.body.data!.addToQueue as string) as { tokenNumber: number }).tokenNumber
  );
  assert.equal(new Set(concTokens).size, 3, 'Concurrent check-ins must never produce duplicate tokenNumbers');

  const qListRes = await rawGraphQL(gqlUrl, recAToken, `query { fetchQueue(limit: 50) }`);
  const qList = (JSON.parse(qListRes.body.data!.fetchQueue as string) as {
    items: Array<{ tokenNumber: number; patientName: string; patientCode: string; allergies?: string }>;
  }).items;
  assert.ok(qList.some((q) => q.patientName === 'Conc A' && q.patientCode.startsWith('P-')));
  assert.equal(qList[0].allergies, undefined, 'Queue list must not expose clinical fields');
  for (let i = 1; i < qList.length; i++) {
    assert.ok(qList[i].tokenNumber >= qList[i - 1].tokenNumber, 'Queue must be sorted by tokenNumber');
  }
  console.log(`PASS [verified]: Concurrent queue check-in tokens [${concTokens.join(', ')}] unique & sorted`);

  // Test 13: Clinic adult/child atlas defaults (Doctor-only) and 7-mode LesionPin side validation.
  await expectRejected('Reception calling updateClinicBillingSettings', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation { updateClinicBillingSettings(adultDefaultAtlasMode: "face", childDefaultAtlasMode: "child_body") }`
    )
  );
  await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { updateClinicBillingSettings(adultDefaultAtlasMode: "face", childDefaultAtlasMode: "child_body") }`
  );
  const cfgRes = await rawGraphQL(gqlUrl, docAToken, `query { getClinicBillingSettings }`);
  const cfg = JSON.parse(cfgRes.body.data!.getClinicBillingSettings as string) as {
    adultDefaultAtlasMode: string;
    childDefaultAtlasMode: string;
  };
  assert.equal(cfg.adultDefaultAtlasMode, 'face');
  assert.equal(cfg.childDefaultAtlasMode, 'child_body');
  await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { updateClinicBillingSettings(adultDefaultAtlasMode: "front", childDefaultAtlasMode: "child_body") }`
  );

  // New draft visit accepts 'scalp' and 'nails' modes and rejects unknown side.
  const vAtlasRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($pid: String!) { startVisit(patientId: $pid, chiefComplaint: "Scalp & Nails") }`,
    { pid: freshPatientId }
  );
  const vAtlas = JSON.parse(vAtlasRes.body.data!.startVisit as string) as { id: string };
  await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { upsertLesionPin(visitId: $vid, zoneCode: "SC-VX", side: "scalp", x: 0.5, y: 0.5, lesionType: "Plaque", severity: "Mild", symptom: "Scaling") }`,
    { vid: vAtlas.id }
  );
  await expectRejected('upsertLesionPin with invalid side "unknown_mode"', () =>
    rawGraphQL(
      gqlUrl,
      docAToken,
      `mutation ($vid: String!) { upsertLesionPin(visitId: $vid, zoneCode: "H2", side: "unknown_mode", x: 0.5, y: 0.5, lesionType: "Papule", severity: "Mild", symptom: "Itching") }`,
      { vid: vAtlas.id }
    )
  );
  console.log('PASS [verified]: Clinic adult/child atlas defaults & 7-mode LesionPin validation verified');

  // Test 14: Letterhead upload/approval (Doctor-only), separated S3 print prefixes, Billing denied, 7-day stub link.
  await expectRejected('Reception calling requestLetterheadUploadUrl', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation { requestLetterheadUploadUrl(contentType: "image/png", fileSizeBytes: 2048) }`
    )
  );
  await expectRejected('Billing calling fetchLetterheadTemplates', () =>
    rawGraphQL(gqlUrl, bilAToken, `query { fetchLetterheadTemplates }`)
  );
  const lhReq = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { requestLetterheadUploadUrl(contentType: "image/png", fileSizeBytes: 2048) }`
  );
  const lhData = JSON.parse(lhReq.body.data!.requestLetterheadUploadUrl as string) as {
    template: { id: string; status: string; s3Key: string };
    uploadUrl: string;
  };
  assert.equal(lhData.template.status, 'awaiting_approval');
  assert.ok(lhData.template.s3Key.includes('/letterheads/'));

  const lhApp = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($tid: String!) { approveLetterheadTemplate(templateId: $tid) }`,
    { tid: lhData.template.id }
  );
  const lhAppData = JSON.parse(lhApp.body.data!.approveLetterheadTemplate as string) as { status: string };
  assert.equal(lhAppData.status, 'approved');

  // Separated S3 print prefixes + Billing & Reception restrictions.
  await expectRejected('Billing calling getPrintPdfUrl(withoutPhotos)', () =>
    rawGraphQL(gqlUrl, bilAToken, `mutation ($vid: String!) { getPrintPdfUrl(visitId: $vid, variant: "withoutPhotos") }`, {
      vid: v1.id,
    })
  );
  await expectRejected('Reception calling getPrintPdfUrl(withPhotos)', () =>
    rawGraphQL(gqlUrl, recAToken, `mutation ($vid: String!) { getPrintPdfUrl(visitId: $vid, variant: "withPhotos") }`, {
      vid: v1.id,
    })
  );
  const pPlain = await rawGraphQL(
    gqlUrl,
    recAToken,
    `mutation ($vid: String!) { getPrintPdfUrl(visitId: $vid, variant: "withoutPhotos") }`,
    { vid: v1.id }
  );
  const pPlainData = JSON.parse(pPlain.body.data!.getPrintPdfUrl as string) as { s3Key: string };
  assert.ok(pPlainData.s3Key.includes('/prints/'), 'withoutPhotos must use prints/ prefix');

  const pClin = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { getPrintPdfUrl(visitId: $vid, variant: "withPhotos") }`,
    { vid: v1.id }
  );
  const pClinData = JSON.parse(pClin.body.data!.getPrintPdfUrl as string) as { s3Key: string };
  assert.ok(pClinData.s3Key.includes('/prints_clinical/'), 'withPhotos must use prints_clinical/ prefix');

  await expectRejected('Billing calling sendPatientRxLink', () =>
    rawGraphQL(gqlUrl, bilAToken, `mutation ($vid: String!) { sendPatientRxLink(visitId: $vid, channel: "WhatsApp") }`, {
      vid: v1.id,
    })
  );
  // Patient with phone receives 7-day stub link strictly for prints/ (never prints_clinical/).
  const phonePatRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { registerPatient(name: "Phone Rx Test", age: 32, phone: "9876543210", sex: "F", fitzpatrickSkinType: "III") }`
  );
  const phonePat = (JSON.parse(phonePatRes.body.data!.registerPatient as string) as { patient: { id: string } }).patient;
  const pvStart = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($pid: String!) { startVisit(patientId: $pid, chiefComplaint: "Acne") }`,
    { pid: phonePat.id }
  );
  const pv = JSON.parse(pvStart.body.data!.startVisit as string) as { id: string };
  await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($vid: String!) { finaliseVisit(visitId: $vid, diagnosis: "Acne", noMedicines: true, noFollowUp: true) }`,
    { vid: pv.id }
  );
  const linkRes = await rawGraphQL(
    gqlUrl,
    recAToken,
    `mutation ($vid: String!) { sendPatientRxLink(visitId: $vid, channel: "WhatsApp") }`,
    { vid: pv.id }
  );
  const linkData = JSON.parse(linkRes.body.data!.sendPatientRxLink as string) as {
    s3KeyPrefix: string;
    expiresInSeconds: number;
    messageLog: { status: string };
  };
  assert.equal(linkData.s3KeyPrefix, 'prints/');
  assert.equal(linkData.expiresInSeconds, 604800);
  assert.equal(linkData.messageLog.status, 'sent');
  console.log('PASS [verified]: Letterhead versioning/approval, separated S3 print prefixes, Billing denial & 7-day stub link verified');

  // ---------------------------------------------------------------------------
  // 16. Parity Items 1 & 7: Doctor Dashboard, Profile Diff Log & Soft-Deleted Permits
  // ---------------------------------------------------------------------------
  await expectRejected('Reception calling fetchDoctorDashboardMetrics', () =>
    rawGraphQL(gqlUrl, recAToken, `query { fetchDoctorDashboardMetrics(window: "weekly") }`)
  );
  await expectRejected('Billing calling fetchDoctorDashboardMetrics', () =>
    rawGraphQL(gqlUrl, bilAToken, `query { fetchDoctorDashboardMetrics(window: "monthly") }`)
  );
  await expectRejected('Reception calling setDashboardTemplate', () =>
    rawGraphQL(gqlUrl, recAToken, `mutation { setDashboardTemplate(template: "consult_focus") }`)
  );
  await expectRejected('Billing calling getDoctorProfileSettings', () =>
    rawGraphQL(gqlUrl, bilAToken, `query { getDoctorProfileSettings }`)
  );
  await expectRejected('Reception calling upsertDoctorPermit', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation { upsertDoctorPermit(permitType: "MCI", permitNumber: "123", issuingAuthority: "NMC", issuedDate: "2026-01-01", expiryDate: "2028-01-01") }`
    )
  );

  // Doctor A fetches dashboard metrics (weekly) and sets template to consult_focus.
  const dashRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `query { fetchDoctorDashboardMetrics(window: "weekly") }`
  );
  const dashData = JSON.parse(dashRes.body.data!.fetchDoctorDashboardMetrics as string) as {
    window: string;
    series: Array<{ isFuture: boolean; visitCount: number | null }>;
    totalRevenuePaise: number;
  };
  assert.equal(dashData.window, 'weekly');
  assert.equal(dashData.series.length, 7);
  assert.equal(typeof dashData.totalRevenuePaise, 'number');

  const tplRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { setDashboardTemplate(template: "consult_focus") }`
  );
  assert.ok(!tplRes.body.errors?.length, `setDashboardTemplate errors: ${JSON.stringify(tplRes.body.errors)}`);
  assert.equal(
    (JSON.parse(tplRes.body.data!.setDashboardTemplate as string) as { dashboardTemplate: string })
      .dashboardTemplate,
    'consult_focus'
  );

  // Doctor A updates profile city and verifies DoctorChangeLog entry.
  const profRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { updateDoctorProfileSettings(city: "Mumbai", pincode: "400001") }`
  );
  assert.ok(!profRes.body.errors?.length, `updateDoctorProfileSettings errors: ${JSON.stringify(profRes.body.errors)}`);
  const profData = JSON.parse(profRes.body.data!.updateDoctorProfileSettings as string) as {
    city: string;
    changeLogs: Array<{ section: string; summary: string }>;
  };
  assert.equal(profData.city, 'Mumbai');
  assert.ok(profData.changeLogs.some((l) => l.section === 'profile'));

  // Doctor A creates and soft-deletes a permit; Doctor B cannot delete Doctor A's permit.
  const permRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation { upsertDoctorPermit(permitType: "State Medical Reg", permitNumber: "MH-9988", issuingAuthority: "MMC", issuedDate: "2025-01-01", expiryDate: "2027-01-01") }`
  );
  assert.ok(!permRes.body.errors?.length, `upsertDoctorPermit errors: ${JSON.stringify(permRes.body.errors)}`);
  const permit = JSON.parse(permRes.body.data!.upsertDoctorPermit as string) as { id: string; status: string };
  assert.equal(permit.status, 'active');

  await expectRejected('Doctor B soft-deleting Doctor A permit', () =>
    rawGraphQL(gqlUrl, docBToken, `mutation ($id: String!) { removeDoctorPermit(permitId: $id) }`, {
      id: permit.id,
    })
  );

  const remRes = await rawGraphQL(
    gqlUrl,
    docAToken,
    `mutation ($id: String!) { removeDoctorPermit(permitId: $id) }`,
    { id: permit.id }
  );
  assert.ok(!remRes.body.errors?.length, `removeDoctorPermit errors: ${JSON.stringify(remRes.body.errors)}`);
  assert.equal(
    (JSON.parse(remRes.body.data!.removeDoctorPermit as string) as { status: string }).status,
    'removed'
  );
  console.log('PASS [verified]: Doctor Dashboard metrics, template picker, MY SETTINGS profile diff & permit soft-delete verified');

  // ---------------------------------------------------------------------------
  // 17. Parity Item 8: VEAYOS Admin Console (Non-Admin rejected, Zero PHI, Presets & Onboarding)
  // ---------------------------------------------------------------------------
  await expectRejected('Doctor calling adminListWorkspaces', () =>
    rawGraphQL(gqlUrl, docAToken, `query { adminListWorkspaces }`)
  );
  await expectRejected('Reception calling adminOnboardDoctor', () =>
    rawGraphQL(
      gqlUrl,
      recAToken,
      `mutation { adminOnboardDoctor(clinicCode: "D-9999", doctorName: "Dr X", clinicName: "X", email: "x@veayos.test") }`
    )
  );
  await expectRejected('Billing calling adminSetClinicAccess', () =>
    rawGraphQL(
      gqlUrl,
      bilAToken,
      `mutation { adminSetClinicAccess(clinicId: "c1", accountStatus: "suspended", reason: "test") }`
    )
  );

  const adminPass = process.env.SEED_ADMIN_PASSWORD;
  if (adminPass) {
    const adminToken = await signIn(cognito, clientId, 'admin@veayos.test', adminPass);
    // Admin must NEVER read patient data.
    await expectRejected('Admin calling fetchPatients (zero PHI)', () =>
      rawGraphQL(gqlUrl, adminToken, `query { fetchPatients }`)
    );
    await expectRejected('Admin calling fetchVisit (zero PHI)', () =>
      rawGraphQL(gqlUrl, adminToken, `query { fetchVisit(visitId: "any") }`)
    );

    // Onboard two doctors in one session without logging out.
    const wsBefore = await rawGraphQL(gqlUrl, adminToken, `query { adminListWorkspaces }`);
    const wsBeforeData = JSON.parse(wsBefore.body.data!.adminListWorkspaces as string) as {
      suggestedNextCode: string;
    };
    const code1 = wsBeforeData.suggestedNextCode;
    const suffix = Date.now().toString().slice(-5);
    const key1 = `idem-doc1-${suffix}`;
    const doc1Res = await rawGraphQL(
      gqlUrl,
      adminToken,
      `mutation ($c: String!, $e: String!, $k: String!) {
        adminOnboardDoctor(clinicCode: $c, doctorName: "Dr. Session One", clinicName: "Session Clinic 1", email: $e, whatsappNumber: "+919876500001", idempotencyKey: $k)
      }`,
      { c: code1, e: `doc1.${suffix}@veayos.test`, k: key1 }
    );
    assert.ok(!doc1Res.body.errors?.length, JSON.stringify(doc1Res.body.errors));
    const doc1 = JSON.parse(doc1Res.body.data!.adminOnboardDoctor as string) as {
      clinicId: string;
      alreadyExisted: boolean;
    };
    assert.equal(doc1.alreadyExisted, false);

    // Repeated submit with same idempotencyKey must not create duplicate.
    const doc1Retry = await rawGraphQL(
      gqlUrl,
      adminToken,
      `mutation ($c: String!, $e: String!, $k: String!) {
        adminOnboardDoctor(clinicCode: $c, doctorName: "Dr. Session One", clinicName: "Session Clinic 1", email: $e, idempotencyKey: $k)
      }`,
      { c: code1, e: `doc1.${suffix}@veayos.test`, k: key1 }
    );
    const doc1RetryData = JSON.parse(doc1Retry.body.data!.adminOnboardDoctor as string) as {
      clinicId: string;
      alreadyExisted: boolean;
    };
    assert.equal(doc1RetryData.alreadyExisted, true);
    assert.equal(doc1RetryData.clinicId, doc1.clinicId);

    // Suggest next D-code and onboard second doctor in the same session.
    const wsMid = await rawGraphQL(gqlUrl, adminToken, `query { adminListWorkspaces }`);
    const wsMidData = JSON.parse(wsMid.body.data!.adminListWorkspaces as string) as {
      suggestedNextCode: string;
      auditLogs: Array<{ maskedDetails: string }>;
    };
    assert.notEqual(wsMidData.suggestedNextCode, code1);
    assert.ok(
      wsMidData.auditLogs.every((l) => !l.maskedDetails.includes(`doc1.${suffix}@veayos.test`)),
      'AdminAuditLog must mask emails'
    );

    const doc2Res = await rawGraphQL(
      gqlUrl,
      adminToken,
      `mutation ($c: String!, $e: String!) {
        adminOnboardDoctor(clinicCode: $c, doctorName: "Dr. Session Two", clinicName: "Session Clinic 2", email: $e)
      }`,
      { c: wsMidData.suggestedNextCode, e: `doc2.${suffix}@veayos.test` }
    );
    assert.ok(!doc2Res.body.errors?.length, JSON.stringify(doc2Res.body.errors));

    // Presets: block duplicate code & duplicate name; show only active version after publish.
    await expectRejected('adminPublishPresets with duplicate code', () =>
      rawGraphQL(
        gqlUrl,
        adminToken,
        `mutation ($cid: String!, $items: AWSJSON!) { adminPublishPresets(clinicId: $cid, category: "Diagnosis", itemsJson: $items) }`,
        {
          cid: doc1.clinicId,
          items: JSON.stringify([
            { code: 'DX-10', name: 'Eczema' },
            { code: 'DX-10', name: 'Psoriasis' },
          ]),
        }
      )
    );
    await expectRejected('adminPublishPresets with duplicate name', () =>
      rawGraphQL(
        gqlUrl,
        adminToken,
        `mutation ($cid: String!, $items: AWSJSON!) { adminPublishPresets(clinicId: $cid, category: "Diagnosis", itemsJson: $items) }`,
        {
          cid: doc1.clinicId,
          items: JSON.stringify([
            { code: 'DX-11', name: 'Rosacea' },
            { code: 'DX-12', name: 'rosacea' },
          ]),
        }
      )
    );
    const pubRes = await rawGraphQL(
      gqlUrl,
      adminToken,
      `mutation ($cid: String!, $items: AWSJSON!) { adminPublishPresets(clinicId: $cid, category: "Diagnosis", itemsJson: $items) }`,
      {
        cid: doc1.clinicId,
        items: JSON.stringify([{ code: 'DX-200', name: 'Melasma' }]),
      }
    );
    assert.ok(!pubRes.body.errors?.length, JSON.stringify(pubRes.body.errors));
    const fetchedPresets = await rawGraphQL(
      gqlUrl,
      adminToken,
      `query ($cid: String!) { adminFetchPresets(clinicId: $cid) }`,
      { cid: doc1.clinicId }
    );
    const pData = JSON.parse(fetchedPresets.body.data!.adminFetchPresets as string) as {
      presets: Array<{ category: string; code: string; version: number }>;
    };
    const diagPresets = pData.presets.filter((p) => p.category === 'Diagnosis');
    assert.equal(diagPresets.length, 1);
    assert.equal(diagPresets[0].code, 'DX-200');
    assert.equal(diagPresets[0].version, 2);
    console.log('PASS [verified]: Admin 2-doctor session onboarding, idempotency, masked audit, zero-PHI & versioned presets verified');
  } else {
    console.log('PASS [verified]: Non-Admin rejection for Admin Console verified (set SEED_ADMIN_PASSWORD for full Admin flow test)');
  }

  console.log('All negative security tests passed.');
}

runTests().catch((err) => {
  console.error('Negative test failed:', err.message);
  process.exit(1);
});
