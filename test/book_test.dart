import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:weighslip/domain/book.dart';
import 'package:weighslip/domain/money.dart';
import 'package:weighslip/domain/weight.dart';

import 'fixtures.dart';

void main() {
  group('Slip', () {
    test('derives net, payable and amount from what was read', () {
      final s = Slip(
        id: 'a',
        no: 1,
        at: day,
        farmerId: 'f1',
        lotCode: 'L',
        grossG: 12460000,
        tareG: 7180000,
        bags: 88,
        bagTareG: 600,
        otherDeductionG: 1000,
        deductionReason: 'dirt',
        rateMinor: 222500,
        rateUnit: RateUnit.quintal,
      );
      expect(s.netG, 5280000);
      expect(s.bagDeductionG, 52800);
      expect(s.totalDeductionG, 53800);
      expect(s.payableG, 5226200);
      expect(s.amountMinor, 11628295); // 52.262 qtl × ₹2,225 = ₹1,16,282.95
      expect(s.ratePerKgMinor, 2225);
    });

    test('refuses records that cannot be a slip', () {
      expect(() => slip(gross: 100, tare: 100), throwsArgumentError);
      expect(() => slip(rate: 0), throwsArgumentError);
      expect(() => slip(farmerId: ''), throwsArgumentError);
      expect(() => slip(lot: ' '), throwsArgumentError);
      expect(
        () => Slip(
          id: 'a',
          no: 1,
          at: day,
          farmerId: 'f1',
          lotCode: 'L',
          grossG: 1000,
          rateMinor: 1,
          rateUnit: RateUnit.kg,
        ),
        throwsArgumentError,
      );
      expect(
        () => Slip(
          id: 'a',
          no: 1,
          at: day,
          farmerId: 'f1',
          lotCode: 'L',
          netOnSlipG: 1000,
          bags: 10,
          bagTareG: 100,
          rateMinor: 1,
          rateUnit: RateUnit.kg,
        ),
        throwsArgumentError,
      );
    });
  });

  group('numbering and voids', () {
    test('slips are numbered in order and numbers are never reused', () {
      var b = baseBook().withNewSlip(slip(id: 'a')).withNewSlip(slip(id: 'b'));
      expect(b.slips.map((s) => s.no), [1, 2]);
      b = b.withVoidedSlip('b', 'wrong farmer', day);
      b = b.withNewSlip(slip(id: 'c'));
      expect(b.slips.map((s) => s.no), [1, 2, 3]);
      expect(b.nextSlipNo, 4);
    });

    test('a void needs a reason and keeps the slip in the book', () {
      final b = baseBook().withNewSlip(slip(id: 'a'));
      expect(() => b.withVoidedSlip('a', ' ', day), throwsArgumentError);
      final v = b.withVoidedSlip('a', 'duplicate', day);
      expect(v.slips, hasLength(1));
      expect(v.slips.single.isVoid, isTrue);
      expect(v.liveSlips, isEmpty);
      // Voiding twice changes nothing.
      expect(
        v.withVoidedSlip('a', 'again', day).slips.single.voided!.reason,
        'duplicate',
      );
    });

    test('a slip for an unknown farmer cannot be added', () {
      expect(
        () => baseBook().withNewSlip(slip(farmerId: 'ghost')),
        throwsArgumentError,
      );
      expect(
        () => baseBook().withPayout(payout('p', 'ghost', 100)),
        throwsArgumentError,
      );
    });
  });

  group('payout ledger', () {
    Book season() => baseBook()
        .withNewSlip(slip(id: 'a')) // ₹1,17,480.00 (52.80 qtl, no bags)
        .withNewSlip(slip(id: 'b', gross: 2000000, tare: 1000000)) // ₹22,250
        .withNewSlip(
          slip(id: 'c', farmerId: 'f2', gross: 1500000, tare: 500000),
        )
        .withPayout(
          payout('p1', 'f1', 10000000, at: day.add(const Duration(hours: 1))),
        )
        .withPayout(payout('p2', 'f2', 3000000));

    test('balance = live slips − payouts, advances kept apart', () {
      final b = season();
      expect(b.earnedBy('f1'), 11748000 + 2225000);
      expect(b.paidTo('f1'), 10000000);
      expect(b.balanceFor('f1'), 3973000);
      expect(b.balanceFor('f2'), 2225000 - 3000000);
      expect(b.totalDue, 3973000);
      expect(b.totalAdvance, 775000);
      expect(b.farmersByBalance().map((f) => f.id), ['f1', 'f2']);
    });

    test('voiding a slip takes it out of the balance', () {
      final b = season().withVoidedSlip('b', 'double entry', day);
      expect(b.balanceFor('f1'), 11748000 - 10000000);
    });

    test('statement runs oldest first with a running balance', () {
      final b = season().withVoidedSlip('b', 'double entry', day);
      final lines = b.statementFor('f1');
      expect(lines, hasLength(3));
      expect(lines.map((l) => l.balanceMinor), [11748000, 11748000, 1748000]);
      expect(lines[1].text, contains('VOID'));
      expect(lines[1].creditMinor, 0);
      expect(lines.last.debitMinor, 10000000);
    });
  });

  test('lot summaries group by lot code, ignoring case and spaces', () {
    final b = baseBook()
        .withNewSlip(slip(id: 'a', lot: 'MZ-1208'))
        .withNewSlip(slip(id: 'b', lot: ' mz-1208', farmerId: 'f2'))
        .withNewSlip(
          slip(id: 'c', lot: 'RG-01', at: day.add(const Duration(days: 1))),
        )
        .withNewSlip(slip(id: 'd', lot: 'MZ-1208'))
        .withVoidedSlip('d', 'test', day);
    final lots = b.lotSummaries();
    expect(lots.map((l) => l.lotCode), ['RG-01', 'MZ-1208']);
    final mz = lots[1];
    expect(mz.slips, 2);
    expect(mz.netG, 2 * 5280000);
    expect(mz.amountMinor, 2 * 11748000);
    expect(mz.farmerIds, {'f1', 'f2'});
    expect(mz.avgRatePerKgMinor, 2225);
  });

  test('slipsOn picks the calendar day, newest first', () {
    final b = baseBook()
        .withNewSlip(slip(id: 'a'))
        .withNewSlip(slip(id: 'b', at: day.add(const Duration(days: 1))))
        .withNewSlip(slip(id: 'c', at: DateTime(2026, 12, 8, 23, 59)));
    expect(b.slipsOn(day).map((s) => s.id), ['c', 'a']);
  });

  test('farmerByName matches ignoring case and spacing', () {
    expect(baseBook().farmerByName('  ramesh   k ')?.id, 'f1');
    expect(baseBook().farmerByName('Ramesh'), isNull);
  });

  test('a scale in use cannot be removed', () {
    final b = baseBook().withNewSlip(slip(scaleId: 's1'));
    expect(b.withoutScale('s1').scales, hasLength(1));
    expect(baseBook().withoutScale('s1').scales, isEmpty);
  });

  group('storage', () {
    test('round-trips through JSON', () {
      final b = baseBook()
          .copyWith(currency: Currency.php, defaultRateUnit: RateUnit.kg)
          .withNewSlip(
            Slip(
              id: 'n',
              no: 0,
              at: day,
              farmerId: 'f1',
              lotCode: 'PL-1',
              netOnSlipG: 1165000,
              otherDeductionG: 23300,
              deductionReason: 'moisture',
              rateMinor: 1950,
              rateUnit: RateUnit.kg,
              photoPath: '/x.jpg',
              scaleId: 's1',
            ),
          )
          .withNewSlip(slip(id: 'b'))
          .withVoidedSlip('b', 'typo', day)
          .withPayout(payout('p', 'f1', 500000));
      final back = Book.fromJson(jsonDecode(jsonEncode(b.toJson())));
      expect(jsonEncode(back.toJson()), jsonEncode(b.toJson()));
      expect(back.currency, Currency.php);
      expect(back.slips.first.amountMinor, 2226315);
      expect(back.slips.last.voided!.reason, 'typo');
      expect(back.scales.single.verifiedUntil, DateTime(2027, 3, 31));
      expect(back.balanceFor('f1'), b.balanceFor('f1'));
    });

    test(
      'a broken record is skipped, not fatal; numbering never goes back',
      () {
        final raw = {
          'nextSlipNo': 1,
          'farmers': [
            ramesh.toJson(),
            'junk',
            {'id': '', 'name': 'x'},
          ],
          'slips': [
            slip(id: 'ok').toJson()..['no'] = 41,
            {'id': 'bad', 'no': 2, 'at': day.toIso8601String(), 'rateMinor': 0},
          ],
          'payouts': [
            {'farmerId': 'f1', 'at': 'nope', 'amountMinor': 5},
          ],
        };
        final b = Book.fromJson(raw);
        expect(b.farmers, hasLength(1));
        expect(b.slips, hasLength(1));
        expect(b.payouts, isEmpty);
        expect(b.nextSlipNo, 42);
        expect(Book.fromJson('garbage').slips, isEmpty);
      },
    );
  });
}
