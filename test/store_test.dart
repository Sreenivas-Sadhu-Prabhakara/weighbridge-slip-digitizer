import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:weighslip/data/book_repository.dart';
import 'package:weighslip/data/book_store.dart';
import 'package:weighslip/domain/book.dart';
import 'package:weighslip/domain/slip_check.dart';

import 'fixtures.dart';

void main() {
  group('BookStore', () {
    test('saves a checked slip with its photo and numbers it', () async {
      final repo = MemoryBookRepository(isPersistent: true);
      final store = BookStore(repo, baseBook());
      final slip = await store.saveSlip(
        maizeDraft,
        photo: Uint8List.fromList([1, 2, 3]),
      );
      expect(slip, isNotNull);
      expect(slip!.no, 1);
      expect(slip.amountMinor, 11630520);
      expect(slip.photoPath, startsWith('memory://'));
      expect(repo.photos, hasLength(1));
      expect(repo.stored!.slips, hasLength(1));
      expect(store.book.balanceFor('f1'), 11630520);
      expect(store.saveError, isNull);
    });

    test('refuses an unsaveable draft and writes nothing', () async {
      final repo = MemoryBookRepository(isPersistent: true);
      final store = BookStore(repo, baseBook());
      const bad = SlipDraft(farmerId: 'f1', lotCode: 'L', gross: '10');
      expect(await store.saveSlip(bad), isNull);
      expect(repo.stored, isNull);
    });

    test('findOrAddFarmer reuses a name, adds a new one', () async {
      final store = BookStore(MemoryBookRepository(), baseBook());
      expect((await store.findOrAddFarmer('ramesh k')).id, 'f1');
      final f = await store.findOrAddFarmer(' Gopal ', village: 'Malur');
      expect(f.name, 'Gopal');
      expect(store.book.farmers, hasLength(3));
    });

    test('payouts must be positive and for a known farmer', () async {
      final store = BookStore(MemoryBookRepository(), baseBook());
      expect(await store.addPayout(farmerId: 'f1', amountMinor: 0), isNull);
      expect(await store.addPayout(farmerId: 'zz', amountMinor: 5), isNull);
      final p = await store.addPayout(
        farmerId: 'f1',
        amountMinor: 5000,
        mode: ' UPI ',
        reference: 'UTR123',
      );
      expect(p!.mode, 'UPI');
      expect(store.book.balanceFor('f1'), -5000);
    });

    test('a scale on a slip cannot be removed', () async {
      final store = BookStore(MemoryBookRepository(), baseBook());
      await store.saveSlip(maizeDraft);
      expect(await store.removeScale('s1'), isFalse);
      expect(store.book.scales, hasLength(1));
    });

    test('a refused write is reported', () async {
      final store = BookStore(_RefusingRepo(), baseBook());
      await store.setCenterName('X');
      expect(store.saveError, isNotNull);
    });
  });

  group('FileBookRepository', () {
    late Directory dir;
    setUp(() {
      final tmp = Directory('.tmp')..createSync(recursive: true);
      dir = tmp.createTempSync('repo-');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('round-trips the book, photos and exports on disk', () async {
      final repo = FileBookRepository(dir);
      expect(await repo.load(), same(Book.empty));
      final store = BookStore(repo, baseBook());
      final s = await store.saveSlip(
        maizeDraft,
        photo: Uint8List.fromList([9, 9]),
      );
      expect(File(s!.photoPath!).readAsBytesSync(), [9, 9]);
      final again = await FileBookRepository(dir).load();
      expect(again.slips.single.amountMinor, 11630520);
      expect(again.nextSlipNo, 2);
      final path = await repo.writeExport('a.csv', 'x,y');
      expect(File(path!).readAsStringSync(), 'x,y');
      expect(File('${dir.path}/book.json.tmp').existsSync(), isFalse);

      await repo.clear();
      expect((await repo.load()).slips, isEmpty);
      expect(File(s.photoPath!).existsSync(), isFalse);
    });

    test('a corrupt book is set aside, not overwritten', () async {
      File('${dir.path}/book.json').writeAsStringSync('{not json');
      final book = await FileBookRepository(dir).load();
      expect(book.slips, isEmpty);
      final kept = dir
          .listSync()
          .map((e) => e.path)
          .where((p) => p.contains('book.json.corrupt-'));
      expect(kept, hasLength(1));
    });
  });
}

class _RefusingRepo extends MemoryBookRepository {
  _RefusingRepo() : super(isPersistent: true);

  @override
  Future<bool> save(Book book) async => false;
}
