# Implementation summary

Smart Family Grocery List 1.0.0+1 is an Android Flutter project with application ID `com.smartfamily.grocerylist`. The original repository contained a Git ignore file and no application or database. Flutter generated the Android scaffold in place. The design follows the supplied emerald Material 3 system, with local onboarding, wallet and launcher artwork.

## What ships

- A skippable introduction, offline setup, multiple households, profile assignments and five persistent tabs. The [screen inventory](UI_COMPONENTS.md) covers all requested destinations, including shared implementations and setup-dependent controls.
- Shopping list CRUD, copying, dates, filters, search, archiving, restoration, category management, favorites and recent grocery shortcuts. Items support quantities, units, estimates, actual prices, notes, member assignment, priority, multi-select, moving and undo.
- Shopping mode with larger checkboxes, category sections, quantity adjustments, editable prices, purchased and estimated totals, optional screen-awake mode and review before checkout. Pending groceries move into another active list.
- Calendar-month budgets with thresholds, independent category-based expenses, receipts, editing, history, list recreation and reports. The app separates currencies and only includes finalized purchases in spending totals.
- Local schedules, calendar, in-app notifications, budget warnings, Android notification links and a receiver for device time and reboot events.
- Android file selection and sharing for static list copies, CSV import and exports, receipt summaries, readable or password-protected backups, pre-restore safety copies and confirmed reset.
- Optional Supabase sign-in, invitation codes, local outbox and revisions, membership administration, remote household recovery, manual and periodic synchronization, conflict decisions and account deletion. The migration is provided for operator deployment.

## Decisions and limits

The database uses UUID-addressed records with indexed projections and embedded receipt lines. This keeps checkout and backup records self-contained. See [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md). Each active household snapshot is read into memory, so unusually large histories should be profiled before broad deployment.

Supabase Realtime signals household revisions. An authenticated SQL RPC fetches changes and checks permissions. Periodic polling covers missed events. The Android background job runs only for linked households. Two Android emulators exercised Auth, Realtime, PostgreSQL, permissions, airplane mode and conflicts against a local Supabase instance. The emulator APK is configured for the development Mac. Standard builds without service configuration support local profiles and static sharing. Hosted deployment and remote push delivery remain outside the verified environment.

Android alarms use native Kotlin and local clock rules. They are inexact. The notification center describes scheduled events and budget status, without assuming system delivery. Device backups and CSV files are readable unless an encrypted application backup is explicitly chosen.

## Deliverables

- [Run, build and sign](README.md)
- [Verification and artifact hashes](TEST_REPORT.md)
- [Backend installation](SYNC_SETUP.md)
- [Phase checklist](CHECKLIST.md)
- [Android test screenshots](docs/screenshots/)
- [Flutter sources](lib/) and [Android project](android/)

All three build outputs use the Android debug signing certificate. A private upload keystore and a configured staging backend are needed to verify the intended distribution setup. No backend was modified, no credentials were added, and no release was published.

