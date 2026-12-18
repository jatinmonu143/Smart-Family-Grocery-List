# Optional Supabase collaboration

The installed app works without a project or account. The supplied builds omit backend configuration. The client checks for an HTTPS URL and a public key and explains local mode when either is missing. Enabling collaboration requires a separate Supabase project.

## Deploy and configure

1. Create a project, enable email and password authentication and set the email verification and redirect settings appropriate to that deployment. If confirmation is enabled, users must confirm the email before signing in.
2. Apply [001_family.sql](supabase/migrations/001_family.sql) once as the project database administrator in a clean project. Review grants, authentication rules, retention and recovery before real family use. Keep the `grocery` schema private.
3. Copy [.env.example](.env.example) to `.env`. Use the project root URL without a trailing slash and a public publishable or anon key. Never include an administrator, service role or database password in a mobile build.
4. Run `flutter run --dart-define-from-file=.env`. Use the same flag for configured APK and AAB builds. These values are compiled into the app and are readable by anyone with the binary.
5. Open More → Account & Sync. Create an account, confirm email if prompted, sign in, then select Share this household. This uploads the current local household. Wait for the first successful sync before inviting others.
6. In Family → Invite or join household, choose Viewer or Editor and create a code. Give it privately to the intended recipient. The server stores only a digest. Codes expire after 48 hours and can be redeemed once or revoked. On the other device, finish local setup, sign in to a separate account, open Household Access and enter the code. Previously joined households are available through Open another shared household.
7. For account deletion, transfer ownership or explicitly remove the cloud household, then leave other shared households. Keep a separate local household on the device. Deleting an account does not erase other people's receipts or exported copies.

## Protocol

The app talks to Supabase Auth and a single authenticated PostgreSQL function over HTTPS. Android secure storage holds the session. Offline data remains in SQLite. Signing out removes the local session and keeps the local household copy, including data previously downloaded. Revoking a member blocks future server access. A server cannot wipe copies already saved offline.

The migration enables row level security, restricts direct schema access, and grants authenticated users execution of the `public.family` RPC. Its fixed search path and explicit `auth.uid()` checks are important because it runs with the function owner's privileges. Server membership controls access. Local member labels do not confer remote permissions.

| Role | Shared operations |
| --- | --- |
| Owner | Manage household, invitations, members, roles, ownership, categories, budgets and shopping data |
| Editor | Read household data and edit lists, items and purchases |
| Viewer | Read shared data |

A local transaction writes the record and its coalesced outbox operation together. The next sync pulls records with server revisions above the household cursor. Three-way merges use the last acknowledged version. Conflicting changes to the same field, incompatible deletes, budgets and financial edits require attention. The client uploads the remaining batch against the server cursor. PostgreSQL locks the household, checks roles and idempotency keys, updates revisions and returns changes. The client acknowledges only matching operation IDs, preserving edits made during the request. Soft deletes propagate. The server also enforces one checkout per source list.

The selected household syncs at startup, on resume, manually and about every 30 seconds while the app runs. Failures back off exponentially, subject to the polling interval. Switching households changes which queue is processed. There is no always-on background service, websocket or remote push service. Reminders, notification inbox, favorites, templates and display settings stay local. Shared activity in the inbox is a summary of pulled changes.

## Recovery and verification

Use Family → Sync & Activity to inspect pending count, failures and last successful exchange. Export a backup before resolving conflicts. Choosing shared versions rebuilds shared tables from the server, discarding pending edits. Choosing local versions keeps the local pending versions where constraints permit. Resolution applies to the household batch and creates a device safety copy. Review purchases first. A second independent checkout of the same list may require choosing shared versions and entering the missing expense separately. An interrupted first upload or a restored copy with a UUID already present on the server needs administrator review before relinking.

For a disposable SQL check with Node installed, run the following from the repository root.

```sh
npm install --prefix /tmp/grocery-pg-test --ignore-scripts --no-audit --no-fund @electric-sql/pglite@0.6.3
NODE_PATH=/tmp/grocery-pg-test/node_modules node supabase/test.mjs
```

This uses local PostgreSQL with a mock Auth schema. Run `flutter test` for the SQLite offline/reconnect test double. Before deployment, use two real accounts and a third unrelated account to verify signup, email confirmation, refresh, offline edits, simultaneous checkout, viewer denial, invitation expiry, revocation and account deletion through the actual network service. The local tests do not cover hosted Auth, PostgREST configuration or device-to-device delivery.
