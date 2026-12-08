/// The slip handed back to the farmer, and the exports for the office.
///
/// The printed slip is plain text, 32 characters wide — the width of a 58 mm
/// thermal printer — using ASCII only, so it prints on the cheap Bluetooth
/// printers gate staff already have and reads correctly when pasted into a
/// chat message.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'book.dart';
import 'money.dart';
import 'weight.dart';

const int slipWidth = 32;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `08 Dec 2026 14:05`.
String formatDateTime(DateTime d) =>
    '${formatDate(d)} ${d.hour.toString().padLeft(2, '0')}:'
    '${d.minute.toString().padLeft(2, '0')}';

/// `08 Dec 2026`.
String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// `label ........ value` on one 32-column line; a value too long for the
/// line goes on its own line, right-aligned.
String _row(String label, String value) {
  final room = slipWidth - label.length - value.length;
  if (room >= 1) return '$label${' ' * room}$value';
  final cut = label.length > slipWidth ? label.substring(0, slipWidth) : label;
  return '$cut\n${value.padLeft(slipWidth)}';
}

/// Wraps free text to the slip width at spaces.
List<String> _wrap(String text) {
  final lines = <String>[];
  var line = '';
  for (final word in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    if (line.isEmpty) {
      line = word;
    } else if (line.length + 1 + word.length <= slipWidth) {
      line = '$line $word';
    } else {
      lines.add(line);
      line = word;
    }
  }
  if (line.isNotEmpty) lines.add(line);
  return lines;
}

String _centre(String s) {
  if (s.length >= slipWidth) return s;
  return '${' ' * ((slipWidth - s.length) ~/ 2)}$s';
}

/// The slip as text, for printing or sharing.
String slipText(Slip slip, Book book) {
  final c = book.currency;
  final farmer = book.farmerById(slip.farmerId);
  final scale = book.scaleById(slip.scaleId);
  String kg(int g) => formatKg(g, grouping: c.grouping);
  final rule = '-' * slipWidth;
  final out = <String>[
    if (book.centerName.isNotEmpty) ..._wrap(book.centerName).map(_centre),
    _centre('WEIGHMENT SLIP'),
    rule,
    _row('Slip no', '#${slip.no}'),
    _row('Date', formatDateTime(slip.at)),
    if (slip.paperSlipNo.isNotEmpty) _row('Kanta slip', slip.paperSlipNo),
    if (scale != null) _row('Scale', scale.name),
    rule,
    _row('Farmer', farmer?.name ?? 'Unknown farmer'),
    if (farmer != null && farmer.village.isNotEmpty)
      _row('Village', farmer.village),
    if (farmer != null && farmer.code.isNotEmpty) _row('Code', farmer.code),
    _row('Lot', slip.lotCode),
    if (slip.commodity.isNotEmpty) _row('Produce', slip.commodity),
    if (slip.vehicleNo.isNotEmpty) _row('Vehicle', slip.vehicleNo),
    rule,
    if (slip.grossG != null) _row('Gross', kg(slip.grossG!)),
    if (slip.tareG != null) _row('Tare', kg(slip.tareG!)),
    _row(slip.grossG == null ? 'Net (from slip)' : 'Net', kg(slip.netG)),
    if (slip.bagDeductionG > 0)
      _row(
        'Bags ${slip.bags} x ${kg(slip.bagTareG)}',
        '-${kg(slip.bagDeductionG)}',
      ),
    if (slip.otherDeductionG > 0)
      _row('Less: ${slip.deductionReason}', '-${kg(slip.otherDeductionG)}'),
    _row('Payable weight', kg(slip.payableG)),
    _row(
      'Rate',
      '${formatMoney(slip.rateMinor, c, ascii: true)}/${slip.rateUnit.code}',
    ),
    rule,
    _row('AMOUNT', formatMoney(slip.amountMinor, c, ascii: true)),
    rule,
    if (slip.isVoid) ...[
      _centre('*** VOID ***'),
      ..._wrap('Reason: ${slip.voided!.reason}'),
      rule,
    ],
    ..._wrap(
      'Amount due is added to your payout account at this centre. '
      'Keep this slip.',
    ),
  ];
  return out.join('\n');
}

/// A farmer's statement as text, for sharing before a payout.
String statementText(Farmer farmer, Book book) {
  final c = book.currency;
  final lines = book.statementFor(farmer.id);
  final rule = '-' * slipWidth;
  final balance = book.balanceFor(farmer.id);
  return <String>[
    if (book.centerName.isNotEmpty) ..._wrap(book.centerName).map(_centre),
    _centre('PAYOUT STATEMENT'),
    rule,
    _row('Farmer', farmer.name),
    if (farmer.village.isNotEmpty) _row('Village', farmer.village),
    rule,
    for (final l in lines) ...[
      formatDate(l.at),
      ..._wrap(l.text),
      if (l.creditMinor > 0)
        _row('  due', '+${formatMoney(l.creditMinor, c, ascii: true)}'),
      if (l.debitMinor > 0)
        _row('  paid', '-${formatMoney(l.debitMinor, c, ascii: true)}'),
    ],
    rule,
    _row('Earned', formatMoney(book.earnedBy(farmer.id), c, ascii: true)),
    _row('Paid', formatMoney(book.paidTo(farmer.id), c, ascii: true)),
    balance >= 0
        ? _row('BALANCE DUE', formatMoney(balance, c, ascii: true))
        : _row('ADVANCE OUT', formatMoney(-balance, c, ascii: true)),
  ].join('\n');
}

/// Quotes a CSV field when it holds a comma, quote or line break, and
/// defuses a leading `=`, `+`, `-` or `@` so a spreadsheet will not run it
/// as a formula. Plain numbers, negative ones included, are left alone.
String csvField(String s) {
  var v = s;
  final number = RegExp(r'^-?\d+(\.\d+)?$').hasMatch(v);
  if (!number && v.isNotEmpty && '=+-@'.contains(v[0])) v = "'$v";
  if (v.contains(RegExp(r'[",\r\n]'))) v = '"${v.replaceAll('"', '""')}"';
  return v;
}

String _csv(List<List<String>> rows) =>
    '${rows.map((r) => r.map(csvField).join(',')).join('\r\n')}\r\n';

/// Every slip, voided ones included and marked, in number order.
String slipsCsv(Book book) {
  final slips = [...book.slips]..sort((a, b) => a.no.compareTo(b.no));
  return _csv([
    [
      'slip_no',
      'date_time',
      'status',
      'void_reason',
      'farmer',
      'farmer_code',
      'village',
      'lot',
      'commodity',
      'vehicle',
      'scale',
      'kanta_slip_no',
      'gross_kg',
      'tare_kg',
      'net_kg',
      'bags',
      'bag_tare_kg',
      'other_deduction_kg',
      'deduction_reason',
      'payable_kg',
      'rate',
      'rate_unit',
      'amount',
      'currency',
      'photo',
    ],
    for (final s in slips)
      () {
        final f = book.farmerById(s.farmerId);
        return [
          '${s.no}',
          s.at.toIso8601String(),
          s.isVoid ? 'void' : 'live',
          s.voided?.reason ?? '',
          f?.name ?? '',
          f?.code ?? '',
          f?.village ?? '',
          s.lotCode,
          s.commodity,
          s.vehicleNo,
          book.scaleById(s.scaleId)?.name ?? '',
          s.paperSlipNo,
          s.grossG == null ? '' : gramsToKgDecimal(s.grossG!),
          s.tareG == null ? '' : gramsToKgDecimal(s.tareG!),
          gramsToKgDecimal(s.netG),
          '${s.bags}',
          gramsToKgDecimal(s.bagTareG),
          gramsToKgDecimal(s.otherDeductionG),
          s.deductionReason,
          gramsToKgDecimal(s.payableG),
          minorToDecimal(s.rateMinor),
          s.rateUnit.code,
          minorToDecimal(s.amountMinor),
          book.currency.code,
          s.photoPath == null ? 'no' : 'yes',
        ];
      }(),
  ]);
}

/// The payout ledger: one row per farmer, plus every payout line.
String payoutCsv(Book book) {
  final c = book.currency.code;
  return _csv([
    [
      'farmer',
      'farmer_code',
      'village',
      'live_slips',
      'earned',
      'paid',
      'balance_due',
      'currency',
    ],
    for (final f in book.farmersByBalance())
      [
        f.name,
        f.code,
        f.village,
        '${book.liveSlips.where((s) => s.farmerId == f.id).length}',
        minorToDecimal(book.earnedBy(f.id)),
        minorToDecimal(book.paidTo(f.id)),
        minorToDecimal(book.balanceFor(f.id)),
        c,
      ],
    [],
    [
      'payout_date_time',
      'farmer',
      'amount',
      'mode',
      'reference',
      'note',
      'currency',
    ],
    for (final p in [...book.payouts]..sort((a, b) => a.at.compareTo(b.at)))
      [
        p.at.toIso8601String(),
        book.farmerById(p.farmerId)?.name ?? '',
        minorToDecimal(p.amountMinor),
        p.mode,
        p.reference,
        p.note,
        c,
      ],
  ]);
}
