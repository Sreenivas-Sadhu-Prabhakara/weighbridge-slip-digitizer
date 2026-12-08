/// Weights, held as whole **grams** in an `int`.
///
/// A weighbridge prints kilograms, often in steps of 5 or 10 kg; a platform
/// scale at a collection centre may print 0.05 kg. Grams cover both exactly,
/// so gross − tare and bag deductions never pick up floating-point dust.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'money.dart' show DigitGrouping, groupDigits;

const int gramsPerKg = 1000;

/// 200 tonnes. No weighbridge an MSME uses goes beyond that, and the cap
/// keeps weight × rate well inside a 64-bit integer.
const int maxWeightGrams = 200000000;

/// Reads a weight typed in kilograms (`12450`, `12,450`, `85.35`) into grams,
/// or `null` if it is not a plain non-negative weight. At most three decimals
/// (one gram); more is rejected rather than rounded.
int? parseKg(String raw) {
  var s = raw.trim().replaceAll(',', '').replaceAll(' ', '');
  if (s.toLowerCase().endsWith('kg')) s = s.substring(0, s.length - 2);
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,3}))?$').firstMatch(s);
  if (m == null) return null;
  final grams =
      int.parse(m.group(1)!) * gramsPerKg +
      int.parse((m.group(2) ?? '0').padRight(3, '0'));
  return grams > maxWeightGrams ? null : grams;
}

/// `12,450 kg`, `85.35 kg`: trailing zero decimals dropped.
String formatKg(
  int grams, {
  DigitGrouping grouping = DigitGrouping.western,
  bool unit = true,
}) {
  final negative = grams < 0;
  final abs = negative ? -grams : grams;
  final whole = groupDigits('${abs ~/ gramsPerKg}', grouping);
  var frac = (abs % gramsPerKg).toString().padLeft(3, '0');
  while (frac.endsWith('0')) {
    frac = frac.substring(0, frac.length - 1);
  }
  final body = frac.isEmpty ? whole : '$whole.$frac';
  return '${negative ? '-' : ''}$body${unit ? ' kg' : ''}';
}

/// `12450.000`-style plain kilograms for CSV, always three decimals.
String gramsToKgDecimal(int grams) {
  final negative = grams < 0;
  final abs = negative ? -grams : grams;
  final frac = (abs % gramsPerKg).toString().padLeft(3, '0');
  return '${negative ? '-' : ''}${abs ~/ gramsPerKg}.$frac';
}

/// What an agreed rate is quoted per.
///
/// Indian mandis mostly quote per quintal (100 kg), Philippine buying stations
/// per kilogram, bulk contracts per tonne.
enum RateUnit {
  kg('kg', 'per kg', 1000),
  quintal('qtl', 'per quintal (100 kg)', 100000),
  tonne('t', 'per tonne (1000 kg)', 1000000);

  const RateUnit(this.code, this.label, this.grams);

  /// Stable short code, used in storage, CSV and on the printed slip.
  final String code;

  final String label;

  /// Grams in one unit.
  final int grams;

  static RateUnit fromCode(String? code) {
    for (final u in RateUnit.values) {
      if (u.code == code) return u;
    }
    return RateUnit.kg;
  }
}
