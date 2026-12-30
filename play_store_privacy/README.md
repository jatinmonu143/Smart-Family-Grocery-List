# Smart Family Grocery List · Privacy pack

**Android 1.0.0 (1)** · English · 30 December 2026

| File | How to use it |
|---|---|
| [Privacy policy](public/privacy-policy.html) | Public-facing, mobile-friendly policy with conditional Supabase sections. The same text is bundled in Flutter. |
| [Deletion page](public/delete-account.html) | Companion web resource for people who lost access, uninstalled or need help with a sole-owner household. |
| [Data safety guide](data-safety.md) | Select one declaration for the entire package. Includes current manual account and deletion questions, conditional provider fields and sharing exceptions. |
| [Offline CSV](data-safety-offline.csv) | For a package with only local-only builds on all covered tracks. |
| [Optional sync CSV](data-safety-sync-REVIEW.csv) | Working draft for any covered build offering online accounts. Do not submit before reviewing cloud logs and fixing account erasure. |
| [Audit and release checks](audit.md) | Permissions, SDKs, flows, tests, retention limits, evidence and release blockers. |

**Publication status** — Local files only. No public URL, verified privacy mailbox, hosted retention schedule or production account-deletion process was supplied. Both public pages point to the package’s Google Play App support entry. Add the monitored address directly before publishing, confirm the developer identity and fill in real retention details. Complete the [release checklist](audit.md#release-checklist). Publish only the contents of `public/`. Keep the two pages together.

Edit [privacy-policy.md](privacy-policy.md) and [delete-account.md](delete-account.md) in the project. These sources use simple paragraphs and level-two headings. Run `python3 tool/build_privacy.py` from the project root to update the HTML and Flutter text. A direct email in the source becomes a clickable email link on the web. Run `python3 tool/build_privacy.py --check` to verify the copies match and rebuild the app when the policy changes.

The accompanying ZIP is a distribution copy of this folder. Source-code links in the audit refer to the original Flutter repository. No credentials, customer records, APKs or project configuration files are included.
