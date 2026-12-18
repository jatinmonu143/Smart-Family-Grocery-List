# Local database

The app opens `family.db` in Android's app-private database directory. [schema.dart](lib/core/database/schema.dart) is the executable schema. [repository.dart](lib/core/database/repository.dart) controls writes. SQLite foreign keys are enabled before creation or migration. SQL values are bound and table names come from the schema catalog. The database is unencrypted.

## Tables and relationships

| Table | Purpose and constraints |
| --- | --- |
| `settings` | Device profile, selected household, shopping and display preferences, backup metadata and budget alert deduplication keys. |
| `homes` | Household UUID, name and currency for new records. |
| `members` | Household profiles, color index, display role and optional remote account UUID. Connected access is authorized by the server. |
| `categories` | Thirteen presets per household plus custom categories. Live names are unique ignoring ASCII case. Stores palette and icon indexes and display rank. |
| `lists` | Household, store, description, local planned date, status, completion timestamp and fixed currency. |
| `items` | List, category, optional assignee, quantity, unit, estimated and actual unit prices, notes, priority, checked flag and timestamp. Currency follows the parent list. |
| `templates` | Last unit cost, category, quantity, unit, favorite and purchase frequency for each household, name and currency. Local to this device. |
| `budgets` | One row per household, calendar month and currency. Positive limit and warning percentage from 1 through 100. |
| `expenses` | Local shopping date, store, list name snapshot, payment method, notes, payer ID and name snapshot, subtotal, discount, charges, total and original currency. The nullable unique list ID prevents a second checkout. |
| `lines` | Receipt snapshots of item and category names, quantity, unit, price and line total. An independent expense has one category line. |
| `reminders` | Optional list, local wall time, recurrence, enabled state and unique Android alarm ID. |
| `notices` | Local event history, related route, type and read state. A saved event does not prove notification delivery. |
| `connections` | Server account, role, enabled state, cursor and last successful exchange per linked home. |
| `outbox` | Durable coalesced operation per household, entity and target UUID. A local edit replaces its operation ID. The matching SQLite row supplies the payload, including deletion markers. |
| `shadow` | Last acknowledged JSON document and server revision per shared record. |

Households own all grocery records directly via `hid`. Shared records and local reminder, template and inbox records have UUIDs, UTC update strings and soft deletion flags. Calendar days and months use local ISO date components. Alarm times follow the device time zone. Indexes cover status, planned date, purchases, item category, household membership, transaction month scans, receipt lookups, upcoming reminders, templates, inbox and queued operations.

## Consistency

Quantities use thousandths. Currency uses hundredths for all supported currencies. Line totals round half up to one minor unit. Checkout re-reads the active list and reviewed item revisions, verifies actual prices and creates the transaction and its snapshots in a single SQLite transaction. Pending items move to a same-currency list. The completed list keeps purchased items. Reordering categories, reassigning records, copying lists, writing independent expenses, applying remote batches and restoring backups also use transactions.

Only undeleted expenses in the selected household, period and currency enter spending totals. Category allocations distribute the final payable amount in proportion to gross line totals using integer remainders. A zero subtotal with a positive final amount is allocated to additional charges. No exchange rates are assumed.

## Migration and restoration

Version 1 establishes the local tables. Version 2 adds collaboration without rebuilding grocery records. The versioned migration callback executes each applicable step in order. Add each future upgrade as a new guarded step and test it against a populated previous version. Avoid destructive downgrade handlers.

Backups use the `family-grocery-v2` JSON envelope and schema version 2. Optional encryption wraps it with a random salt and AES-GCM ciphertext, nonce and tag. The device-specific connection state, credentials, shadow and unsent operation IDs are excluded. All local grocery rows, including pending changes and tombstones, are retained. The preview performs the replacement in a transaction and deliberately rolls it back after checking constraints, column sets, household relationships and receipt totals. Confirmation writes a private safety file, signs out and repeats the transaction for real. A restored household is detached. A server household with the same UUID cannot be silently replaced by a restore.
