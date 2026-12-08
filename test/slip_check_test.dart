import 'package:flutter_test/flutter_test.dart';
import 'package:weighslip/domain/book.dart';
import 'package:weighslip/domain/slip_check.dart';
import 'package:weighslip/domain/weight.dart';

import 'fixtures.dart';

SlipDraft d({
  String? farmerId = 'f1',
  String lot = 'MZ-1208',
  String? scaleId = 's1',
  String paper = '',
  String gross = '12460',
  String tare = '7180',
  String net = '',
  String bags = '',
  String bagTare = '',
  String other = '',
  String reason = '',
  String rate = '2225',
  RateUnit unit = RateUnit.quintal,
  bool photo = true,
}) => SlipDraft(
  farmerId: farmerId,
  lotCode: lot,
  scaleId: scaleId,
  paperSlipNo: paper,
  gross: gross,
  tare: tare,
  net: net,
  bags: bags,
  bagTare: bagTare,
  otherDeduction: other,
  deductionReason: reason,
  rate: rate,
  rateUnit: unit,
  hasPhoto: photo,
);

void main() {
  final book = baseBook();

  test('the worked example: gross − tare − bags, × rate per quintal', () {
    final c = checkSlip(maizeDraft, book, day);
    expect(c.issues, isEmpty);
    expect(c.netG, 5280000);
    expect(c.bags, 88);
    expect(c.bagTareG, 600);
    expect(c.payableG, 5227200);
    expect(c.amountMinor, 11630520);
    expect(c.isSaveable, isTrue);
  });

  test('a Philippine palay slip with a moisture deduction, per kg', () {
    final c = checkSlip(
      d(
        scaleId: null,
        gross: '3145',
        tare: '1980',
        other: '23.3',
        reason: 'moisture 2%',
        rate: '19.50',
        unit: RateUnit.kg,
      ),
      book,
      day,
    );
    expect(c.errors, isEmpty);
    expect(c.payableG, 1141700);
    expect(c.amountMinor, 2226315);
  });

  group('blocking errors', () {
    void expectError(SlipDraft draft, SlipIssue issue) {
      final c = checkSlip(draft, book, day);
      expect(c.errors, contains(issue));
      expect(c.isSaveable, isFalse);
    }

    test('farmer, lot and rate are required', () {
      expectError(d(farmerId: null), SlipIssue.noFarmer);
      expectError(d(farmerId: 'ghost'), SlipIssue.noFarmer);
      expectError(d(lot: '  '), SlipIssue.noLot);
      expectError(d(rate: ''), SlipIssue.badRate);
      expectError(d(rate: '0'), SlipIssue.badRate);
      expectError(d(rate: 'abc'), SlipIssue.badRate);
    });

    test('weights must be readable and complete', () {
      expectError(d(gross: '12,4x0'), SlipIssue.badGross);
      expectError(d(tare: '-5'), SlipIssue.badTare);
      expectError(d(gross: '', tare: '', net: 'x'), SlipIssue.badNet);
      expectError(d(gross: '', tare: ''), SlipIssue.noWeights);
      expectError(d(tare: ''), SlipIssue.grossWithoutTare);
      expectError(d(gross: ''), SlipIssue.tareWithoutGross);
      expectError(d(gross: '7000', tare: '7180'), SlipIssue.tareNotBelowGross);
      expectError(d(gross: '7180', tare: '7180'), SlipIssue.tareNotBelowGross);
    });

    test('a net that disagrees with gross − tare is caught', () {
      expectError(d(net: '5180'), SlipIssue.netMismatch);
      final ok = checkSlip(d(net: '5280'), book, day);
      expect(ok.errors, isEmpty);
    });

    test('deductions must be explained and leave something to pay for', () {
      expectError(d(bags: '2.5'), SlipIssue.badBags);
      expectError(d(bags: '-1'), SlipIssue.badBags);
      expectError(d(bagTare: '0.6'), SlipIssue.bagTareWithoutBags);
      expectError(d(bags: '10', bagTare: 'abc'), SlipIssue.badBagTare);
      expectError(d(other: '50'), SlipIssue.deductionWithoutReason);
      expectError(d(other: 'x', reason: 'dirt'), SlipIssue.badDeduction);
      expectError(
        d(other: '5280', reason: 'all of it'),
        SlipIssue.deductionsExceedNet,
      );
      expectError(d(bags: '1000', bagTare: '6'), SlipIssue.deductionsExceedNet);
    });

    test('a scale removed since the form opened', () {
      expectError(d(scaleId: 'gone'), SlipIssue.unknownScale);
    });
  });

  group('warnings, which do not block', () {
    List<SlipIssue> warn(SlipDraft draft, {Book? b, DateTime? now}) {
      final c = checkSlip(draft, b ?? book, now ?? day);
      return c.warnings;
    }

    test('readings off the scale interval look mis-copied', () {
      expect(warn(d(gross: '12465')), contains(SlipIssue.grossOffDivision));
      expect(warn(d(tare: '7185')), contains(SlipIssue.tareOffDivision));
      expect(
        warn(d(gross: '', tare: '', net: '5285')),
        contains(SlipIssue.netOffDivision),
      );
      expect(warn(d()), isNot(contains(SlipIssue.grossOffDivision)));
    });

    test('readings outside Max / Min', () {
      expect(
        warn(d(gross: '61000', tare: '7180')),
        contains(SlipIssue.overMax),
      );
      expect(warn(d(gross: '300', tare: '150')), contains(SlipIssue.underMin));
    });

    test('no scale chosen means no instrument checks', () {
      expect(warn(d(scaleId: null, gross: '12465')), isEmpty);
    });

    test('verification date: expired, due soon, fine', () {
      expect(
        warn(d(), now: DateTime(2027, 4, 1)),
        contains(SlipIssue.verificationExpired),
      );
      expect(
        warn(d(), now: DateTime(2027, 3, 31, 18)),
        isNot(contains(SlipIssue.verificationExpired)),
      );
      expect(
        warn(d(), now: DateTime(2027, 3, 10)),
        contains(SlipIssue.verificationDueSoon),
      );
      expect(warn(d()), isEmpty);
    });

    test('net-only slips are accepted but flagged', () {
      final c = checkSlip(d(gross: '', tare: '', net: '5280'), book, day);
      expect(c.errors, isEmpty);
      expect(c.warnings, [SlipIssue.netOnly]);
      expect(c.netOnSlipG, 5280000);
      expect(c.grossG, isNull);
    });

    test('the same kanta slip number on the same scale is flagged', () {
      final b = book.withNewSlip(slip(paper: '4471', scaleId: 's1'));
      final c = checkSlip(d(paper: ' 4471 '), b, day);
      expect(c.warnings, contains(SlipIssue.duplicatePaperSlip));
      expect(c.duplicate?.no, 1);
      // A different scale, or a voided earlier slip, is not a duplicate.
      expect(
        checkSlip(d(paper: '4471', scaleId: null), b, day).warnings,
        isNot(contains(SlipIssue.duplicatePaperSlip)),
      );
      final voided = b.withVoidedSlip(b.slips.single.id, 'typo', day);
      expect(
        checkSlip(d(paper: '4471'), voided, day).warnings,
        isNot(contains(SlipIssue.duplicatePaperSlip)),
      );
    });

    test('no photo is a warning, not an error', () {
      final c = checkSlip(d(photo: false), book, day);
      expect(c.isSaveable, isTrue);
      expect(c.warnings, [SlipIssue.noPhoto]);
    });
  });

  group('slipFromCheck', () {
    test('builds the slip the check describes', () {
      final c = checkSlip(maizeDraft, book, day);
      final s = slipFromCheck(
        check: c,
        draft: maizeDraft,
        id: 'a',
        at: day,
        photoPath: '/p/a.jpg',
      )!;
      expect(s.netG, 5280000);
      expect(s.payableG, 5227200);
      expect(s.amountMinor, 11630520);
      expect(s.vehicleNo, 'KA05AB1234');
      expect(s.photoPath, '/p/a.jpg');
      expect(s.deductionReason, '');
    });

    test('refuses an unsaveable check', () {
      final draft = d(rate: '');
      final c = checkSlip(draft, book, day);
      expect(slipFromCheck(check: c, draft: draft, id: 'a', at: day), isNull);
    });
  });
}
