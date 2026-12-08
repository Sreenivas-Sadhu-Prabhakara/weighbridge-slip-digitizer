/// Money for the payout ledger.
///
/// Every amount is a whole number of **minor units** in an `int` — paise for
/// rupees, centavos for pesos — so a season of slips added together can never
/// drift by a fraction of a paise.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// How a currency groups the digits left of the decimal point.
enum DigitGrouping {
  /// Last three digits, then groups of two: `12,34,567`.
  indian,

  /// Groups of three: `1,234,567`.
  western,
}

/// The two currencies the app supports. Both have 100 minor units to one.
enum Currency {
  inr('INR', '₹', 'Rs', DigitGrouping.indian),
  php('PHP', '₱', 'PHP', DigitGrouping.western);

  const Currency(this.code, this.symbol, this.asciiSymbol, this.grouping);

  /// ISO 4217 code.
  final String code;

  /// Display symbol, e.g. `₹`.
  final String symbol;

  /// What goes on a printed slip: many thermal printers have no `₹` glyph.
  final String asciiSymbol;

  final DigitGrouping grouping;

  static const int minorPerMajor = 100;

  /// Reads a stored code back, falling back to [Currency.inr].
  static Currency fromCode(String? code) {
    for (final c in Currency.values) {
      if (c.code == code) return c;
    }
    return Currency.inr;
  }
}

/// The largest amount any single line may hold: 1,00,00,00,000 major units.
/// Beyond that it is a slipped finger, and the cap keeps products in range.
const int maxAmountMinor = 100000000000;

/// Groups [digits] (only `0`-`9`) the way [grouping] says.
String groupDigits(String digits, DigitGrouping grouping) {
  if (digits.length <= 3) return digits;
  if (grouping == DigitGrouping.western) return _groupFromRight(digits, 3);
  final last3 = digits.substring(digits.length - 3);
  final rest = digits.substring(0, digits.length - 3);
  return '${_groupFromRight(rest, 2)},$last3';
}

String _groupFromRight(String digits, int size) {
  final out = <String>[];
  var end = digits.length;
  while (end > size) {
    out.insert(0, digits.substring(end - size, end));
    end -= size;
  }
  out.insert(0, digits.substring(0, end));
  return out.join(',');
}

/// `₹12,345.50`, always with two decimals: a payout is quoted to the paisa.
String formatMoney(int minor, Currency currency, {bool ascii = false}) {
  final negative = minor < 0;
  final abs = negative ? -minor : minor;
  final major = abs ~/ Currency.minorPerMajor;
  final frac = (abs % Currency.minorPerMajor).toString().padLeft(2, '0');
  final symbol = ascii ? '${currency.asciiSymbol} ' : currency.symbol;
  return '${negative ? '-' : ''}$symbol'
      '${groupDigits('$major', currency.grouping)}.$frac';
}

/// `12345.50` — no symbol, no grouping, for CSV files and text fields.
String minorToDecimal(int minor) {
  final negative = minor < 0;
  final abs = negative ? -minor : minor;
  final major = abs ~/ Currency.minorPerMajor;
  final frac = (abs % Currency.minorPerMajor).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}$major.$frac';
}

/// Reads a typed amount (`2400`, `2,400`, `2400.5`, `₹2400`) into minor
/// units, or `null` when it is not a plain non-negative amount.
///
/// More than two decimals is rejected, not rounded: silently changing what
/// someone typed into a money field is worse than asking again.
int? parseMoney(String raw) {
  var s = raw.trim().replaceAll(',', '').replaceAll(' ', '');
  for (final prefix in const ['₹', '₱', 'Rs.', 'Rs', 'rs', 'PHP', 'php']) {
    if (s.startsWith(prefix)) {
      s = s.substring(prefix.length);
      break;
    }
  }
  if (s.endsWith('/-')) s = s.substring(0, s.length - 2);
  final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final major = int.parse(m.group(1)!);
  final frac = int.parse((m.group(2) ?? '0').padRight(2, '0'));
  final minor = major * Currency.minorPerMajor + frac;
  return minor > maxAmountMinor ? null : minor;
}

/// Integer division of [numerator] by a positive [denominator], rounded to
/// the nearest whole number with halves going up (away from zero).
///
/// This is the only rounding in the app: weight × rate is exact in integers
/// and is rounded once, here, to the paisa.
int divRoundHalfUp(int numerator, int denominator) {
  if (denominator <= 0) {
    throw ArgumentError.value(denominator, 'denominator', 'must be positive');
  }
  final negative = numerator < 0;
  final abs = negative ? -numerator : numerator;
  final r = (abs * 2 + denominator) ~/ (denominator * 2);
  return negative ? -r : r;
}
