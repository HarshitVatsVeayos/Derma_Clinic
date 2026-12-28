# VEAYOS Derma ClinicalOS

A multi-tenant, role-isolated Dermatology Clinic Management & EMR platform built with **Flutter** (Web, Windows, macOS, Android, iOS) and **AWS Amplify Gen 2** (`ap-south-1`).

---

## Architecture Overview

```text
Flutter App (Riverpod + GoRouter + Material 3)
   │
   ├── Auth: Amazon Cognito (Email + Password, Optional TOTP MFA, 5 RBAC Groups, custom:clinicId)
   ├── API:  AWS AppSync (GraphQL, JWT-authenticated)
   │            ├── Lambda: apiHandler       (Clinic/RBAC/Billing/Dashboard/Print/Admin)
   │            ├── Lambda: photoPresign     (Consent-gated 5-min S3 presigned URLs)
   │            └── Lambda: preTokenGeneration (Injects clinicId & role into JWT claims)
   ├── DB:   Amazon DynamoDB (19 clinic-scoped tables, byClinic GSIs, PITR + SSE, atomic Tx)
   └── Blob: Amazon S3 (ClinicalPhotoBucket: BLOCK_ALL public access, SSE-S3, SSL enforced)
```

---

## AWS Backend & Database (`amplify/`)

| Service | Resource / File | Purpose |
|---|---|---|
| **Amplify Gen 2 / CDK** | [`amplify/backend.ts`](amplify/backend.ts) | Root IaC stack, IAM least-privilege policies, `ALLOWED_WEB_ORIGINS` CORS config. |
| **Amazon Cognito** | [`amplify/auth/resource.ts`](amplify/auth/resource.ts) | Staff auth (`allowAdminCreateUserOnly: true`), 12+ char strong password policy, optional TOTP MFA, immutable `custom:clinicId`, and 5 groups: `Doctor`, `Reception`, `Assistant`, `Billing`, `Admin`. |
| **AWS AppSync** | [`amplify/data/resource.ts`](amplify/data/resource.ts) | Authenticated GraphQL schema routing all queries and mutations to Lambda resolvers. |
| **AWS Lambda** | `apiHandler`, `photoPresign`, `preTokenGeneration` | Business logic, server-enforced RBAC & clinic isolation, atomic DynamoDB transactions, S3 presigning. |
| **Amazon DynamoDB** | 19 tables with `byClinic` GSIs | `Clinic`, `Staff`, `Patient`, `Appointment`, `QueueEntry`, `Visit`, `LesionPin`, `Prescription`, `Consent`, `Photo`, `Bill`, `Payment`, `AuditLog`, `LetterheadTemplate`, `MessageLog`, `DoctorPermit`, `DoctorChangeLog`, `PresetItem`, `AdminAuditLog`. Full-page `LastEvaluatedKey` pagination via [`ddb-pagination.ts`](amplify/functions/shared/ddb-pagination.ts), SSE encryption, and PITR enabled. |
| **Amazon S3** | `ClinicalPhotoBucket` | Private encrypted storage for EXIF-stripped clinical photos, clinic letterheads, and separated PDFs (`prints/` without photos vs. Doctor-only `prints_clinical/` with photos). |

---

## Role-Based Access Control (Enforced on Server)

- **Doctor** (1 per clinic): Lands on `/dashboard` (6 layouts + IST metrics engine), full Consultation, 8-mode Skin Atlas, Consent-gated Clinical Photos, GST Billing & Refunds, A4 Rx/Invoice Printing, and `MY SETTINGS` (Clinic & GST, Letterhead & A4, Profile & Clinic, Permits, Login & Security).
- **Reception**: Lands on `/queue`, Patient registration & basic directory, Queue check-in/status (when `ReceptionLed`), Billing & part-payments (no refunds), and finalise-only Rx printing **without photos**.
- **Assistant**: Patient intake, Queue support, and Clinical Photo capture/upload (with consent).
- **Billing**: Ledger, bills, part-payments, and GST Tax Invoices (**no** prescriptions, clinical notes, or photos).
- **Admin** (VEAYOS Platform Admin): `/admin/onboard`, `/admin/presets` (CSV validation + versioned publish + adult/child atlas defaults), `/admin/access` (suspend/reactivate + global sign-out + masked `AdminAuditLog`). Zero access to patient/clinical data.

---

## Key Features Implemented

- **Single-Page Consultation**: 6 cards (Diagnosis & Body Pins, Clinical Photos, Plan & Bill, Medicines, Follow-up, Summary & Finalise), debounced autosave (never writes payments), immutable `Finalised` versions, `v2+` amendments with pin copy, and 6 frozen clinician snapshots.
- **8-Mode Skin Atlas**: Realistic 2D `front`, `back`, `face`, `scalp`, `palms_soles`, `nails`, `child_body`, and `child_back` maps sharing `LesionPinController` with persistent lesion IDs across visits.
- **Clinical Photography**: Consent-gated capture/upload, automatic EXIF/GPS metadata removal, resized JPEG upload via 5-min S3 presigned URLs, and side-by-side Before/After comparison.
- **Integer Paise Billing & A4 PDFs**: All money stored in integer paise, atomic `idempotencyKey` transactions for payments/refunds, GST/GSTIN support, bundled `NotoSans` (`₹` symbol), clinic letterhead overlay preview/approval, and 7-day stub Rx links.
- **Theming & Flavors**: `System / Light / Dark` themes (`VeayosColors`), `WhitePaperPreview` for PDFs/letterheads in dark mode, `dev` / `demo` / `prod` build flavors (`lib/core/config/app_flavor.dart`), and 15-minute idle auto sign-out.

---

## Local Setup & Commands

### Prerequisites
- Flutter SDK (stable) + Chrome / Android / Desktop toolchain
- Node.js 20+ & npm
- AWS CLI profile configured (e.g., `AWS_PROFILE=veayos`, region `ap-south-1`)

### 1. Backend Sandbox & Seeding
```powershell
npm install
$env:AWS_PROFILE="veayos"
npm run sandbox          # Deploy Amplify Gen 2 sandbox & generate amplify_outputs.json

$env:SEED_ADMIN_PASSWORD="<admin-password>"
$env:SEED_STAFF_PASSWORD="<staff-password>"
npm run seed             # Seed Clinic, Doctor, Reception, Billing, Admin & sample data
```

### 2. Run & Test Flutter App
```powershell
flutter pub get
flutter run -d chrome    # Dev flavor (or --dart-define=APP_FLAVOR=prod for release checks)

dart format lib test
flutter analyze
flutter test             # 52 unit & widget tests
```

### 3. Backend Negative / RBAC Security Tests
```powershell
$env:AWS_PROFILE="veayos"
$env:SEED_STAFF_PASSWORD="<staff-password>"
npm run test:negative    # Verifies cross-clinic isolation, RBAC denials, idempotency & tokens
```

---

## Known Deferred / Pending Items
- **Phone / SMS OTP Login**: Currently uses Cognito Email + Password (optional TOTP MFA ready in Cognito); SMS OTP awaits TRAI DLT + SNS/SMS gateway setup.
- **Mobile Device Testing**: Tested on Web (Chrome); physical Android & iOS QA pass is pending.
- **Future Modules** (see [`docs/GAP.md`](docs/GAP.md)): Multi-session laser/peel packages, procedure flowsheets, inventory, live ABDM/WhatsApp carrier hooks, and 3D WebGL atlas.
