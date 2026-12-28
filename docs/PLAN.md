# VEAYOS Derma ClinicalOS — Architecture & Build Plan

Sources of truth:
- Screens, fields, colours, and flow: [`design/reference.html`](../design/reference.html)
- Company requirements: [`design/Dermatology_Clinic_Management_EMR_Solutions_Simple.pdf`](../design/Dermatology_Clinic_Management_EMR_Solutions_Simple.pdf)
- Project rules: [`.agents/rules/project.md`](../.agents/rules/project.md)

---

## 1. Screen List (Every Field & Button)

### Global App Shell (Authenticated Screens)
- **Topbar**:
  - Brand: `VEAYOS` / `DERMA CLINIC MANAGEMENT`
  - Field: `Search patient name, then press Enter` (`#find`, search input)
  - Button: Theme toggle (`☀ Light` / `☾ Dark`)
  - *(Removed from Today: topbar role switcher — role comes from authenticated Cognito user)*
- **Sidebar & Mobile Pill Bar**:
  - Clinic & doctor banner (`clinic`, `doc`)
  - Navigation links (filtered by Cognito role):
    - **Today**: `Queue` (default landing screen after login, with count badge), `Patients`, `Consultation` (Doctor), `Photos` (Doctor/Assistant), `Records`, `Print Rx` (Doctor & Reception for finalised visits only)
    - **Later**: `Dashboard`, `Sessions`, `History` (`Patient profile`), `Settings`, `Inventory`, `Reports`, `Admin`

### 1.1 Login (`#login`) — **Today**
- **Auth Method**: AWS Cognito email + password with forced first-login password change (`NEW_PASSWORD_REQUIRED` challenge). *(Phone SMS OTP, country code, role preview select, and topbar role switcher removed from Today; Phone OTP moved to Later.)*
- **Fields**:
  - `Email` (email input, required)
  - `Password` (password input, required)
  - `New password` & `Confirm new password` (shown on forced first-login password change challenge)
- **Buttons**:
  - `Sign in`
  - `Set new password and sign in` (first-login challenge)
  - Theme toggle (`☀ Light` / `☾ Dark`)
- **Post-login route**: Opens **Queue** (`/queue`) for clinic roles.

### 1.2 Queue (`Queue`) — **Today (Default Landing Screen)**
- **Header**:
  - Pills: `Reception-led`, `Doctor-led`
  - Button: `+ Add patient` (navigates to `Patients`)
- **Card: Assigned visits, `<Doctor>`**:
  - Table: `Patient`, `Patient ID`, `Visit ID`, `Time`, `Status`, `Workflow action`
  - Buttons per row: `Move to consultation` (when `Waiting`), `Open consultation` (Doctor only, when `In consultation`), `Reopen` (when `Done` — **only changes `QueueEntry.status`; never unlocks a `Finalised` `Visit`**)
- **Card: Appointments** *(Later)*:
  - Table: `Patient`, `Date`, `Time`, `Check in` button

### 1.3 Patients (`Patients`) — **Today**
- **Card: Register patient**:
  - Fields: `Name`, `Age` (number, 0–120), `Sex` (`F`, `M`, `Other`), `Fitzpatrick skin type` (`I`–`VI`), `Allergies`, `Mobile number (10 digits)`, `Visit time` (time, default `11:00`)
  - Button: `Register and add to queue`
- **Card: Directory**:
  - Table: `Name`, `Age`, `Sex`, `Skin type`, `Allergies` *(Billing sees only `Name`, `Phone`, and `Patient ID`)*
- **Card: Today's queue**:
  - Table: `Patient`, `Patient ID`, `Visit ID`, `Time`, `Status`, `Workflow action`
- **Card: Open a profile**:
  - Field: Patient selector (`#cur`)
- **Embedded Patient Profile**:
  - `Patient profile` summary (age, sex, skin type, allergies, pending balance)
  - `Visit timeline` (Doctor/Assistant only; hidden from Reception & Billing)
  - `Photos` (Before / After preview — Doctor/Assistant only)
- **Card: Edit `<Patient>`, queue and appointment**:
  - Fields: `Name`, `Mobile`, `Age`, `Allergies`, `Medical history (diabetes, past treatment)` *(Doctor/Assistant only)*, `Current medicines` *(Doctor/Assistant only)*
  - Buttons: `Save details`, `Add to today's queue`
  - Fields *(Later)*: `Appointment date` (date), `Time` (time, default `10:00`)
  - Button *(Later)*: `Book appointment`
- **Card: Skin history and consent: `<Patient>`**:
  - Checkboxes *(Today)*: `Photo consent` (managed on `Photos`), `Treatment consent`
  - Fields & Checkboxes *(Later)*: `Keloid history`, `Scars`, `Recent tanning`, `Photosensitising medicines`, `ABHA ID (not verified)`, `WhatsApp messages`, `SMS messages`
  - Button: `Save history and consent`

### 1.4 Consultation (`Consultation`) — **Today (Doctor only)**
- **Header**:
  - Patient selector (`#cur`), Allergy alert banner (shown if allergies ≠ `None`), Finalised lock banner + `Add addendum` button (when `Visit.status == Finalised`)
  - Step pills: `1. Complaint`, `2. Body pins`, `3. Diagnosis`, `4. Medicines`, `5. Review and print`
  - Navigation buttons: `Back`, `Next`
- **Step 1 — Complaint**:
  - Quick-select pills: `Itching`, `Rash`, `Acne`, `Hair fall`, `Pigmentation`, `Nail change`
  - Fields: `Complaint`, `Since when`
- **Step 2 — Body pins**:
  - Zoom pills: `Zoom 1×`, `Zoom 1.5×`, `Zoom 2.5×`
  - Mode pills: `Body map`, `Face`, `Region list`
  - Interactive SVG canvas (Front/Back body with Fitzpatrick tone, Face SVG, or Region chips `H1`–`RC`, `FH`–`CH`; tap to place pin)
  - Pin form (`New pin` / `Edit pin N`):
    - Fields: `Lesion` (`Papule`, `Macule`, `Patch`, `Plaque`, `Pustule`, `Nodule`, `Vesicle`, `Wheal`), `Severity` (`Mild`, `Moderate`, `Severe`), `Symptom` (`Itching`, `Pain`, `Burning`, `Scaling`, `None`), `% of region involved` (0–100, default `20`)
    - Buttons: `Add lesion` (or `Update pin` + `Delete pin` when editing and visit is `Draft`), `Edit` button per pin row
    - Computed display: `Body surface involved: X%`
- **Step 3 — Diagnosis**:
  - Diagnosis preset pills: `Acne`, `Eczema`, `Tinea corporis`, `Psoriasis`
  - Fields: `Diagnosis`, `Clinical notes`
  - *(Later)* Condition templates pills (`Acne`, `Eczema`, `Psoriasis`, `Skin check`, `Biopsy`)
  - *(Later)* Saved prescription templates: `Template name`, `Save current diagnosis and medicines` button, saved template pills
- **Step 4 — Medicines**:
  - Repeatable medicine rows: `Medicine <N>` (autocomplete from medicine master), `Dose and duration`, `Remove` button
  - Button: `+ Add medicine`
  - Field: `Follow-up date` (date)
- **Step 5 — Review and print**:
  - Read-only summary of complaint, diagnosis, follow-up, pins, and medicines
  - Fields: `Fee (₹)` (entered in ₹, stored as integer paise), `Paid now (₹)` (entered in ₹, stored as integer paise)
  - Buttons: `Save draft`, `Finalise and open print view` (sets `Visit.status = Finalised`, locking `Visit`, `Prescription`, and `LesionPin`)
- **Addendum (for `Finalised` visits)**:
  - Field: `Addendum note`
  - Button: `Add dated addendum` (appends timestamped addendum by `Doctor`; never unlocks or overwrites original finalised fields)

### 1.5 Photos (`Photos`) — **Today (Doctor & Assistant)**
- **Header**: Patient selector (`#cur`)
- **Card: Photo consent**:
  - Status text (`Consent recorded on <date>` or `Take consent before adding photos.`)
  - Button: `Patient has given consent` / `Withdraw consent`
- **Card: Compare** *(when consent granted)*:
  - Fields: `Before photo` (file/camera input), `After photo` (file/camera input)
- **Card: Link photos to a pin** *(when consent granted)*:
  - Fields: `Before` pin select, `After` pin select
- **Card: Saved photo record** *(when consent granted)*:
  - Fields: `Lesion / site` select (`General` or patient's lesions), `Add photo to record` (file/camera input)
  - Gallery: Saved photos with captions
  - *(Moved to Later: `Annotation text` & tap-to-annotate marks on photos)*

### 1.6 Records (`Records`) — **Today (core billing) / Later (refunds, reminders)**
- **Card: Bills & Visits**:
  - Doctor view: `Patient`, `Diagnosis`, `Prescription`, `Follow-up`, `Fee`, `Paid`, `Balance`, `Mark paid` button
  - Reception / Billing view: `Patient`, `Item / Type`, `Fee`, `Paid`, `Balance`, `Mark paid` button (**never shows diagnosis or clinical notes**)
- **Card: Add a bill**:
  - Fields: `Type` (`Consultation`, `Procedure`, `Product`), `Item`, `Amount (₹)` (stored as integer paise), `Stock item sold` *(Later)*, Patient selector (`#cur`)
  - Button: `Add bill`
- **Card: Record a part payment**:
  - Fields: `Bill` select, `Amount (₹)` (stored as integer paise)
  - Button: `Record payment`
- **Card: Payment mode**:
  - Fields: `Mode for the next payment` (`Cash`, `UPI`, `Card`)
  - *(Later: `Receipt` select, `Refund amount (₹)`, `Refund` button)*
- **Card: Receipts**:
  - Table: `Receipt`, `Patient`, `Date`, `Amount`
- **Card: Reminders (demo, nothing is sent)** *(Later)*:
  - Table: `Patient`, `For`, `Date`, `Mark sent` button

### 1.7 Print Rx (`Print Rx`) — **Today (Doctor & Reception for Finalised visits only)**
- **Header**: Patient selector (`#cur`)
- **Access rule**:
  - `Doctor` can print their clinic's `Finalised` prescriptions.
  - `Reception` can view and print **only `Finalised` visits** in their own clinic via a dedicated server query (`getPrintablePrescription`), with an `AuditLog` entry recorded on every print view. `Draft` visits are never visible to `Reception`.
  - `Billing` has **no** access to `Print Rx`.
- **Card: Clinic Prescription**:
  - Clinic name, Doctor name, Qualification, Address, Reg. no., Patient name, age, sex, allergies, Visit date, Diagnosis, Medicines table (`Medicine`, `Dose and duration`), Follow-up date, Signature line
- *(Moved to Later: `Tax invoice` / GST breakdown card)*

### 1.8 Later Screens
- **Dashboard (`Dashboard`)**: Overview / Front desk / Collections tabs, KPI hero cards, alerts, grouped bar chart, queue pie chart
- **Patient Profile / History (`History`)**: Full timeline, visit comparison, lab tests & skin biopsy, lesion follow-up watch list, patient ledger
- **Sessions (`Sessions`)**: NB-UVB/Laser/Peel courses, procedure flowsheets, package balance
- **Settings (`Settings`)**: Doctor/clinic profile, Staff management (Doctor manages `Reception`, `Assistant`, `Billing` in own clinic via server function), GST/UPI/language, medicine master
- **Inventory (`Inventory`)**: Stock & consumables, low-stock alerts
- **Reports (`Reports`)**: Revenue by service/provider/mode, package use, pending receivables, AuditLog viewer
- **Admin (`Admin`)**: Platform-wide VEAYOS employee portal (onboard clinic + single Doctor, Plan 1/2/3 feature matrix; zero access to patient PHI)

---

## 2. Data Model (AWS Amplify Gen 2 / TypeScript)

Every record includes: `id`, `clinicId`, `createdAt`, `updatedAt`.
All monetary values are stored as **integer paise** (e.g., ₹500.00 = `50000`).

| Model | Fields |
|---|---|
| **Clinic** | `id`, `clinicId`, `name`, `address`, `gstin`, `gstPercent`, `upiId`, `defaultFeePaise` (int), `patientSeqCounter` (int), `queueOwnershipMode` (`ReceptionLed` \| `DoctorLed`), `language` (`en` \| `hi`), `plan` (`Plan1` \| `Plan2` \| `Plan3`), `createdAt`, `updatedAt` |
| **Staff** | `id`, `clinicId`, `cognitoSub`, `email`, `name`, `phone`, `role` (`Doctor` \| `Reception` \| `Assistant` \| `Billing` \| `Admin`), `qualification`, `registrationNo`, `isActive`, `createdAt`, `updatedAt` |
| **Patient** | `id`, `clinicId`, `patientCode`, `name`, `phone`, `age`, `sex` (`F` \| `M` \| `Other`), `fitzpatrickSkinType` (`I`–`VI`), `allergies`, `medicalHistory`, `currentMedicines`, `keloidHistory`, `scars`, `recentTanning`, `photosensitisingMeds`, `abhaId`, `isArchived` (bool), `createdAt`, `updatedAt` |
| **QueueEntry** | `id`, `clinicId`, `patientId`, `doctorId`, `tokenNumber`, `visitDate`, `visitTime`, `status` (`Waiting` \| `InConsultation` \| `Done`), `ownershipMode` (`ReceptionLed` \| `DoctorLed`), `createdAt`, `updatedAt` |
| **Visit** | `id`, `clinicId`, `patientId`, `doctorId`, `queueEntryId`, `visitDate`, `status` (`Draft` \| `Finalised`), `finalisedAt`, `chiefComplaint`, `complaintDuration`, `diagnosis`, `clinicalNotes`, `followUpDate`, `bsaPercent`, `addenda` (`[{ text, addedAt, addedByStaffId }]`), `isArchived` (bool), `createdAt`, `updatedAt` |
| **LesionPin** | `id`, `clinicId`, `patientId`, `visitId`, `lesionCode`, `zoneCode`, `view` (`front` \| `back` \| `face` \| `list`), `x`, `y`, `lesionType`, `severity` (`Mild` \| `Moderate` \| `Severe`), `symptom`, `extentPercent`, `revisitDate`, `createdAt`, `updatedAt` |
| **Prescription** | `id`, `clinicId`, `visitId`, `patientId`, `doctorId`, `items` (`[{ medicine, doseAndDuration }]`), `followUpDate`, `isArchived` (bool), `createdAt`, `updatedAt` |
| **Photo** | `id`, `clinicId`, `patientId`, `visitId`, `lesionPinId`, `consentId`, `category` (`Before` \| `After` \| `General`), `s3Key`, `capturedDate`, `annotations` (`[{ xPercent, yPercent, text }]` — Later), `createdAt`, `updatedAt` |
| **Consent** | `id`, `clinicId`, `patientId`, `type` (`Photo` \| `Treatment` \| `WhatsApp` \| `SMS`), `granted` (bool), `recordedAt`, `withdrawnAt`, `recordedByStaffId`, `createdAt`, `updatedAt` |
| **Bill** | `id`, `clinicId`, `patientId`, `visitId`, `billType` (`Consultation` \| `Procedure` \| `Package` \| `Product`), `itemDescription`, `amountPaise` (int), `paidAmountPaise` (int, server-calculated), `balancePaise` (int, server-calculated), `status` (`Unpaid` \| `Partial` \| `Paid`, server-calculated), `voided` (bool), `createdAt`, `updatedAt` |
| **Payment** | `id`, `clinicId`, `billId`, `patientId`, `receiptCode`, `idempotencyKey`, `amountPaise` (int), `mode` (`Cash` \| `UPI` \| `Card`), `paidAt`, `refundOfPaymentId`, `recordedByStaffId`, `voided` (bool), `createdAt`, `updatedAt` |
| **AuditLog** | `id`, `clinicId`, `actorStaffId`, `actorRole`, `action`, `targetType`, `targetId`, `occurredAt`, `createdAt`, `updatedAt` *(no PII/PHI logged)* |

---

## 3. Permission Table (Server-Enforced)

Legend: **R** = Read, **C** = Create, **U** = Update, **D** = Delete, **—** = Denied. All clinic roles are strictly scoped to their `clinicId` from Cognito claims.

| Record | Doctor | Reception | Assistant | Billing | Admin |
|---|---|---|---|---|---|
| **Clinic** | R, U | R | R | R | R, C, U, D |
| **Staff** | R, C\*, U\*, D\* | R (self) | R (self) | R (self) | R, C\*, U\*, D\* |
| **Patient** | R, C, U | R, C, U | R, C, U | R (limited\*\*) | — |
| **QueueEntry** | R, C, U, D | R, C, U, D | R, C, U | R | — |
| **Visit** | R, C, U (Draft) / Addendum (Finalised) | — | R | — | — |
| **LesionPin** | R, C, U, D (while Visit=Draft) | — | R | — | — |
| **Prescription** | R, C, U (while Visit=Draft) | R (via `getPrintablePrescription` for Finalised only) | R | — | — |
| **Photo** | R, C, U, D | — | R, C, U | — | — |
| **Consent** | R, C, U | R, C, U | R, C, U | — | — |
| **Bill** | R, C, U (server-calc) | R, C, U (no diagnosis; server-calc) | R (no diagnosis) | R, C, U (no diagnosis; server-calc) | — |
| **Payment** | R, C (server-calc) | R, C (server-calc) | — | R, C (server-calc) | — |
| **AuditLog** | R | — | — | — | R |

### Server Enforcement Rules
1. **Single Doctor per Clinic**: The server function creating/updating `Staff` rejects any request that would create a second active `Doctor` for the same `clinicId`.
2. **Staff Management**:
   - `Doctor` can create/update/deactivate only `Reception`, `Assistant`, and `Billing` in their own `clinicId` via a server function (creates Cognito user with forced first-login password change, sets `custom:clinicId` + role group, and writes `Staff`).
   - No clinic user (`Doctor`, `Reception`, `Assistant`, `Billing`) can create or assign `Admin` or another `Doctor`.
   - `Admin` is platform-wide (VEAYOS employee) with zero access to patient PHI (`Patient`, `Visit`, `LesionPin`, `Prescription`, `Photo`, `Consent`, `Bill`, `Payment`, `QueueEntry`).
3. **Visit Locking**:
   - Locking is governed solely by `Visit.status == Finalised`.
   - Reopening a `QueueEntry` (`Done` → `Waiting`/`InConsultation`) never unlocks a `Finalised` `Visit`, `Prescription`, or `LesionPin`.
   - Mutations to `Visit`, `Prescription`, or `LesionPin` are rejected by server resolvers once `Visit.status == Finalised`, except `addVisitAddendum` (Doctor only), which appends a dated addendum.
4. **Field-Level Limits & Dedicated Queries (Reception & Billing)**:
   - Direct AppSync model queries on `Patient`, `Visit`, `Prescription`, and `Bill` are disabled or restricted for `Reception` and `Billing` so they cannot fetch unprojected fields via GraphQL selection sets.
   - **Billing Patient Limit**: Billing reads patients only through a custom server query (`listBillingPatients` / `getBillingPatient`) that projects and returns **only** `id`, `patientCode`, `name`, and `phone` from DynamoDB — stripping `allergies`, `fitzpatrickSkinType`, `medicalHistory`, `currentMedicines`, and all clinical data.
   - **Reception & Billing Bill Limit**: Bills never store `diagnosis`; `Bill` records store only `billType`, `itemDescription`, `amountPaise`, `paidAmountPaise`, `balancePaise`, and `status`. Custom billing queries never join `Visit.diagnosis` or `Visit.clinicalNotes`.
   - **Reception Printable Prescription**: Reception has **no** read access to `Visit` or `Prescription` models. Instead, Reception calls a dedicated server query `getPrintablePrescription(visitId)` which:
     1. Verifies caller belongs to `clinicId` and has role `Doctor` or `Reception`.
     2. Fetches `Visit`, `Prescription`, `Patient`, `Clinic`, and `Staff` (Doctor) on the server.
     3. Rejects if `Visit.status != Finalised` (Drafts are never visible to Reception).
     4. Returns **only** the printable DTO: clinic details, doctor details, patient `name`, `age`, `sex`, `allergies`, `visitDate`, `diagnosis`, `medicines`, and `followUpDate` — omitting `clinicalNotes`, `medicalHistory`, `currentMedicines`, `LesionPin`, and `Photo`.
     5. Writes an `AuditLog` entry (`action: PRINT_RX_VIEW`, `targetType: Visit`, `targetId: visitId`).
5. **Server-Side Money Calculations, Idempotency & Doctor-Only Refunds**:
   - Clients submit `amountPaise` and a required `idempotencyKey` when calling `recordPayment` or `refundPayment`.
   - The server executes an atomic DynamoDB `TransactWriteCommand` (preventing duplicate charges/refunds on retries) and computes `Bill.paidAmountPaise`, `Bill.balancePaise`, and `Bill.status` (`Unpaid` | `Partial` | `Paid`).
   - **Refunds are Doctor-only**: `Reception`, `Billing`, `Assistant`, and `Admin` are rejected on `refundPayment`.
6. **Queue Ownership & Sequential Patient Codes**:
   - `Clinic.queueOwnershipMode` (`ReceptionLed` | `DoctorLed`) can only be changed by the `Doctor`. When `DoctorLed`, the server rejects `Reception` calls to `updateQueueStatus`.
   - Patient registration atomically increments `Clinic.patientSeqCounter` to assign sequential `P-0001` codes per clinic.
7. **Photo Consent Gate**:
   - Server resolver checks `Consent` (`type: Photo`, `granted: true`) before generating S3 presigned upload/read URLs.
8. **PDF Font**:
   - Bundled `NotoSans` font is used in Prescription & Tax Invoice PDFs for crisp `₹` rendering across all 4 platforms.

---

## 4. Scope: Today vs Later

### Today (Phase 1)
1. **Login**: Cognito email + password with forced first-login password change; lands on **Queue**.
2. **Patients**: Register patient, directory, view/edit patient details (role-scoped fields), treatment/photo consent.
3. **Queue**: Today's visit queue (`Waiting` → `InConsultation` → `Done`), Reception-led / Doctor-led toggle.
4. **Consultation with Body/Face Pins**: 5-step wizard (Complaint, Body/Face/Region pins + BSA, Diagnosis + presets, Medicines, Review & Finalise + dated addenda).
5. **Photos**: Consent gate, Before/After & General photo capture, S3 upload via presigned URL, link to `LesionPin`.
6. **Prescription**: Save `Prescription` with `Visit`, `Print Rx` view (Doctor & Reception for `Finalised` visits only via dedicated server query + audit log).
7. **Bill**: Integer paise billing, part-payment, mark paid, server-calculated `paidAmountPaise` / `balancePaise` / `status`, `Payment` receipt.
8. **AuditLog**: Server-side `AuditLog` written on all mutations and `Print Rx` views from Day 1.

### Later (Phase 2+)
- Single scrolling consultation page, structured medicines, and frozen clinician snapshots (`D1`)
- `AccountSuspendedPage` lockout UI (`D5`)
- Dashboard (KPIs, alerts, grouped bar/pie charts, 6 layout templates)
- GST tax invoice & GSTIN/CGST/SGST breakdown
- Photo annotation (tap-to-annotate marks on saved photos)
- Appointments booking & check-in
- Treatment sessions / packages (NB-UVB, Laser, Peel courses, procedure flowsheets, consumables deduction)
- Inventory & low-stock alerts
- Lab tests & biopsy orders/results
- Lesion follow-up watch list & revisit alerts
- Visit comparison & condition/prescription templates
- WhatsApp / SMS reminders & opt-out handling
- Refunds workflow & Reports screen (including AuditLog viewer UI)
- Settings UI (Doctor profile, Staff management UI, medicine master)
- VEAYOS Employee Admin portal (clinic onboarding & Plan 1/2/3 feature matrix)
- Hindi (`hi`) localization & ABHA ID integration

---

## 5. Negative Tests Required

1. **Auth & Role Isolation**:
   - Unauthenticated request to any query/mutation is rejected.
   - Cross-clinic access (`clinicA` user requesting `clinicB` `Patient`/`Visit`/`Bill`/`Photo`) is rejected.
   - `Admin` attempting to read any patient PHI (`Patient`, `Visit`, `Prescription`, `Photo`, `Bill`) is rejected.
2. **Doctor & Staff Rules**:
   - Creating a second active `Doctor` in the same clinic is rejected.
   - `Doctor` attempting to create/assign `Admin` or another `Doctor`, or modify staff in another clinic, is rejected.
   - `Reception`, `Assistant`, or `Billing` attempting to create/update/delete `Staff` is rejected.
3. **Visit Finalisation & Locking**:
   - Updating `Visit`, `Prescription`, or `LesionPin` after `Visit.status == Finalised` is rejected.
   - Reopening a `QueueEntry` (`Done` → `InConsultation`) does **not** allow editing the `Finalised` `Visit`, `Prescription`, or `LesionPin`.
   - Non-Doctor attempting to call `addVisitAddendum` is rejected.
4. **Reception & Billing Access Limits**:
   - `Reception` calling direct `Visit`, `Prescription`, `LesionPin`, or `Photo` queries/mutations is rejected.
   - `Reception` calling `getPrintablePrescription` on a `Draft` visit is rejected.
   - `Reception` calling `getPrintablePrescription` on a `Finalised` visit in another clinic is rejected.
   - `Reception` calling `getPrintablePrescription` returns only printable fields (no `clinicalNotes`, `medicalHistory`, `LesionPin`, `Photo`) and creates an `AuditLog` entry.
   - `Billing` calling `getPrintablePrescription`, `Visit`, `Prescription`, `LesionPin`, or `Photo` is rejected.
   - `Billing` patient query returns only `id`, `patientCode`, `name`, `phone` (no `allergies`, `medicalHistory`, `fitzpatrickSkinType`).
   - `Reception` / `Billing` bill queries never return `diagnosis`.
5. **Money, Idempotency, Queue Ownership & Consent**:
   - Creating a `Bill` or `Payment` with `amountPaise <= 0`, or `Payment.amountPaise > bill.balancePaise`, or client-supplied `paidAmountPaise`/`balancePaise`/`status` is rejected/ignored in favour of server calculation.
   - `Reception` or `Billing` calling `refundPayment` is rejected (Doctor-only).
   - Retrying `recordPayment` or `refundPayment` with the same `idempotencyKey` does not record money twice.
   - `Reception` calling `updateQueueStatus` when `Clinic.queueOwnershipMode == DoctorLed` is rejected; `Reception` calling `setQueueOwnershipMode` is rejected.
   - Registering patients assigns sequential `P-0001` codes per clinic.
   - Requesting a `Photo` upload/read URL without an active `Consent` (`type: Photo`, `granted: true`) is rejected.

---

## 6. Assumed Decisions (Unconfirmed)

1. **`Staff.email` uniqueness**: Assumed one email maps to one Cognito user and one `Staff` record (a staff member does not belong to multiple clinics with the same email).
2. **`Assistant` prescription/visit visibility**: Assumed `Assistant` can read `Visit`, `LesionPin`, and `Prescription` (within their clinic) to assist the Doctor, but cannot create/edit/delete them. Please confirm if `Assistant` should also be restricted from `Visit`/`Prescription`.
3. **Standalone `Bill` without `Visit`**: Assumed `Reception` and `Billing` can create standalone `Bill` records (e.g., `Product` or `Procedure` bills with `visitId = null`), and `Bill.itemDescription` is free text entered at billing without referencing `Visit.diagnosis`.
4. **Consultation `Fee` -> `Bill` creation**: Assumed finalising a `Visit` with a fee > 0 automatically creates the corresponding `Bill` (and `Payment` if `paidNow > 0`) on the server in the same transaction/resolver.
5. **Photo `Consent` withdrawal**: Assumed withdrawing `Photo` consent blocks new uploads and hides/denies presigned read URLs for existing photos until consent is re-granted, rather than deleting S3 objects immediately.
6. **Billing access to `QueueEntry`**: Assumed `Billing` has read-only access to `QueueEntry` (to see today's patients waiting to pay) — please confirm if `Billing` only needs `Bill`, `Payment`, and limited `Patient`.
