# Weighbridge Slip Digitizer — gross, tare, net tied to farmer, lot and rate

At collection centres and mandi gates, gross, tare and net are scribbled on a paper
kanta slip, and the link to the farmer, the lot and the agreed rate is gone before the
slip reaches the office. This Flutter app (Android and iOS) records the weighment on a
numbered gate slip tied to the farmer, the lot and the rate, checks the arithmetic as it
is typed, prints or shares the slip, and feeds the farmer's payout ledger — offline, on
the phone.

Explainer site: **https://sreenivas-sadhu-prabhakara.github.io/weighbridge-slip-digitizer/** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) (MSME-141).

## What it does

- **Capture the slip.** Photograph the paper weighbridge slip (or pick a photo already on
  the phone) and type its figures: gross and tare, or only the net when that is all the
  paper shows. The photo is kept with the digital slip as evidence.
- **Tie it to farmer, lot and rate.** Every slip names the farmer (new farmers are added
  from the form), the lot code, produce, vehicle, the weighbridge's own slip number and
  the agreed rate per kg, per quintal (100 kg) or per tonne.
- **Compute and check.** Net = gross − tare; payable = net − bags × empty-bag weight −
  any other agreed deduction (which must have a reason); amount = payable × rate, in whole
  grams and paise/centavos, rounded once, half up. Blocking errors and warnings are listed
  below.
- **Print or share.** A 32-column ASCII slip (58 mm thermal-printer width) goes to the
  share sheet — a Bluetooth printer app, WhatsApp, SMS — with the photo attached.
- **Payout ledger.** Each live slip adds to the farmer's account; payouts and advances
  (cash, UPI, bank, GCash, with a reference) come off it. The farmer's page shows every
  line with a running balance and a shareable statement. Totals owed and advances out
  are on the first screen.
- **Lots.** Net, deductions, payable weight, value and average rate per lot.
- **Audit trail.** Gate slip numbers only count up; a wrong slip is **voided with a
  reason**, never deleted, and stays in the book and in the CSV.
- **Export.** CSV of every slip and of the payout ledger (balances + every payout).

### The checks

| Blocking (cannot save) | Warning (can save anyway) |
| --- | --- |
| No farmer, no lot code, no rate | Reading not a multiple of the scale interval *e* |
| A weight that is not a number (max 3 decimals) | Reading above the scale's Max / below its Min |
| Gross without tare, or tare without gross | Scale verification date passed, or within 30 days |
| Tare not below gross | Same paper slip number already entered for that scale |
| Net on the paper ≠ gross − tare | Only the net recorded (no gross/tare) |
| Bag weight without a bag count; bad bag count | No photo of the paper slip |
| "Other" deduction without a reason | |
| Deductions that leave nothing payable | |

## Who it's for

Collection-centre and trader gate staff — FPO and dairy/produce collection centres,
commission agents and traders at mandi gates in India, and buying stations and traders
in the Philippines — who weigh farmers' loads on a weighbridge or platform scale and pay
out against those weights.

## The named rules it implements

| Rule | Where | What the app does with it |
| --- | --- | --- |
| Legal Metrology Act, 2009 and Legal Metrology (General) Rules, 2011 | India | Weighing instruments used in trade must be verified and stamped. Each scale carries a user-entered *verified until* date and certificate number; slips warn when it has passed or is within 30 days. The re-verification period is not encoded — check current rules. |
| Republic Act No. 9236, National Metrology Act of 2003; weights-and-measures verification and sealing (DTI / local government) | Philippines | Same verification date and seal number fields and warnings. Who seals your scale, and how often, is not encoded — check current rules. |
| Max, Min and scale interval *e* of non-automatic weighing instruments (OIML R 76 terms, as on the data plate) | Both | Readings are checked against the Max, Min and *e* you copy from the data plate. No values are assumed. |
| Deductions from a farmer's produce | Both | Every deduction is explicit, with a reason, on the farmer's slip. Whether a deduction is allowed in your market is not decided by the app — check current rules. |

## Install and run

Flutter 3.44 or newer with Dart 3.12.

```sh
flutter pub get
flutter run                 # on a connected phone or emulator

flutter test                # weighment, deduction, rate, ledger, storage and UI tests
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
```

The camera is opened through the phone's own camera app; if there is no camera or the
clerk refuses, the slip is entered by hand and saved with a "no photo" warning.

### Where the data is stored

`<app documents>/weighslip/book.json` (written to a temp file and renamed, so a crash
never leaves half a book; a corrupt file is set aside, not overwritten) and
`<app documents>/weighslip/photos/<slip-id>.jpg`. Exports are written to
`.../exports/` and handed to the share sheet. No account, no server, no sync, no
analytics; the release Android manifest has no `INTERNET` permission.

### How the code is laid out

```
lib/
  domain/   pure Dart, no Flutter imports (a test enforces this)
    money.dart        integer paise/centavos, parsing, Indian/western grouping, half-up rounding
    weight.dart       integer grams, kg parsing/formatting, rate units (kg, quintal, tonne)
    book.dart         farmers, scales, slips, payouts, voids, balances, statements, lot totals, JSON
    slip_check.dart   the gate form's draft → derived figures + blocking errors + warnings
    slip_text.dart    printable slip, farmer statement, CSV exports
  data/     file storage (book + photos) and the camera/share-sheet wrapper
  ui/       screens: today, slip form, slip, farmer account, lots, settings
test/       unit tests per rule, store/file tests, widget tests of the whole flow
docs/       the explainer site published with GitHub Pages
```

Money is integer minor units and weight is integer grams everywhere: `amount =
round_half_up(payable_g × rate_minor / grams_per_rate_unit)` is the only rounding.

### Dependencies

| Dependency | Why |
| --- | --- |
| `image_picker` | Opens the phone's camera / gallery to photograph the paper slip. |
| `path_provider` | Finds the app's private documents folder for the book and photos. |
| `share_plus` | Hands the slip, statement or CSV to a printer app, chat or mail. The app never sends anything itself. |
| `flutter_lints` | Lint rules, development only. |

## Scope and accuracy — what it does NOT do

- **No OCR.** The photo is evidence; the figures are typed. Reading the photo
  automatically was left out to keep the app offline, small and predictable.
- **No link to the weighbridge indicator** (serial/RS-232/Bluetooth). Figures are copied
  from the paper slip or the display.
- **One phone, one book.** No cloud sync, no multi-user gate, no automatic backup — use
  the CSV export.
- **Direct printing** is through the share sheet to a printer app you already have; the
  app has no printer driver of its own.
- **Not a legal weighment certificate**, and it does not decide whether a scale is
  legally fit for use or whether a deduction is lawful. It encodes no verification
  period, market fee, commission, cess or tax — all of those are outside it or are
  user-entered. The 30-day "due soon" warning is a reminder window chosen by this app,
  not a legal figure.
- **Rate units** are kg, quintal (100 kg) and tonne. Other local units (e.g. a cavan or
  a maund) must be converted to one of these before entry.
- **Payout ledger** records slips and payouts; it does not pay anyone, compute interest,
  or replace your accounts. An advance shows as a negative balance on that farmer only.
- **English-only interface.**
- Decisions made without asking: slip numbers are per phone; "other" deductions require a
  reason; a net on paper that disagrees with gross − tare blocks the save (clear the net
  field to use gross − tare); a scale used on any slip cannot be removed.

MIT licensed. Part of Open MSME.
