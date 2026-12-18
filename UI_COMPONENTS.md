# UI implementation

The 34 supplied Stitch HTML exports and accompanying token sheet guided the Android layouts. Screens share Material 3 components. Related tasks use a common view with a different route or mode. All example names, transactions and budget values are omitted from normal startup.

| Stitch screens | Entry points | Source |
| --- | --- | --- |
| 01–03 | Launch, onboarding, household setup | `lib/main.dart`, `features/onboarding/setup.dart` |
| 04 | Home, household switcher, quick actions | `features/dashboard/home.dart` |
| 05–07, 11 | Lists, list editor, details and Shopping Mode | `features/shopping_lists/lists.dart` |
| 08–10 | Item editor, Quick Add & Favorites, categories and reordering | `features/grocery_items/items.dart` |
| 12–20 | Checkout, budget, expense list and editor, receipt, history, history detail, reports | `features/budget/finance.dart` |
| 21–24, 33 | Family, invitations, member details, activity and account | `features/family/family.dart` |
| 25–28 | Calendar, reminders, reminder editor and inbox | `features/reminders/calendar.dart` |
| 29–30 | Backup, restore preview, import and export | `features/backup/files.dart` |
| 31–32, 34 | More, preferences, appearance and help | `features/settings/settings.dart` |

Paths beginning with `features/` are relative to `lib/`. Route registration, theme tokens, snackbars and the indexed five-tab shell live in `lib/app/app.dart`. Detail pages and forms use the outer navigator. The app preserves the primary branches when switching tabs. Shopping and checkout provide persistent bottom actions. Android back and app-bar back leave focused routes.

## Visual system

- Light mode uses #16803C on #F7F9F6, white cards and #DCFCE7 featured panels. Dark mode uses #86EFAC on #101713 with #18221B cards and #14532D featured panels.
- Android Roboto, tabular figures, 16 dp page padding, 12 dp input corners, 16 dp cards and 24 dp hero panels follow the references. Content is centered with a 680 dp maximum width.
- The basket, family, kitchen, receipt, wallet and logo are local PNGs extracted from the supplied exports. Android launch resources use a matching vector basket and checkmark.
- `core/widgets/shared.dart` defines shared panels, fields, month navigation, filters, confirmations, list tiles, status feedback, icons and form submission guards. Search is debounced. Chip strips scroll horizontally. Progress transitions account for reduced motion. Monetary summaries accompany the charts.

## Interaction checks

On a phone, create a list from Home. Add a fractional item, change quantity and actual cost, switch between Pending and Purchased, and use Select to move multiple items. In Shopping Mode, tap a row to check it or use its pencil to edit it. Review pending items before confirming checkout. Open the receipt and recreate the list. Switch between light, dark and system appearance under More.

For accessibility review, repeat with a large text scale and TalkBack, then rotate to landscape with the keyboard open. Check the calendar, chips, quantity controls, confirmation dialogs, error labels and bottom actions. The automated compact tests cover selected routes. Full assistive-technology and form-factor coverage remains a release check.
