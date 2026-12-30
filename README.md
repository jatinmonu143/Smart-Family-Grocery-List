# Smart Family Grocery List

An Android grocery planner written in Flutter. Create a household without an account, organize lists by aisle, check items off in the store, and confirm actual prices at checkout. Receipts feed the monthly budget and reports. INR is the default. Each list and purchase retains its own currency.

## Run locally

Use Flutter 3.50.0 stable with Dart 3.14, Android SDK platform 36, build tools 36.0.0, a compatible JDK and an Android 8.0 or newer device. The verified environment used OpenJDK 23, Java and Kotlin bytecode target 17, Gradle 9.5.0 and Android Gradle Plugin 9.3.1. Android Studio is optional with the command line tools installed.

```sh
flutter doctor -v
flutter pub get
flutter devices
flutter run -d <android-device-id>
```

Use an emulator ID from the device list, for example `emulator-5554`. On a fresh checkout Flutter supplies ignored Gradle wrapper files. Run `flutter doctor --android-licenses` if the SDK requires license acceptance. No account, API key or environment file is needed for local use. This project targets Android only.

## First shopping trip

1. Skip or finish the introduction. Enter a display name, household, currency and optional monthly budget.
2. Under **Lists**, create a list. Add an item, enter a quantity and choose its unit. Prices are per unit. Add a family profile under **Family** to assign items.
3. Tap **Start Shopping**. Check purchased items and use the pencil to change actual unit prices. Long-press to select multiple items.
4. Tap **Complete Shopping**. Review every unit price, any discount and extra charges. If prices are missing, the form proposes the estimates for explicit confirmation. Unchecked items can move to a new or existing active list in the same currency.
5. Confirm the purchase once. Check **Budget** for the receipt and spending totals. **More** opens history, reports, independent expenses, reminders, categories, shortcuts, preferences and file tools.

## Architecture

| Area | Responsibility |
| --- | --- |
| `lib/main.dart` | Startup, local storage initialization, retry UI and headless sync entry point |
| `lib/app.dart` | Riverpod providers, catalog updates, lifecycle, GoRouter stateful shell and routes |
| `lib/app/components.dart` | Shared form fields, lists, navigation and feedback |
| `lib/core/domain.dart` | Record validation, exact amounts, schedules, month summaries |
| `lib/core/database.dart`, `repository.dart` | Migrations, SQL bindings, local transactions, checkout and alerts |
| `lib/core/sync.dart`, `platform.dart`, `transfer.dart` | Authenticated sync, Android bridge, CSV and backup formats |
| `lib/features/` | Dashboard, onboarding, lists, grocery items, shopping, finance, household, reminders and settings screens |
| `android/app/src/main/` | Adaptive icon, launch resources, alarms, permission flow and network-constrained jobs |
| `supabase/` | Household and Realtime migrations, plus isolated SQL tests |
| `tool/` | Local Supabase launcher and two-emulator sync tests |
| `assets/images/` | Optimized local artwork from the supplied Stitch export |

SQLite is authoritative for local reads and writes. A changed repository publishes a refresh to Riverpod after commit. Each state contains the selected household, its records and a per-currency summary cache. The UI uses separate navigation stacks for Home, Lists, Budget, Family and More. The [database guide](DATABASE_SCHEMA.md) explains projections, relationships, transactions and migrations. See the [screen map](UI_COMPONENTS.md) for the complete inventory.

## Dependencies

- `material_ui` supplies Material 3 on this Flutter version. `cupertino_icons` includes glyphs referenced by adaptive controls. Icons and illustrations are bundled.
- `flutter_riverpod` manages state and injects the repository. `go_router` keeps each main tab’s navigation state.
- `sqflite` and `path` handle the sandboxed database. `uuid`, `collection` and `intl` support identifiers, structural comparisons and display formatting.
- `csv`, `file_picker` and `share_plus` support data exchange through Android document and share interfaces. `cryptography` provides optional encrypted backups.
- `http` accesses Supabase Auth and a PostgreSQL RPC in configured builds. `realtime_client` subscribes to household revisions. `flutter_secure_storage` stores account session credentials separately from the database.
- `flutter_test`, `integration_test`, `sqflite_common_ffi` and `flutter_lints` support automated checks. Commit `pubspec.lock` with source changes.

## Notifications

The app asks for notification permission when setting a reminder or saving an alert-enabled budget. You can also request it in **More → Application Settings**. On denial the record remains available. An in-app due entry records a scheduled occurrence, independent of whether Android displayed a notification.

Android uses inexact wakeup alarms, boot, package replacement, clock and time-zone broadcasts, and local wall time. Daily and weekly reminders follow the local clock. Monthly recurrences clamp to shorter months and return to the original day when available. A recurring reminder can be paused or deleted. Budget alerts are keyed by household, month, currency and threshold. Family alerts reflect changes received during sync. There is no remote push provider.

Doze, force-stop, manufacturer battery settings, reboot before first unlock, and notification channel settings can delay or suppress alerts. Reopen the app after force-stop. Exact alarm and broad file storage permissions are unnecessary.

## Data management and privacy

**More → Backup & Restore** exports all households and preferences in a versioned `.grocery` file. A blank password produces readable JSON. A password of at least eight characters enables PBKDF2-HMAC-SHA256 with 210,000 iterations, a fresh random salt and AES-256-GCM. Losing the password makes an encrypted backup inaccessible. SQLite itself is unencrypted in the app sandbox. Authentication tokens and synchronization state are excluded from exports.

Restore validates the format, database schema, IDs, links, field types and receipt arithmetic. The app previews counts and prompts for a safety backup before replacing local data transactionally. Cancel the save picker to abort. Restored households are local. Review them before reconnecting. Reset clears local households and reminders, including unsynced changes. It leaves external backup files and remote records intact.

**More → Import & Export** accepts a UTF-8 grocery CSV with a header in this order.

```csv
name,quantity,unit,price,category,currency
```

Use a current household category, the selected currency, up to three quantity decimals and up to two price decimals. Supported unit codes are `pc`, `pack`, `packet`, `bottle`, `box`, `dozen`, `kg`, `g`, `L`, `ml`. Imports are capped at 32 MiB and 5,000 item rows per CSV. Grocery exports contain estimated unit prices. History exports contain finalized totals, currencies and item names. Text sharing creates a static copy.

## Optional collaboration

For local live sync on the development Mac, run `python3 tool/local_supabase.py start` and `flutter run --dart-define-from-file=.sync-lab/emulator.json` on an Android emulator. [SYNC_SETUP.md](SYNC_SETUP.md) includes two-device setup, test commands and hosted deployment instructions. Builds without configuration use local profiles and static sharing. See the [test report](TEST_REPORT.md) for the paired Android results.

## Test and build

```sh
dart format .
flutter analyze
flutter test
flutter test integration_test -d <android-device-id>
flutter build apk --debug
flutter build apk --release
flutter build appbundle --release
```

Run the integration test on a test emulator. It installs a test application and uses a per-run database. Rebuild the regular APK after integration tests so the debug artifact has the application entry point.

| Output | Location relative to the project |
| --- | --- |
| Debug APK | `build/app/outputs/flutter-apk/app-debug.apk` |
| Release APK | `build/app/outputs/flutter-apk/app-release.apk` |
| Release App Bundle | `build/app/outputs/bundle/release/app-release.aab` |

## Release signing

The application ID is `com.smartfamily.grocerylist`. Set the version and build number in `pubspec.yaml`. The local fallback signs release builds with the Android debug key for testing. **Do not upload these artifacts to Google Play.**

For a distribution build, use an existing protected upload key or generate a new one with the JDK’s `keytool`. Keep it outside this repository. Store a private `android/key.properties` file with these four properties, using the actual values locally.

```properties
storeFile=/absolute/path/to/upload.jks
storePassword=<keystore password>
keyAlias=<upload key alias>
keyPassword=<private key password>
```

Gradle selects this key when the file exists. Keep credentials out of Git and CI logs. Rebuild both release targets and check the certificate with `apksigner verify --print-certs` on the APK and `jarsigner -verify` on the bundle. For sync-enabled releases include the public configuration flags from the setup guide. Retest upgrades and recovery against a staging project before distribution.

## Limits and handoff

The app uses in-memory snapshots for the active household and progressively displays history in pages of 40. Very large households require profiling. There is no exchange-rate conversion. Category charts use line subtotals before order-level adjustments. Same-record conflicts require a user decision. A production backend, physical-device reliability, extended battery testing, TalkBack review and production signing remain deployment checks. See [implementation summary](IMPLEMENTATION_SUMMARY.md), [checklist](CHECKLIST.md) and [test report](TEST_REPORT.md).

