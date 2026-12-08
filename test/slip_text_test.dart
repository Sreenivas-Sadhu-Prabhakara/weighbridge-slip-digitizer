import 'package:flutter_test/flutter_test.dart';
import 'package:weighslip/domain/book.dart';
import 'package:weighslip/domain/slip_check.dart';
import 'package:weighslip/domain/slip_text.dart';
import 'package:weighslip/domain/weight.dart';

import 'fixtures.dart';

void main() {
  Book withMaize() {
    final b = baseBook();
    final c = checkSlip(maizeDraft, b, day);
    return b.withNewSlip(
      slipFromCheck(check: c, draft: maizeDraft, id: 'm', at: day)!,
    );
  }

  test('the printed slip carries every figure, 32 ASCII columns wide', () {
    final b = withMaize();
    final text = slipText(b.slips.single, b);
    for (final line in text.split('\n')) {
      expect(line.length, lessThanOrEqualTo(slipWidth), reason: line);
      expect(line.codeUnits.every((u) => u < 128), isTrue, reason: line);
    }
    expect(text, contains('WEIGHMENT SLIP'));
    expect(text, contains('#1'));
    expect(text, contains('08 Dec 2026 09:30'));
    expect(text, contains('Kanta slip'));
    expect(text, contains('Ramesh K'));
    expect(text, contains('MZ-1208'));
    expect(text, contains('KA05AB1234'));
    expect(text, contains('12,460 kg'));
    expect(text, contains('7,180 kg'));
    expect(text, contains('5,280 kg'));
    expect(text, contains('Bags 88 x 0.6 kg'));
    expect(text, contains('-52.8 kg'));
    expect(text, contains('5,227.2 kg'));
    expect(text, contains('Rs 2,225.00/qtl'));
    expect(text, contains('Rs 1,16,305.20'));
    expect(text, isNot(contains('VOID')));
  });

  test('a voided slip says so on the slip', () {
    final b = withMaize().withVoidedSlip('m', 'entered twice', day);
    final text = slipText(b.slips.single, b);
    expect(text, contains('*** VOID ***'));
    expect(text, contains('entered twice'));
  });

  test('a long deduction reason and centre name still fit', () {
    final b = baseBook()
        .copyWith(
          centerName: 'Sri Lakshmi Venkateswara Farmers Producer Company',
        )
        .withNewSlip(
          Slip(
            id: 'l',
            no: 0,
            at: day,
            farmerId: 'f1',
            lotCode: 'L',
            netOnSlipG: 1000000,
            otherDeductionG: 12500,
            deductionReason:
                'foreign matter and moisture above the agreed level',
            rateMinor: 1950,
            rateUnit: RateUnit.kg,
          ),
        );
    final text = slipText(b.slips.single, b);
    expect(text.split('\n').every((l) => l.length <= slipWidth), isTrue);
    expect(text, contains('Net (from slip)'));
    expect(text, contains('-12.5 kg'));
  });

  test('the statement nets slips against payouts', () {
    final b = withMaize().withPayout(payout('p', 'f1', 10000000));
    final text = statementText(ramesh, b);
    expect(text, contains('PAYOUT STATEMENT'));
    expect(text, contains('+Rs 1,16,305.20'));
    expect(text, contains('-Rs 1,00,000.00'));
    expect(text, contains('BALANCE DUE'));
    expect(text, contains('Rs 16,305.20'));
    final adv = baseBook().withPayout(payout('p', 'f2', 50000));
    expect(statementText(lakshmi, adv), contains('ADVANCE OUT'));
  });

  group('CSV', () {
    test('quotes and defuses text but leaves numbers alone', () {
      expect(csvField('plain'), 'plain');
      expect(csvField('a,b'), '"a,b"');
      expect(csvField('say "hi"'), '"say ""hi"""');
      expect(csvField('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
      expect(csvField('-12.50'), '-12.50');
      expect(csvField('-cmd'), "'-cmd");
    });

    test('slips CSV has one row per slip, voids marked', () {
      final b = withMaize()
          .withNewSlip(slip(id: 'z'))
          .withVoidedSlip('z', 'typo', day);
      final rows = slipsCsv(b).trim().split('\r\n');
      expect(rows, hasLength(3));
      expect(rows[0], startsWith('slip_no,date_time,status'));
      expect(
        rows[1],
        contains(
          '12460.000,7180.000,5280.000,88,0.600,0.000,,5227.200,'
          '2225.00,qtl,116305.20,INR,no',
        ),
      );
      expect(rows[2], contains(',void,typo,'));
    });

    test('payout CSV shows balances, then every payout line', () {
      final b = withMaize().withPayout(payout('p', 'f2', 50000));
      final csv = payoutCsv(b);
      expect(
        csv,
        contains('Ramesh K,M-17,Hosur,1,116305.20,0.00,116305.20,INR'),
      );
      expect(csv, contains('Lakshmi,,Kolar,0,0.00,500.00,-500.00,INR'));
      expect(csv, contains('payout_date_time,farmer,amount'));
    });
  });
}
