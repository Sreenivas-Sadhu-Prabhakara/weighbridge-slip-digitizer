import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weighslip/data/book_repository.dart';
import 'package:weighslip/data/book_store.dart';
import 'package:weighslip/data/device.dart';
import 'package:weighslip/domain/book.dart';
import 'package:weighslip/main.dart';

import 'fixtures.dart';

/// Camera and share sheet, scripted.
class FakeDevice implements DeviceCapture {
  final List<({String subject, String text, List<String> files})> shared = [];

  // A 1x1 transparent PNG.
  static final Uint8List png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  @override
  Future<Uint8List?> pickPhoto({required bool camera}) async => png;

  @override
  Future<void> share({
    required String subject,
    required String text,
    List<String> filePaths = const [],
  }) async => shared.add((subject: subject, text: text, files: filePaths));
}

Future<(BookStore, FakeDevice)> pumpApp(
  WidgetTester tester, {
  Book? book,
}) async {
  tester.view.physicalSize = const Size(480, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = BookStore(
    MemoryBookRepository(isPersistent: true),
    book ?? baseBook(),
  );
  final device = FakeDevice();
  await tester.pumpWidget(WeighSlipApp(store: store, device: device));
  await tester.pumpAndSettle();
  return (store, device);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String key, String value) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, value);
  await tester.pumpAndSettle();
}

bool saveEnabled(WidgetTester tester) => tester
    .widget<ButtonStyleButton>(find.byKey(const ValueKey('save')))
    .enabled;

void main() {
  testWidgets('an empty gate invites the first slip', (tester) async {
    await pumpApp(tester, book: Book.empty);
    expect(find.textContaining('No slips yet'), findsOneWidget);
    expect(find.text('New slip'), findsOneWidget);
  });

  testWidgets('weigh, check, save, print, then pay out', (tester) async {
    final (store, device) = await pumpApp(tester);

    await tapKey(tester, 'newSlip');
    expect(find.text('Slip #1'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);

    await tapKey(tester, 'camera');
    await type(tester, 'farmer', 'Ramesh K');
    await type(tester, 'lot', 'MZ-1208');
    await type(tester, 'commodity', 'Maize');
    await type(tester, 'gross', '12460');
    await type(tester, 'tare', '12460');
    expect(find.text('Tare must be less than gross.'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);

    await type(tester, 'tare', '7180');
    await type(tester, 'bags', '88');
    await type(tester, 'bagTare', '0.6');
    await type(tester, 'rate', '2225');
    expect(find.text('5,227.2 kg'), findsOneWidget);
    expect(find.text('₹1,16,305.20'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);

    await tapKey(tester, 'save');
    expect(find.text('Slip #1'), findsOneWidget);
    expect(find.text('Print or share slip'), findsOneWidget);
    expect(store.book.slips.single.amountMinor, 11630520);
    expect(store.book.slips.single.photoPath, isNotNull);

    await tapKey(tester, 'share');
    expect(device.shared.single.text, contains('Rs 1,16,305.20'));
    expect(device.shared.single.text, contains('WEIGHMENT SLIP'));

    // To the farmer's payout account.
    await tester.tap(find.textContaining('Ramesh K'));
    await tester.pumpAndSettle();
    expect(find.text('Balance due'), findsOneWidget);
    expect(find.text('₹1,16,305.20'), findsWidgets);

    await tapKey(tester, 'payout');
    await tester.enterText(find.byKey(const ValueKey('payAmount')), '100000');
    await tapKey(tester, 'payConfirm');
    expect(store.book.balanceFor('f1'), 1630520);
    expect(find.text('₹16,305.20'), findsOneWidget);
  });

  testWidgets('a first-time farmer is added on save', (tester) async {
    final (store, _) = await pumpApp(tester);
    await tapKey(tester, 'newSlip');
    await type(tester, 'farmer', 'Gopal');
    expect(find.text('New farmer — added on save'), findsOneWidget);
    await type(tester, 'village', 'Malur');
    await type(tester, 'lot', 'RG-1');
    await tapKey(tester, 'scale');
    await tester.tap(find.text('Other / not listed').last);
    await tester.pumpAndSettle();
    await type(tester, 'net', '1165');
    await type(tester, 'rate', '19.5');
    await tapKey(tester, 'unit');
    await tester.tap(find.text('per kg').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Only the net is recorded; gross and tare are not on file.'),
      findsOneWidget,
    );
    expect(find.text('Save slip anyway'), findsOneWidget);
    await tapKey(tester, 'save');
    final gopal = store.book.farmerByName('gopal')!;
    expect(gopal.village, 'Malur');
    expect(store.book.balanceFor(gopal.id), 2271750);
  });

  testWidgets('a slip is voided with a reason and leaves the balance', (
    tester,
  ) async {
    final book = baseBook().withNewSlip(slip(id: 'v', at: DateTime.now()));
    final (store, _) = await pumpApp(tester, book: book);
    await tester.tap(find.text('Ramesh K'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'void');
    await tester.enterText(
      find.byKey(const ValueKey('reason')),
      'entered twice',
    );
    await tester.tap(find.text('Void'));
    await tester.pumpAndSettle();
    expect(store.book.slips.single.isVoid, isTrue);
    expect(store.book.balanceFor('f1'), 0);
    expect(find.text('Slip #1 (VOID)'), findsOneWidget);
  });

  testWidgets('lots and farmers tabs show the totals', (tester) async {
    final book = baseBook()
        .withNewSlip(slip(id: 'a'))
        .withNewSlip(slip(id: 'b', farmerId: 'f2'))
        .withPayout(payout('p', 'f2', 12000000));
    await pumpApp(tester, book: book);
    await tester.tap(find.text('Lots'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lot MZ-1208'), findsOneWidget);
    expect(find.textContaining('2 slips · 2 farmers'), findsOneWidget);
    await tester.tap(find.text('Farmers'));
    await tester.pumpAndSettle();
    expect(find.text('Advance ₹2,520.00'), findsOneWidget);
    expect(find.text('₹1,17,480.00'), findsWidgets);
  });

  testWidgets('settings: add a scale, export the ledger', (tester) async {
    final (store, device) = await pumpApp(tester, book: Book.empty);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'addScale');
    await tester.enterText(
      find.byKey(const ValueKey('scale-name')),
      'Platform 500 kg',
    );
    await tester.enterText(find.byKey(const ValueKey('scale-max')), '500');
    await tester.enterText(find.byKey(const ValueKey('scale-e')), '0.1');
    await tester.enterText(
      find.byKey(const ValueKey('scale-until')),
      '2027-06-30',
    );
    await tapKey(tester, 'scaleSave');
    final s = store.book.scales.single;
    expect(s.maxG, 500000);
    expect(s.divisionG, 100);
    expect(s.verifiedUntil, DateTime(2027, 6, 30));
    expect(find.textContaining('verified to 30 Jun 2027'), findsOneWidget);

    await tester.tap(find.text('Payout ledger (CSV)'));
    await tester.pumpAndSettle();
    expect(device.shared.single.files.single, startsWith('memory://payouts-'));
  });
}
