# Verification report

Run on 17 December 2026 from the Smart-Family-Grocery-List repository.

## Environment

- macOS arm64, 16 GB RAM and eight CPU cores. Git 2.54.0.
- Flutter stable 3.50.0 with Dart 3.14.0, Java 23.0.2, Gradle 9.5.0 wrapper and Android Gradle Plugin 9.3.1.
- Android Studio 2026.2 was installed. Android toolchain accepted by `flutter doctor -v`. Android SDK platform 37 and build tools 36.0.0 were already installed. No Android device was initially connected. CocoaPods was missing for Apple development. The Android build does not use it.
- Tests used a temporary Android 13 / API 33 arm64 emulator. The existing 800 MB Pixel data partition had insufficient space for the test runner APK. A fresh AVD under the system temporary directory supplied 3 GB without wiping the user's original device.

## Host checks

| Command | Outcome |
| --- | --- |
| `flutter pub get` | Dependencies resolved and locked |
| `dart format .` | Completed |
| `flutter analyze` | No issues |
| `flutter test` | 16 passed |
| `NODE_PATH=/tmp/grocery-pg-test/node_modules node supabase/test.mjs` | Passed against PGlite 0.6.3 with mock Auth |

Host tests cover decimal validation, half-up rounding, discounts, adjusted category allocations, budget and recurrence boundaries, permission rules and merge conflicts. SQLite tests cover schema creation and migration, rollback on stale carts and invalid destinations, one receipt per checkout, item snapshots, reopening the database, period and currency isolation, expense edits, alert deduplication, foreign keys, household boundaries, reassignment, removal and undo. The backup tests exercise preview rollback, invalid data rejection, encrypted round trip and wrong password handling. Sync tests use a failed transport and separate SQLite databases with an in-memory transport for retries, incremental changes, resolution and deletion propagation.

Widget tests cover both themes, one 420 dp wide layout and one 320 dp wide layout at 145% text scale. They exercise the dashboard, list filters, empty state, details, shopping checklist and tab navigation. Emulator screens were also inspected during setup, item entry and checkout.

The PostgreSQL check applies the migration and exercises unaffiliated account denial, retry idempotency, stale cursor rejection, one-time invitation redemption, viewer restrictions, editor permissions, ownership transfer and removal. The test substitutes the Auth schema. It does not authenticate to a hosted Supabase service.

## Android integration

Both cases passed with Wi-Fi and mobile data disabled on the disposable emulator. The command was `flutter test integration_test -d emulator-5560 -r expanded`.

1. Setup → create list → add 1.5 units at an estimated ₹50 → check item in shopping mode → enter actual unit price ₹40, ₹5 discount and ₹2 extra → confirm ₹57. Verified no expense before checkout, receipt and budget after checkout, reports navigation, dark preference, reminder creation, editing and deletion, backup preview and restore, and persistence after closing and reopening SQLite.
2. Registered a weekly local reminder using the Android plugin, inspected the pending request, exercised the reminder payload route and verified that deletion removed the pending request.

During debugging the checkout spinner kept animating under a modal, a test targeted a lazy list row before scrolling, and the emulator keyboard sent the previous composing text during an edit. The final test waits for visible controls and registers Flutter's test keyboard for deterministic editing. This exercises Android SQLite and Flutter navigation. Real keyboard composition is a separate manual check.

## Android packaging

The initial Android build exposed a compile SDK mismatch. The project now targets and compiles against API 37. APK metadata inspection confirmed the application label, `com.smartfamily.grocerylist`, version 1.0.0+1, minimum API 24 and three ABIs (arm64-v8a, armeabi-v7a, x86_64). The manifest has notification, boot, internet and vibration permissions. It does not request broad storage or exact alarm access.

The release APK passed `apksigner verify`. The AAB passed `jarsigner -verify` with the expected self-signed certificate and timestamp warnings. The Android debug certificate was used for local verification. Production upload signing is outstanding.

The following commands succeeded. Paths are relative to the repository root. [SHA-256 checksums](docs/SHA256SUMS) cover the three artifacts.

| Build | Output | Bytes |
| --- | --- | ---: |
| `flutter build apk --debug` | `build/app/outputs/flutter-apk/app-debug.apk` | 220,233,363 |
| `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` | 60,678,383 |
| `flutter build appbundle --release` | `build/app/outputs/bundle/release/app-release.aab` | 59,191,347 |

The standard debug APK was rebuilt after the integration APK. The release APK was installed on the isolated emulator and cold-started offline. A test household and ₹12,000 budget were entered through the release UI. After force-stop and cold restart, the app displayed the same household and budget. See [onboarding](docs/onboarding.png) and [dashboard](docs/home.png). The temporary device was then shut down and its data removed.

## Remaining verification

- Hosted Supabase Auth, deployment-specific permissions, expiring invitations, real two-device collaboration, account deletion and refresh-token behavior.
- Actual notification display, granting and denying OS permission, process termination, device restart, travel across time zones and OEM power restrictions. A registered alarm does not prove delivery.
- Real document providers, external share targets, physical devices, landscape and tablet coverage, TalkBack and high-volume history performance.
- Google Play upload key configuration, distribution testing and review of any production backend before enabling collaboration.

