/**
 * File: amplify/data/resource.ts
 * Purpose: Defines all 12 DynamoDB models and server-enforced GraphQL queries/mutations
 * for VEAYOS Derma ClinicalOS.
 * Used by: amplify/backend.ts.
 * Security note:
 * - Raw model operations are restricted to backend Lambda resources ONLY (no direct client access).
 * - All client requests go through custom GraphQL queries/mutations handled by apiHandler
 *   and photoPresign, which enforce clinic isolation, RBAC, field limits, and AuditLog writes.
 */

import { type ClientSchema, a, defineData } from '@aws-amplify/backend';
import { apiHandler } from '../functions/api-handler/resource';
import { photoPresign } from '../functions/photo-presign/resource';

const schema = a
  .schema({
    // =========================================================================
    // 1. DynamoDB Models (every record has id, clinicId, createdAt, updatedAt)
    // =========================================================================
    Clinic: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        clinicCode: a.string(),
        accountStatus: a.string(),
        billingStatus: a.string(),
        onboardingKey: a.string(),
        welcomePdfStatus: a.string(),
        welcomeAttempts: a.integer(),
        name: a.string().required(),
        address: a.string(),
        gstin: a.string(),
        gstPercent: a.integer(),
        upiId: a.string(),
        defaultFeePaise: a.integer().required(),
        patientSeqCounter: a.integer(),
        dailyQueueDate: a.string(),
        dailyQueueSeq: a.integer(),
        queueOwnershipMode: a.string(),
        adultDefaultAtlasMode: a.string(),
        childDefaultAtlasMode: a.string(),
        activeLetterheadTemplateId: a.string(),
        dashboardTemplate: a.string(),
        city: a.string(),
        state: a.string(),
        pincode: a.string(),
        contactPhone: a.string(),
        whatsappNumber: a.string(),
        language: a.string(),
        plan: a.string(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Staff: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        cognitoSub: a.string().required(),
        email: a.string().required(),
        clinicCode: a.string(),
        accountStatus: a.string(),
        billingStatus: a.string(),
        onboardingKey: a.string(),
        welcomePdfStatus: a.string(),
        welcomeAttempts: a.integer(),
        name: a.string().required(),
        phone: a.string(),
        role: a.string().required(),
        qualification: a.string(),
        registrationNo: a.string(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Patient: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientCode: a.string().required(),
        clinicCode: a.string(),
        accountStatus: a.string(),
        billingStatus: a.string(),
        onboardingKey: a.string(),
        welcomePdfStatus: a.string(),
        welcomeAttempts: a.integer(),
        name: a.string().required(),
        phone: a.string(),
        age: a.integer().required(),
        ageMonths: a.integer(),
        address: a.string(),
        lastVisitDate: a.string(),
        sex: a.string().required(),
        fitzpatrickSkinType: a.string().required(),
        allergies: a.string(),
        medicalHistory: a.string(),
        currentMedicines: a.string(),
        keloidHistory: a.string(),
        scars: a.string(),
        recentTanning: a.string(),
        photosensitisingMeds: a.string(),
        abhaId: a.string(),
        isArchived: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Appointment: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        appointmentDate: a.string().required(),
        appointmentTime: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    QueueEntry: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        tokenNumber: a.integer().required(),
        visitDate: a.string().required(),
        visitTime: a.string().required(),
        status: a.string().required(),
        ownershipMode: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Visit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        doctorId: a.string().required(),
        queueEntryId: a.string(),
        visitDate: a.string().required(),
        status: a.string().required(),
        version: a.integer(),
        rootVisitId: a.string(),
        parentVisitId: a.string(),
        openAmendmentVisitId: a.string(),
        finalisedAt: a.string(),
        chiefComplaint: a.string(),
        complaintDuration: a.string(),
        diagnosis: a.string(),
        clinicalNotes: a.string(),
        followUpDate: a.string(),
        followUpReason: a.string(),
        noMedicines: a.boolean(),
        noFollowUp: a.boolean(),
        bsaPercent: a.float(),
        addenda: a.json(),
        doctorDisplayNameSnapshot: a.string(),
        clinicNameSnapshot: a.string(),
        qualificationsSnapshot: a.string(),
        registrationNumberSnapshot: a.string(),
        clinicAddressSnapshot: a.string(),
        clinicContactPhoneSnapshot: a.string(),
        printWithoutPhotosS3Key: a.string(),
        printWithPhotosS3Key: a.string(),
        isArchived: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    LesionPin: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        visitId: a.string().required(),
        lesionCode: a.string().required(),
        zoneCode: a.string().required(),
        side: a.string().required(),
        x: a.float().required(),
        y: a.float().required(),
        lesionType: a.string().required(),
        severity: a.string().required(),
        symptom: a.string().required(),
        extentPercent: a.float(),
        revisitDate: a.string(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Prescription: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        visitId: a.string().required(),
        patientId: a.string().required(),
        doctorId: a.string().required(),
        items: a.json().required(),
        followUpDate: a.string(),
        isArchived: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Photo: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        visitId: a.string(),
        lesionPinId: a.string(),
        category: a.string().required(),
        s3Key: a.string().required(),
        capturedDate: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Consent: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        type: a.string().required(),
        granted: a.boolean().required(),
        recordedAt: a.string(),
        withdrawnAt: a.string(),
        recordedByStaffId: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Bill: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        visitId: a.string(),
        billType: a.string().required(),
        itemDescription: a.string().required(),
        amountPaise: a.integer().required(),
        paidAmountPaise: a.integer().required(),
        balancePaise: a.integer().required(),
        status: a.string().required(),
        voided: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    Payment: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        billId: a.string().required(),
        patientId: a.string().required(),
        receiptCode: a.string().required(),
        idempotencyKey: a.string(),
        amountPaise: a.integer().required(),
        mode: a.string().required(),
        paidAt: a.string().required(),
        refundOfPaymentId: a.string(),
        recordedByStaffId: a.string().required(),
        voided: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        actorRole: a.string().required(),
        action: a.string().required(),
        targetType: a.string().required(),
        targetId: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    LetterheadTemplate: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        version: a.integer().required(),
        status: a.string().required(),
        s3Key: a.string().required(),
        layoutSpec: a.json().required(),
        approvedAt: a.string(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    MessageLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        patientId: a.string().required(),
        visitId: a.string().required(),
        channel: a.string().required(),
        status: a.string().required(),
        expiresAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorPermit: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
        status: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    DoctorChangeLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        section: a.string().required(),
        summary: a.string().required(),
        diffJson: a.json().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    PresetItem: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        category: a.string().required(),
        code: a.string().required(),
        name: a.string().required(),
        defaultFeePaise: a.integer(),
        formOrStrength: a.string(),
        version: a.integer().required(),
        isActive: a.boolean().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    AdminAuditLog: a
      .model({
        id: a.id().required(),
        clinicId: a.string().required(),
        actorStaffId: a.string().required(),
        event: a.string().required(),
        maskedDetails: a.string().required(),
        occurredAt: a.string().required(),
      })
      .secondaryIndexes((index) => [index('clinicId').name('byClinic')]),

    // =========================================================================
    // 2. Custom Server-Enforced Operations (all client access goes through here)
    // =========================================================================
    adminCreateClinic: a
      .mutation()
      .arguments({
        clinicCode: a.string(),
        accountStatus: a.string(),
        billingStatus: a.string(),
        onboardingKey: a.string(),
        welcomePdfStatus: a.string(),
        welcomeAttempts: a.integer(),
        name: a.string().required(),
        address: a.string(),
        gstin: a.string(),
        upiId: a.string(),
        defaultFeePaise: a.integer(),
        plan: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchClinics: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    createStaffUser: a
      .mutation()
      .arguments({
        email: a.string().required(),
        clinicCode: a.string(),
        accountStatus: a.string(),
        billingStatus: a.string(),
        onboardingKey: a.string(),
        welcomePdfStatus: a.string(),
        welcomeAttempts: a.integer(),
        name: a.string().required(),
        role: a.string().required(),
        clinicId: a.string(),
        phone: a.string(),
        qualification: a.string(),
        registrationNo: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchStaff: a
      .query()
      .arguments({ clinicId: a.string() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    deactivateStaffUser: a
      .mutation()
      .arguments({ staffId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    registerPatient: a
      .mutation()
      .arguments({
        clinicCode: a.string(),
        accountStatus: a.string(),
        billingStatus: a.string(),
        onboardingKey: a.string(),
        welcomePdfStatus: a.string(),
        welcomeAttempts: a.integer(),
        name: a.string().required(),
        age: a.integer().required(),
        ageMonths: a.integer(),
        address: a.string(),
        sex: a.string().required(),
        fitzpatrickSkinType: a.string().required(),
        allergies: a.string(),
        phone: a.string(),
        medicalHistory: a.string(),
        currentMedicines: a.string(),
        visitTime: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    editPatient: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        name: a.string(),
        age: a.integer(),
        ageMonths: a.integer(),
        address: a.string(),
        phone: a.string(),
        allergies: a.string(),
        medicalHistory: a.string(),
        currentMedicines: a.string(),
        keloidHistory: a.string(),
        scars: a.string(),
        recentTanning: a.string(),
        photosensitisingMeds: a.string(),
        abhaId: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchPatients: a
      .query()
      .arguments({
        limit: a.integer(),
        nextToken: a.string(),
        search: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    listBillingPatients: a
      .query()
      .arguments({
        limit: a.integer(),
        nextToken: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    addToQueue: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        visitTime: a.string().required(),
        ownershipMode: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchQueue: a
      .query()
      .arguments({
        limit: a.integer(),
        nextToken: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    bookAppointment: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        appointmentDate: a.string().required(),
        appointmentTime: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchAppointments: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    checkInAppointment: a
      .mutation()
      .arguments({
        appointmentId: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    updateQueueStatus: a
      .mutation()
      .arguments({
        queueEntryId: a.string().required(),
        status: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    setQueueOwnershipMode: a
      .mutation()
      .arguments({
        mode: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    recordConsent: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        type: a.string().required(),
        granted: a.boolean().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    startVisit: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        queueEntryId: a.string(),
        chiefComplaint: a.string(),
        complaintDuration: a.string(),
        diagnosis: a.string(),
        clinicalNotes: a.string(),
        followUpDate: a.string(),
        followUpReason: a.string(),
        noMedicines: a.boolean(),
        noFollowUp: a.boolean(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    saveVisitDraft: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        chiefComplaint: a.string(),
        complaintDuration: a.string(),
        diagnosis: a.string(),
        clinicalNotes: a.string(),
        followUpDate: a.string(),
        followUpReason: a.string(),
        noMedicines: a.boolean(),
        noFollowUp: a.boolean(),
        bsaPercent: a.float(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    finaliseVisit: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        diagnosis: a.string(),
        followUpDate: a.string(),
        followUpReason: a.string(),
        noMedicines: a.boolean(),
        noFollowUp: a.boolean(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    amendVisit: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    addVisitAddendum: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        text: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchVisit: a
      .query()
      .arguments({ visitId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    upsertLesionPin: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        pinId: a.string(),
        lesionCode: a.string(),
        zoneCode: a.string().required(),
        side: a.string().required(),
        x: a.float().required(),
        y: a.float().required(),
        lesionType: a.string().required(),
        severity: a.string().required(),
        symptom: a.string().required(),
        extentPercent: a.float(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    removeLesionPin: a
      .mutation()
      .arguments({ pinId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchLesionPins: a
      .query()
      .arguments({ visitId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchPatientLesions: a
      .query()
      .arguments({ patientId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchPatientTimeline: a
      .query()
      .arguments({ patientId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    upsertPrescription: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        prescriptionId: a.string(),
        items: a.json().required(),
        followUpDate: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    getPrintablePrescription: a
      .query()
      .arguments({ visitId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    issueBill: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        visitId: a.string(),
        billType: a.string().required(),
        itemDescription: a.string().required(),
        amountPaise: a.integer().required(),
        paidNowPaise: a.integer(),
        mode: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    recordPayment: a
      .mutation()
      .arguments({
        billId: a.string().required(),
        amountPaise: a.integer().required(),
        mode: a.string().required(),
        idempotencyKey: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchBills: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchPayments: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    refundPayment: a
      .mutation()
      .arguments({
        paymentId: a.string().required(),
        amountPaise: a.integer().required(),
        idempotencyKey: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchPatientLedger: a
      .query()
      .arguments({ patientId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    getClinicBillingSettings: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    updateClinicBillingSettings: a
      .mutation()
      .arguments({
        gstin: a.string(),
        gstPercent: a.integer(),
        upiId: a.string(),
        adultDefaultAtlasMode: a.string(),
        childDefaultAtlasMode: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    requestPhotoUploadUrl: a
      .mutation()
      .arguments({
        patientId: a.string().required(),
        visitId: a.string(),
        lesionPinId: a.string(),
        category: a.string(),
        contentType: a.string().required(),
        fileSizeBytes: a.integer().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(photoPresign)),

    getPhotoViewUrl: a
      .query()
      .arguments({ photoId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(photoPresign)),

    fetchPatientPhotos: a
      .query()
      .arguments({ patientId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(photoPresign)),

    requestLetterheadUploadUrl: a
      .mutation()
      .arguments({
        contentType: a.string().required(),
        fileSizeBytes: a.integer().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchLetterheadTemplates: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    updateLetterheadLayout: a
      .mutation()
      .arguments({
        templateId: a.string().required(),
        layoutSpec: a.json().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    approveLetterheadTemplate: a
      .mutation()
      .arguments({ templateId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    getPrintPdfUrl: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        variant: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    sendPatientRxLink: a
      .mutation()
      .arguments({
        visitId: a.string().required(),
        channel: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    // Doctor Dashboard (Parity Item 1 — Doctor only)
    fetchDoctorDashboardMetrics: a
      .query()
      .arguments({
        window: a.string().required(),
        referenceDate: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    setDashboardTemplate: a
      .mutation()
      .arguments({ template: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    // Doctor Self-Service MY SETTINGS (Parity Item 7 — Doctor only)
    getDoctorProfileSettings: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    updateDoctorProfileSettings: a
      .mutation()
      .arguments({
        doctorName: a.string(),
        qualification: a.string(),
        registrationNo: a.string(),
        clinicName: a.string(),
        address: a.string(),
        city: a.string(),
        state: a.string(),
        pincode: a.string(),
        contactPhone: a.string(),
        whatsappNumber: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    fetchDoctorPermits: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    upsertDoctorPermit: a
      .mutation()
      .arguments({
        permitId: a.string(),
        permitType: a.string().required(),
        permitNumber: a.string().required(),
        issuingAuthority: a.string().required(),
        issuedDate: a.string().required(),
        expiryDate: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    removeDoctorPermit: a
      .mutation()
      .arguments({ permitId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    logSecurityChange: a
      .mutation()
      .arguments({ summary: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    // VEAYOS Employee Admin Console (Parity Item 8 — Admin only, zero PHI)
    adminListWorkspaces: a
      .query()
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminOnboardDoctor: a
      .mutation()
      .arguments({
        clinicCode: a.string().required(),
        doctorName: a.string().required(),
        clinicName: a.string().required(),
        email: a.string().required(),
        whatsappNumber: a.string(),
        idempotencyKey: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminCreateClinicStaff: a
      .mutation()
      .arguments({
        clinicId: a.string().required(),
        role: a.string().required(),
        name: a.string().required(),
        email: a.string().required(),
        phone: a.string(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminRetryWelcome: a
      .mutation()
      .arguments({ clinicId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminFetchPresets: a
      .query()
      .arguments({ clinicId: a.string().required() })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminPublishPresets: a
      .mutation()
      .arguments({
        clinicId: a.string().required(),
        category: a.string().required(),
        itemsJson: a.json().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminUpdateAtlasDefaults: a
      .mutation()
      .arguments({
        clinicId: a.string().required(),
        adultDefaultAtlasMode: a.string().required(),
        childDefaultAtlasMode: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminSetClinicAccess: a
      .mutation()
      .arguments({
        clinicId: a.string().required(),
        accountStatus: a.string().required(),
        billingStatus: a.string(),
        reason: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),

    adminRecoverDoctorEmail: a
      .mutation()
      .arguments({
        clinicId: a.string().required(),
        newEmail: a.string().required(),
        reviewerName: a.string().required(),
        verificationNotes: a.string().required(),
      })
      .returns(a.json())
      .authorization((allow) => [allow.authenticated()])
      .handler(a.handler.function(apiHandler)),
  })
  // Restrict raw model access so no client can bypass server-side Lambdas
  // (no Cognito user is ever assigned to __InternalServerOnly__).
  .authorization((allow) => [allow.group('__InternalServerOnly__')]);

export type Schema = ClientSchema<typeof schema>;

export const data = defineData({
  schema,
  authorizationModes: {
    // Only Cognito User Pool tokens are accepted; no public API key or guest access.
    defaultAuthorizationMode: 'userPool',
  },
});
