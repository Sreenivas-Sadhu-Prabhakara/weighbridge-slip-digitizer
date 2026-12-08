import 'package:flutter_test/flutter_test.dart';
import 'package:weighslip/domain/book.dart';
import 'package:weighslip/domain/money.dart';
import 'package:weighslip/domain/weight.dart';

void main() {
  group('parseMoney', () {
    test('reads the shapes a clerk types', () {
      expect(parseMoney('2225'), 222500);
      expect(parseMoney('2,225'), 222500);
      expect(parseMoney('₹2225.5'), 222550);
      expect(parseMoney('Rs 19.50'), 1950);
      expect(parseMoney('₱19.05'), 1905);
      expect(parseMoney('500/-'), 50000);
      expect(parseMoney('0'), 0);
    });

    test('refuses what is not an amount', () {
      for (final bad in ['', 'abc', '-5', '1.234', '1e3', '12..5']) {
        expect(parseMoney(bad), isNull, reason: bad);
      }
      expect(parseMoney('9999999999999'), isNull);
    });
  });

  group('formatMoney', () {
    test('groups Indian and western style, always two decimals', () {
      expect(formatMoney(11630520, Currency.inr), '₹1,16,305.20');
      expect(formatMoney(2226315, Currency.php), '₱22,263.15');
      expect(formatMoney(-50000, Currency.inr), '-₹500.00');
      expect(formatMoney(5, Currency.php, ascii: true), 'PHP 0.05');
    });

    test('minorToDecimal is plain and signed', () {
      expect(minorToDecimal(11630520), '116305.20');
      expect(minorToDecimal(-7), '-0.07');
    });
  });

  group('divRoundHalfUp', () {
    test('rounds halves up and everything else to nearest', () {
      expect(divRoundHalfUp(5, 10), 1);
      expect(divRoundHalfUp(4, 10), 0);
      expect(divRoundHalfUp(15, 10), 2);
      expect(divRoundHalfUp(-15, 10), -2);
      expect(divRoundHalfUp(2, 3), 1);
      expect(divRoundHalfUp(1, 3), 0);
    });

    test('rejects a non-positive denominator', () {
      expect(() => divRoundHalfUp(1, 0), throwsArgumentError);
    });
  });

  group('parseKg / formatKg', () {
    test('reads kilograms into exact grams', () {
      expect(parseKg('12460'), 12460000);
      expect(parseKg('12,460'), 12460000);
      expect(parseKg('0.6'), 600);
      expect(parseKg('85.35 kg'), 85350);
      expect(parseKg('0.001'), 1);
    });

    test('refuses junk, negatives, too many decimals and absurd loads', () {
      for (final bad in ['', 'x', '-5', '1.2345', '250000']) {
        expect(parseKg(bad), isNull, reason: bad);
      }
    });

    test('formats without trailing zeros', () {
      expect(formatKg(5227200), '5,227.2 kg');
      expect(formatKg(5227200, grouping: DigitGrouping.indian), '5,227.2 kg');
      expect(
        formatKg(123456000, grouping: DigitGrouping.indian),
        '1,23,456 kg',
      );
      expect(formatKg(600, unit: false), '0.6');
      expect(gramsToKgDecimal(52800), '52.800');
    });
  });

  group('amountFor', () {
    test('per quintal, exact to the paisa', () {
      // 5,227.2 kg at ₹2,225 / quintal = ₹1,16,305.20
      expect(amountFor(5227200, 222500, RateUnit.quintal), 11630520);
    });

    test('per kg, exact to the centavo', () {
      // 1,141.7 kg at ₱19.50 / kg = ₱22,263.15
      expect(amountFor(1141700, 1950, RateUnit.kg), 2226315);
    });

    test('per tonne', () {
      expect(amountFor(2500000, 1800000, RateUnit.tonne), 4500000);
    });

    test('rounds once, half up', () {
      expect(amountFor(500, 1, RateUnit.kg), 1); // 0.5 centavo → 1
      expect(amountFor(499, 1, RateUnit.kg), 0);
      expect(amountFor(1001, 5, RateUnit.kg), 5); // 5.005 → 5
    });

    test('the largest slip fits in an int', () {
      expect(amountFor(maxWeightGrams, 100000000, RateUnit.kg), 20000000000000);
    });
  });
}
