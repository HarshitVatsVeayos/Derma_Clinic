# VEAYOS Derma ClinicalOS — Parity & Gap Analysis (`docs/GAP.md`)

Compared [`docs/DENTAL_PARITY.md`](DENTAL_PARITY.md) against [`docs/PLAN.md`](PLAN.md), [`.agents/rules/project.md`](../.agents/rules/project.md), and the current codebase (`lib/`, `amplify/`, `test/`).

**Domain adaptations applied:**
- Dental teeth/findings → **Body lesion pins** (`front`, `back`, `face`)
- Dental X-rays → **Clinical photos**
- `chairside_focus` → **`consult_focus`**

**Kept decisions (non-negotiable):**
- Email + password login (forced password change on first login)
- Exactly one `Doctor` per clinic
- `Reception` views and prints only `Finalised` prescriptions without photos
- `Billing` has no prescription access
- Every permission enforced on the server

---

## 1. Parity Checklist (Every Item & Sub-Item)

### §1. Authentication, Access Control & Session Safety
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Email + password login (adapted from OTP) | **Done** | [`amplify/auth/resource.ts`](../amplify/auth/resource.ts), [`lib/features/auth/data/auth_repository.dart`](../lib/features/auth/data/auth_repository.dart), [`lib/features/auth/presentation/login_page.dart`](../lib/features/auth/presentation/login_page.dart) |
| Forced first-login password change | **Done** | [`lib/features/auth/presentation/auth_controller.dart`](../lib/features/auth/presentation/auth_controller.dart) (`completeNewPassword`), [`amplify/functions/api-handler/staff.ts`](../amplify/functions/api-handler/staff.ts) (`AdminCreateUserCommand`) |
| Strict server-enforced RBAC (`Doctor`, `Reception`, `Assistant`, `Billing`, `Admin`) | **Done** | [`amplify/functions/shared/auth-context.ts`](../amplify/functions/shared/auth-context.ts), [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts), [`lib/core/router/app_router.dart`](../lib/core/router/app_router.dart) |
| 15-minute idle auto sign-out | **Done** | [`lib/core/session/idle_logout_wrapper.dart`](../lib/core/session/idle_logout_wrapper.dart) |
| Unregistered / Suspended lockout screens (`NotRegisteredPage`, `AccountSuspendedPage` + `doctorStatus == 'suspended'`) | **Missing** | Not implemented in `lib/` or `amplify/` (`Staff.isActive` disables Cognito user, but no dedicated suspended UI route) |

### §2. Doctor Analytics Dashboard
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Doctor-only gate on dashboard & revenue queries | **Missing** | Dashboard is under **Later** in [`docs/PLAN.md`](PLAN.md) (§4); no dashboard route exists yet |
| Pure metrics engine (`Today's patients`, `Total patients`, `Total revenue (paise)`, `Weekly`/`Monthly`/`Quarterly` windows, IST timezone, empty/future buckets) | **Missing** | Not implemented |
| Interactive drill-down charts (`fl_chart`) | **Missing** | Not implemented |
| 6 switchable templates (`practice_overview`, `front_desk_handoff`, `consult_focus`, `collections_desk`, `quarterly_review`, `compact_day_list`) | **Missing** | Not implemented (note: `chairside_focus` adapted to `consult_focus`) |
| Template selection saved in clinic config & dev-only gallery | **Missing** | Not implemented |

### §3. Patient Registration, Directory & Clinical History
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Patient intake (`RegisterPatientPage` / form, duplicate queue check, save & add to queue) | **Done** | [`lib/features/patients/presentation/patients_page.dart`](../lib/features/patients/presentation/patients_page.dart), [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts) |
| Sequential `P-0001` atomic counter | **Done** | [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts) (`ADD patientSeqCounter :one` in `registerPatient`), [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts), [`test/patients_queue_test.dart`](../test/patients_queue_test.dart) |
| Adult (`years`) + Child (`years` + `0–11 months`) age intake | **Missing** | [`lib/features/patients/domain/patient.dart`](../lib/features/patients/domain/patient.dart) validates integer `age` `0..120` years only |
| Optional phone & residential address | **Partial** | Phone is optional (`10` digits when provided); residential address field is not in [`Patient`](../amplify/data/resource.ts) |
| Directory search & pagination | **Done** | [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts) (`listPatients`), [`lib/features/patients/presentation/patients_page.dart`](../lib/features/patients/presentation/patients_page.dart) |
| Patient profile & clinical timeline (Doctor/Assistant only; counts, visits, pins, photos, ledger) | **Done** | [`lib/features/patients/presentation/patient_profile_page.dart`](../lib/features/patients/presentation/patient_profile_page.dart), [`amplify/functions/api-handler/clinical.ts`](../amplify/functions/api-handler/clinical.ts) (`fetchPatientTimeline`) |
| `"Age at last visit"` display | **Missing** | Shows current `age` only in [`patient_profile_page.dart`](../lib/features/patients/presentation/patient_profile_page.dart) |

### §4. Daily Visit Queue & Queue Ownership Modes
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Idempotent check-in & duplicate prevention on IST date | **Done** | [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts) (`addToQueue`, `todayIst()`), [`test/patients_queue_test.dart`](../test/patients_queue_test.dart) |
| Queue progression (`Waiting` ↔ `InConsultation` ↔ `Done` + `Reopen` never unlocks `Finalised` visit) | **Done** | [`lib/features/queue/presentation/queue_page.dart`](../lib/features/queue/presentation/queue_page.dart), [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts) |
| Appointments booking & check-in | **Done** | [`amplify/functions/api-handler/appointments.ts`](../amplify/functions/api-handler/appointments.ts), [`lib/features/queue/presentation/queue_page.dart`](../lib/features/queue/presentation/queue_page.dart) |
| Server-enforced `queueOwnershipMode` (`ReceptionLed` vs `DoctorLed` rejecting receptionist status advancement) | **Done** | [`amplify/functions/api-handler/staff.ts`](../amplify/functions/api-handler/staff.ts) (`setQueueOwnershipMode`), [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts) (`updateQueueStatus`), [`lib/features/queue/presentation/queue_page.dart`](../lib/features/queue/presentation/queue_page.dart), [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts) |

### §5. Consultation & Prescriptions (Adapted to Dermatology)
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Consultation flow (5-step wizard: Complaint, Body pins, Diagnosis, Medicines, Review; persistent unsaved draft; allergy warning) | **Done** | [`lib/features/consultation/presentation/consultation_page.dart`](../lib/features/consultation/presentation/consultation_page.dart), [`lib/features/consultation/presentation/consultation_draft_provider.dart`](../lib/features/consultation/presentation/consultation_draft_provider.dart) |
| Single scrolling page (`PrescriptionPage`) with 6 `AppCard` sections, sticky header/footer, debounced autosave, `SingleLineFieldRow` | **Missing** | Implemented as 5-step wizard per [`docs/PLAN.md`](PLAN.md) (§1.4), not a single scrolling page with debounced autosave |
| Multiple medicines with dose & duration + diagnosis presets | **Done** | [`lib/features/consultation/presentation/consultation_page.dart`](../lib/features/consultation/presentation/consultation_page.dart) |
| Structured medicine fields (`doseAmount`, `doseUnit`, `timesPerDay`, `timing`, `durationDays`) + `createCustomMedicinePreset` + `"No medicines this visit"` | **Missing** | Uses free-text `medicine` + `doseAndDuration` in [`consultation_models.dart`](../lib/features/consultation/domain/consultation_models.dart) |
| Immutable finalisation (`Visit.status = 'Finalised'`), locked edits, dated addenda | **Done** | [`amplify/functions/api-handler/clinical.ts`](../amplify/functions/api-handler/clinical.ts) (`finaliseVisit`, `addVisitAddendum`) |
| Versioned amendment drafts (`v2+`, `parentPrescriptionId`) + 6 frozen clinician snapshots on finalisation | **Missing** | Uses `Visit.addenda` array instead of `v2+` amendment documents; printable Rx joins current `Clinic`/`Staff` rather than frozen snapshots |

### §6. Skin Atlas & Lesion Pins (Adapted from 20 Dental Tooth Pickers)
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Front, Back, and Face drawings from `design/reference.html` with Fitzpatrick skin tones (`I–VI`) | **Done** | [`lib/features/consultation/presentation/body_map_widget.dart`](../lib/features/consultation/presentation/body_map_widget.dart) |
| Pinch & button zoom (`1×`, `1.5×`, `2.5×`), tap-to-drop, tap-to-edit/delete, severity colour, size-independent `0..1` coordinates | **Done** | [`body_map_widget.dart`](../lib/features/consultation/presentation/body_map_widget.dart), [`consultation_models.dart`](../lib/features/consultation/domain/consultation_models.dart), [`test/pin_coordinates_test.dart`](../test/pin_coordinates_test.dart) |
| Persistent lesion ID (`lesionCode`) across visits | **Done** | [`amplify/functions/api-handler/clinical.ts`](../amplify/functions/api-handler/clinical.ts) (`upsertLesionPin`, `listPatientLesions`) |
| Region list mode (`H1–RC`, `FH–CH` chips) + BSA % calculation | **Partial** | `zoneForPoint` maps zones automatically, but standalone `Region list` chip mode & live BSA % readout are not shown in [`consultation_page.dart`](../lib/features/consultation/presentation/consultation_page.dart) |
| 20 tooth pickers (2D + 3D WebGL) | **N/A (Adapted)** | Replaced by dermatology body/face lesion atlas per prompt |

### §7. Clinical Photos & Inbox (Adapted from X-Rays)
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Private S3 bucket (`BLOCK_ALL`, encrypted, SSL) + 5-min presigned URLs + consent gate + JPEG/PNG `<= 5 MB` | **Done** | [`amplify/backend.ts`](../amplify/backend.ts), [`amplify/functions/photo-presign/handler.ts`](../amplify/functions/photo-presign/handler.ts) |
| Camera/File picker + EXIF/GPS metadata removal + resize + link to visit/lesion + Before/After comparison | **Done** | [`lib/features/photos/presentation/photos_page.dart`](../lib/features/photos/presentation/photos_page.dart), [`lib/features/photos/data/photo_processor.dart`](../lib/features/photos/data/photo_processor.dart), [`test/pin_coordinates_test.dart`](../test/pin_coordinates_test.dart) |
| Workstation mapped folder & Cross-device Doctor Inbox + retry failed upload queue | **Missing** | Uses direct camera/file picker only |

### §8. Treatment Plan, Multi-Visit Ledger & Billing
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Integer paise accounting (`amountPaise`, `paidAmountPaise`, `balancePaise`, server-calculated status) | **Done** | [`amplify/functions/api-handler/billing.ts`](../amplify/functions/api-handler/billing.ts), [`lib/features/records/domain/billing_models.dart`](../lib/features/records/domain/billing_models.dart), [`test/money_calculations_test.dart`](../test/money_calculations_test.dart) |
| Bills, part payments, receipts, patient ledger, and refunds (`<=` remaining receipt) | **Done** | [`amplify/functions/api-handler/billing.ts`](../amplify/functions/api-handler/billing.ts) (`refundPayment`, `fetchPatientLedger`), [`lib/features/records/presentation/records_page.dart`](../lib/features/records/presentation/records_page.dart) |
| Idempotent atomic payment transactions (`idempotencyKey`) | **Done** | [`amplify/functions/api-handler/billing.ts`](../amplify/functions/api-handler/billing.ts) (`recordPayment` & `refundPayment` via `TransactWriteCommand`), [`lib/features/records/data/billing_repository.dart`](../lib/features/records/data/billing_repository.dart), [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts) |
| Long-lived `ProcedureLine` items & per-line `PaymentAllocation` snapshots | **Missing** | Uses `Bill` + `Payment` records without separate `ProcedureLine` / `PaymentAllocation` |
| Doctor-only refund restriction | **Done** | [`amplify/functions/api-handler/billing.ts`](../amplify/functions/api-handler/billing.ts) (`requireRole(caller, ['Doctor'])`), [`lib/features/records/presentation/records_page.dart`](../lib/features/records/presentation/records_page.dart), [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts) |

### §9. A4 PDF Printing & Bills
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Cross-platform Prescription PDF & GST-aware Tax Invoice PDF (default 0% GST) | **Done** | [`lib/features/records/data/pdf_generator.dart`](../lib/features/records/data/pdf_generator.dart), [`lib/features/records/presentation/print_rx_page.dart`](../lib/features/records/presentation/print_rx_page.dart), [`records_page.dart`](../lib/features/records/presentation/records_page.dart) |
| Reception prints only `Finalised` prescriptions without photos + `AuditLog` | **Done** | [`amplify/functions/api-handler/clinical.ts`](../amplify/functions/api-handler/clinical.ts) (`getPrintablePrescription`), [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts) |
| Doctor-only `"Print with Clinical Photos"` (`withXray` equivalent) PDF variant + immutable stored S3 reprint PDFs | **Missing** | `pdf_generator.dart` generates Rx PDF on-device without photos and does not cache immutable PDFs in S3 |
| Bundled `NotoSans` font for `₹` symbol across all platforms | **Done** | [`assets/fonts/NotoSans-Regular.ttf`](../assets/fonts/NotoSans-Regular.ttf), [`assets/fonts/NotoSans-Bold.ttf`](../assets/fonts/NotoSans-Bold.ttf), [`pubspec.yaml`](../pubspec.yaml), [`lib/features/records/data/pdf_generator.dart`](../lib/features/records/data/pdf_generator.dart), [`test/money_calculations_test.dart`](../test/money_calculations_test.dart) |

### §10. Clinic Letterhead Upload & Comparison
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Upload letterhead PNG/JPG + editable `LetterheadLayoutSpec` + A4 opacity overlay comparison + versioned approval | **Missing** | Not implemented (only text clinic name/address/reg no. used in [`pdf_generator.dart`](../lib/features/records/data/pdf_generator.dart)) |

### §11. Doctor Self-Service Settings (`MY SETTINGS`)
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Profile & Clinic editor with before/after diff (`doctor_change_log`) | **Partial** | GSTIN/GST%/UPI editor exists in [`records_page.dart`](../lib/features/records/presentation/records_page.dart); full profile/address/reg no. UI is **Later** in [`docs/PLAN.md`](PLAN.md) |
| Regulatory Permits (`doctor_permits` with expiry tracking) | **Missing** | Not in [`docs/PLAN.md`](PLAN.md) |
| Login & Security self-service (email/password or MFA setup UI) | **Missing** | Forced first-login password change works, but no post-login settings UI for MFA/password |

### §12. Outbound Patient Link Messaging
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| `"Send link to patient"` on Print screen + 7-day signed URLs + `message_log` | **Missing** | WhatsApp/SMS reminders are under **Later** in [`docs/PLAN.md`](PLAN.md) (§4) |

### §13. VEAYOS Employee Admin Console & Server Functions
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| Backend `adminCreateClinic` & `createStaffUser` (enforces 1 Doctor per clinic, Doctor manages `Reception`/`Assistant`/`Billing`) | **Done** | [`amplify/functions/api-handler/staff.ts`](../amplify/functions/api-handler/staff.ts) |
| Admin Console UI (`/admin/doctors`, `/admin/presets`, `/admin/access` subscription/suspension) | **Missing** | Admin UI is under **Later** in [`docs/PLAN.md`](PLAN.md) (§1.8, §4) |
| CSV Preset Catalogue import + validation + versioned publish | **Missing** | Not implemented |

### §14. Theming, Branding, Responsive UI & Multi-Platform Chrome
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| `VeayosColors` light/dark tokens + `SharedPreferences` persistence + topbar toggle + white-paper PDF | **Done** | [`lib/core/theme/app_theme.dart`](../lib/core/theme/app_theme.dart), [`lib/core/widgets/state_views.dart`](../lib/core/widgets/state_views.dart) |
| Brand logo (`design/veayos-logo.png`), responsive sidebar (`>=900px`) / drawer + bottom nav (`<900px`) | **Done** | [`lib/core/widgets/state_views.dart`](../lib/core/widgets/state_views.dart), [`lib/features/auth/presentation/login_page.dart`](../lib/features/auth/presentation/login_page.dart) |
| Bundled `NotoSans` font, generated launcher icons/splash, web `index.html` dark-flash fix, automated hard-coded color test | **Missing** | Uses default launcher icons and `web/index.html`; no hard-coded color lint test |

### §15. Release Hygiene, Checklists & Handover
| Sub-Item | Status | Proof / Gap |
|---|---|---|
| `kAllowDevTools` release gate & `dev`/`demo`/`prod` flavors + `docs/RELEASE.md` | **Missing** | Single Amplify sandbox config via `amplify_outputs.json` |
| Negative security tests & unit tests | **Done** | [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts), [`test/`](../test/) |

---

## 2. Conflicts Between `docs/DENTAL_PARITY.md` and `docs/PLAN.md`

| # | Area | `docs/DENTAL_PARITY.md` | `docs/PLAN.md` (Current Rules) |
|---|---|---|---|
| **1** | **Auth Method** | Passwordless Phone SMS OTP only (`SignInPage`); password login excluded. | Email + password with forced first-login password change (`NEW_PASSWORD_REQUIRED`); Phone OTP is **Later**. *(Kept Decision)* |
| **2** | **Roles & Doctor Count** | 3 roles (`doctor`, `receptionist` with multi-doctor `assignedDoctorIds`, `veayos_admin`). | 5 roles (`Doctor`, `Reception`, `Assistant`, `Billing`, `Admin`); **exactly 1 `Doctor` per clinic**. *(Kept Decision)* |
| **3** | **Reception Prescriptions** | §1 says Reception has zero access to prescriptions; §9 allows `withoutXray` print. | Reception views & prints only `Finalised` prescriptions without photos via `getPrintablePrescription` + `AuditLog`. *(Kept Decision)* |
| **4** | **Refund Permissions** | §8: Refunds are **Doctor-only** (`Record refund` hidden from receptionists). | `billing.ts` currently allows `Doctor`, `Reception`, and `Billing` to issue refunds. |
| **5** | **Consultation UI** | §5: **Single scrolling page** with 6 cards, debounced autosave, `SingleLineFieldRow`. | §1.4: **5-step wizard** (`Complaint`, `Body pins`, `Diagnosis`, `Medicines`, `Review`). |
| **6** | **Structured Medicines & Snapshots** | §5: Structured dose/unit/frequency/timing/duration + frozen 6 clinician snapshots + `v2+` amendments. | §1.4 & §2: Free-text `medicine` + `doseAndDuration`; `Visit.addenda` instead of `v2+` docs. |
| **7** | **7-Day Signed Print Links** | §12: `"Send link to patient"` mints 7-day signed PDF URLs + `message_log`. | §4: Messaging/reminders are **Later**; S3 photo URLs expire in 5 minutes. |
| **8** | **Letterhead Upload & `MY SETTINGS`** | §10–11: Image letterhead upload/opacity overlay, `doctor_permits`, `doctor_change_log`. | §1.8 & §4: Text letterhead in `Settings` (**Later**); no image letterhead or permits in `PLAN.md`. |
| **9** | **Dashboard & Admin UI** | §2 & §13: 6 Doctor dashboard templates (`consult_focus`, etc.) & Admin portal live. | §4: Both Dashboard (landing on `Queue` instead) and Admin UI are **Later**. |

---

## 3. Questions for You

1. **Refunds (`Conflict #4`)**: Should refunds be **Doctor-only** (like `docs/DENTAL_PARITY.md` §8), or should **Billing** (and/or **Reception**) also be allowed to issue refunds?
2. **Consultation Layout (`Conflict #5`)**: Do you want to keep the **5-step wizard** (`docs/PLAN.md` & `design/reference.html`), or switch to the **single scrolling page** with debounced autosave from `docs/DENTAL_PARITY.md` §5?
3. **Structured Medicines & Frozen Clinician Snapshots (`Conflict #6`)**: Should we add structured medicine fields (`doseAmount`, `unit`, `timesPerDay`, `timing`, `durationDays`) and freeze the 6 clinician/clinic fields onto each `Finalised` visit so future clinic profile edits never alter past prescriptions?
4. **Queue Ownership Enforcement (`§4`)**: Should we persist `queueOwnershipMode` (`reception_led` vs `doctor_led`) on `Clinic` and reject Reception status advancements on the server when `doctor_led` is active?
5. **Account Lockout & `NotoSans` Font (`§1`, `§9`)**: Do you want `AccountSuspendedPage` (for `Clinic`/`Staff` suspension) and bundled `NotoSans` font (for `₹` rupee symbol in PDFs across all 4 platforms) included in the current phase?
6. **Next Scope Priority**: Which **Missing / Later** items from `docs/DENTAL_PARITY.md` (e.g., 6 Doctor Dashboard templates with `consult_focus`, `Print with Clinical Photos` PDF, `idempotencyKey` on `recordPayment`, sequential `P-0001` counter, or Admin Console UI) should we build next?
