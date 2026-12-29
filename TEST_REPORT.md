# Verification report

Tested on the supplied Apple silicon Mac with 16 GB RAM, Flutter 3.50.0 stable, Dart 3.14, OpenJDK 23.0.2, Android SDK build tools 36.0.0 and a read-only Android API 35 ARM64 emulator. Android Studio and an Android virtual device were installed. The Android licenses were accepted. The Gradle wrapper supplied Gradle 9.5.0. Flutter Doctor’s CocoaPods warning applies to Apple builds. This project targets Android.

## Executed checks

| Check | Result |
| --- | --- |
| `flutter --version`, `dart --version`, `flutter doctor -v`, `flutter devices`, `java -version`, `adb devices` | Android toolchain available. No physical phone connected. |
| `flutter pub get` | Resolved, lockfile included |
| `dart format .` | Completed |
| `flutter analyze` | No issues found |
| `flutter test -r expanded` | 20 passed, 0 failed |
| `flutter test integration_test -d emulator-5554 -r expanded` | 1 passed, 0 failed in the final run |
| Separate airplane-mode run | Same integration scenario passed with airplane mode enabled and Wi-Fi off. Connectivity restored. |
| PostgreSQL migration and RPC checks | Passed using PGlite 0.6.4 with local test identities |
| `flutter build apk --debug` | Succeeded after integration testing |
| `flutter build apk --release` | Succeeded |
| `flutter build appbundle --release` | Succeeded |
| APK and bundle signature verification | Both APKs verified using apksigner. The bundle verified using jarsigner, with self-signed certificate trust and timestamp warnings. |
| Final release installation | Installed and launched on the emulator. A cold restart retained the test household, list, budget and dark theme. |

The emulator was started without a saved snapshot in read-only mode. Test records belonged to temporary databases and that emulator only. The session was closed after verification.

## Automated coverage

The 13 repository and domain tests cover fixed precision, rounding, validation, calendar rules, schema upgrades, foreign keys, stale edits, category reassignment, currency restrictions, checkout rollback and replay, reopen persistence, receipt snapshots, prior months, alert deduplication, CSV and encrypted backup round trips, invalid archive rejection, atomic restore rollback, role denial and synchronization. The sync double simulates an offline endpoint, a dropped acknowledgement, conflicting purchases and two SQLite databases exchanging edits and tombstones.

Seven widget tests cover dashboard and list rendering, navigation, filters, confirmation, quantity controls and totals, compact layouts in both themes, 1.4× text scaling, a budget link with a specified month, 1024 × 600 navigation and primary-action contrast.

The device scenario creates a household, creates a list, enters an item with quantity 1.5, estimate ₹60 and actual unit price ₹50, checks it in shopping mode, confirms checkout, verifies ₹75 actual spending, reopens SQLite, checks the unit-price snapshot, creates, edits and removes a reminder record, then restores a backup. The test uses an isolated database. Native notification and share interfaces are outside the automated scenario.

The SQL harness verifies direct table denial, non-member isolation, household discovery, one-time invitation use, revision and batch replay checks, viewer denial, editor scope, ownership transfer, removal and deleting a non-owner account. It runs against the actual SQL migration with a local substitute for the authentication schema.

## Emulator observations and corrections

- Inspected [onboarding](docs/screenshots/onboarding.png), [light dashboard](docs/screenshots/home-light.png), [list form](docs/screenshots/create-list.png) and [dark dashboard after restart](docs/screenshots/home-dark.png). These captures contain test data.
- Exercised notification denial and subsequent grant. The denied path retained the reminder and showed explanatory feedback. Android’s alarm service registered, cancelled and re-registered the reminder as it was switched off and on.
- Recorded a test ₹10,000 purchase against a ₹12,000 budget. The dashboard showed ₹2,000 remaining and 83% used. Android displayed the budget warning. Tapping it opened the correct month. The first implementation left Home highlighted, so the route now changes the active branch. A widget regression test verifies the Budget selection.
- The initial debug compile found a nullable file length. The import path now checks known sizes and bounds reads while streaming. An early widget test tapped an offscreen filter. It now scrolls the chip into view. The analyzer and final automated runs are clean.

## Generated outputs

The following paths are relative to `/Users/jatinkumar/Desktop/Apps/Smart-Family-Grocery-List`. The application is version 1.0.0, build 1, minimum SDK 26 and target SDK 36. The release configuration used the Android Debug certificate. These are test builds.

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `build/app/outputs/flutter-apk/app-debug.apk` | 215072439 | `f87547d41d45b8c3969a6d10036f66226d4c5c847d0ead817ce52274289e4a50` |
| `build/app/outputs/flutter-apk/app-release.apk` | 58699395 | `270310ada73abdd5dcc445002562d3a6e03cada1aabd9d79949863fa9886b319` |
| `build/app/outputs/bundle/release/app-release.aab` | 57243535 | `7d8331f04f6d84ef70711fcaae06db1a24d285b28a4af4f22c883ba0e1526917` |

## Remaining verification

No Supabase credentials or live pair of devices were supplied. Verify production authentication, invitation delivery, access removal, two-device convergence, background jobs and reconnection on a staging deployment. Test scheduled alarm delivery after reboot, clock and time-zone transitions, idle periods and manufacturer battery restrictions on physical devices. Exercise document-provider cancellations, large-file restore, Android share targets and TalkBack manually. Run sustained load and upgrade tests using realistic data volumes. Configure a distribution signing key and test the signed bundle on an internal track before publication.

