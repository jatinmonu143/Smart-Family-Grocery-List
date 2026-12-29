# Screen and component guide

The Stitch assets and Material 3 tokens guide the Android implementation. The app uses flexible layouts, native pickers and current household records. Displayed financial figures come from receipts. Sample names, budgets and purchases in mockups are absent on first launch.

## Screen inventory

| Screen | Entry point |
| --- | --- |
| 01 Splash | Native launch background, then database startup with retry |
| 02 Onboarding | First launch, three steps with Skip |
| 03 Household setup | Finish onboarding or create a household from Home |
| 04 Home | Household selector, greeting, monthly summary, quick actions, active lists, reminders and recent purchases |
| 05 All lists | Lists tab with status, search and sort |
| 06 List editor | Create List or list menu → Edit |
| 07 List detail | Open a list card |
| 08 Item editor | Add Item or select an active item |
| 09 Quick add and favorites | List detail or More |
| 10 Categories | More → Grocery Categories |
| 11 Shopping mode | Start Shopping or Home → Shop Now |
| 12 Checkout | Complete Shopping after checking items |
| 13 Monthly budget | Budget tab with month and year picker |
| 14 Budget editor | Set Budget or Edit Budget |
| 15 Expenses | More → Expenses or Budget → View all |
| 16 Expense editor | Add Expense or Edit from a receipt |
| 17 Expense details | Select an expense |
| 18 History | More → Shopping History |
| 19 History details | Open a history record to view, share or recreate the list |
| 20 Reports | Budget → Reports or More → Reports |
| 21 Family | Family tab with household, profiles and shared lists |
| 22 Invite and join | Family → Account & sync → Invitations, when configured |
| 23 Profile and permissions | Family → member, or Add member for a local profile |
| 24 Sync status | Family → Sync status |
| 25 Calendar | More → Calendar, then select a day |
| 26 Reminders | More → Reminders |
| 27 Reminder editor | Add Reminder, open a reminder or use list actions |
| 28 Notification center | Bell on Home or More |
| 29 Backup and restore | More → Backup & Restore |
| 30 Import and export | More → Import & Export |
| 31 Settings | More → Application Settings, including currency, units and shopping preferences |
| 32 Appearance | More → Theme & Appearance |
| 33 Account | Family or More → Account & Sync |
| 34 Help | More → About & Help, including Flutter open-source licenses |

History and expense detail use a shared receipt component. Shopping and detail share the item renderer with different controls. Dark themes, data-free views, pending sync, permission denial and unavailable records are states of working screens. Account and invitation controls require a configured binary.

## Reusable design

- `groceryTheme` defines light and dark color schemes. Emerald primary actions, mint budget panels, teal collaboration accents, amber warnings and red overspend cues are paired with text. Android supplies the platform sans-serif font. Financial headings use tabular numerals.
- `frame` supplies SafeArea, a scrollable column up to 720 logical pixels wide, app bar, floating action and a focused bottom action area. The main destinations use a persistent five-tab navigation bar. Forms and checkout can use the full viewport.
- `panel` uses a thin outline and a 16-pixel radius, increasing to 24 for highlights. Fields use 12-pixel corners. Main buttons have a minimum 52-pixel height and 14-pixel corners. Chips scroll horizontally. Dashboard actions switch to two columns for narrow screens or larger text.
- `field`, `select`, `dateField`, `monthBar`, `options` and debounced search share input behavior. Form controllers and timers are disposed with the page. Validation messages keep the entered values on screen.
- `progress` animates changes and respects disabled animations. Category expansion, item highlighting and undo feedback accompany purchases. Long-press an item for bulk selection. The chart painter draws a donut with a textual key. Horizontal bars and monthly trends retain their numeric labels.
- Bundled images include the grocery basket, wallet and food illustration, wallet icon and supplied basket/checkmark branding. The Android adaptive launcher uses the same artwork.

Compact width and increased text scale have automated coverage. Full TalkBack navigation, very large text, every landscape keyboard combination and physical tablet testing remain release checks.

