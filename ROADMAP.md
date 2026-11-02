# Roadmap

What Bayarin does today is in the [README](README.md): the due list, varying bills with
estimates, bill scanning, electricity estimates, reminders (notifications on phones, `.ics` on the
web), renewals, auto-debit, history charts, English and Filipino, and JSON backup.

These are the next features, in the order they are being built. Each one is pure Dart logic with
unit tests where it can be, and works on the web app as well as the phone.

## Now

1. **Bill insights.** On History, call out what changed: a bill that came in well above its usual
   amount ("Meralco ₱4,210, 23% above your usual ₱3,420"), electricity kWh up or down against the
   last few months, and the month's total against the monthly average.
2. **Monthly budget.** Set a monthly limit for bills in Settings. The home card shows how much of it
   this month's bills use and turns red when they go over; the History chart draws the budget line.
3. **CSV export.** Download every payment as a spreadsheet (date, bill, category, amount, kWh, note)
   from Settings, for people who track spending in Sheets or Excel.
4. **Reminders polish.** A "still unpaid" reminder the day after a bill's due date (skipped for
   auto-debit), and the reminder plan moved into pure Dart so it is unit tested.
5. **Backup nudge.** Data lives only on the device, so remind people to back up when the last
   backup is over a month old, on the home screen and in Settings.

## Later

- **Android home-screen widget** with what is due this week. Needs native widget code and testing
  on a real phone.
- **Scanner flows.** Scan several bills in a row, crop before reading, and tuning from real photos.
  The ML Kit scanner has not been tried on a phone yet, so this waits for that.
- **Calendar view.** A month grid with due dates and renewals.
- **Notification actions.** "Mark paid" straight from a reminder, and tapping one opens the bill.
