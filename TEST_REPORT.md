# Verification report

Tested on the supplied Apple silicon Mac with 16 GB RAM, Flutter 3.50.0 stable, Dart 3.14, OpenJDK 23.0.2, Android SDK build tools 36.0.0 and a read-only Android API 35 ARM64 emulator. Android Studio and an Android virtual device were installed. The Android licenses were accepted. The Gradle wrapper supplied Gradle 9.5.0. Flutter Doctor’s CocoaPods warning applies to Apple builds. This project targets Android.

## Executed checks

| Check | Result |
| --- | --- |
| `flutter --version`, `dart --version`, `flutter doctor -v`, `flutter devices`, `java -version`, `adb devices` | Android toolchain available. No physical phone connected. |
| `flutter pub get` | Resolved, lockfile included |
| `dart format .` | Completed |
| `flutter analyze` | No issues found |
| `flutter test -r expanded` | 22 passed, 0 failed |
| `flutter test integration_test -d emulator-5554 -r expanded` | 1 passed, 0 failed in the final run |
| Separate airplane-mode run | Same integration scenario passed with airplane mode enabled and Wi-Fi off. Connectivity restored. |
| PostgreSQL migration and RPC checks | Passed using PGlite 0.6.4 with local test identities |
| Paired Android emulators with local Supabase | Auth, Realtime, offline persistence, conflict resolution and role checks passed |
| `flutter build apk --debug` | Succeeded after integration testing |
| `flutter build apk --release` | Succeeded |
| `flutter build appbundle --release` | Succeeded |
| APK and bundle signature verification | Both APKs verified using apksigner. The bundle verified using jarsigner, with self-signed certificate trust and timestamp warnings. |
| Final release installation | Installed and launched on the emulator. A cold restart retained the test household, list, budget and dark theme. |

The emulator was started without a saved snapshot in read-only mode. Test records belonged to temporary databases and that emulator only. The session was closed after verification.

## Live Supabase verification on two Android emulators

The automated scenario ran on two simultaneous, read-only Android API 35 ARM64 emulators, `emulator-5554` and `emulator-5556`. The backend was an isolated local Supabase CLI 3.8.0 project on the Mac with PostgreSQL, Auth, PostgREST and Realtime. The app used the public client key. Each emulator had its own Android secure storage, signed-in user and SQLite database. The separate development project contains no QA accounts from this run.

The [driver](tool/test_sync_pair.py) sends actions to a [debug-only entry point](tool/sync_device.dart) over ADB. It calls the regular account, repository and sync code and compares database snapshots, revision cursors and pending counts. Foreground delivery uses the app's lifecycle and subscription logic. Other steps explicitly initiate sync to control the order of operations. These are device-level service tests. They do not tap through every screen.

| Scenario | Observed result |
| --- | --- |
| Authentication and invitations | Two distinct email sign-ups, local sign-outs and password sign-ins succeeded. Pulling before joining and reusing a one-time code were rejected. |
| Viewer | Joined and read shared data. The app rejected edits and the server independently denied a direct write and an invitation request. |
| Editor and owner | The owner promoted the member. The editor added Rice and both devices showed it. The server denied editor changes to budgets and invitations. |
| Airplane mode | With Wi-Fi off, the member changed Milk from 1 L to 2.5 L. The network request failed, one change stayed queued and the quantity and queue survived a process restart. |
| Reconnection | The owner added the note “Low fat” while the member was offline. Both devices retained the note and 2.5 L after reconnecting. |
| Same field | Competing prices of ₹60 and ₹63 required a decision. Choosing the member's local version left both devices at ₹60. |
| Financial conflict | The same receipt changed to ₹19.50 and ₹21. Choosing the server version left one ₹21 receipt, including after another sync. |
| Realtime | Both clients subscribed to household revisions and the owner received a WebSocket event. A foreground note change propagated in 1.5 seconds on the first Realtime run and 1.7 seconds on the final run without a manual sync. An earlier polling-only run took 47.1 seconds. These are individual observations. |
| Demotion while offline | The editor saved a note while disconnected and the owner changed their role to viewer. On reconnect the note remained queued and the owner's copy was unchanged. A direct write was denied. Restoring editor access allowed the queued note to reach both devices. |
| Deletion and removal | Removing Rice propagated. After membership removal the server denied reads and writes. The local linked copy became read-only and stayed locked after a restart. |

The SQL harness also checks that a member can read the relevant revision, unrelated or removed accounts see no revision rows, and a client cannot write revision signals directly. The development backend returned HTTP 200 for Auth health and REST discovery and HTTP 401 for anonymous revision reads. See [setup and reproduction steps](SYNC_SETUP.md).

Moving the working folder interrupted an intermediate build and paired run. Once the folder was back at the original path, both services restarted, the full ten-check scenario passed and the regular emulator APK installed and cold-launched to onboarding. Both emulators had airplane mode off at cleanup. The QA backend and temporary emulators were stopped.

## Automated coverage

The 15 repository and domain tests cover fixed precision, rounding, validation, calendar rules, schema upgrades, foreign keys, stale edits, category reassignment, currency restrictions, checkout rollback and replay, reopen persistence, receipt snapshots, prior months, alert deduplication, CSV and encrypted backup round trips, invalid archive rejection, atomic restore rollback, role denial and synchronization. The sync double simulates an offline endpoint, a dropped acknowledgement, conflicting purchases and two SQLite databases exchanging edits and tombstones. Regression tests cover retaining offline edits after removal and recovering a rejected in-flight batch after a downgrade.

Seven widget tests cover dashboard and list rendering, navigation, filters, confirmation, quantity controls and totals, compact layouts in both themes, 1.4× text scaling, a budget link with a specified month, 1024 × 600 navigation and primary-action contrast.

The device scenario creates a household, creates a list, enters an item with quantity 1.5, estimate ₹60 and actual unit price ₹50, checks it in shopping mode, confirms checkout, verifies ₹75 actual spending, reopens SQLite, checks the unit-price snapshot, creates, edits and removes a reminder record, then restores a backup. The test uses an isolated database. Native notification and share interfaces are outside the automated scenario.

The SQL harness verifies direct table denial, non-member isolation, household discovery, one-time invitation use, revision and batch replay checks, viewer denial, editor scope, ownership transfer, removal and deleting a non-owner account. It runs against the actual SQL migration with a local substitute for the authentication schema.

## Emulator observations and corrections

- Inspected [onboarding](docs/screenshots/onboarding.png), [light dashboard](docs/screenshots/home-light.png), [list form](docs/screenshots/create-list.png) and [dark dashboard after restart](docs/screenshots/home-dark.png). These captures contain test data.
- Exercised notification denial and subsequent grant. The denied path retained the reminder and showed explanatory feedback. Android’s alarm service registered, cancelled and re-registered the reminder as it was switched off and on.
- Recorded a test ₹10,000 purchase against a ₹12,000 budget. The dashboard showed ₹2,000 remaining and 83% used. Android displayed the budget warning. Tapping it opened the correct month. The first implementation left Home highlighted, so the route now changes the active branch. A widget regression test verifies the Budget selection.
- The initial debug compile found a nullable file length. The import path now checks known sizes and bounds reads while streaming. An early widget test tapped an offscreen filter. It now scrolls the chip into view. The analyzer and final automated runs are clean.

## Generated outputs

The following paths are relative to `/Users/jatinkumar/Desktop/Apps/Smart-Family-Grocery-List`. The application is version 1.0.0, build 1, minimum SDK 26 and target SDK 36. These are debug-signed test builds. The release APK and bundle are from the earlier offline build, before the Realtime changes. Both updated debug APKs passed signature verification, use the regular application ID and exclude the test driver. Only the emulator APK includes the locally generated public client configuration. The local server's service-role key, secret key and database URL were absent from the compiled Flutter code in both APKs.

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `build/sync-demo/app-supabase-emulator.apk` | 215536758 | `2da1427ade91955a421d489d72328270b47b1cb9599c69e8bcc7d546671e15f5` |
| `build/app/outputs/flutter-apk/app-debug.apk` | 215535615 | `4eca4643d7813eca746786aac9ee6127b786a8b2e97026ddfd8dd2964a4f05c4` |
| `build/app/outputs/flutter-apk/app-release.apk` | 58699395 | `270310ada73abdd5dcc445002562d3a6e03cada1aabd9d79949863fa9886b319` |
| `build/app/outputs/bundle/release/app-release.aab` | 57243535 | `7d8331f04f6d84ef70711fcaae06db1a24d285b28a4af4f22c883ba0e1526917` |

## Remaining verification

Hosted Supabase deployment requires a staging project and authorized access. Repeat the paired checks with hosted authentication, email confirmation, token expiry and background jobs. Test scheduled alarm delivery after reboot, clock and time-zone transitions, idle periods and manufacturer battery restrictions on physical devices. Exercise document-provider cancellations, large-file restore, Android share targets and TalkBack manually. Run sustained load and upgrade tests using realistic data volumes. Configure a distribution signing key and test the signed bundle on an internal track before publication.

