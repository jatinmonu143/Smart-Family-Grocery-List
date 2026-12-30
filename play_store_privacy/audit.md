# Android privacy audit

**Smart Family Grocery List** · `com.smartfamily.grocerylist` · 1.0.0+1 · 30 December 2026

**Decision.** The offline-only declaration is a candidate for an exclusively local distribution. The account-enabled declaration requires the deletion and provider checks below. This review covers the working tree based on `df43c6e`, including the new privacy screens. No production Supabase project, Play Console release inventory, privacy mailbox or public hosting was available for verification. No production records were read or modified.

## Release evidence

The release checks used an isolated Android project copy with the same Dart code and dependency lock, default local signing, min SDK 26 and target SDK 36. Test artifacts are unsuitable for store upload. The checks inspected both the merged release manifest and the permissions reported by Android build-tools 36.0.0 `aapt dump permissions`. The optional configuration uses a reserved invalid host with a dummy key. It tests compile-time feature selection without a live account or traffic.

| Permission in APK | Why it appears | User impact |
|---|---|---|
| `android.permission.INTERNET` | Optional Auth, API and live connection | Granted on install. A local build has no configured cloud endpoint. |
| `android.permission.ACCESS_NETWORK_STATE` | Network-aware job scheduling | Granted on install. No app logic for harvesting SSIDs, nearby networks or locations was found. |
| `android.permission.POST_NOTIFICATIONS` | Reminder, budget and family alerts | Requested at runtime on Android 13+ for notifications. Android can show private content depending on settings. |
| `android.permission.RECEIVE_BOOT_COMPLETED` | Restores reminder alarms and supports persisted jobs | Can resume scheduled activity across restarts. |
| `com.smartfamily.grocerylist.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | AndroidX signature-protected receiver permission | App-specific, with no general personal-data access. |

The app disables cleartext traffic and sets `allowBackup=false`. This setting does not protect manual exports or guarantee that every device migration path is disabled. `BIND_JOB_SERVICE` and `DUMP` restrict callers of components. Neither is requested from the user. Queries cover text processing and document selection or creation. The share provider is non-exported and can grant temporary access to chosen files. No broad storage/media, contacts, calendar, location, camera, microphone, phone, SMS, exact-alarm, advertising ID or all-packages permission was found.

Evidence includes [the manifest](../android/app/src/main/AndroidManifest.xml), [Android notifications and alarms](../android/app/src/main/kotlin/com/smartfamily/grocerylist/MainActivity.kt), [the background job](../android/app/src/main/kotlin/com/smartfamily/grocerylist/GrocerySyncJob.kt) and [the Dart bridge](../lib/core/platform.dart).

## Dependencies and actual use

Reviewed [pubspec](../pubspec.yaml), [resolved versions](../pubspec.lock), generated Android plugin registration and the Gradle `releaseRuntimeClasspath`. No advertising, attribution, Firebase, third-party app analytics, crash reporting, push messaging, payments or social-login SDK was identified. Server-side logs are a separate issue.

| Resolved libraries | Observed use |
|---|---|
| sqflite / sqflite_android 2.4.7, path 1.9.1, uuid 4.7.0 | Private SQLite database, record IDs and operation IDs. IDs can identify a person through their household even when randomly generated. |
| flutter_secure_storage 11.2.0 | The saved online session contains account ID, access and refresh tokens and expiry. The app does not persist a raw sign-in password. |
| http 1.7.0, realtime_client 2.13.2 | Direct Supabase Auth and database RPC calls plus a live channel. No full Supabase SDK is required for these transfers. |
| file_picker 13.6.3, android_file_picker 2.4.1, share_plus 13.3.1, csv 6.0.0 | System file selection, import, save and share. A provider can be cloud-backed and temporary files may exist in app caches. |
| cryptography 2.9.0 | Optional password-protected backup. No general database or shared-record end-to-end encryption. |
| flutter_riverpod 3.5.0, go_router 18.2.1, material_ui 1.14.0, cupertino_icons 1.0.9, intl 0.20.3, collection 1.19.1 | App state, navigation, UI, formatting and local data handling. |
| jni 1.3.0, jni_flutter 1.1.1, path_provider_android 2.3.2 | Native integration and local paths. Test-only packages including integration_test are outside the release runtime. |

## Verification results

- Flutter analysis found no issues. The local test suite passed 24 tests. The configured suite passed 25 tests using mock secure storage and a nonfunctional endpoint. Tests cover the policy before setup and through More and Account & Sync, light and dark layouts, and canceling enable or join on a compact screen. These tests do not verify hosted data deletion.
- Both ARM64 release APKs built. Packaged permissions and merged manifests matched. The release dependency report completed without unresolved entries.
- Offline review APK SHA-256 — `83f4f13ae97eb57d00902d0030c7604fd07edddd0f99ebf36e6f2f8a01dd8071`.
- Configured review APK SHA-256 — `e3f6bebd28e43493624a9eb87daccfcd7598621ec6add0537c3b0b91fdce5292`.
- Build logs and local checks are under `build/privacy-audit/`. Existing upload artifacts and remote services were left unchanged.

## Data flow and retention

1. **Local setup.** [Storage](../lib/core/database.dart) and [the repository](../lib/core/repository.dart) create `groceries.db`. Tables hold records and preferences, links to accounts, local copies of previous sync state and queued work. SQLite has no additional encryption. Android stores scheduled reminder details separately in private `localSchedules` preferences. Local reset clears application tables and signs out when configured. It is not a secure wipe of cached files, exported backups or online content.
2. **Imports and exports.** [Transfer code](../lib/core/transfer.dart) and [settings](../lib/features/settings.dart) read selected files, parse list rows, export readable list and expense CSV, and share copies of lists, receipts and backups. A full snapshot reads every row of each included household, even records marked deleted, along with preferences. This can include account IDs, notes, notices and reminders. It excludes session tokens and the separate links, shadow and outbox tables. Passwordless archives are readable. Password protection uses AES-256-GCM with a derived key. Restore requires a safety copy, strips member account links, disables restored notice sending and replaces local records. It does not itself invalidate an existing secure-storage session or delete server data.
3. **Optional sign-in.** [The transport](../lib/core/sync.dart) requires an HTTPS endpoint and public key for releases. A debug-only exception permits an explicitly enabled emulator host. Auth endpoints receive email and password at signup or login and a refresh token for renewal. Supabase Auth [stores password hashes](https://supabase.com/docs/guides/auth/password-security). Local sign-out deletes the device’s session, with no explicit server-wide sign-out. [Supabase warns that issued access tokens can remain usable until expiration](https://supabase.com/docs/guides/auth/managing-user-data). Check session expiry and membership enforcement during deletion tests.
4. **Choosing a household.** [The sync allowlist](../lib/core/domain.dart) contains exactly `home`, `member`, `category`, `list`, `item`, `trip` and `budget`. First enable queues existing data across those kinds, including deleted entries and local profiles. Joining sends a code and the current display name. Pulls include shared documents marked deleted. Editors write lists, items and trips. Viewers can read every shared category. Owners administer membership and budgets. Templates, favorites, local alarms, notice records and private app preferences are outside this sync path.
5. **Ongoing transfers.** [Live updates](../lib/core/live_updates.dart) authenticate a WSS session, subscribe by household and signal revisions. The service retrieves full changes through `rest/v1/rpc/family`. Foreground edits, resume and periodic checks trigger sync. [Background work](../lib/main.dart) can process every enabled link when Android allows network work, requested at 30-minute intervals. Temporary offline use or a pause can defer transmission. Local versus remote conflict decisions can affect everyone’s copy.
6. **Server retention.** [The main migration](../supabase/migrations/001_family.sql) restricts direct reads through row-level security and validates membership in the authenticated RPC. [The Realtime migration](../supabase/migrations/002_family_realtime.sql) limits revision access to members. Invitations are stored as digests and expire after 48 hours. Successful use and revocation delete the invitation, expiry alone does not purge its row. No scheduled purge was found for hidden records, dormant households or replay-protection rows. API, email, network and Auth logs, exported logs and backups have separate retention settings.

## Release checklist

### Both configurations

- [ ] Verify the developer shown on the listing and a monitored public privacy email. The pages currently refer to the listing’s **App support** email. The link is derived from the app ID and its availability is unverified. Put a working direct email in both Markdown sources before launch, especially if the listing is not yet public. Confirm the contact inbox, how long support requests are kept and who handles them. Do not put secrets or a personal address into the policy without authorization. See [Google’s developer support guidance](https://support.google.com/googleplay/android-developer/answer/113477?hl=en).
- [ ] Publish [the privacy policy](public/privacy-policy.html) and [deletion instructions](public/delete-account.html) together at stable public HTTPS addresses. Check both without a login, app installation, geographic restriction or edit access. The policy must be a web page. Enter its URL in Play Console. [Google’s User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311?hl=en) also calls for policy access within the app. Use the revised build that includes the policy under **More**, **Account & Sync** and household setup.
- [ ] Recheck the final signed bundle, permissions, SDKs, build defines and all covered Play tracks. Confirm the offline path with a clean launch and after upgrading a previously linked install. Verify no unexpected app-initiated network transfers through setup, reminders, shopping, export and reset. Keep the sync declaration if any covered version transmits personal data.
- [ ] Check the listing, target audience, actual providers and publisher-specific legal requirements. No target age, geographic scope, legal entity, support SLA, advertising program or certification was assumed.

### Additional checks before distributing sync

- [ ] Confirm Supabase project region, service terms, subprocessors, SMTP provider, TLS, Auth settings, abuse controls, log drains and actual log fields. Review [API and database logs](https://supabase.com/docs/guides/telemetry/logs), [IP-derived fields](https://supabase.com/kb/troubleshooting/discovering-and-interpreting-api-errors-in-the-logs-7xREI9), [Auth audit records](https://supabase.com/docs/guides/auth/audit-logs) and [backups and recovery](https://supabase.com/docs/guides/platform/backups). Check any database copy of Auth logs separately. Record real expiry periods for each store, including separately exported logs and manual backups. Update the public pages and [Data safety answers](data-safety.md) accordingly.
- [ ] Validate the revised consent prompts on real production-like devices for enable, join, recovery, sign-in and resume. Check that canceling leaves household uploads disabled and a member understands that viewers see all shared finances. Verify permission removal and reconnection using synthetic identities.
- [ ] Complete the deletion procedure below. Enter the actual public deletion URL in the Data safety form. Review any separate partial erasure answer independently. Do not release based solely on the draft CSV.

### Account deletion verification

**Current blocker.** In [the in-app flow](../lib/features/family.dart), a successful call detaches linked households for this account and clears its saved session. In [the database function](../supabase/migrations/001_family.sql), any owner is refused until ownership is transferred. A sole owner has no in-app way to complete this step independently. Other users lose their Auth row and cascading memberships. The function flags member documents as deleted without removing the name or account ID. It does not address former memberships, `grocery_private.applied.account`, individually attributable shared history, notes or offline replicas. Retained details can still be transmitted in pulls or preserved in backups.

**Required outcome.** Establish a functioning in-app and web request path and remove associated user data, subject only to specific legitimate retention exceptions. [Google’s account deletion rules](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en) extend to provider-held data. Indefinite retention merely for implementation convenience is insufficient.

1. Staff and test the external contact route, including requests from a user without the app or account access. Verify identity through a safe channel. Never request passwords, codes, tokens or raw backups. Record only what is needed.
2. Support a sole owner without requiring an invitation. Verify authority and household scope. Transfer to a consenting member where appropriate or handle closure of a sole household. Protect other members’ own data.
3. Before losing the account mapping, identify current and former memberships, profile rows, change keys, invites, references, attributable content and logs. Delete associated personal data or irreversibly remove identifying information where independent shared records must remain. Propagate removals to connected clients and prevent stale offline changes or restored backups from reviving deleted data.
4. End service access, remove Auth and membership data and handle relevant provider copies. Set and disclose a specific purpose and expiry for any justified retention. Test recovery from backups so a restore cannot reverse account erasure. Independent copies outside the service’s control must be distinguished from developer-controlled replicas.
5. Test sole owner, transferred owner, member, former member, multiple households, pending edits, expired login and web-only requests. Verify results in Auth, the private tables, recovery paths and two clients. Confirm completion to the requester and update the public retention text to match the tested behavior.
