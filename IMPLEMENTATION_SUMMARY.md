# Smart Family Grocery List 1.0.0

## Delivered

The new Flutter Android project uses the supplied Stitch exports, with a local Material 3 implementation, bundled illustrations and a basket launcher icon. See the [screen map](UI_COMPONENTS.md) for the 34 reference workflows. The sample data in the design files is excluded from the application.

- Home supports local setup, household switching, a personalized dashboard, shopping shortcuts and budget summaries.
- Lists support creation, duplication, search, filters, sharing, planned dates, reminders, archive, restore and deletion. Items support category grouping, fractional units, assignment, estimated and actual costs, favorites, quick add, bulk edits and undo.
- Shopping supports a dedicated checklist, display and wake preferences, a running purchased amount, checkout review and routing of pending groceries. Duplicate checkout attempts are rejected.
- Budget supports currency-specific spending, finalized expense records, category breakdowns, independent manual expenses, receipts, history recreation, warnings and reports.
- Family supports local profiles and an optional authenticated collaboration service. Remote roles, invitations and server-side revisions are defined in the SQL migration. The default build works without an account.
- More includes appearance, preferences, calendar, reminder management, notification history, backup, restore, CSV, privacy information, licenses and local reset.

## Engineering decisions

The repository was empty. Flutter generated the Android platform project and package structure. The notification dependency required compile API 37. The Android API 33 emulator uses a disposable data directory. Release builds fall back to a local debug identity when no protected upload configuration is present.

Riverpod injects the SQLite repository. GoRouter preserves five primary tab branches. Stateful forms own and dispose their input controllers. Shared widgets control spacing, input validation, date pickers, status messages, confirmations and busy states. The database writer records changes atomically with queued operations. Cached indexes group rows by list, receipt and reporting period.

One expense table handles both manual expenses and finalized trips. Historical currency and receipt item snapshots survive later catalog edits. Financial math uses minor units, and quantity multiplication rounds once per line. The default budget warning threshold is 80%. The current implementation counts each recorded purchase, including a manual expense, as one trip in the monthly average.

The backend uses Supabase Auth, PostgreSQL and an authenticated function over HTTPS. It polls for changed rows while active and syncs on resume. Network access is optional. The in-app notification center reflects local state changes. Family activity updates require a successful pull.

## Handoff

- [README](README.md) covers installation, packages, operation, privacy and upload signing.
- [Database schema](DATABASE_SCHEMA.md) explains data ownership, integrity, upgrades and backups.
- [Optional sync](SYNC_SETUP.md) covers provisioning, permissions, local tests and conflict recovery.
- [Verification report](TEST_REPORT.md) records actual results, artifact locations and remaining release checks.

This is a testable build. Production publishing requires the intended signing identity, live service verification for any sync-enabled build and the outstanding device checks in the report.
