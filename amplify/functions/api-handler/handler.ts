/**
 * File: amplify/functions/api-handler/handler.ts
 * Purpose: Central AppSync Lambda router that authenticates the caller via Cognito JWT
 * and dispatches operations to staff, patient, clinical, or billing handlers.
 * Used by: AWS AppSync custom queries and mutations defined in amplify/data/resource.ts.
 * Security note: Rejects unauthenticated callers and never logs PHI or tokens.
 */

import { getCallerContext } from '../shared/auth-context';
import { bookAppointment, checkInAppointment, listAppointments } from './appointments';
import {
  createBill,
  fetchPatientLedger,
  getClinicBillingSettings,
  listBills,
  listPayments,
  recordPayment,
  refundPayment,
  updateClinicBillingSettings,
} from './billing';
import {
  addVisitAddendum,
  createVisit,
  deleteLesionPin,
  getVisit,
  listLesionPins,
  listPatientLesions,
  updateVisit,
  upsertLesionPin,
  upsertPrescription,
} from './clinical';
import {
  amendVisit,
  finaliseVisit,
} from './clinical_amendments';
import {
  fetchPatientTimeline,
  getPrintablePrescription,
} from './clinical_queries';
import {
  approveLetterheadTemplate,
  listLetterheadTemplates,
  requestLetterheadUploadUrl,
  updateLetterheadLayout,
} from './letterhead';
import {
  adminCreateClinicStaff,
  adminFetchPresets,
  adminListWorkspaces,
  adminOnboardDoctor,
  adminPublishPresets,
  adminRecoverDoctorEmail,
  adminRetryWelcome,
  adminSetClinicAccess,
  adminUpdateAtlasDefaults,
} from './admin_console';
import { fetchDoctorDashboardMetrics, setDashboardTemplate } from './dashboard';
import {
  getDoctorProfileSettings,
  listDoctorPermits,
  logSecurityChange,
  removeDoctorPermit,
  updateDoctorProfileSettings,
  upsertDoctorPermit,
} from './doctor_settings';
import { getPrintPdfUrl, sendPatientRxLink } from './printing';
import {
  listBillingPatients,
  listPatients,
  recordConsent,
  registerPatient,
  updatePatient,
} from './patients';
import { addToQueue, listQueue, updateQueueStatus } from './queue';
import { createClinic, createStaffUser, deactivateStaffUser, listClinics, listStaff, setQueueOwnershipMode } from './staff';

interface AppSyncEvent {
  fieldName?: string;
  info?: { fieldName?: string };
  identity: unknown;
  arguments: Record<string, unknown>;
}

/**
 * AppSync Lambda resolver entry point.
 *
 * @param event - AppSync resolver event with fieldName, identity, and arguments.
 * @returns Result of the requested operation.
 * @throws Unauthorized, Forbidden, ValidationError, NotFound, or Conflict errors.
 */
export const handler = async (event: AppSyncEvent) => {
  const caller = await getCallerContext(event.identity);
  const args = event.arguments ?? {};
  const fieldName = event.info?.fieldName ?? event.fieldName ?? '';

  switch (fieldName) {
    // Clinic & Staff management
    case 'adminCreateClinic':
      return createClinic(caller, args);
    case 'fetchClinics':
      return listClinics(caller);
    case 'createStaffUser':
      return createStaffUser(caller, args);
    case 'fetchStaff':
      return listStaff(caller, args);
    case 'deactivateStaffUser':
      return deactivateStaffUser(caller, args);

    // Patients, Queue & Consent
    case 'registerPatient':
      return registerPatient(caller, args);
    case 'editPatient':
      return updatePatient(caller, args);
    case 'fetchPatients':
      return listPatients(caller, args);
    case 'listBillingPatients':
      return listBillingPatients(caller, args);
    case 'addToQueue':
      return addToQueue(caller, args);
    case 'fetchQueue':
      return listQueue(caller, args);
    case 'updateQueueStatus':
      return updateQueueStatus(caller, args);
    case 'setQueueOwnershipMode':
      return setQueueOwnershipMode(caller, args);
    case 'bookAppointment':
      return bookAppointment(caller, args);
    case 'fetchAppointments':
      return listAppointments(caller);
    case 'checkInAppointment':
      return checkInAppointment(caller, args);
    case 'recordConsent':
      return recordConsent(caller, args);

    // Clinical (Visit, LesionPin, Prescription, Printable Rx)
    case 'startVisit':
      return createVisit(caller, args);
    case 'saveVisitDraft':
      return updateVisit(caller, args);
    case 'finaliseVisit':
      return finaliseVisit(caller, args);
    case 'amendVisit':
      return amendVisit(caller, args);
    case 'addVisitAddendum':
      return addVisitAddendum(caller, args);
    case 'fetchVisit':
      return getVisit(caller, args);
    case 'upsertLesionPin':
      return upsertLesionPin(caller, args);
    case 'removeLesionPin':
      return deleteLesionPin(caller, args);
    case 'fetchLesionPins':
      return listLesionPins(caller, args);
    case 'fetchPatientLesions':
      return listPatientLesions(caller, args);
    case 'fetchPatientTimeline':
      return fetchPatientTimeline(caller, args);
    case 'upsertPrescription':
      return upsertPrescription(caller, args);
    case 'getPrintablePrescription':
      return getPrintablePrescription(caller, args);

    // Billing & Payments
    case 'issueBill':
      return createBill(caller, args);
    case 'recordPayment':
      return recordPayment(caller, args);
    case 'refundPayment':
      return refundPayment(caller, args);
    case 'fetchBills':
      return listBills(caller);
    case 'fetchPayments':
      return listPayments(caller);
    case 'fetchPatientLedger':
      return fetchPatientLedger(caller, args);
    case 'getClinicBillingSettings':
      return getClinicBillingSettings(caller);
    case 'updateClinicBillingSettings':
      return updateClinicBillingSettings(caller, args);

    // Letterhead, Printing & 7-day Stub Links
    case 'requestLetterheadUploadUrl':
      return requestLetterheadUploadUrl(caller, args);
    case 'fetchLetterheadTemplates':
      return listLetterheadTemplates(caller);
    case 'updateLetterheadLayout':
      return updateLetterheadLayout(caller, args);
    case 'approveLetterheadTemplate':
      return approveLetterheadTemplate(caller, args);
    case 'getPrintPdfUrl':
      return getPrintPdfUrl(caller, args);
    case 'sendPatientRxLink':
      return sendPatientRxLink(caller, args);

    // Doctor Dashboard (Parity Item 1)
    case 'fetchDoctorDashboardMetrics':
      return fetchDoctorDashboardMetrics(caller, args);
    case 'setDashboardTemplate':
      return setDashboardTemplate(caller, args);

    // Doctor MY SETTINGS (Parity Item 7)
    case 'getDoctorProfileSettings':
      return getDoctorProfileSettings(caller);
    case 'updateDoctorProfileSettings':
      return updateDoctorProfileSettings(caller, args);
    case 'fetchDoctorPermits':
      return listDoctorPermits(caller);
    case 'upsertDoctorPermit':
      return upsertDoctorPermit(caller, args);
    case 'removeDoctorPermit':
      return removeDoctorPermit(caller, args);
    case 'logSecurityChange':
      return logSecurityChange(caller, args);

    // VEAYOS Employee Admin Console (Parity Item 8)
    case 'adminListWorkspaces':
      return adminListWorkspaces(caller);
    case 'adminOnboardDoctor':
      return adminOnboardDoctor(caller, args);
    case 'adminCreateClinicStaff':
      return adminCreateClinicStaff(caller, args);
    case 'adminRetryWelcome':
      return adminRetryWelcome(caller, args);
    case 'adminFetchPresets':
      return adminFetchPresets(caller, args);
    case 'adminPublishPresets':
      return adminPublishPresets(caller, args);
    case 'adminUpdateAtlasDefaults':
      return adminUpdateAtlasDefaults(caller, args);
    case 'adminSetClinicAccess':
      return adminSetClinicAccess(caller, args);
    case 'adminRecoverDoctorEmail':
      return adminRecoverDoctorEmail(caller, args);

    default:
      throw new Error(`Unsupported operation: ${fieldName}`);
  }
};
