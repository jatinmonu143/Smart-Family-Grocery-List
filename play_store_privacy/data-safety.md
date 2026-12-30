# Google Play Data safety form

**Smart Family Grocery List** · Android · `com.smartfamily.grocerylist` · 1.0.0 (1) · 30 December 2026

**Use one form for the package.** Choose the offline column only if every covered build is local-only. If even one build offers online accounts or sync, use the sync column, even if most people stay offline. Check production, open testing and closed testing in all countries. Internal-only testing is exempt. See [Google’s form instructions and definitions](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en).

## 1. Collection, security and account access

| Play Console question | Offline-only | Optional Supabase, including mixed releases |
|---|---|---|
| Does the app collect or share a covered data type? | **No**, subject to the file and sharing checks below. Stop if the console skips the remaining data types. | **Yes**. Signing in already transmits data. |
| Is all collected data encrypted in transit? | Inapplicable when skipped. Do not treat local storage as data in transit. | **Yes** for the reviewed release design. Confirm all production HTTPS/WSS endpoints, redirects, provider and mail paths before attesting. |
| Can people create accounts? | **My app does not allow users to create an account.** Local display names are profiles only. | **Username and password**. The username is email. Do not select OAuth, a passwordless or federated method. Recheck if production enables another login flow. |
| Can users log in with accounts created outside the app, if asked under “no creation”? | **No** | Branch does not apply. |
| Account and associated data deletion | No app account. Leave the account URL blank when skipped. | **Release blocked.** The in-app action exists but complete deletion is unverified. Supply the live HTTPS address of [delete-account.html](public/delete-account.html) only once the request channel and full deletion process work. |
| Can users request erasure of some or all data while keeping the account? | Skip when hidden. Otherwise **No** for remote requests. Users control local storage. | **No** on present evidence. Change to **Yes** with a working URL only after a separate process can actually perform partial erasure. |
| Automatically erases all collected data within 90 days? | Inapplicable, never infer from local reset. | **No**. No such expiry exists. |
| Independent security review or other optional badges | Leave unselected. | Leave unselected. No audit badge, payment verification or Families certification was established. |
| Privacy policy | Public HTTPS URL for [privacy-policy.html](public/privacy-policy.html). | Same URL. Publish the conditional online sections too. |

Only users’ deliberate actions send copies to another app via the Android chooser or file picker. No app-controlled remote export endpoint was found. This is the basis for the offline answer. Recheck if a build adds silent backup, telemetry, uploads or automatic forwarding. A CSV import into a connected list **does** send the parsed item data when synced.

[Google’s account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en) apply even if account creation is optional. [The release checklist](audit.md#release-checklist) describes the missing steps. An in-app login deletion button alone cannot support a full erasure claim.

## 2. Data types and handling for the sync configuration

The offline form has **no selected types**. For **each** selected sync row below choose **Collected**, **Optional**, **not processed ephemerally**, and the collection purposes shown. Leave **Shared** and all sharing purposes unselected only under the conditions in section 3. The app can be used without an account in every reviewed flow. If any covered version makes collection mandatory, update its required status.

**Purpose key** — F = App functionality · A = Account management · S = Fraud prevention, security and compliance · D = Analytics (technical diagnostics only).

| Category and Play field | Purposes | What this selection covers |
|---|---|---|
| Personal info → Name | F, A | Display names and named member profiles, including the name supplied when joining. |
| Personal info → Email address | F, A, S | Supabase sign-up, password login, verification and authentication records. |
| Personal info → User IDs | F, A, S | Auth user IDs, account-to-member links, role checks, sessions and replay protection. |
| Personal info → Other info | F, A, S | Conservative mapping for authentication credentials and personal role details. The template has no dedicated password row. Supabase retains a password hash. |
| Financial info → Purchase history | F | Stores, dates, lines, actual prices, discounts, fees, totals, payer, currency and method labels. |
| Financial info → Other financial info | F | Monthly limits, thresholds, planned amounts and household budgets. |
| Contacts → Contacts | F | Conservative mapping for the named household membership graph. No phone contacts permission. |
| App activity → Other user-generated content | F | Household and list names, grocery entries, categories, assignments, quantities, planned dates, prices and free-form notes. |
| App activity → Other actions | F | Synced checks, completion state, changes, invitations and role changes. |
| App activity → App interactions | F, A, S | Sign-up, login, refresh and account events recorded by Auth. Confirm event fields and uses in the deployed logs. |
| Location → Approximate location | S | Hosted gateway assumption. IP-derived country, region or city used for service security. Confirm actual inference, granularity, purpose and retention. |
| App info and performance → Diagnostics | F, D | Hosted operations assumption. Response errors and timing used to operate and troubleshoot the app. Confirm actual measurements and use. |

**Provider checks can change these answers.** The last two rows assume common hosted processing. They are included in the review CSV to prevent overlooking IP-derived location and troubleshooting. Inspect representative sign-up, API and Realtime logs for a synthetic test account, check provider processing beyond fields visible to you and document actual purposes. Remove rows if absent. Add Analytics to any other fields actually used for diagnostics or usage analysis. Remove any security or analytics purpose that does not apply. The grocery app itself includes no analytics SDK. [Supabase gateway fields](https://supabase.com/kb/troubleshooting/discovering-and-interpreting-api-errors-in-the-logs-7xREI9) and [Auth audit records](https://supabase.com/docs/guides/auth/audit-logs) explain why these checks matter.

**Identifiers and location.** The client generates record and batch IDs, with no advertising or persistent installation ID found. Account identifiers belong under User IDs. If IP, client headers, tokens, fingerprints or another identifier are used to recognize an individual device, browser or app instance, add **Device or other IDs** with the real purposes. Inspect IP-derived coordinates for actual accuracy. If any source infers a location narrower than 3 km², also assess **Precise location**. Missing Android location permissions alone does not settle either answer.

**Leave other fields unselected on present evidence.** No address, phone, sensitive demographic fields, financial account details, credit score, health or fitness data, messages, photo/video/audio, device calendar, browsing history, search logs, installed-app inventory, crash dumps or other app-performance data were found in outgoing app payloads. A payment method label cannot make a payment. The app’s calendar displays its own dates. Raw backup and CSV files go through user-selected providers, with no file upload to Supabase. A free-text field is covered as user content. Reclassify if the product asks for new information.

## 3. Sharing and purpose checks

- **Supabase and related providers** can qualify for the service-provider exception only when they process these data solely on the developer’s instructions. Check hosting, email, edge routing and any log drains or downstream services. If a recipient uses data independently outside an exception, mark each affected field **Shared**, identify actual sharing purposes and update the policy before release.
- **Household members** receive readable copies as part of the requested collaboration. Keep explicit disclosure and affirmative choice before enabling, joining or reconnecting. A viewer can see the shared budget too. Explain background updates, retained copies and existing data. Do not describe family data as end-to-end encrypted.
- **Chooser transfers** rely on the specific user action and the expected destination. Lists, receipt text, codes, CSV exports and backups have different contents. Reassess if the app ever chooses the recipient, transfers unexpected fields or uploads independently.
- **Purposes** exclude ad targeting, marketing, developer news and online personalization for this code. Local quick-add suggestions and locally scheduled reminders do not create server collection. Confirm that no production service changes these facts. See [Google’s collection, sharing and purpose rules](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en).

## 4. How to use the CSV files

1. Open **Play Console → App content → Data safety**. Export your current answers before importing. An import overwrites existing answers.
2. Choose [offline CSV](data-safety-offline.csv) or [sync review CSV](data-safety-sync-REVIEW.csv) using the rule at the top. The drafts use the [official sample linked by Google](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en) with its example answers cleared. Each file has 763 response rows and one header. The human labels in that sample can differ from the current console.
3. Compare the machine-readable IDs with a fresh Console export. If the schema differs, use the tables above to complete the latest form manually. The sample lacks account methods, separate deletion questions and URLs. Complete those directly in Console. There has been no live import or submission.
4. The sync CSV deliberately answers the older general deletion question **FALSE** until an operational request mechanism is verified. This is a draft safeguard. It is **not** a way to release an account-enabled app without meeting deletion requirements. Once verified, answer the general question **Yes**, add the public URL and assess the separate partial-deletion question independently.
5. Preview the public summary. Compare every field with the final signed build, production configuration and privacy policy. Resolve all open items in the [audit](audit.md) before submitting.
