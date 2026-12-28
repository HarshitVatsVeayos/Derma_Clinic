# VEAYOS Derma ClinicalOS — Build, Flavors & Release Checklist

## 1. Flavors (`dev`, `demo`, `prod`) & Dev Tools Gate

- **Compile-time flavor:** `--dart-define=APP_FLAVOR=dev|demo|prod` (configured in `lib/core/config/app_flavor.dart`).
- **Release gate:** `kAllowDevTools` is `kDebugMode && bool.fromEnvironment('SHOW_DEV_TOOLS', defaultValue: false)`, and `AppConfig.allowDevTools` is additionally gated on `!AppConfig.isProd`. Release builds **never** include dev tools or seeders.

### Build Commands
```powershell
# Web (Prod)
flutter build web --release --dart-define=APP_FLAVOR=prod

# Android APK / AppBundle by flavor
flutter build apk --release --flavor dev --dart-define=APP_FLAVOR=dev
flutter build apk --release --flavor demo --dart-define=APP_FLAVOR=demo
flutter build appbundle --release --flavor prod --dart-define=APP_FLAVOR=prod

# Windows / macOS
flutter build windows --release --dart-define=APP_FLAVOR=prod
flutter build macos --release --dart-define=APP_FLAVOR=prod
```

## 2. Android Release Signing Template

Create `android/key.properties` (never commit to Git):
```properties
storePassword=<keystore-password>
keyPassword=<key-password>
keyAlias=veayos
storeFile=../veayos-release.jks
```

## 3. Pre-Release Verification Checklist

1. **Automated Gates:**
   - `dart format lib test` (0 unformatted files)
   - `flutter analyze` (`No issues found!`)
   - `flutter test` (all unit & widget tests pass, including WCAG AA 4.5:1 contrast & hard-coded color lint)
   - `$env:AWS_PROFILE="veayos"; $env:SEED_ADMIN_PASSWORD=...; $env:SEED_STAFF_PASSWORD=...; npm run test:negative` (`51/51` backend security checks pass)
2. **Theme, White-Paper & Chrome:**
   - Toggle `System -> Light -> Dark` in sidebar; verify `web/index.html` shows no white flash in Dark Mode.
   - Open **Print Rx** in Dark Mode and confirm `WhitePaperPreview` renders crisp white paper with dark ink.
3. **RBAC & Security:**
   - Confirm `Admin` lands on `/admin/onboard` and cannot access patient/clinical routes.
   - Confirm `Reception` prints only `Finalised` prescriptions (`withoutPhotos`), `Billing` sees no diagnosis/Rx, and `Doctor` owns `/dashboard`, `Consultation`, and `MY SETTINGS`.
