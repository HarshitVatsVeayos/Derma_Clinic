# VEAYOS Derma ClinicalOS — Parity & Gap Analysis (`docs/GAP.md`)

Re-audited [`docs/DENTAL_PARITY.md`](DENTAL_PARITY.md) against the current codebase (`lib/`, `amplify/`, `test/`, `android/`, `web/`, `docs/`) on `2026-12-29`.
Every **Done** item below cites its proof file and either an automated test or a manual verification step.

**Domain adaptations applied:**
- Dental teeth/findings → **8-mode Dermatology Skin Atlas & Lesion Pins** (`front`, `back`, `face`, `scalp`, `palms_soles`, `nails`, `child_body`, `child_back`)
- Dental X-rays → **Clinical Photos** (`Before`, `After`, `General`)
- `chairside_focus` → **`consult_focus`**
- Phone SMS OTP → **Cognito Email + Password with forced first-login password change** (Phone OTP is Later)
- Multi-doctor receptionists → **Single-clinic staff (`clinicId` from JWT)**; **1 Doctor per clinic**

---

## 1. Parity Checklist (Every Item & Sub-Item)

### §1. Authentication, Access Control & Session Safety
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Email + password login & forced first-login password change | **Done** | [`amplify/auth/resource.ts`](../amplify/auth/resource.ts), [`lib/features/auth/presentation/auth_controller.dart`](../lib/features/auth/presentation/auth_controller.dart), [`lib/features/auth/presentation/login_page.dart`](../lib/features/auth/presentation/login_page.dart). **Test:** `npm run seed` & `npm run test:negative` Cognito sign-in + manual first-login check. |
| Strict server-enforced RBAC (`Doctor`, `Reception`, `Assistant`, `Billing`, `Admin`) | **Done** | [`amplify/functions/shared/auth-context.ts`](../amplify/functions/shared/auth-context.ts), [`lib/core/router/app_router.dart`](../lib/core/router/app_router.dart). **Tests:** [`amplify/tests/negative.test.ts`](../amplify/tests/negative.test.ts) (`51/51` checks), [`test/admin_console_test.dart`](../test/admin_console_test.dart), [`test/dashboard_and_settings_test.dart`](../test/dashboard_and_settings_test.dart), [`test/ui_design_test.dart`](../test/ui_design_test.dart). |
| 15-minute idle auto sign-out | **Done** | [`lib/core/session/idle_logout_wrapper.dart`](../lib/core/session/idle_logout_wrapper.dart). **Manual check:** leave app idle 15 min -> signs out to `/login`. |
| Unregistered / Suspended lockout screens (`NotRegisteredPage`, `AccountSuspendedPage`) | **Done** | [`lib/features/auth/presentation/lockout_pages.dart`](../lib/features/auth/presentation/lockout_pages.dart), [`lib/core/router/app_router.dart`](../lib/core/router/app_router.dart), [`lib/features/auth/presentation/auth_controller.dart`](../lib/features/auth/presentation/auth_controller.dart). **Test:** [`test/patients_queue_test.dart`](../test/patients_queue_test.dart) (`Appointment.displayName` & lockout state checks) + manual suspended login check. |

### §2. Doctor Analytics Dashboard
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Doctor-only gate on dashboard & revenue queries | **Done** | [`amplify/functions/api-handler/dashboard.ts`](../amplify/functions/api-handler/dashboard.ts), [`app_router.dart`](../lib/core/router/app_router.dart). **Tests:** [`negative.test.ts`](../amplify/tests/negative.test.ts) (Reception/Billing rejected), [`test/dashboard_and_settings_test.dart`](../test/dashboard_and_settings_test.dart). |
| Pure metrics engine (IST `Weekly`/`Monthly`/`Quarterly`, `null` future vs `0`, integer paise net revenue) | **Done** | [`lib/features/dashboard/domain/dashboard_metrics_engine.dart`](../lib/features/dashboard/domain/dashboard_metrics_engine.dart), [`dashboard.ts`](../amplify/functions/api-handler/dashboard.ts). **Test:** [`test/dashboard_and_settings_test.dart`](../test/dashboard_and_settings_test.dart). |
| Interactive drill-down charts (`fl_chart`) | **Done** | [`lib/features/dashboard/presentation/dashboard_widgets.dart`](../lib/features/dashboard/presentation/dashboard_widgets.dart). **Manual check:** tap chart point/bar or bucket chip on `/dashboard` to open visit/receipt drill-down. |
| 6 switchable templates (`practice_overview`, `front_desk_handoff`, `consult_focus`, `collections_desk`, `quarterly_review`, `compact_day_list`) + persisted picker | **Done** | [`lib/features/dashboard/presentation/dashboard_layouts.dart`](../lib/features/dashboard/presentation/dashboard_layouts.dart), [`lib/features/dashboard/presentation/dashboard_page.dart`](../lib/features/dashboard/presentation/dashboard_page.dart). **Tests:** [`test/dashboard_and_settings_test.dart`](../test/dashboard_and_settings_test.dart) (renders all 6 templates), [`negative.test.ts`](../amplify/tests/negative.test.ts) (`setDashboardTemplate`). |
| Dev-only `/doctor/dashboard-gallery` route | **Partial** | Replaced by the **Layout** picker dialog directly on `/dashboard`; no separate gallery route. |

### §3. Patient Registration, Directory & Clinical History
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Patient intake, duplicate check, save & add to queue | **Done** | [`lib/features/patients/presentation/patients_page.dart`](../lib/features/patients/presentation/patients_page.dart), [`amplify/functions/api-handler/patients.ts`](../amplify/functions/api-handler/patients.ts). **Test:** [`test/patients_queue_test.dart`](../test/patients_queue_test.dart). |
| Sequential `P-0001` atomic counter | **Done** | [`patients.ts`](../amplify/functions/api-handler/patients.ts). **Tests:** [`negative.test.ts`](../amplify/tests/negative.test.ts), [`test/patients_queue_test.dart`](../test/patients_queue_test.dart). |
| Adult (`years`) + Child (`years` + `0–11 months`) age intake & `"Age at last visit"` | **Done** | [`lib/features/patients/domain/patient.dart`](../lib/features/patients/domain/patient.dart), [`patients_page.dart`](../lib/features/patients/presentation/patients_page.dart). **Tests:** [`test/patients_queue_test.dart`](../test/patients_queue_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |
| Optional phone & residential address | **Done** | [`amplify/data/resource.ts`](../amplify/data/resource.ts) (`Patient.address`), [`patients_page.dart`](../lib/features/patients/presentation/patients_page.dart). **Manual check:** register patient without mobile/address. |
| Directory search, pagination & Doctor-only clinical timeline | **Done** | [`lib/features/patients/presentation/patient_profile_page.dart`](../lib/features/patients/presentation/patient_profile_page.dart), [`amplify/functions/api-handler/clinical_queries.ts`](../amplify/functions/api-handler/clinical_queries.ts). **Test:** [`negative.test.ts`](../amplify/tests/negative.test.ts) (timeline dedup). |

### §4. Daily Visit Queue & Queue Ownership Modes
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Idempotent conditional check-in & atomic IST daily token counter | **Done** | [`amplify/functions/api-handler/queue.ts`](../amplify/functions/api-handler/queue.ts) (`nextDailyToken`, `listQueue` full-day scan). **Tests:** [`negative.test.ts`](../amplify/tests/negative.test.ts) (concurrent check-in tokens unique & sorted), [`test/patients_queue_test.dart`](../test/patients_queue_test.dart). |
| Queue progression (`Waiting` ↔ `InConsultation` ↔ `Done` + `Reopen`), appointments & server-enforced `ReceptionLed`/`DoctorLed` | **Done** | [`lib/features/queue/presentation/queue_page.dart`](../lib/features/queue/presentation/queue_page.dart), [`queue.ts`](../amplify/functions/api-handler/queue.ts), [`appointments.ts`](../amplify/functions/api-handler/appointments.ts). **Test:** [`negative.test.ts`](../amplify/tests/negative.test.ts). |

### §5. Single-Page Consultation & Prescriptions
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Single scrolling `ConsultationPage` with 6 ordered cards, sticky header/footer, debounced autosave (never writes payments), `SingleLineFieldRow` | **Done** | [`lib/features/consultation/presentation/consultation_page.dart`](../lib/features/consultation/presentation/consultation_page.dart), [`lib/core/widgets/single_line_field_row.dart`](../lib/core/widgets/single_line_field_row.dart). **Test:** [`test/consultation_test.dart`](../test/consultation_test.dart) + manual check. |
| Structured medicines (`doseAmount`, `doseUnit`, `timesPerDay`, `timing`, `durationDays`) + explicit `noMedicines` & `noFollowUp` | **Done** | [`lib/features/consultation/domain/consultation_models.dart`](../lib/features/consultation/domain/consultation_models.dart), [`consultation_medicines_card.dart`](../lib/features/consultation/presentation/cards/consultation_medicines_card.dart), [`consultation_followup_card.dart`](../lib/features/consultation/presentation/cards/consultation_followup_card.dart). **Test:** [`negative.test.ts`](../amplify/tests/negative.test.ts). |
| Immutable `Finalised` visits, `v2+` amendments (pin copy, single open draft), 6 frozen clinician snapshots | **Done** | [`amplify/functions/api-handler/clinical_amendments.ts`](../amplify/functions/api-handler/clinical_amendments.ts), [`consultation_summary_card.dart`](../lib/features/consultation/presentation/cards/consultation_summary_card.dart). **Test:** [`negative.test.ts`](../amplify/tests/negative.test.ts). |
| `createCustomMedicinePreset` (save custom medicine directly into clinic presets from Consultation) | **Missing** | Clinic presets are managed by Admin in `/admin/presets`; custom medicines in Consultation apply to that visit only. |
| Admin SDK snapshot backfill script | **N/A** | Intentionally omitted (fake test data only). |

### §6. Skin Atlas & Lesion Pins (Adapted from 20 Dental Tooth Pickers)
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| 8 realistic 2D `AtlasMode`s (`front`, `back`, `face`, `scalp`, `palms_soles`, `nails`, `child_body`, `child_back`) sharing `LesionPinController` + clinic adult/child defaults | **Done** | [`lib/features/consultation/domain/lesion_pin_controller.dart`](../lib/features/consultation/domain/lesion_pin_controller.dart), [`atlas_body_painters.dart`](../lib/features/consultation/presentation/atlas_body_painters.dart), [`atlas_painters.dart`](../lib/features/consultation/presentation/atlas_painters.dart), [`body_map_widget.dart`](../lib/features/consultation/presentation/body_map_widget.dart). **Tests:** [`test/atlas_modes_test.dart`](../test/atlas_modes_test.dart), [`test/pin_coordinates_test.dart`](../test/pin_coordinates_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |
| Standalone `Region list` chip mode & live BSA % readout | **Partial** | `PinCoordinates.zoneForPoint` maps anatomical zones automatically and `Visit.bsaPercent` exists, but no standalone region-chip UI is rendered. |
| 3D WebGL atlas | **Later** | 2D realistic atlas complete; 3D deferred. |

### §7. Clinical Photos & Inbox (Adapted from X-Rays)
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Private S3 bucket (`BLOCK_ALL`), 5-min presigned URLs, server consent gate, EXIF/GPS stripping, inline Section 2 multi-photo upload (`Before`/`After`/`General`), `/photos` Before/After comparison | **Done** | [`amplify/backend.ts`](../amplify/backend.ts), [`amplify/functions/photo-presign/handler.ts`](../amplify/functions/photo-presign/handler.ts), [`consultation_photos_card.dart`](../lib/features/consultation/presentation/cards/consultation_photos_card.dart), [`photos_page.dart`](../lib/features/photos/presentation/photos_page.dart). **Tests:** [`test/pin_coordinates_test.dart`](../test/pin_coordinates_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |
| Workstation mapped folder & cross-device `doctor_inbox` + retry failed upload queue | **Missing** | Uses direct Camera / File upload inline in Consultation and on `/photos`. |

### §8. Treatment Plan, Multi-Visit Ledger & Billing
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Integer paise accounting, multi-visit carried-forward balance, `idempotencyKey` atomic transactions, Doctor-only refunds | **Done** | [`amplify/functions/api-handler/billing.ts`](../amplify/functions/api-handler/billing.ts), [`lib/features/records/domain/billing_models.dart`](../lib/features/records/domain/billing_models.dart), [`consultation_billing_card.dart`](../lib/features/consultation/presentation/cards/consultation_billing_card.dart). **Tests:** [`test/money_calculations_test.dart`](../test/money_calculations_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |
| Long-lived `ProcedureLine` & per-line `PaymentAllocation` snapshots | **Missing** | Uses `Bill` + `Payment` records rather than separate `ProcedureLine` / `PaymentAllocation` tables. |

### §9. A4 PDF Printing & Bills
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Separated `withoutPhotos` (`prints/`) vs Doctor-only `withPhotos` (`prints_clinical/` with grouped `Before`/`After`/`General` photo appendix), unchanged reprints, bundled `NotoSans` (`₹`), GST Tax Invoice PDF | **Done** | [`amplify/functions/api-handler/printing.ts`](../amplify/functions/api-handler/printing.ts), [`lib/features/records/data/pdf_generator.dart`](../lib/features/records/data/pdf_generator.dart), [`lib/features/records/presentation/print_rx_page.dart`](../lib/features/records/presentation/print_rx_page.dart). **Tests:** [`test/pdf_letterhead_test.dart`](../test/pdf_letterhead_test.dart), [`test/money_calculations_test.dart`](../test/money_calculations_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |

### §10. Clinic Letterhead Upload & Comparison
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Upload PNG/JPG (<= 5 MB), versioned templates, editable A4 mm margins, persisted overlay opacity preview (`previewOpacity`), Doctor approval | **Done** | [`amplify/functions/api-handler/letterhead.ts`](../amplify/functions/api-handler/letterhead.ts), [`lib/features/letterhead/presentation/letterhead_page.dart`](../lib/features/letterhead/presentation/letterhead_page.dart). **Tests:** [`test/pdf_letterhead_test.dart`](../test/pdf_letterhead_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts) + manual check. |

### §11. Doctor Self-Service Settings (`MY SETTINGS`)
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| Profile & Clinic (diff review & `DoctorChangeLog`), Permits (soft delete & expiry badges), Login & Security (`updatePassword` + Cognito TOTP MFA) | **Done** | [`amplify/functions/api-handler/doctor_settings.ts`](../amplify/functions/api-handler/doctor_settings.ts), [`profile_settings_page.dart`](../lib/features/doctor_settings/presentation/profile_settings_page.dart), [`permits_settings_page.dart`](../lib/features/doctor_settings/presentation/permits_settings_page.dart), [`security_settings_page.dart`](../lib/features/doctor_settings/presentation/security_settings_page.dart). **Tests:** [`test/dashboard_and_settings_test.dart`](../test/dashboard_and_settings_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |

### §12. Outbound Patient Link Messaging
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| 7-day signed URLs scoped strictly to `prints/` + `MessageLog` + stub sender | **Done** | [`printing.ts`](../amplify/functions/api-handler/printing.ts), [`print_rx_page.dart`](../lib/features/records/presentation/print_rx_page.dart). **Test:** [`negative.test.ts`](../amplify/tests/negative.test.ts). Real WhatsApp/SMS carrier dispatch awaits credentials. |

### §13. VEAYOS Employee Admin Console
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| `/admin/onboard` (2-doctor session onboarding, single-clinic staff, welcome stub), `/admin/presets` (CSV duplicate code/name blocking, versioned active-only publish, Adult/Child Atlas defaults), `/admin/access` (Suspend/Reactivate + global sign-out, email recovery, masked `AdminAuditLog`), zero PHI | **Done** | [`amplify/functions/api-handler/admin_console.ts`](../amplify/functions/api-handler/admin_console.ts), [`admin_onboard_page.dart`](../lib/features/admin/presentation/admin_onboard_page.dart), [`admin_presets_page.dart`](../lib/features/admin/presentation/admin_presets_page.dart), [`admin_access_page.dart`](../lib/features/admin/presentation/admin_access_page.dart). **Tests:** [`test/admin_console_test.dart`](../test/admin_console_test.dart), [`negative.test.ts`](../amplify/tests/negative.test.ts). |

### §14. Theming, Branding, Responsive UI & Multi-Platform Chrome
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| `VeayosColors`, WCAG AA 4.5:1 contrast + raw color lint, `WhitePaperPreview` in dark mode, `VeayosSnackBar`, `ShimmerList`, Web dark-flash fix, Web & Android icons + Android splash | **Done** | [`lib/core/theme/app_theme.dart`](../lib/core/theme/app_theme.dart), [`white_paper_preview.dart`](../lib/core/widgets/white_paper_preview.dart), [`veayos_snackbar.dart`](../lib/core/widgets/veayos_snackbar.dart), [`web/index.html`](../web/index.html), [`android/app/src/main/res/`](../android/app/src/main/res/). **Tests:** [`test/ui_design_test.dart`](../test/ui_design_test.dart), [`test/parity_item11_test.dart`](../test/parity_item11_test.dart). |
| iOS / macOS / Windows native icon & splash assets | **Partial** | Web & Android assets generated from `design/veayos-logo.png`; iOS/macOS/Windows still use default Flutter icons. |

### §15. Release Hygiene, Checklists & Handover
| Sub-Item | Status | Proof & Test / Manual Check |
|---|---|---|
| `AppFlavor` (`dev`/`demo`/`prod`), `kAllowDevTools` release gate, Android `productFlavors`, `docs/RELEASE.md` | **Done** | [`lib/core/config/app_flavor.dart`](../lib/core/config/app_flavor.dart), [`android/app/build.gradle.kts`](../android/app/build.gradle.kts), [`docs/RELEASE.md`](RELEASE.md). **Test:** [`test/parity_item11_test.dart`](../test/parity_item11_test.dart). |
| `docs/AWS_MIGRATION.md` / `docs/openapi.yaml` | **N/A** | Derma is already built directly on AWS Amplify Gen 2 + DynamoDB + S3 + Cognito. |

---

## 2. Remaining Gaps (What Is Still Missing or Partial)

1. **Doctor `createCustomMedicinePreset` (§5 — Missing):** Custom medicines entered in Consultation are saved on that visit only; clinic-wide presets are published via Admin `/admin/presets`.
2. **Workstation Mapped Folder & Cross-Device `doctor_inbox` (§7 — Missing):** Photos are uploaded inline via Camera / File picker only.
3. **`ProcedureLine` & `PaymentAllocation` split (§8 — Missing):** Billing uses `Bill` + `Payment` records rather than separate per-line allocation tables.
4. **Standalone Region-Chip Mode & BSA % UI (§6 — Partial)** and **3D WebGL Atlas (§6 — Later)**.
5. **iOS / macOS / Windows native launcher icons (§14 — Partial)** and **Dev-only `/doctor/dashboard-gallery` route (§2 — Partial)**.
6. **Real WhatsApp / TRAI DLT SMS carrier dispatch (§12 — Stubbed):** 7-day links & `MessageLog` work; external carrier API awaits credentials.
