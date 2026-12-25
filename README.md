# Bayarin

**Bills and renewals for Filipino households.** Bayarin reminds you before your Meralco, water, internet, rent and credit card bills are due, reads a photo of a bill to record it, and warns you early when your passport, driver's license or car registration is about to expire.

Built with Flutter for Android, iOS and the web. Data stays on the device: there is no account and no server.

**Try it:** [bayarin-3q5.pages.dev](https://bayarin-3q5.pages.dev) (web version; scanning and notifications need the phone app).

<p align="center">
  <img src="docs/screenshot.png" alt="Bayarin on a desktop browser" width="72%">
  <img src="docs/screenshot-mobile.png" alt="Bayarin on a phone" width="22%">
</p>

## Features

- **Due list.** Overdue bills, what is due in the next 7 days, and what is coming up, with a monthly paid/left total. One tap marks a bill paid, with Undo.
- **Bills that change every month.** Meralco, water and credit cards can have no fixed amount. Enter each bill when it arrives, scan it, or let Bayarin estimate from the average of your last three payments.
- **Bill scanning.** Take a photo and Bayarin reads the total amount due, due date, kWh used, billing period and account number with on-device OCR (Google ML Kit). It is tuned for Meralco, with fallbacks for Maynilad, Manila Water, PLDT, Converge, Globe, SSS, PhilHealth, Pag-IBIG and the major credit cards. You review what it read before anything is saved, and the photo is kept with that cycle.
- **Electricity estimate.** Turns kWh into pesos using Meralco's published typical bills, or any utility's DOE residential rate, both from [Presyo](https://presyo.pages.dev).
- **Reminders.** Local notifications on Android and iOS, scheduled on the phone so they fire with the app closed: a few days before, on the due date, and a "still unpaid?" nudge the day after. Each has "Mark paid" and "Remind me tomorrow" buttons that work without opening the app. Browsers cannot do this, so the web app exports an `.ics` calendar file with recurring events and alerts instead.
- **Home-screen widget (Android).** Overdue bills and what is due in the next 7 days, with the total; estimates are marked with `~`. Tap a bill to open it. Amounts can be hidden in Settings, since others can see a home screen. New: it has not been tried on a real phone yet.
- **Renewals.** Passport, license, LTO registration, PRC, NBI, insurance and business permits. For cars and motorcycles it works out the deadline from the plate's last two digits (LTO's renewal schedule). "I renewed it" moves the expiry forward by the document's usual validity.
- **Auto-debit.** Bills charged automatically are marked paid on their due date.
- **History.** Monthly spending chart, breakdown by category, and a per-bill chart with kWh. A "What changed" card calls out bills well above or below their usual amount.
- **Calendar.** A month grid of due dates and renewals, from the Bills tab.
- **Paid with.** Record whether a bill went through GCash, Maya, a bank, a card, over the counter or cash; History totals the month by method.
- **Year in review.** The year's total, the biggest bills and the change from the year before.
- **Search.** Find a bill by name, category or account number.
- **Budget.** An optional monthly limit: the home card says how far under or over the month is, and the History chart draws the line.
- **Backup and export.** JSON backup and restore, a reminder to back up when the last one is over a month old, and every payment as CSV for Sheets or Excel.
- **The rest.** English and Filipino, light and dark themes, phone and desktop layouts, and sample data for trying it out.

## Stack

| | |
|---|---|
| UI | Flutter 3.35, Material 3 |
| State | Riverpod 3 (`Notifier`, no code generation) |
| Routing | go_router (`StatefulShellRoute` for the tabs) |
| Storage | shared_preferences (JSON) |
| OCR | google_mlkit_text_recognition, on device |
| Reminders | flutter_local_notifications, `.ics` export on the web |
| Charts | fl_chart |
| Home-screen widget | Kotlin, `RemoteViews`, no plugin |

## Code layout

```
lib/
  models/models.dart      Bill, Statement (one cycle's actual bill), Payment, Renewal
  logic/                  Pure Dart, unit tested
    schedule.dart         Due dates, overdue cycles, month totals, auto-debit
    bill_parser.dart      Reads amounts, dates, kWh and account numbers out of OCR text
    ics.dart              iCalendar export (RRULE, VALARM, line folding)
    reminders.dart        Which notifications to schedule, and when
    widget_snapshot.dart  What the Android widget shows, a day at a time
    insights.dart         Bills that came in well off their usual amount
    csv.dart, backup.dart Payments CSV export, when to suggest a backup
    calendar.dart         What falls on each day of a month
    search.dart           Bill search
    lto.dart              LTO plate-ending renewal schedule
    power.dart            Meralco and DOE rate estimates
  state/store.dart        Riverpod store, settings, English/Filipino strings
  services/               Notifications and their buttons, home-screen widget, scanner, Presyo fetch, file save/pick
  screens/                Home, bills, bill detail/form, renewals, history, year, calendar, scan, estimate, settings
  ui/                     Shell (bottom bar or side rail), shared widgets, formatting
android/app/src/main/kotlin/  DueWidget draws the snapshot; the provider and application class say when
```

A bill's schedule is its first due date plus an interval in months. Payments and statements attach to a scheduled cycle, so a Meralco bill whose printed due date drifts a few days still lands on the right month.

The widget never starts Flutter. Every change to the bills saves a worded snapshot of the next 30 days; native code picks the current day in Manila time and redraws when the snapshot changes, just after midnight, and after a reboot or a clock or time-zone change. If the app has not been opened for 30 days, the widget asks for that instead of guessing. It follows the phone's light or dark mode, not the theme picked in the app.

Scanning rebuilds rows from ML Kit's line boxes before parsing, because bills print labels and amounts in separate columns that OCR reads as separate blocks.

## Running

```bash
flutter pub get
flutter run                 # a connected phone or emulator
flutter run -d chrome       # the web app (no scanning or notifications)
flutter test                # logic and widget tests
flutter test integration_test   # on an Android emulator: reminder buttons, and drawing the widget
```

Release builds for the web go to Cloudflare Pages:

```bash
./scripts/release.sh               # build and deploy
./scripts/release.sh --no-deploy   # build only, into build/web
```

The app icon is drawn by `assets/icon/make_icon.py`; regenerate the platform icons with `dart run flutter_launcher_icons`.

## Data sources

Electricity rates come from Presyo's published JSON (`presyo.pages.dev/data/power/`), which parses Meralco's monthly residential bill tables and DOE's utility rate sheets. Estimates are approximate: arrears, taxes and adjustments change the real bill.
