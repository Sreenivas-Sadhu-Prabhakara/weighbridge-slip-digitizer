import 'package:flutter/foundation.dart';

import '../domain/book.dart';
import '../domain/money.dart';
import '../domain/slip_check.dart';
import '../domain/weight.dart';
import 'book_repository.dart';

/// Holds the one book on screen and writes every change straight to disk.
///
/// All the arithmetic lives in the domain; this class only decides when to
/// save and where new ids come from.
class BookStore extends ChangeNotifier {
  BookStore(this._repository, [Book initial = Book.empty]) : _book = initial;

  final BookRepository _repository;

  Book _book;
  Book get book => _book;

  bool get isPersistent => _repository.isPersistent;

  /// Set when the last write failed, so the UI can say so.
  String? _saveError;
  String? get saveError => _saveError;

  int _sequence = 0;

  /// Unique within one phone's book: the clock plus a counter.
  String newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  Future<void> _commit(Book next) async {
    _book = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok || !isPersistent
        ? null
        : 'This phone would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  /// The farmer with this name, created if new.
  Future<Farmer> findOrAddFarmer(String name, {String village = ''}) async {
    final existing = _book.farmerByName(name);
    if (existing != null) return existing;
    final f = Farmer(
      id: newId('f'),
      name: name.trim(),
      village: village.trim(),
    );
    await _commit(_book.withFarmer(f));
    return f;
  }

  Future<void> saveFarmer(Farmer f) => _commit(_book.withFarmer(f));

  Future<void> saveScale(Scale s) => _commit(_book.withScale(s));

  /// False when the scale is on a slip and so cannot be removed.
  Future<bool> removeScale(String id) async {
    final next = _book.withoutScale(id);
    if (identical(next, _book)) return false;
    await _commit(next);
    return true;
  }

  /// The only door into the book for a slip. Re-checks the draft against the
  /// book as it is now, keeps the photo, and adds the slip under the next
  /// gate number. Returns null if the draft is not saveable.
  Future<Slip?> saveSlip(
    SlipDraft draft, {
    Uint8List? photo,
    String note = '',
  }) async {
    final at = DateTime.now();
    final check = checkSlip(draft, _book, at);
    if (!check.isSaveable) return null;
    final id = newId('s');
    final path = photo == null ? null : await _repository.savePhoto(id, photo);
    final slip = slipFromCheck(
      check: check,
      draft: draft,
      id: id,
      at: at,
      photoPath: path,
      note: note,
    );
    if (slip == null) return null;
    final next = _book.withNewSlip(slip);
    await _commit(next);
    return next.slips.last;
  }

  Future<void> voidSlip(String slipId, String reason) =>
      _commit(_book.withVoidedSlip(slipId, reason, DateTime.now()));

  /// Records money handed to a farmer. Null if the amount is not valid.
  Future<Payout?> addPayout({
    required String farmerId,
    required int amountMinor,
    String mode = '',
    String reference = '',
    String note = '',
  }) async {
    if (amountMinor <= 0 || amountMinor > maxAmountMinor) return null;
    if (_book.farmerById(farmerId) == null) return null;
    final p = Payout(
      id: newId('p'),
      farmerId: farmerId,
      at: DateTime.now(),
      amountMinor: amountMinor,
      mode: mode.trim(),
      reference: reference.trim(),
      note: note.trim(),
    );
    await _commit(_book.withPayout(p));
    return p;
  }

  Future<void> setCenterName(String name) =>
      _commit(_book.copyWith(centerName: name.trim()));

  Future<void> setCurrency(Currency c) => _commit(_book.copyWith(currency: c));

  Future<void> setDefaultRateUnit(RateUnit u) =>
      _commit(_book.copyWith(defaultRateUnit: u));

  Future<String?> writeExport(String name, String content) =>
      _repository.writeExport(name, content);

  /// Empties the book and deletes every photo. There is no other copy, so
  /// the caller must confirm first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _book = Book.empty;
    _saveError = null;
    notifyListeners();
  }
}
