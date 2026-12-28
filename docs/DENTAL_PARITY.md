# VEAYOS Dental Clinic — Complete Feature Inventory

This document is the canonical feature catalog for the **VEAYOS Dental Clinic** codebase (`docs/SPEC.md`, `lib/`, `functions/`, `firestore.rules`, `storage.rules`, and `assets/`). Every feature listed below is verified against the current repository implementation.

---

## Status Summary

| Category | Status | Scope / Notes |
| :--- | :--- | :--- |
| **Core Clinic Workflows & Governance** | **LIVE** | Auth OTP, RBAC, 6 Doctor Dashboards, Patient Intake, Daily Queue, Single-Page Rx (`PrescriptionPage`), 20 Tooth Pickers (2D + 3D WebGL), X-rays, Multi-Visit Billing & Refunds, Privacy-Split PDF Printing, Letterhead Overlay, Doctor Self-Service (`MY SETTINGS`), Employee Admin Console (`/admin/*`), Light/Dark Themes. |
| **Per-Clinic Settings** | **CONFIGURABLE** | Queue Ownership (`reception_led` / `doctor_led`), 6 Dashboard Templates, Adult/Primary Default Pickers (`A01–A10`, `P01–P10`), Versioned CSV Presets + Custom Medicines, Clinic Letterhead & A4 Margins, `dev` / `demo` / `prod` Flavors. |
| **Messaging Dispatch, AWS & Phase 2** | **PLANNED / STUBBED** | 7-day signed PDF link minting and `message_log` tracking are live; real WhatsApp Business / TRAI DLT SMS carrier dispatch awaits credentials & approvals. AWS migration (`docs/AWS_MIGRATION.md`, `docs/openapi.yaml`), AI letterhead auto-parsing, `/doctor/reports` export CSV/PDF, DigiLocker/Aadhaar KYC, and clinical 3D tooth review are Phase 2. |
| **Outside Project Scope** | **NOT INCLUDED** | Separate Patient Care App *(patients receive PDFs / 7-day links)*, Allopathy AI Reference panel, General Vitals sheet, Full Offline-First sync *(live connectivity required for atomic counters, ledger, OTP, and uploads)*. |

---

## 1. Authentication, Access Control & Session Safety (`lib/features/auth/`, `lib/core/navigation/`)

- **Passwordless Phone OTP Login (`SignInPage`):** Staff authenticate via phone number + SMS OTP (`requestSmsOtp` / `verifySmsOtp`) with E.164 normalization across Web (reCAPTCHA v2 fallback), Android, and iOS. Password login and password resets are intentionally excluded.
- **Strict Custom-Claim RBAC (`StaffRole`):** Server custom claims `{ role, doctorId, assignedDoctorIds, doctorStatus }` enforced in `app_router.dart`, `clinic_access_guard.dart`, `firestore.rules`, `storage.rules`, and Cloud Functions v2:
    - `doctor` -> `/doctor/dashboard` (full clinic ownership for own `doctorId` only).
    - `receptionist` -> `/reception/queue` (non-clinical intake, daily queue, payments & plain bill/prescription printing; zero access to dashboards, revenue, clinical notes, prescriptions, X-rays, refunds, or history).
    - `veayos_admin` -> `/admin/doctors` (clinic onboarding, preset catalogues, suspension/recovery; zero access to patient clinical notes or X-rays).
- **Unregistered & Suspended Lockout Screens:**
    - Unregistered numbers are signed out automatically and routed to `NotRegisteredPage` (`/not-registered`).
    - Workspaces with `doctorStatus == 'suspended'` or revoked refresh tokens hit `AccountSuspendedPage` (`/suspended`) showing `"Account suspended, contact VEAYOS"` and forcing sign-out.

---

## 2. Doctor Analytics Dashboard (`lib/features/dashboard/`)

- **Doctor-Only Gate:** Receptionists and Admins cannot access `/doctor/dashboard` or revenue queries (`SPEC §1.2` & `§4.5`).
- **Pure Metrics Engine (`DashboardMetricsService`):**
    - `Today's patients` = distinct `patientId` count in `queue_entries` for clinic local date.
    - `Total patients` = Firestore `count()` aggregation on `patients` scoped by `doctorId`.
    - `Total revenue (paise)` = `sum(payments) - sum(refunds)` in integer paise within the active window.
    - **Reporting Windows & Clinic Timezone (`Asia/Kolkata` default):**
        - `Weekly`: Monday–Sunday daily buckets (up to 7 points).
        - `Monthly`: calendar-week segments clipped at month edges (`1–6`, `7–13`, `14–20`, `21–27`, `28–end`).
        - `Quarterly`: 3 calendar months (`Jan–Mar`, `Apr–Jun`, `Jul–Sep`, `Oct–Dec`), with active current month flagged **partial**.
    - **Empty / Future Buckets:** Future dates render empty (`null`, never zero), while completed days with zero visits render `0`.
    - **Interactive Drill-Down (`fl_chart`):** Tapping any chart bar/point or bucket chip reveals the exact underlying visits and receipts.
- **All 6 Switchable Dashboard Templates (`DashboardTemplateRegistry`):**
    1. `practice_overview` (`PracticeOverviewLayout`) — 3 KPI cards, Patient visits area/line chart, Today's queue card with status chips, `"Current visit"` footer.
    2. `front_desk_handoff` (`FrontDeskHandoffLayout`) — Top nav strip, 3 KPI cards, 3-column queue board (`Waiting` / `In consultation` / `Done` showing counts, first 2 patient names + `"+N more"`, each column linking to full queue) beside visits chart, `"Queue ownership: Reception-led · Dr ..."` footer.
    3. `chairside_focus` (`ChairsideFocusLayout`) — Highlighted Today's patients KPI, dark `"In consultation"` active patient card (name, code, age, treated tooth & reason + `"Open prescription"` button), visits chart, and `"Next waiting patient"` bar.
    4. `collections_desk` (`CollectionsDeskLayout`) — Highlighted Total revenue card, Collections bar chart (₹ thousands; clipped monthly segments), and `"Latest receipts"` table (`RC-XXXX`, Patient, Paid) where tapping a receipt opens `payment.allocations` breakdown (e.g., `"RC-0271 · 1,500 allocated to tooth 46"`).
    5. `quarterly_review` (`QuarterlyReviewLayout`) — Dual collections bars + visits line across 3 months, December/current month flagged partial, `"Period to date ..."` footer, tap bar to inspect entries.
    6. `compact_day_list` (`CompactDayListLayout`) — Left-accent-border KPI cards + Today's queue table (`Time`, `Patient`, `Status`) collapsing cleanly into stacked cards on phones.
- **Template Selection & Gallery:** Saved in `doctor_config.dashboardTemplate` via Doctor Settings thumbnail picker; dev-only `DashboardGalleryPage` (`/doctor/dashboard-gallery`) stripped from release builds.

---

## 3. Patient Registration, Directory & Clinical History (`lib/features/patients/`)

- **Patient Intake (`RegisterPatientPage`):**
    - Sequential clinic code (`P-0001`, atomic `counters/{doctorId}.patientSeqCounter` increment).
    - Supports **Adult (`years`)** and **Child (`years` + `0–11 months`)** intake cleanly (e.g., pediatric `6 years 4 months`).
    - **Phone & Residential Address Optional:** Blank phone/address saves cleanly (`null`); patient link buttons respect missing phone numbers (`SPEC §2.2.6`).
    - Duplicate patient check and `"Save and add to today's queue"` one-step flow.
- **Directory Search (`PatientDirectoryPage`):** Search by `normalizedName` prefix, `P-XXXX` code, or optional phone. Displays `"Age at last visit"` cleanly.
- **Doctor-Only Record Counts & Clinical Timeline (`PatientHistoryPage`):**
    - Shows doctor-only counts badge (`Prescriptions`, `Images`, `Bills`) and reverse-chronological visit cards (`VisitTimelineEntry` with diagnosis title, tooth chips, X-ray/PDF/bill badges, and follow-up date).

---

## 4. Daily Visit Queue & Queue Ownership Modes (`lib/features/queue/`)

- **Idempotent Check-In (`enqueueOrGetExisting`):** Uses deterministic key `{doctorId}_{clinicLocalDate}_{patientId}`. Adding the same patient twice on the same clinic date opens the existing `QueueEntry` and `Visit` without creating duplicates or advancing `visitSeqCounter` (`V-MMDD-NN`).
- **Queue Progression (`DailyQueuePage`):** Real-time synced list (`waiting`, `in_consultation`, `done`) with arrival `tokenTime`, late status correction audit (`previousStatus`), and doctor `"Open prescription"` action gated to `in_consultation`.
- **Configurable Queue Ownership Mode (`doctor_config.queueOwnershipMode`):**
    - `reception_led`: Receptionists and Doctors can transition any queue status (`Waiting` ↔ `In consultation` ↔ `Done`).
    - `doctor_led`: Receptionists can add patients as `Waiting` only; status advancement by receptionists is rejected by both UI and `firestore.rules`.

---

## 5. Single-Page Dental Consultation & Prescriptions (`lib/features/prescription/`)

- **Single Scrolling Page (`PrescriptionPage`):**
    - Replaces multi-step wizards with one continuous scrolling workspace containing **6 ordered `AppCard` sections**:
        1. **Diagnosis** (`DiagnosisStepView`): Multi-tooth selection (`selectedToothFdiIds`, `missingToothFdiIds`), surface codes (`M`, `D`, `B`, `L`, `O`, `I`), searchable preset selector (`DX-014`), optional notes, `"Apply to N teeth"`, and recorded findings list.
        2. **X-ray** (`AttachXrayView`): Import via device gallery/file picker, desktop mapped folder, or cross-device doctor inbox; link image to tooth FDI or visit-level.
        3. **Surgical / Treatment Plan & Billing** (`TreatmentPlanStepView`): Live reactive list inheriting selected FDI teeth from Section 1, preset procedure fee pre-fill (`TX-021`), per-visit payment entry, visit-wise payment table, and `"Record refund"`.
        4. **Medicines** (`MedicinesStepView`): Searchable clinic medicine presets + custom entry; separate structured `doseAmount`, `doseUnit`, `timesPerDay`, `timing`, `durationDays`, and `additionalDirections` fields; live plain-language preview; auto-option to save custom medicines into clinic presets (`createCustomMedicinePreset`); explicit `"No medicines this visit"` flag.
        5. **Follow-up** (`FollowUpStepView`): Target `YYYY-MM-DD` date + optional reason, or explicit `"No follow-up planned"` confirmation.
        6. **Visit Summary & Finalise** (`VisitSummarySectionView`): Live preview across all sections prior to signing.
- **Sticky Header, Debounced Autosave & Full-Page Validation:**
    - Sticky top bar displays patient/visit chip, `Draft vN` / `Finalised` badge, and section-jump chips with live completion ticks (`✓`).
    - Sticky bottom bar shows live autosave state (`Saved HH:MM` / `Saving...` / `Retry`) and `"Review and finalise"`, validating all sections together and auto-scrolling to the first incomplete card.
    - Legacy `/doctor/prescriptions/step/*` routes redirect seamlessly to `/doctor/prescriptions`.
    - **Safety rule:** Debounced autosave and `"Review and finalise"` **never** invoke `postPaymentAtomic`.
- **`SingleLineFieldRow` Layout (`lib/shared/widgets/single_line_field_row.dart`):**
    - Renders form inputs on one non-wrapping horizontal line edge-to-edge on desktop (`1280px+`), automatically switching to a horizontally scrollable row (visible desktop scrollbar + mobile touch scroll, left-to-right keyboard traversal) on narrow screens (`360px`).
- **Immutable Finalisation, Amendments (`v2+`) & Clinician Snapshots:**
    - Finalising sets `status: 'finalised'`, locks edits (`firestore.rules` + service guard), links `visits.activePrescriptionId` / `latestPrescriptionVersion` / `prescriptionPdfStorageKey`, and freezes **6 clinician snapshots** (`doctorDisplayNameSnapshot`, `clinicNameSnapshot`, `qualificationsSnapshot`, `registrationNumberSnapshot`, `clinicAddressSnapshot`, `clinicContactPhoneSnapshot`).
    - Editing a finalised visit creates an amendment draft (`version = max + 1`, `parentPrescriptionId`) without touching previous versions.
    - One-time Admin SDK backfill script: `tools/backfill_doctor_snapshots.js` (dry-run default, `--apply` to write).

---

## 6. 20 Interactive Dental Tooth Pickers (`lib/shared/widgets/tooth_pickers/`, `assets/tooth3d/`, `assets/teeth_2d/`)

- **Canonical ISO 3950 / FDI Engine (`FdiToothService`):** Validates all 32 permanent (`11–18`, `21–28`, `31–38`, `41–48`) and 20 primary (`51–55`, `61–65`, `71–75`, `81–85`) teeth alongside Universal (`1–32`, `A–T`) numbering lookups.
- **Single Source of Truth (`ToothSelectionController`):** Selected teeth (including mixed dentition such as `[46, 85]`), missing/shed marks, and finding surfaces persist seamlessly across dentition switches (`Permanent` / `Primary` / `Mixed`) and across every 2D ↔ 3D picker swap.
- **10 Native 2D Pickers (`A01–A05` & `P01–P05`):**
    - `A01` / `P01`: Arch map (`CustomPainter` crowns).
    - `A02` / `P02`: Four-quadrant interactive grid (arrow keys + space keyboard navigation).
    - `A03` / `P03`: Five-zone surface schematic + per-tooth surface dropdown.
    - `A04` / `P04`: Crown-and-root SVG silhouettes (`assets/teeth_2d/<fdi>.svg`, generated via `tools/teeth_pipeline/make_2d.js`) with missing/shed strike-through toggle.
    - `A05` / `P05`: Large-target `>=56px` keypad with quadrant tabs and SVG tooth key icons.
- **10 Interactive 3D WebGL Pickers (`A06–A10` & `P06–P10`):**
    - Built in plain JS + bundled `three.js` (`assets/tooth3d/picker/tooth_factory.js`, `scenes.js`, `index.html`), embedded via iframe (`HtmlElementView`) on Web and `flutter_inappwebview` on Android/iOS (`Tooth3dBridge`), with 8-second timeout fallback to 2D picker, reduced-motion flag, single-WebGL-context lifecycle, and light/dark background syncing:
        - `A06` / `P06`: `ARCH_ORBIT` (single arch, Upper/Lower, R/L markers, Gums on / Roots visible toggle).
        - `A07` / `P07`: `OPEN_BITE` (animated jaw open/close, isolate upper/lower).
        - `A08` / `P08`: `EXPLODED_QUADRANT` (quadrant separation animation & quadrant switcher).
        - `A09` / `P09`: `SINGLE_TOOTH` (close-up single anatomy inspector with Previous / FDI Search / Next).
        - `A10` / `P10`: `NEIGHBOUR` (adjacent two-tooth view with multi-select support).
- **Dev Picker Gallery (`/doctor/picker-gallery`):** Lists all 20 pickers sharing one live state (excluded from release builds).

---

## 7. Clinical X-Ray / Imaging Attachments & Inbox (`lib/features/attachments/`)

- **Doctor-Only Storage Isolation:** Stored under `doctors/{doctorId}/patients/{patientId}/visits/{visitId}/{id}_{filename}` and `doctors/{doctorId}/inbox/` (JPG/PNG up to 10 MB; receptionists and admins have zero read/write access in `storage.rules` and `firestore.rules`).
- **3 Acquisition Modes (`AttachmentSourceMode`):** Device gallery/file picker (`device_picker`), Workstation mapped folder (`mapped_folder`), and Cross-device Doctor Inbox (`doctor_inbox`, automatically used on Web/iOS where OS folder monitoring is unavailable).
- **Failure Recovery:** Records `pending -> uploaded` or `failed`, supports manual `retryFailedUpload`, and unlinks via `detachFromPrescription` without destroying audit trail.

---

## 8. Treatment Plan, Multi-Visit Ledger & Billing (`lib/features/prescription/`)

- **Exact Paise Accounting (`BIGINT` / `int`):** Every monetary value is stored in integer paise (`₹1 = 100 paise`) with zero floating-point arithmetic (`SPEC §4.1`).
- **Long-Lived `ProcedureLine` Items:** Agreed fee (`agreedFeePaise`) is locked after first payment or finalisation (`balancePaise = agreedFeePaise - totalPaidPaise`). Unpaid balances carry forward automatically to future visits.
- **Idempotent Atomic Payments (`postPaymentAtomic`):**
    - Uses deterministic document ID `{doctorId}_{idempotencyKey}` inside ONE Firestore transaction (all reads before writes). Retries, double-taps, and reprints return the stored receipt without re-charging.
    - Atomically increments `counters/{doctorId}.receiptSeqCounter` by `1` (`RC-XXXX`), updates `procedure_lines.totalPaidPaise` + `balancePaise`, updates `visits.totalPaidThisVisitPaise`, and records per-line `PaymentAllocation` snapshots.
- **Doctor-Only Atomic Refunds (`postRefundAtomic`):**
    - Restricted strictly to active `doctor` role (`Record refund` UI hidden from receptionists; `firestore.rules` blocks non-doctors).
    - Requires positive amount (`<=` net paid amount on target procedure line) and mandatory clinical/billing reason; records `entryType: 'refund'` with own `RC-XXXX` receipt, decreases `procedure_lines.totalPaidPaise`, increases `balancePaise` without changing `agreedFeePaise`, and updates `visits.totalPaidThisVisitPaise`.
    - Displayed as negative entries in the visit payments table and subtracted from gross collections on the Doctor Dashboard.

---

## 9. A4 PDF Printing (With / Without X-Ray) & Bills (`lib/features/printing/`)

- **Variant Isolation (`PrescriptionPrintVariant`):**
    - `withoutXray` (`doctors/{doctorId}/prints/rx_{visitId}_v{version}_withoutXray.pdf`) — Printable by both Doctor and assigned Receptionist; plain A4 prescription with letterhead & multi-page pagination.
    - `withXray` (`doctors/{doctorId}/prints_clinical/rx_{visitId}_v{version}_withXray.pdf`) — **Doctor-only** (`storage.rules` + service + UI gate). Shows X-ray checkboxes + thumbnails; appends selected X-ray pages scaled to preserve aspect ratio with patient/visit/tooth/filename captions; skips corrupt/unloadable images gracefully with a notice so printing never blocks.
    - Visits without X-ray attachments hide X-ray controls; Receptionists see `"Print with X-ray"` disabled with a privacy notice and cannot view filenames or clinical paths.
- **Visit Bill PDF (`BillPdfBuilder`):** Renders itemized procedures, agreed/paid/balance breakdown, and separate `"Refund"` line with receipt number (refunds never masquerade as payments).
- **Reprint Invariance & Fonts:** Reprints fetch stored immutable PDFs and never invoke payment transactions or counter increments; bundled `NotoSans` guarantees crisp `₹` rupee symbol rendering across Web, Android, and iOS via `package:printing`.

---

## 10. Clinic Letterhead Upload & Comparison (`lib/features/doctor_settings/`)

- Upload clean clinic letterhead PNG/JPG (max 5 MB) to `doctors/{doctorId}/letterheads/`.
- Creates a `letterhead_templates` doc (`version = previous + 1`, `status: 'awaiting_approval'`) with editable percentage `LetterheadLayoutSpec` (`headerArea`, `logoBox`, `margins`, `footerArea`, `writingArea`).
- Interactive A4 **Preview Comparison** dialog (side-by-side + overlay mode with opacity slider).
- `"Approve template"` sets `status: 'approved'`, archives any previously approved template, and updates `doctor_config.activeLetterheadTemplateId` while keeping historical versions intact for accurate reprints.

---

## 11. Doctor Self-Service Settings (`MY SETTINGS`, `lib/features/doctor_settings/`)

Bottom dark-navy sidebar & drawer section visible strictly to active doctors (`role == 'doctor'`):
- **Profile & Clinic (`/doctor/my-settings/profile`):** Single-line rows for display name, qualifications, registration number, clinic name, address, city, state, 6-digit pincode, clinic contact phone, and WhatsApp number. `"Review changes"` previews a before/after diff of **only modified fields**, updates permitted `doctors` fields, and appends an immutable `doctor_change_log` record.
- **Permits (`/doctor/my-settings/permits`):** Add, edit, and soft-remove (`status = 'removed'`) regulatory permits (`doctor_permits`) with automatic expiry tracking (`Valid`, `Expiring in 30 days` warning banner, `Expired`) and change history table.
- **Login & Security (`/doctor/my-settings/security`):** Displays masked current login phone. Verifies fresh SMS OTP on the **new** phone using an isolated secondary Firebase app instance (`veayos_phone_proof`) plus recent-login re-auth if stale, then invokes `changeMyLoginPhone` callable to atomically update Auth `phoneNumber`, `users.phoneE164`, and `doctors.registeredMobileE164`, revoke refresh tokens globally, record `doctor_change_log` without OTPs, and prompt fresh OTP login on the new number (with compensating rollback if batch commit fails).

---

## 12. Outbound Patient Link Messaging (`lib/features/messaging/`, `functions/src/messaging_stub.js`)

- **`"Send link to patient"` on Print Screen:** Enabled only when `patient.phoneE164` exists; calls `createSignedPrintLink` / `StubMessageSender` (`dispatchPatientDocumentLink` stub) to mint 7-day expiring signed URLs scoped strictly to `doctors/{doctorId}/prints/` (never `prints_clinical/`) and records attempts in `message_log` (`pending` / `sent` / `failed` chip).
- **Zero Client Secrets:** Flutter embeds no WhatsApp/SMS keys; server-side integration hooks and DLT/Meta template copy are documented in `docs/HANDOVER.md`.

---

## 13. VEAYOS Employee Admin Console & Cloud Functions (`lib/features/admin/`, `functions/`)

Strictly gated to `role == 'veayos_admin'` (`AdminPortalShell` + `firestore.rules` + callable auth checks):
- **Onboard a Doctor (`/admin/doctors`):**
    - Auto-suggests next `D-XXXX` clinic code.
    - Idempotent callable `onboardDoctor`: creates/reuses phone Auth user, stamps custom claims, generates `doctors/{doctorId}/onboarding/welcome.pdf` (no passwords/OTPs), and commits `doctors`, `users`, `doctor_config` (`A01`/`P05`, `reception_led`, `practice_overview`), `counters` (zeros), starter presets, and `admin_audit_logs` in ONE batch.
    - `retryWelcomePdfWhatsApp` callable increments attempts & records audit log (`TODO` hook for Meta WhatsApp Business API).
    - `createReceptionist` callable provisions receptionist phone Auth accounts with multi-doctor `assignedDoctorIds`.
- **Presets & Tooth Pickers (`/admin/presets`):**
    - Doctor selector by name/`D-XXXX`, 3 preset tabs (Diagnosis, Procedures, Medicines), `file_selector` CSV upload with `CsvCatalogueImportService` validation flagging 1-based row errors (empty cells, duplicate/conflicting codes, negative/non-numeric fees, unknown medicine forms) and blocking Publish until clean.
    - Versioned publish (`catalogVersion = current + 1`, deactivating old version while retaining snapshots + `logConfigPublished` callable audit entry).
    - Adult (`A01–A10`) & Primary (`P01–P10`) default dropdowns with live selected-tooth preview (`46` / `85`) + `"Sample visit check"` read-only verification preview.
- **Subscription & Recovery (`/admin/access`):**
    - Billing chip (`Paid` / `Overdue` / `Trial`).
    - `setDoctorAccountStatus` callable: Suspends or reactivates a clinic (requires reason/payment ref), propagates `doctorStatus` claim to the doctor **and all assigned receptionists**, revokes all refresh tokens (`revokeRefreshTokens`), leaves other doctors untouched, preserves all records, and writes `admin_audit_logs`.
    - `changeDoctorPhone` callable for lost-phone recovery (`Registered-phone OTP` / `Verified identity review`), rejecting Aadhaar numbers, ID images, OTPs, and passwords cleanly, revoking sessions, and displaying the `admin_audit_logs` table.
- *(Note: An Admin-side `"Doctor Settings"` editor is intentionally **ON HOLD** in favor of Doctor Self-Service Settings.)*

---

## 14. Theming, Branding, Responsive UI & Multi-Platform Chrome (`lib/core/theme/`, `lib/shared/widgets/`, `web/`)

- **Single Token Source (`VeayosColors`):** Light and dark theme extensions (`context.veayos`) matching `docs/ui-reference/css/styles.css` with WCAG AA `4.5:1` contrast-adjusted green/cyan KPI stops (`#378434 -> #2A6927`, `#137DA1 -> #0B607D`) and an automated test banning hard-coded `Color(0x...)` / `Colors.*` literals outside token files.
- **Theme Persistence & White-Paper Print Preview:** `ThemeController` (`System` / `Light` / `Dark`) saved in `shared_preferences`, quick top-bar toggle for all roles, pre-load web background matched in `index.html` to prevent white flash in dark mode, while bill/prescription print cards stay white paper.
- **Brand Assets & Adaptive Navigation:** `assets/branding/logo.jpeg` inside white rounded frames, bundled `NotoSans` font, generated Android/iOS/Web launcher icons and native splash screens, desktop sidebar rail (`1280px+`) collapsing to drawer + bottom navigation bar on phones (`360px`), shimmer loaders, and themed snackbars (`VeayosSnackBar`).

---

## 15. Release Hygiene, Checklists & AWS Migration Handover (`docs/`)

- **Release Gates:** `kAllowDevTools = kDebugMode && bool.fromEnvironment('SHOW_DEV_TOOLS', defaultValue: false)` excludes dev seeders and picker/dashboard galleries from release builds; `AppFlavor` supports `dev`, `demo`, and `prod` alongside Gradle flavors and release keystore templates (`docs/RELEASE.md`).
- **Verification & Checklists:** End-to-end QA guides in `docs/DAY1_CHECKLIST.md` through `docs/DAY4_CHECKLIST.md` and `docs/FINAL_CHECKLIST.md` (Page 37 release scenarios).
- **AWS Migration Handover:** Complete Phase 2 architecture mapping, PostgreSQL 16 DDL, S3 prefix rules, atomic SQL transaction specs, 19-file Firebase import inventory (`AppEnv` / `BackendProviderKind.fastApi`), OpenAPI 3.0.3 spec covering all `100` domain repository methods + `10` Cloud Function callables (`docs/openapi.yaml`), RBAC matrix, and CI contract verifier (`tools/check_openapi`) in `docs/AWS_MIGRATION.md`.
