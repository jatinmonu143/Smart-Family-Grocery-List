# Optional Supabase collaboration

The default build works offline and omits online controls that need configuration. No backend was provisioned and no service credentials are in the project. A local household profile is an assignment label. Remote roles are enforced against authenticated accounts.

## Deploy a staging backend

1. Create a dedicated Supabase project. Enable email and password authentication and configure the project’s email confirmation, redirect targets and mail delivery. With confirmation enabled, verify the email, then return to the app and sign in.
2. Apply [the initial migration](supabase/migrations/001_family.sql) once through your migration runner or the project SQL editor with the database owner role. The script creates the private schema and tables, RLS policies and the `public.family` RPC. Use a fresh project. Resolve existing naming collisions before deployment.
3. Keep `grocery_private` outside exposed API schemas. The public RPC accepts only authenticated callers. Its account deletion branch needs permission to delete the authenticated caller from `auth.users`. Confirm that privilege and foreign key behavior in staging.
4. Copy `.env.example` to the Git-ignored `.env`. Set `SUPABASE_URL` to the HTTPS project root without a trailing slash and `SUPABASE_ANON_KEY` to the public anonymous or publishable key. Dart defines can be extracted from a built app. Never include service-role, admin, database, JWT signing, mail or keystore secrets.
5. Build or run a configured binary.

```sh
flutter run --dart-define-from-file=.env
flutter build apk --release --dart-define-from-file=.env
flutter build appbundle --release --dart-define-from-file=.env
```

## Connect two devices

Create an offline profile on each device. On the first device open **Family → Account & sync**, sign in and enable sharing for the selected household. Wait for a successful sync. Create a one-use invitation for an editor or viewer and share the code privately. The backend stores only a digest and expires it after 48 hours. Owners can inspect and revoke pending invitations. On the second device sign in with a different account and paste the code into **Invitations & joining**. Joining adds a household without replacing the local one. The Home selector switches households.

An account that already belongs to a remote household can use **Open a connected household** to recover a missing local copy. Signing out clears the session from secure storage and leaves existing local data available on that phone. Disable sync to pause requests while continuing to queue local edits. Transfer ownership before leaving or deleting an owner account. Membership changes require connectivity. Removing access prevents further server reads and writes. It cannot erase previously downloaded copies from an offline phone.

## Protocol and boundaries

- Each shared entity has a UUID. The server stores one current JSON document per household and entity, including deletion markers. Household, member, category, list, item, receipt and budget changes sync. Device-specific reminders, notification history, favorite templates and preferences remain local.
- A SQLite transaction stores a local mutation and a durable outbox token. Multiple pending edits to a record coalesce. A sync cycle fetches documents newer than its acknowledged revision, checks the account and membership, and compares shared changes with the last acknowledged copy.
- Nonoverlapping field changes can merge. Competing edits to the same field, competing receipt or budget versions, and delete/edit conflicts require review. The sync screen offers an explicit choice of local or remote versions for the current set of conflicts. Back up first. Conflicting funds are never added together.
- The RPC locks the household and compares its revision with the proposed cursor. A changed revision forces another pull. The server applies each batch once per account and household. A saved in-flight batch allows retries after response loss. Local acknowledgement updates the shadow, outbox, cursor and success timestamp together. An intervening local edit keeps its mutation token and triggers a replay.
- Table permissions and restrictive RLS policies deny direct client access. The security-definer function fixes its search path, reads the authenticated caller, scopes operations to membership, checks record kinds and references, and restricts invitations and membership administration to owners. Editors may write lists, items and purchases. Viewers may only read shared records. Local-only controls remain available.
- Foreground checks run on resume and roughly every 25 seconds, with capped exponential backoff. Manual sync is available. A persisted, network-constrained Android job requests periodic background sync at 30-minute intervals when sharing is enabled. Android controls actual execution. In-app family notifications are generated from pulls. This design uses revision polling, with no WebSocket or remote push dependency.
- Financial totals are validated by the app before local storage. The backend validates permissions, record identity, references and checkout uniqueness. A hostile authorized editor or malformed data can still cause a sync validation error. For an untrusted deployment add server-side payload quotas and full domain validation, monitor failed requests without logging personal data, and test recovery procedures. There is no automatic purge of tombstones or replay keys.

## Verification

The repository test suite exercises recovery, outbox durability, duplicate retries, role enforcement and conflicts using an in-process transport. The SQL test loads the migration into a fresh embedded PostgreSQL instance. It supplies a temporary stand-in for Supabase identities and roles and never connects to a hosted project.

```sh
npm install --prefix /tmp/grocery-pg-validation --ignore-scripts --no-audit --no-fund @electric-sql/pglite@0.6.4
NODE_PATH=/tmp/grocery-pg-validation/node_modules node supabase/test.cjs
```

Before distribution, test email verification, refresh expiry, revoked invitations, a viewer attempting a write, access from an unrelated account, reconnect after offline edits, conflicting checkouts, background restrictions, sign-out, account deletion and ownership transfer against your own staging project. Keep an independent backup before changing backend rules.

