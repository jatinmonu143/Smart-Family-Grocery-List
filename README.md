# Smart Family Grocery List

A Flutter Android app for planning household shopping and tracking actual spend. Local setup works offline and does not require an account. The application ID is `com.smartfamily.grocerylist`, version 1.0.0+1. The included build configuration uses Android API 24 minimum and API 37 compile and target levels.

<img src="docs/onboarding.png" width="245" alt="Onboarding with grocery basket illustration"> <img src="docs/home.png" width="245" alt="Home with monthly budget and shopping shortcuts">

Screenshots are from the release APK using a disposable test household.

## Start using it

1. Start the app, skip or read the introduction, then enter a name, household and preferred currency. INR is the default. A monthly budget is optional.
2. Create a list. Add items with quantities, units, categories and estimated prices. Add local profiles under Family to assign shopping and attribute purchases.
3. Start Shopping, check items and record actual prices. Review discounts, charges, store, date, payer and pending groceries. Confirm once. Checked items alone never count as spending.
4. Visit Budget to review spending, add independent expenses, recreate previous purchases and open reports. Select a month and reporting currency. Lists and receipts keep their original currency.
5. Use More for appearance, categories, reminders, backup, CSV exchange, settings and help.

## Build and run

Tested on macOS arm64 with Flutter stable 3.50.0, Dart 3.14.0, JDK 23.0.2, Android platform 37, build tools 36.0.0, Gradle wrapper 9.5.0 and Android Gradle Plugin 9.3.1. The Android project uses Java 17 bytecode and core library desugaring. Install the Android SDK, platform tools and an emulator image or connect a USB-debugging device. Android Studio is optional for the command-line workflow.

```sh
flutter doctor -v
flutter devices
flutter pub get
flutter run -d <android-device-id>
```

For a prebuilt APK, use `adb install -r build/app/outputs/flutter-apk/app-release.apk` on a compatible test device. Check the signing identity before replacing any existing installation. An AAB is intended for distribution tooling.

## Features and architecture

- Multi-household setup, dashboard, planned trips, list search and filters, archive and restore, duplication, readable share copies and CSV.
- Category grouping, item editing, quantity controls, favorites, recent and frequent suggestions, assignment, bulk moves and deletion, undo, shopping mode and reviewed checkout.
- Fixed-precision amounts and quantities, monthly budgets, threshold warnings, independent expenses, immutable checkout line snapshots, receipt sharing and history recreation.
- Spending trend, category donut, per-person and store comparisons, daily average, prior month comparison and accessible text summaries.
- Calendar, local reminders, notification center, device preferences, light, dark and system themes. Optional authenticated Supabase collaboration.
- Versioned backup and restore, optional password encryption, preview and a private safety copy before replacement.

| Location | Responsibility |
| --- | --- |
| `lib/main.dart` | Start Flutter, open SQLite, load the selected household, inject Riverpod store |
| `lib/app/app.dart` | Material 3 themes, GoRouter, indexed tab navigation, lifecycle and service wiring |
| `lib/core/domain.dart` | Amount parsing, quantity math, reporting rules, permissions and recurrence |
| `lib/core/database/` | Versioned SQLite schema, repository, transaction writer and outbox |
| `lib/core/services/` | Android local notification scheduling and budget alerts |
| `lib/core/widgets/` | Reusable forms, fields, cards, filters and navigation helpers |
| `lib/features/` | Screens grouped by workflow, sync transport and backup codec |
| `assets/` | Bundled grocery art from the provided Stitch exports |
| `supabase/` | Optional SQL migration and local protocol test |
| `test/`, `integration_test/` | Host and Android verification |

SQLite is the local source of truth. The Riverpod-provided repository publishes household data after commits. Screens read cached rows and derived values. A failed upload leaves data and pending operations on the device. See [database schema and migration rules](DATABASE_SCHEMA.md), [backend setup and recovery](SYNC_SETUP.md) and [UI components](UI_COMPONENTS.md).

## Packages

`flutter_riverpod` handles injection and change subscriptions. `go_router` manages route stacks. `material_ui` provides Material components. `sqflite` provides local storage. `uuid` supplies record identities. `intl` formats dates and currency. `flutter_local_notifications`, `timezone` and `flutter_timezone` schedule Android alerts. `wakelock_plus` supports the shopping screen preference. `file_picker`, `path_provider`, `share_plus` and `csv` handle files and sharing. `cryptography` protects password-enabled exports. `http` and `flutter_secure_storage` support optional account sessions. Charts use Flutter painting and layout primitives. Tests use Flutter's test SDKs and SQLite FFI. Package versions are pinned by `pubspec.lock`.

## Notifications and privacy

Shopping alerts are inexact. Android notification permission is requested in context when enabling alerts or saving an enabled reminder. Manifest receivers handle scheduled alarms, restart and app replacement. Launch and resume reconcile wall-clock schedules after a time-zone change. Monthly reminders skip dates absent from a month. A closed app may experience delays from power management, OEM restrictions or force stop. Open it again after a force stop. Budget checks use the active household's current month and currency and deduplicate by period and threshold. Remote push is not configured.

SQLite and the in-app restore safety file are unencrypted in private app storage. Android automatic backup is disabled. Credentials use secure storage and are excluded from exports. Exported backup files contain personal shopping information. An optional password enables PBKDF2-HMAC-SHA256 with a random salt and 600,000 iterations plus AES-256-GCM. A lost password cannot be recovered. Keep backup files private. No ad or tracking SDKs are included.

CSV import expects UTF-8 with the exact header below. Prices are per unit, using a decimal point. Use existing category names, a single supported currency, up to three quantity decimals and two price decimals. The app previews the first rows, validates the entire file and creates a new list atomically. The file picker accepts files below 30 MB. Use a list export as a template.

```csv
name,quantity,unit,price,category,currency
```

## Test and package

```sh
dart format .
flutter analyze
flutter test
flutter test integration_test -d <android-device-id>
flutter build apk --debug
flutter build apk --release
flutter build appbundle --release
```

Use a disposable device for integration tests because the test runner installs its own APK and exercises the app's notification queue. Rebuild the standard debug APK after integration testing. See [test results](TEST_REPORT.md) for the actual run and remaining checks.

## Signing

For development, Gradle uses the local Android debug key when `android/key.properties` is absent. This also applies to the supplied release-mode builds. **Do not submit those artifacts to Google Play.** Generate and securely back up an upload key outside the repository. For example, run the following interactively to avoid putting passwords in shell history.

```sh
keytool -genkeypair -keystore "$HOME/grocery-upload.jks" -alias upload -keyalg RSA -keysize 3072 -validity 10000
```

Create the ignored file `android/key.properties` on the build machine or provision it from protected CI secrets.

```properties
storeFile=/absolute/private/path/grocery-upload.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=upload
keyPassword=YOUR_KEY_PASSWORD
```

Rebuild the release APK and bundle, check their signing certificates against the intended upload identity and increment the build number in `pubspec.yaml` before distribution.

## Limitations

The supplied artifacts use local mode. A separate configured backend and live testing are required for remote accounts and collaboration. Live updates use foreground polling and resume sync. Shared data stays locally accessible after sign-out. Full history and active household records are cached in memory, so very large archives need performance testing. Manual expenses have one category per entry. Finalized checkout supports editing receipt metadata while item snapshots and monetary totals stay fixed. Testing on physical devices, vendor-specific notification behavior, real Android document providers and publication signing remains outstanding.

See [implementation summary](IMPLEMENTATION_SUMMARY.md), [development checklist](CHECKLIST.md) and [verification report](TEST_REPORT.md).
