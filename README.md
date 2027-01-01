# DuitKu

[Bahasa Indonesia](README.id.md) | **English**

A daily money-management app for Android, built for people who don't want to fuss over logging every expense.

Set up your spending items, then just tick them off when they're paid. The app works out your remaining balance, your daily allowance, and whether your money will last until the next payday. All data stays on your device: no server, no internet.

## Modes

There are two modes, switchable at any time in the Settings tab. Each has its own balance and history.

- **Unemployed** — one balance, daily items, and a "how many days will this last" estimate based on what you have.
- **Employed** — salary, pay period, savings, and multiple wallets (Cash, m-Banking, e-Wallet, etc.).

## Features

### Language
- The interface is available in **Bahasa Indonesia** and **English**, chosen in Settings → Bahasa / Language. Names of your own items and wallets are not translated. Notification-reader keywords stay in Indonesian because bank and e-wallet notifications are in Indonesian.

### Spending items
- **Flexible frequency** — every day (optionally on certain weekdays only), per pay period (e.g. twice a month), every few weeks (e.g. every 2 weeks on Friday), or **every N days** (e.g. every 2 days, every 7 days) with a number of times per round.
- **Daily checklist** — tick an item once it's paid and the balance drops right away. Unticking restores the balance.
- **Progress items** — for spending that happens in bits or many times (e.g. snacks, top-ups). Shown as a progress bar; each entry records an amount and a note, and the item disappears from Home once its budget is reached.
  - Progress is counted per **round** according to the item's frequency: daily = today; per period = since the last payday (Employed) or the start of the month (Unemployed); every few weeks and every N days = the latest round. A new round always starts from 0, even if the previous target wasn't reached.
  - With "N times per round", once one budget is filled the item shows up again from 0 until N times are reached.
- **Variable price** — for items like mobile data or promos. When ticked, you enter the price you actually paid. If the last 3 are often above budget, the app suggests raising the default.
- **Priority items** (Employed) — non-priority items are hidden automatically when the balance runs short.

### Faster expense logging
- **Auto item** — the "- Expense" dialog offers items as chips. The item is picked from your note: notes you've filed under an item before are recognised again (e.g. "Bakso D Munjul" → Snacks), as are notes that mention an item's name ("Fuel", "Snacks at work"). You can still change it before saving. Items whose budget is used up still accept expenses, so you can see when you've gone over.
- **Quick chips** — notes used at least 3 times in the last 60 days appear as "Frequent" chips (e.g. "Parking · 2,000"). Tap one to fill in the amount, note, item, and wallet at once; rare ones (once a year, etc.) don't appear.
- **Daily reminder** — Settings → Reminder & History. A notification at your chosen time to log cash spending and purchases that send no notification (e.g. ShopeePay when shopping on Shopee).
- **Tidy up old history** — Settings → Reminder & History. Links old entries without an item to the right item based on their notes; you can review and untick everything first. Balances don't change.

### Wallets (Employed)
- **Multiple wallets** — create as many as you need, each with a type (Cash, m-Banking, e-Wallet, Other). Add, edit, and delete them in Settings.
- **Savings wallet** — wallets marked as savings don't count toward day-to-day spendable money. You need at least one regular wallet and one savings wallet.
- **Remembers your last wallet** — the wallet you picked last becomes the default in the next dialog, so you don't keep switching away from Cash. Applies to expenses, income, salary, to/from savings, progress items, and variable-price items. The Transfer dialog remembers its own From/To pair. The choice is saved in `data.json`, so it survives closing the app.
- **Transfer between wallets** — move money between wallets, including to or from savings, with a ⇅ swap button.
- **Set balance manually** — correct a wallet's balance. The difference is logged as an adjustment in history.

### Salary and pay period
- **Salary input** — choose the destination wallet. The savings percentage is deducted and moved to the savings wallet automatically, with the savings amount and the spendable remainder shown live as you type.
- **Salary settings** — set the salary amount, period length (days), and savings percentage.
- **Pay period** — a progress bar for the day of the period, and a countdown to the next payday.
- **Extra income** — log money that comes in outside your salary.

### Warnings and automatic calculations
- **Needs summary** — estimated priority and non-priority needs until payday, compared with your balance, plus free money per day.
- **Spending exceeds salary warning** — shown when adding or editing an item if total spending per period is more than your spendable salary.
- **Automatic balance check** — after each transaction, the app tells you if the balance is limited (non-priority items hidden), critical, or needs a top-up from savings.
- **Top-up from savings** — if the balance can't cover priority items but savings can, the shortfall is taken from savings and logged. The amount is rounded up to a multiple of Rp50,000 or Rp100,000 like an ATM withdrawal (or the exact shortfall, your choice). If savings can't cover the next multiple, whatever is there is taken. Can be turned off in Settings → Top-up from Savings; when off, you only get a warning and a suggested amount.

### History
- **Daily recap** — transactions grouped by date with total in and out, plus a daily bar chart.
- **Pay-period filter** — view all time or a single pay period (Employed).
- **Wallet labels** — each transaction shows its source and destination wallet when you have more than one.
- **Delete a transaction** — swipe the row left. Balances, checklist ticks, and price-trend records are restored to how they were. Deleting a salary also deletes its savings deduction. Balance adjustments and automatic bookkeeping entries can't be deleted on their own.
- Transfers between wallets and balance adjustments don't count as income or expense in the recap.
- **Calendar view** — the History tab has three views: List, Calendar, and Summary. In Calendar, each date shows total out (red) and in (green) in short form (e.g. -25k, +1.2m). Tap a date to see its transactions below the calendar; rows can still be swiped to delete. The ‹ › buttons change month within the selected range, and active filters still apply.
- **Tappable summary** — in Summary, each row under "Spending per wallet" and "Spending per item" can be tapped. A wallet shows its breakdown per item; an item shows its breakdown per wallet; both are sorted largest first, followed by all transactions from largest. Tap an item inside a wallet to see only that item's transactions in that wallet. The "Other" row opens the rest.

### Backup and reset
- **Export and Import** — save all data to a `.json` file via a Save As dialog, and load it on another device. Import replaces the active data and rejects files that aren't DuitKu data.
- **Reset** — reset today, reset balances, reset history, or reset everything. All of them ask for confirmation.
- **Automatic migration** — data files from older versions are opened and migrated without losing data (current schema is version 3).

### Reading payment notifications (in the background)
- Handled by a native Kotlin service (`DuitkuNotifListener`), not a plugin. Notifications with an amount are saved to a file queue, `notif_queue.jsonl`, so they **aren't lost even if the app is closed or killed by the system**. When the app opens, the queue moves into "Awaiting confirmation".
- `KeepAliveService` shows a persistent notification (like a VPN app) so the process isn't killed, checks the listener every 15 minutes, and reconnects it if it drops.
- `BootReceiver` starts the service again after the phone restarts or the app is updated.
- Settings has a "Keep running in the background" panel with status and shortcuts to battery optimisation, Autostart (Xiaomi/Redmi), and App info.
- **Items when confirming notifications** — outgoing transactions from notifications get their item guessed right away (from the note or your history, e.g. "ShopeeFood" → Snacks), shown on each "Awaiting confirmation" row. Tap a row to change the item, wallet, amount, or note. The transaction date follows the date the notification arrived.
- **Ads filtered out** — promo notifications from registered apps don't land in "Unread".

## Structure

```
lib/
  main.dart          -> app shell (app bar, bottom nav, saving data)
  models.dart        -> data structures, schema migration, read/write data.json
  logic.dart         -> all business logic (transactions, periods, recaps, warnings)
  dialogs.dart       -> amount, salary, transfer, wallet form, item form dialogs
  i18n.dart          -> Indonesian / English text
  import_export.dart -> export and import data.json
  notif_parser.dart  -> recognises amounts and transaction types in notifications
  notif_service.dart -> bridge to the native notification service, confirm queue
  theme.dart         -> colour palette and theme (dark by default)
  widgets/
    common.dart      -> stat cards, item rows, history rows, recap, charts, etc.
  screens/
    beranda_tab.dart     -> stats, daily checklist, action buttons
    alokasi_tab.dart     -> manage items (add, edit, delete)
    riwayat_tab.dart     -> history list, calendar, summary
    pengaturan_tab.dart  -> mode, salary, wallets, language, backup, reset
    notif_settings.dart  -> notification reader settings and diagnostics
    pending_sheet.dart   -> "Awaiting confirmation" list
    relink_sheet.dart    -> tidy up old history
android/app/src/main/kotlin/com/example/duitku/
  DuitkuNotifListener.kt, KeepAliveService.kt, BootReceiver.kt,
  NotifQueue.kt, DailyReminder.kt, MainActivity.kt
```

## Running

1. Install the Flutter SDK: https://docs.flutter.dev/get-started/install
2. Open the project folder and fetch dependencies:

   ```bash
   flutter pub get
   ```

3. Prepare the app icon at `assets/icon.png` (used by `flutter_launcher_icons`, see `pubspec.yaml`).
4. Connect an Android phone (with USB debugging on) or start an emulator, then:

   ```bash
   flutter run
   ```

5. To build the APK:

   ```bash
   flutter build apk --release --split-per-abi
   ```

   The APKs are in `build/app/outputs/flutter-apk/`. Most phones use `app-arm64-v8a-release.apk`.

## Data storage

Data is stored locally in `data.json` in the app's documents folder. There is no connection to any server or the internet at all. Use Export in the Settings tab to make a backup or move your data to another device.

## Support this project

DuitKu is free and open source. If it helps you manage your money, you can buy the developer a coffee ☕

[![PayPal](https://img.shields.io/badge/PayPal-mdiaznf23-00457C?style=for-the-badge&logo=paypal&logoColor=white)](https://www.paypal.com/paypalme/mdiaznf23)
[![Trakteer](https://img.shields.io/badge/Trakteer-mdiaznf23-BE1E2D?style=for-the-badge)](https://trakteer.id/mdiaznf23)

- **PayPal** — for supporters outside Indonesia.
- **Trakteer** — for supporters in Indonesia (QRIS, e-wallets, bank transfer).

Other kinds of support mean a lot too: star ⭐ this repo, report bugs in [Issues](https://github.com/MDiaznf23/Duitku/issues), or send a pull request.
