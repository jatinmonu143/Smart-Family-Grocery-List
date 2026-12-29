# SQLite storage

The app opens `groceries.db` under the platform database directory. It enables foreign keys before schema changes. Version 1 creates the settings and record tables. Version 2 adds the remote link, last acknowledged documents and durable outbox. Fresh installations execute the same ordered migrations as upgrades.

## Physical tables

| Table | Columns and constraints |
| --- | --- |
| `prefs` | Key and JSON value. Includes active household, display preferences, unit and sorting defaults, notification switches and backup summary. |
| `records` | UUID primary key, household, kind, JSON data, deleted flag, parent list, category, member, name, status, date, currency, amount, quantity, created and updated UTC timestamps. Household, parent, category and member point to records through deferred foreign keys. |
| `links` | One row per linked household with remote account UUID, authoritative role, server revision cursor, enable flag, last successful UTC sync, retry count and optional serialized in-flight batch. |
| `shadow` | Last acknowledged document for each ID, scoped to a linked household. Used as the three-way merge base. |
| `outbox` | A pending record ID, household and unique mutation token. Repeated edits coalesce until a sync captures their content. |

The implementation uses a common record envelope. Projected columns support indexed lookups and uniqueness, while kind-specific fields live in the JSON payload. The repository binds query values and writes the payload and projections together. Compound indexes cover household with kind and deletion, list and purchase status, category, member, status, date and case-insensitive name. Unique partial indexes enforce active category names, a budget per household/month/currency and one receipt per source list. Each outbox household is indexed. Foreign keys to the link cascade on detach.

## Record kinds

| Kind | Content |
| --- | --- |
| home | Self-referencing household ID, name and default currency |
| member | Name, local self flag, Owner / Editor / Viewer, optional remote account ID |
| category | Name, icon index, color index, display order, built-in flag |
| list | Name, store, notes, planned date, creation and completion times, Active / Completed / Archived, currency |
| item | List, category, name, thousandths of a unit, estimated and optional actual price, unit, currency, notes, priority, assignee, purchase flag, buyer and time |
| template | Local shortcut keyed by household, normalized name and currency, with price, quantity, category, favorite state and purchase count |
| trip | Independent expense or confirmed list checkout. Store, date, member, payment, notes, source, discount, charges, total and line snapshots |
| budget | Deterministic ID for the month and currency. Limit in minor units, warning percentage defaulting to 80 |
| alarm | Local start, repeat rule, enabled flag, optional list, message and last processed boundary |
| notice | Event type, display text, timestamp, read state, related route and pending system notification flag |

A receipt embeds each purchased line’s original name, category, quantity, unit, price and optional item ID. It survives later list or category edits. Deletion generally sets a tombstone to preserve references. Custom category deletion reassigns active items and templates, leaving closed lists and receipt snapshots intact.

## Financial rules

Unit prices and all adjustments use integer hundredths of the selected currency. Quantities use integer thousandths. For non-negative values a line total is `(quantity * unitPrice + 500) ~/ 1000`. Round each line once, sum the results, subtract the discount and add charges. Negative payable amounts are rejected. Finalized purchases use the selected local calendar date. A summary considers only undeleted transactions in that month and currency. Its remaining amount can be negative. Without a budget the utilization bar is omitted.

Checkout validates the current list and item snapshot inside a write transaction. It records prices, moves pending items, completes the original list, writes the receipt and templates, disables linked reminders, checks alerts and queues shared edits. The deterministic receipt ID and unique list reference protect against retries. Changing a checkbox alone never writes a receipt.

## Maintenance

For a schema change, increment `schema`, append a guarded migration to `migrate`, backfill projections before enforcing new constraints and test a file created at each supported prior version. Keep the old database on upgrade errors. Add explicit archive conversion before accepting older backups with a different schema. The current reader accepts archive version 1 with schema 2 only. Restore performs a transaction across every household and clears remote links. Do a test restore into an isolated database before migrating real data.

