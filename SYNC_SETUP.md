# Supabase family sync

The default build works offline. Use a configured build for live collaboration. A local household profile is an assignment label. The server checks permissions against authenticated accounts.

## Use the local project on Android emulators

From the repository root on the development Mac, run the following commands with Python 3, npm, Flutter and Android platform tools available.

```sh
python3 tool/local_supabase.py start
flutter run -d emulator-5554 --dart-define-from-file=.sync-lab/emulator.json
```

Run the second command in another terminal with the second emulator ID. The helper installs Supabase CLI 3.8.0 into the ignored `.sync-lab/` directory, starts PostgreSQL, Auth, REST and Realtime with the [Supabase native runtime](https://supabase.com/docs/guides/local-development/docker-and-native-runtimes), applies pending migrations locally and generates a public client configuration. This experimental runtime was tested on Apple silicon. Use fictitious accounts and data. The local stack does not require a Supabase cloud login. Keep the entire directory private because the server state includes credentials.

The debug build permits HTTP only for the emulator’s host alias `10.0.2.2` with `SUPABASE_EMULATOR=true` and an explicit port. Release builds require HTTPS. The local APK depends on this Mac and the port and public key at build time. Rebuild if the configuration changes. Use an emulator without an existing installation when switching servers so the local household and session stay separate.

```sh
flutter build apk --debug --dart-define-from-file=.sync-lab/emulator.json
python3 tool/local_supabase.py stop
```

Stop the stack when you finish using it. Start it again with the first command above. The local database is separate from the automated emulator tests.

## Deploy a staging backend

1. Create a dedicated Supabase project. Enable email and password authentication and configure the project’s email confirmation, redirect targets and mail delivery. With confirmation enabled, verify the email, then return to the app and sign in.
2. Apply [001_family.sql](supabase/migrations/001_family.sql) and [002_family_realtime.sql](supabase/migrations/002_family_realtime.sql) in order, once each. Use a migration runner or the project SQL editor with the database owner role. Check for naming collisions first. Verify that the `supabase_realtime` publication contains `public.family_revisions`. If the publication was unavailable at migration time, enable this table under Database → Publications.
3. Keep `grocery_private` outside exposed API schemas. The public RPC accepts only authenticated callers. Its account deletion branch needs permission to delete the authenticated caller from `auth.users`. Confirm that privilege and foreign key behavior in staging.
4. Copy `.env.example` to the Git-ignored `.env`. Set `SUPABASE_URL` to the HTTPS project root without a trailing slash and `SUPABASE_ANON_KEY` to the public anonymous or publishable key. Dart defines can be extracted from a built app. Never include service-role, admin, database, JWT signing, mail or keystore secrets.
5. Build or run a configured binary.

```sh
flutter run --dart-define-from-file=.env
flutter build apk --release --dart-define-from-file=.env
flutter build appbundle --release --dart-define-from-file=.env
```

For an assisted deployment, connect the Supabase plugin with permission to apply migrations in the selected staging project and supply the project reference. The project URL and public key suffice for a client build after deployment. For cloud verification use two independent staging identities, verifying their email addresses when required. Keep passwords, access tokens and privileged keys out of chat and source control.

## Connect two devices

Create an offline profile on each device. On the first device open **Family → Account & sync**, sign in and enable sharing for the selected household. Wait for a successful sync. Create a one-use invitation for an editor or viewer and share the code privately. The backend stores only a digest and expires it after 48 hours. Owners can inspect and revoke pending invitations. On the second device sign in with a different account and paste the code into **Invitations & joining**. Joining adds a household without replacing the local one. The Home selector switches households.

An account that already belongs to a remote household can use **Open a connected household** to recover a missing local copy. Signing out clears the session from secure storage and leaves existing local data available on that phone. Disable sync to pause requests while continuing to queue local edits. Transfer ownership before leaving or deleting an owner account. Membership changes require connectivity.

If an editor becomes a viewer while offline, the server refuses new writes when the device reconnects. Unsent edits stay in SQLite until editing rights return. Removal blocks server reads and writes immediately. The next sync that receives an explicit membership denial locks the linked copy and pauses sync. **Keep local copy** disconnects that copy, retaining its existing records as a separate local household. Removal cannot erase data that was already downloaded.

## Protocol and boundaries

- Each shared entity has a UUID. The server stores one current JSON document per household and entity, including deletion markers. Household, member, category, list, item, receipt and budget changes sync. Device-specific reminders, notification history, favorite templates and preferences remain local.
- A SQLite transaction stores a local mutation and a durable outbox token. Multiple pending edits to a record coalesce. A sync cycle fetches documents newer than its acknowledged revision, checks the account and membership, and compares shared changes with the last acknowledged copy.
- Nonoverlapping field changes can merge. Competing edits to the same field, competing receipt or budget versions, and delete/edit conflicts require review. The sync screen offers an explicit choice of local or remote versions for the current set of conflicts. Back up first. Conflicting funds are never added together.
- The RPC locks the household and compares its revision with the proposed cursor. A changed revision forces another pull. The server applies each batch once per account and household. A saved in-flight batch allows retries after response loss. Local acknowledgement updates the shadow, outbox, cursor and success timestamp together. An intervening local edit keeps its mutation token and triggers a replay.
- Table permissions and restrictive RLS policies deny direct client access. The security-definer function fixes its search path, reads the authenticated caller, scopes operations to membership, checks record kinds and references, and restricts invitations and membership administration to owners. Editors may write lists, items and purchases. Viewers may only read shared records. Local-only controls remain available.
- In the foreground, pending edits trigger a sync after 350 ms of inactivity. The active household subscribes to Supabase Realtime updates of `public.family_revisions`. A read-only RLS policy restricts the signal to members. Each signal contains a household ID and a revision number. The app retrieves the actual records with the usual authenticated RPC and runs the same conflict checks. Pausing sync, switching households or signing out closes the old subscription.
- Resume checks, a roughly 25-second foreground poll and manual sync cover missed events and subscription failures. Retries use capped exponential backoff. A network-constrained Android job requests periodic background sync at 30-minute intervals when sharing is enabled. Android controls actual execution. Family notifications are generated from pulls. No remote push delivery is configured.
- Financial totals are validated by the app before local storage. The backend validates permissions, record identity, references and checkout uniqueness. A hostile authorized editor or malformed data can still cause a sync validation error. For an untrusted deployment add server-side payload quotas and full domain validation, monitor failed requests without logging personal data, and test recovery procedures. There is no automatic purge of tombstones or replay keys.

## Verification

Start two disposable Android API 35 ARM64 emulators on ports 5554 and 5556. Run each command in its own terminal. Replace the AVD name with one from `emulator -list-avds`.

```sh
emulator -avd YOUR_AVD -read-only -no-snapshot -no-audio -port 5554
emulator -avd YOUR_AVD -read-only -no-snapshot -no-audio -port 5556
python3 tool/local_supabase.py test
```

The test starts a separate local Supabase project under `build/sync-lab/`, builds a debug-only `.synctest` application, restores the ordinary debug APK and drives the pair over `adb reverse`. It creates random local test identities, toggles airplane mode and Wi-Fi on the second emulator, restarts its app and checks both SQLite databases. The driver cleans up the test packages and port mappings and restores connectivity. The helper stops the QA services. Test database files remain in the ignored build tree. Do not run `flutter clean` during the test. See the [verification report](TEST_REPORT.md) for the results.

The repository test suite exercises recovery, outbox durability, duplicate retries, role enforcement and conflicts using an in-process transport. The SQL test loads the migration into a fresh embedded PostgreSQL instance. It supplies a temporary stand-in for Supabase identities and roles and never connects to a hosted project.

```sh
npm install --prefix /tmp/grocery-pg-validation --ignore-scripts --no-audit --no-fund @electric-sql/pglite@0.6.4
NODE_PATH=/tmp/grocery-pg-validation/node_modules node supabase/test.cjs
```

Before distribution, test email verification, refresh expiry, revoked invitations, a viewer attempting a write, access from an unrelated account, reconnect after offline edits, conflicting checkouts, background restrictions, sign-out, account deletion and ownership transfer against your own staging project. Keep an independent backup before changing backend rules.

