# VEAYOS Derma ClinicalOS — UI & Design System Specification (`docs/UI.md`)

Reference: `design/dental/` screenshots and `design/reference.html`.
Scope: Shared theme tokens, typography, spacing, navigation shell (`MY SETTINGS` Doctor-only), cards, chips, empty states, snackbars, shimmer loaders, and motion specs.

---

## 1. Non-Negotiable Anti-Regressions (Problems We Do NOT Copy)
1. **No invisible button text:** Every `ElevatedButton`, `OutlinedButton`, and `TextButton` must specify explicit high-contrast `foregroundColor` / `backgroundColor` tokens in both Light and Dark themes (`>= 4.5:1` contrast).
2. **No duplicate top menu:** Do not render a second horizontal navigation bar repeating the sidebar items.
3. **No false completion ticks:** Section chips show a checkmark (`✓`) **only** with real saved data or an explicit `"none"` choice (`noMedicines`, `noFollowUp`).
4. **No letterhead overlap:** Printable A4 PDFs reserve explicit header/margin padding and never overlap clinic letterhead text.
5. **No unbuilt menu items:** Only routes that exist and are permitted for the signed-in Cognito role appear in the sidebar or mobile drawer.

---

## 2. Colour Tokens (`VeayosColors` + `VeayosThemeExtension`)

### Brand & Semantic Accents
| Token | Hex | Usage |
|---|---|---|
| `headerBlue` | `#0A66C2` | Light-mode primary buttons, active sidebar nav pill (both themes), focus border |
| `headerBlueDeep` | `#074C94` | Top bar / pressed primary accent |
| `brandTeal` | `#0E9F8E` | Icons, large accents, dark-mode eyebrow labels |
| `brandTealBright` | `#2DD4BF` | Dark-mode primary button background (paired with `#081220` dark text, `>10:1` contrast) |
| `brandTealDeep` | `#0B6E62` | **Light-mode small text / eyebrow labels / completion ticks** (`>=5.6:1` contrast on light surfaces) |
| `sidebarNavy` | `#0A2E52` | Doctor-only `MY SETTINGS` dark-mode container |
| `kpiGreen` | `#2A6927` (light) / `#4DB848` (dark) | Positive status / paid badges |
| `kpiCyan` | `#0B607D` (light) / `#1BB3E6` (dark) | Info chips / secondary metrics |
| `kpiPurple` | `#783FD6` | Accent badge |
| `kpiCoral` | `#DF4B59` | Errors, allergy banners, overdue/carried-forward balance |

### Light Mode Surfaces & Text
| Token | Hex | Usage |
|---|---|---|
| `lightCanvas` | `#F1F5F9` | Page scaffold background |
| `lightSurface` | `#FFFFFF` | Cards, inputs, dialogs, sidebar |
| `lightSurfaceMuted` | `#F8FAFC` | Table headers, `MY SETTINGS` block (light), shimmer base |
| `lightText` | `#0F2744` | Primary headings & body text |
| `lightTextMuted` | `#475569` | Subtitles, helper text, timestamps |
| `lightBorder` | `#E2E8F0` | 1px card & input borders |
| `lightShimmerHighlight` | `#FFFFFF` | Shimmer sweep highlight |

### Dark Mode Surfaces & Text
| Token | Hex | Usage |
|---|---|---|
| `darkCanvas` | `#081220` | Page scaffold background |
| `darkSurface` | `#0F1D32` | Cards, inputs, dialogs |
| `darkSidebar` | `#0B172A` | Left navigation rail & drawer background |
| `darkSurfaceMuted` | `#162742` | Table headers, shimmer base |
| `darkText` | `#EDF4FC` | Primary headings & body text |
| `darkTextMuted` | `#94A3B8` | Subtitles, helper text, timestamps |
| `darkBorder` | `#1F3554` | 1px card & input borders |
| `darkShimmerHighlight` | `#243B5E` | Shimmer sweep highlight |

---

## 3. Typography & Spacing

### Typography Scale
- **Page Title:** `22px`, `FontWeight.w800`, `-0.3` letter spacing (`headlineSmall`)
- **Card / Section Title:** `16px`, `FontWeight.w800` (`titleMedium`)
- **Eyebrow Label:** `11px`, `FontWeight.w700`, `0.8` letter spacing, uppercase (`brandTealDeep` on light, `brandTealBright` on dark)
- **Body / Input:** `14px`, `FontWeight.w400` (`bodyMedium`)
- **Caption / Helper:** `12px`, `FontWeight.w500` (`bodySmall`, muted text colour)

### Spacing & Radius Grid
- **Base unit:** `4px` (`xs: 4`, `sm: 8`, `md: 12`, `lg: 16`, `xl: 24`)
- **Page padding:** `16px`
- **Card padding:** `16px` (or `20px` on wide forms), `borderRadius: 12px`, `1px` border, `elevation: 0`
- **Input / Button radius:** `8px`, minimum button height `42px`
- **Chip / Pill radius:** `20px` (or `8px` for status tags)

---

## 4. Navigation Shell, Sidebar (`MY SETTINGS`) & Mobile Drawer

- **Breakpoints:**
  - `>= 900px` (Desktop / Tablet landscape): Persistent `240px` left sidebar + main content area (`VeayosShell`).
  - `< 900px` (Phone / Narrow): AppBar with hamburger menu opening a `Drawer` (with the exact same role-filtered items + `MY SETTINGS` + Sign out) and bottom `NavigationBar` for quick switching.
- **Sidebar Structure:**
  1. **Brand Header:** VEAYOS logo inside white `8px` rounded frame, `"VEAYOS"` title, and **Theme selector** (`System` / `Light` / `Dark` cycle or menu).
  2. **Role-Filtered Primary Nav:** Only built Today-scope routes permitted for the Cognito role (`Queue`, `Patients`, `Consultation`, `Photos`, `Records`, `Print Rx`). Active item uses `headerBlue` pill with white text & icon.
  3. **`MY SETTINGS` Block (Doctor-only):** Rendered in `sidebarNavy` (dark) / `lightSurfaceMuted` (light) at the bottom of the sidebar/drawer **only when `user.role == StaffRole.doctor`**. Contains only built Doctor settings actions (e.g., `Clinic & GST Settings` -> `/records` where Doctor edits GSTIN/GST%/UPI), never unbuilt placeholders.
  4. **Account Footer:** Role/name label + `Sign out` outlined button.

---

## 5. Shared UI Components

| Component | File | Behaviour |
|---|---|---|
| `AppCard` | `lib/core/widgets/app_card.dart` | Surface card (`12px` radius, `1px` border, optional eyebrow + title + trailing badge). |
| `VeayosChip` | `lib/core/widgets/veayos_chip.dart` | Status/section pill with optional `✓` icon, semantic tint, and high-contrast label. |
| `EmptyView` | `lib/core/widgets/state_views.dart` | Centered icon in tinted circular badge, bold title, muted message, optional CTA button. |
| `VeayosSnackBar` | `lib/core/widgets/veayos_snackbar.dart` | Floating rounded (`12px`) snackbar with leading icon (`success` green, `error` coral, `info` teal) and readable white text. |
| `ShimmerBox` / `ShimmerList` / `ShimmerCard` | `lib/core/widgets/shimmer_loader.dart` | Animated gradient skeleton placeholders shown **only on first load** (never on autosave or refresh); static muted fill when reduced motion is active. |
| `AnimatedPageEntry` / `AnimatedSection` | `lib/core/widgets/motion.dart` | `StatefulWidget` transitions that play **once on mount** (never replaying while typing or autosaving) and collapse to `Duration.zero` under reduced motion. |

---

## 6. Motion & Reduced-Motion Specification

Every animation checks `MediaQuery.disableAnimationsOf(context)` (and uses `Duration.zero` when `true`):

| Animation | Duration | Curve | Effect |
|---|---|---|---|
| **Page entrance** (`AnimatedPageEntry`) | `220ms` | `Curves.easeOutCubic` | Fade `0 -> 1` + `12px` upward slide |
| **Section / Card entrance** (`AnimatedSection`) | `200ms` | `Curves.easeOut` | Fade `0 -> 1` + `8px` upward slide (optional `40ms * index` stagger, capped at `200ms`) |
| **Chip / Theme / State toggle** | `160ms` | `Curves.easeInOut` | `AnimatedContainer` / `AnimatedSwitcher` |
| **Section jump scroll** | `280ms` | `Curves.easeInOut` | `Scrollable.ensureVisible` |
| **Shimmer sweep** (`ShimmerBox`) | `1200ms` | `Curves.linear` | Repeating left-to-right highlight sweep (disabled -> static fill under reduced motion) |
| **Snackbar entrance** | `200ms` | `Curves.easeOut` | Floating slide/fade |









<!-- Here are the seeded test accounts for Clinic A (password is Veayos#Staff2026! unless you changed it during seeding):

Doctor: doctor.a@veayos.test / Veayos#Staff2026!
Reception: reception.a@veayos.test / Veayos#Staff2026!
Billing: billing.a@veayos.test / Veayos#Staff2026! -->
<!-- ="Veayos#Admin2026!" -->