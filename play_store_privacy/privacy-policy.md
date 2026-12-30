# Privacy policy

Smart Family Grocery List · Android · Updated 30 December 2026

You can plan, shop and track spending without an online account. If you only use the app locally, we do not receive your grocery records. In versions with family sync, signing in sends account information to Supabase. Connecting a household also sends its shared records, including changes made offline.

## Who is responsible and how to reach us

We are the developer listed for Smart Family Grocery List on Google Play. For questions, corrections, access or deletion requests, open this app’s Google Play listing, expand App support and use the developer email shown there. Include the app name and your request. Never send passwords, codes, tokens or backup files.

If you contact us, we and our email provider receive the address and details you send. We use them to verify and respond to your request. Send only what we need to identify the issue or account.

## What stays on your device

To organize your shopping, the app saves household and display names, member roles, shopping lists, items, quantities, prices, categories, assignments, dates, notes, favorites, purchases, budgets and preferences. It uses these records to show shopping progress, history, spending reports and suggestions.

A payment method is a label such as Cash, UPI or Debit Card. The app does not process payments or ask for bank account numbers, card details or PINs. Keep sensitive details out of names and notes.

Android keeps the app’s database in private app storage. The database has no separate app-level encryption. Anyone able to open the app on an unlocked device may see downloaded records, even after sign-out. Use a device screen lock.

## Reminders and Android access

Reminders, notification history, favorite templates and app settings stay out of family sync. Android stores schedules locally so reminders can resume after a restart. If you allow notifications, reminders and budget or family alerts may show private details on your screen. You can turn them off in Android settings.

The app uses internet and network status access for online features and can resume scheduled work after a restart. It does not read your address book or device calendar, request GPS, camera or microphone access, or scan your files. We do not sell personal data or use advertising or third-party behavioral tracking SDKs.

## Files and copies you choose to share

When you select a file, the app reads it to import groceries or restore a backup. Imported items in a connected list can sync. Restoring a backup replaces local data, disconnects restored households from sync and requires saving a safety copy. It does not erase the online household.

Lists, receipt text, CSV files, invitations and backups can leave your device through the apps, file providers or recipients you choose. Receipt text can include notes. A full backup covers all local households and preferences and can contain member IDs, reminders and records marked deleted. It excludes sign-in tokens. Backups are readable unless you set a backup password, which enables AES-256-GCM encryption on the device. Text and CSV exports are readable.

Check the destination and contents before sharing. Other services handle copies under their own policies. Delete exported files separately. We cannot recall copies saved by recipients.

## Optional accounts and family sync

If Account & Sync says “Family sync is not configured”, the online features below do not operate in your build. Simply creating a local profile does not create an online account.

When you create an account or sign in, Supabase Auth receives your email and password to authenticate you. It stores a password hash. An email provider may deliver a verification message. The app keeps your account ID, session tokens and expiry in secure device storage. Signing in can resume sync for households already linked to that account.

When you enable sync, Supabase stores the selected household’s name and currency, member names, roles and account links, categories, lists, items, assignments, prices, dates, checkmarks, notes, purchases, stores, payment labels and budgets. This can include profiles you added for other people and records previously marked deleted. Tell people before adding their information. Other unlinked households stay local.

Joining sends your invitation code and display name and links your account to the household. The service uses IDs, timestamps, revisions and change records to manage access, prevent duplicate updates and reconcile edits. An invitation code can give someone access until used, revoked or expired after 48 hours. Share it privately.

Connected households can update while the app is open or in the background. Changes made offline wait on your device and may upload when the network returns. The app receives update signals and fetches the changed records. To pause automatic updates for a household, open More → Account & Sync and turn off Synchronize this household. Queued changes can upload later.

## Who can see synced data

Supabase provides authentication, database hosting and live updates for us. Its infrastructure and email delivery providers may process data for these services. Connections use encrypted HTTPS and secure WebSockets in release builds. Our service can read synced data. Family sync does not use end-to-end encryption.

Household members, including viewers, can receive copies of all shared records, including budgets, spending and member details. Owners manage membership and permissions. Editors can change lists, items and purchases. Removing a member stops future authorized access but cannot erase copies already downloaded.

Online requests expose your IP address, app or client details, account and session events, request times, response status and technical information to the service. Its network providers may infer a city or region from the IP address. These records help operate the service, investigate errors and protect accounts. We do not use this information for advertising.

## Retention and deletion

On your device, records stay until you remove or replace the local data. Deleting an individual entry can hide it while preserving its fields for history and sync. More → Application Settings → Reset local data removes all households, preferences and pending changes from the app database on this device. To remove remaining app storage, including cached files and schedules, clear the app’s storage in Android settings. Neither action deletes online data or external backups.

Online records remain as long as the service holds the household. The current service has no automatic expiry for shared records, entries marked deleted, expired invitation records or change identifiers. Sign-out removes the saved session on this device. Leaving a household keeps a local copy.

For online deletion, first transfer any household you own to another connected member, then use More → Account & Sync → Delete online account. If you are the only member, cannot transfer ownership, have lost access or have uninstalled the app, request deletion by email through App support. Include your account email and ask to delete your account and associated data. We may need to verify ownership.

The in-app action removes the online login and memberships. It can leave profile names, account references, shopping history and other shared records on the service. Contact us to request removal of remaining personal data. Operational logs and recovery backups can persist until their configured retention periods end. This action cannot erase other people’s downloaded copies, your local records or exported files.
