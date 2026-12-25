# Roadmap

What Bayarin does today is in the [README](README.md): the due list, varying bills with
estimates, bill scanning, electricity estimates, reminders (notifications on phones, `.ics` on the
web), renewals, auto-debit, history charts, English and Filipino, and JSON backup.

Each feature keeps its logic in pure Dart with unit tests where it can, and works on the web app
as well as the phone.

## Done

1. **Bill insights.** On History, call out what changed: a bill that came in well above its usual
   amount ("Meralco ₱4,210, 23% above your usual ₱3,420") or well below it, with electricity kWh
   against the last few months.
2. **Monthly budget.** Set a monthly limit for bills in Settings. The home card says how far under or
   over this month's bills are, in red when over; the History chart draws the budget line.
3. **CSV export.** Download every payment as a spreadsheet (date, bill, category, amount, kWh, note)
   from Settings, for people who track spending in Sheets or Excel.
4. **Reminders polish.** A "still unpaid" reminder the day after a bill's due date (skipped for
   auto-debit), and the reminder plan moved into pure Dart so it is unit tested.
5. **Backup nudge.** Data lives only on the device, so remind people to back up when the last
   backup is over a month old, on the home screen and in Settings.
6. **Paid with.** Record how a bill was paid (GCash, Maya, bank transfer, card, over the counter,
   cash) on the pay sheet, remembered per bill. History breaks the month down by method, and the
   CSV gets a column for it.
7. **Calendar view.** A month grid on the Bills tab with each day's bills and renewals, colored
   paid, due or late. Tap a day to see what is on it.
8. **Year in review.** On History, a year's total, the biggest bills, and the change from the year
   before, per bill and overall.
9. **Find a bill.** Search the Bills tab by name or account number, and filter by category.
10. **Notification actions.** "Mark paid" and "Remind me tomorrow" straight from a bill reminder, with
    the app open or closed, and tapping a reminder opens what it is about. Not yet tried on a phone.
11. **Android home-screen widget.** Overdue bills and what is due in the next 7 days, with the total,
    in a small or a wide size. Tapping a bill opens it, and Settings can hide the amounts. Not yet
    tried on a real phone: placing it, resizing it, the midnight change and TalkBack need a look.

Features 6 to 9 were written while builds and tests were on hold, so they still need a
`flutter analyze`, a `flutter test` run and a look on the web app.

## Later

- **Scanner flows.** Scan several bills in a row, crop before reading, and tuning from real photos.
  The ML Kit scanner has not been tried on a phone yet, so this waits for that.
