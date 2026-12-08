/// The gate book: farmers, scales, weighment slips and payouts.
///
/// This is the paper kanta-slip pile and the payout register, modelled
/// directly and kept linked. A slip names the farmer, the lot and the agreed
/// rate, and its amount is owed to that farmer until a payout clears it.
/// Nothing is deleted or rewritten: a wrong slip is **voided** with a reason
/// and stays in the book, and a payout is its own line.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'money.dart';
import 'weight.dart';

/// Someone who brings produce to the gate.
class Farmer {
  const Farmer({
    required this.id,
    required this.name,
    this.village = '',
    this.phone = '',
    this.code = '',
  });

  final String id;
  final String name;
  final String village;
  final String phone;

  /// Membership, FPO or supplier code, if the centre uses one.
  final String code;

  Farmer copyWith({
    String? name,
    String? village,
    String? phone,
    String? code,
  }) => Farmer(
    id: id,
    name: name ?? this.name,
    village: village ?? this.village,
    phone: phone ?? this.phone,
    code: code ?? this.code,
  );

  /// `Ramesh K (Hosur)`.
  String get label => village.isEmpty ? name : '$name ($village)';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (village.isNotEmpty) 'village': village,
    if (phone.isNotEmpty) 'phone': phone,
    if (code.isNotEmpty) 'code': code,
  };

  static Farmer? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], name = raw['name'];
    if (id is! String || id.isEmpty || name is! String || name.trim().isEmpty) {
      return null;
    }
    String s(String k) => raw[k] is String ? raw[k] as String : '';
    return Farmer(
      id: id,
      name: name,
      village: s('village'),
      phone: s('phone'),
      code: s('code'),
    );
  }
}

/// A weighing instrument at the gate: the weighbridge, or a platform scale.
///
/// Capacity, division and verification date are copied by the operator from
/// the instrument's data plate and its verification certificate. The app only
/// checks readings against what was entered; it does not know the law's
/// numbers for any particular instrument.
class Scale {
  const Scale({
    required this.id,
    required this.name,
    this.maxG = 0,
    this.minG = 0,
    this.divisionG = 0,
    this.verifiedUntil,
    this.certificate = '',
  });

  final String id;
  final String name;

  /// Max capacity in grams; 0 = not entered, not checked.
  final int maxG;

  /// Min capacity in grams; 0 = not entered, not checked.
  final int minG;

  /// Scale interval (`e` / `d`) in grams: every reading should be a multiple
  /// of it. 0 = not entered, not checked.
  final int divisionG;

  /// Last day the verification stamp/seal is valid, if entered.
  final DateTime? verifiedUntil;

  /// Verification certificate or seal reference.
  final String certificate;

  Scale copyWith({
    String? name,
    int? maxG,
    int? minG,
    int? divisionG,
    DateTime? verifiedUntil,
    bool clearVerifiedUntil = false,
    String? certificate,
  }) => Scale(
    id: id,
    name: name ?? this.name,
    maxG: maxG ?? this.maxG,
    minG: minG ?? this.minG,
    divisionG: divisionG ?? this.divisionG,
    verifiedUntil: clearVerifiedUntil
        ? null
        : verifiedUntil ?? this.verifiedUntil,
    certificate: certificate ?? this.certificate,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (maxG > 0) 'maxG': maxG,
    if (minG > 0) 'minG': minG,
    if (divisionG > 0) 'divisionG': divisionG,
    if (verifiedUntil != null) 'verifiedUntil': dayKey(verifiedUntil!),
    if (certificate.isNotEmpty) 'certificate': certificate,
  };

  static Scale? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], name = raw['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    int n(String k) => raw[k] is int && (raw[k] as int) > 0 ? raw[k] as int : 0;
    final until = raw['verifiedUntil'];
    return Scale(
      id: id,
      name: name,
      maxG: n('maxG'),
      minG: n('minG'),
      divisionG: n('divisionG'),
      verifiedUntil: until is String ? DateTime.tryParse(until) : null,
      certificate: raw['certificate'] is String
          ? raw['certificate'] as String
          : '',
    );
  }
}

/// Why and when a slip was voided.
class VoidMark {
  const VoidMark({required this.reason, required this.at});
  final String reason;
  final DateTime at;
}

/// One weighment, tied to a farmer, a lot and an agreed rate.
///
/// Only what was read off the scale and agreed at the gate is stored. Net,
/// payable weight and amount are derived from it by one set of rules, so the
/// slip, the lot total and the payout ledger can never disagree.
class Slip {
  /// Throws [ArgumentError] if the readings do not make a payable slip.
  /// Drafts are checked by `checkSlip` first; this is the last line of
  /// defence, so a broken record cannot get into the book.
  Slip({
    required this.id,
    required this.no,
    required this.at,
    required this.farmerId,
    required this.lotCode,
    required this.rateMinor,
    required this.rateUnit,
    this.grossG,
    this.tareG,
    this.netOnSlipG,
    this.bags = 0,
    this.bagTareG = 0,
    this.otherDeductionG = 0,
    this.deductionReason = '',
    this.commodity = '',
    this.vehicleNo = '',
    this.scaleId,
    this.paperSlipNo = '',
    this.photoPath,
    this.note = '',
    this.voided,
  }) {
    if (farmerId.isEmpty) throw ArgumentError('farmerId must not be empty');
    if (lotCode.trim().isEmpty) {
      throw ArgumentError('lotCode must not be empty');
    }
    if ((grossG == null) != (tareG == null)) {
      throw ArgumentError('gross and tare go together');
    }
    if (grossG == null && netOnSlipG == null) {
      throw ArgumentError('a slip needs gross and tare, or a net');
    }
    if (bags < 0 || bagTareG < 0 || otherDeductionG < 0) {
      throw ArgumentError('counts and deductions cannot be negative');
    }
    if (netG <= 0) throw ArgumentError.value(netG, 'netG', 'must be positive');
    if (payableG <= 0) {
      throw ArgumentError.value(payableG, 'payableG', 'must be positive');
    }
    if (rateMinor <= 0) throw ArgumentError.value(rateMinor, 'rateMinor');
    if (amountMinor > maxAmountMinor) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'too large');
    }
  }

  final String id;

  /// Gate slip number: sequential in this book, never reused.
  final int no;

  final DateTime at;
  final String farmerId;
  final String lotCode;
  final String commodity;
  final String vehicleNo;
  final String? scaleId;

  /// The number printed on the weighbridge's own paper slip, if any.
  final String paperSlipNo;

  final int? grossG;
  final int? tareG;

  /// The net as written on the paper slip, when gross and tare are not.
  final int? netOnSlipG;

  /// Number of bags/crates in the load, and the agreed weight of one empty
  /// bag/crate, deducted when the bridge weighed the produce in its bags.
  final int bags;
  final int bagTareG;

  /// Any other agreed deduction in grams (moisture, dirt, sample), and why.
  final int otherDeductionG;
  final String deductionReason;

  /// Agreed price, in minor units per [rateUnit].
  final int rateMinor;
  final RateUnit rateUnit;

  /// Where the photo of the paper slip is kept on this phone, if taken.
  final String? photoPath;

  final String note;
  final VoidMark? voided;

  bool get isVoid => voided != null;

  /// Gross − tare when both were read; otherwise the net from the slip.
  int get netG => grossG != null ? grossG! - tareG! : netOnSlipG!;

  int get bagDeductionG => bags * bagTareG;

  int get totalDeductionG => bagDeductionG + otherDeductionG;

  /// The weight the farmer is paid for.
  int get payableG => netG - totalDeductionG;

  /// payable × rate, rounded once to the paisa/centavo (half up).
  int get amountMinor => amountFor(payableG, rateMinor, rateUnit);

  /// Effective price per kg, in minor units, rounded — for display only.
  int get ratePerKgMinor =>
      divRoundHalfUp(rateMinor * gramsPerKg, rateUnit.grams);

  Slip copyWith({VoidMark? voided, String? photoPath}) => Slip(
    id: id,
    no: no,
    at: at,
    farmerId: farmerId,
    lotCode: lotCode,
    rateMinor: rateMinor,
    rateUnit: rateUnit,
    grossG: grossG,
    tareG: tareG,
    netOnSlipG: netOnSlipG,
    bags: bags,
    bagTareG: bagTareG,
    otherDeductionG: otherDeductionG,
    deductionReason: deductionReason,
    commodity: commodity,
    vehicleNo: vehicleNo,
    scaleId: scaleId,
    paperSlipNo: paperSlipNo,
    photoPath: photoPath ?? this.photoPath,
    note: note,
    voided: voided ?? this.voided,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'no': no,
    'at': at.toIso8601String(),
    'farmerId': farmerId,
    'lotCode': lotCode,
    'rateMinor': rateMinor,
    'rateUnit': rateUnit.code,
    'grossG': ?grossG,
    'tareG': ?tareG,
    'netOnSlipG': ?netOnSlipG,
    if (bags > 0) 'bags': bags,
    if (bagTareG > 0) 'bagTareG': bagTareG,
    if (otherDeductionG > 0) 'otherDeductionG': otherDeductionG,
    if (deductionReason.isNotEmpty) 'deductionReason': deductionReason,
    if (commodity.isNotEmpty) 'commodity': commodity,
    if (vehicleNo.isNotEmpty) 'vehicleNo': vehicleNo,
    'scaleId': ?scaleId,
    if (paperSlipNo.isNotEmpty) 'paperSlipNo': paperSlipNo,
    'photoPath': ?photoPath,
    if (note.isNotEmpty) 'note': note,
    if (voided != null) 'voidReason': voided!.reason,
    if (voided != null) 'voidAt': voided!.at.toIso8601String(),
  };

  /// Reads a slip back, or `null` if the record is unusable.
  static Slip? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String s(String k) => raw[k] is String ? raw[k] as String : '';
    int? i(String k) => raw[k] is int ? raw[k] as int : null;
    final at = DateTime.tryParse(s('at'));
    final no = i('no'), rate = i('rateMinor');
    if (s('id').isEmpty || at == null || no == null || rate == null) {
      return null;
    }
    final voidAt = DateTime.tryParse(s('voidAt'));
    try {
      return Slip(
        id: s('id'),
        no: no,
        at: at,
        farmerId: s('farmerId'),
        lotCode: s('lotCode'),
        rateMinor: rate,
        rateUnit: RateUnit.fromCode(s('rateUnit')),
        grossG: i('grossG'),
        tareG: i('tareG'),
        netOnSlipG: i('netOnSlipG'),
        bags: i('bags') ?? 0,
        bagTareG: i('bagTareG') ?? 0,
        otherDeductionG: i('otherDeductionG') ?? 0,
        deductionReason: s('deductionReason'),
        commodity: s('commodity'),
        vehicleNo: s('vehicleNo'),
        scaleId: s('scaleId').isEmpty ? null : s('scaleId'),
        paperSlipNo: s('paperSlipNo'),
        photoPath: s('photoPath').isEmpty ? null : s('photoPath'),
        note: s('note'),
        voided: voidAt == null
            ? null
            : VoidMark(reason: s('voidReason'), at: voidAt),
      );
    } on ArgumentError {
      return null;
    }
  }
}

/// payable grams × rate per unit, in minor units, rounded half up.
int amountFor(int payableG, int rateMinor, RateUnit unit) =>
    divRoundHalfUp(payableG * rateMinor, unit.grams);

/// Money handed to a farmer: a payout against slips, or an advance.
class Payout {
  Payout({
    required this.id,
    required this.farmerId,
    required this.at,
    required this.amountMinor,
    this.mode = '',
    this.reference = '',
    this.note = '',
  }) {
    if (amountMinor <= 0 || amountMinor > maxAmountMinor) {
      throw ArgumentError.value(amountMinor, 'amountMinor');
    }
    if (farmerId.isEmpty) throw ArgumentError('farmerId must not be empty');
  }

  final String id;
  final String farmerId;
  final DateTime at;
  final int amountMinor;

  /// Cash, UPI, bank transfer, GCash, cheque — as the operator writes it.
  final String mode;

  /// UTR, reference or cheque number.
  final String reference;
  final String note;

  Map<String, dynamic> toJson() => {
    'id': id,
    'farmerId': farmerId,
    'at': at.toIso8601String(),
    'amountMinor': amountMinor,
    if (mode.isNotEmpty) 'mode': mode,
    if (reference.isNotEmpty) 'reference': reference,
    if (note.isNotEmpty) 'note': note,
  };

  static Payout? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String s(String k) => raw[k] is String ? raw[k] as String : '';
    final at = DateTime.tryParse(s('at'));
    final amount = raw['amountMinor'];
    if (at == null || amount is! int) return null;
    try {
      return Payout(
        id: s('id'),
        farmerId: s('farmerId'),
        at: at,
        amountMinor: amount,
        mode: s('mode'),
        reference: s('reference'),
        note: s('note'),
      );
    } on ArgumentError {
      return null;
    }
  }
}

/// One line of a farmer's payout statement.
class StatementLine {
  const StatementLine({
    required this.at,
    required this.text,
    required this.creditMinor,
    required this.debitMinor,
    required this.balanceMinor,
    this.slip,
    this.payout,
  });

  final DateTime at;
  final String text;

  /// Owed to the farmer by this line (a slip).
  final int creditMinor;

  /// Paid to the farmer by this line (a payout).
  final int debitMinor;

  /// Still owed after this line; negative = advance outstanding.
  final int balanceMinor;
  final Slip? slip;
  final Payout? payout;
}

/// Totals for one lot across all its live slips.
class LotSummary {
  const LotSummary({
    required this.lotCode,
    required this.slips,
    required this.netG,
    required this.deductionG,
    required this.payableG,
    required this.amountMinor,
    required this.farmerIds,
    required this.commodities,
    required this.first,
    required this.last,
  });

  final String lotCode;
  final int slips;
  final int netG;
  final int deductionG;
  final int payableG;
  final int amountMinor;
  final Set<String> farmerIds;
  final Set<String> commodities;
  final DateTime first;
  final DateTime last;

  /// Weighted average price per kg in minor units, for display.
  int get avgRatePerKgMinor =>
      payableG == 0 ? 0 : divRoundHalfUp(amountMinor * gramsPerKg, payableG);
}

/// The whole book, immutable. Every change returns a new [Book].
class Book {
  const Book({
    this.centerName = '',
    this.currency = Currency.inr,
    this.defaultRateUnit = RateUnit.quintal,
    this.farmers = const [],
    this.scales = const [],
    this.slips = const [],
    this.payouts = const [],
    this.nextSlipNo = 1,
  });

  static const Book empty = Book();

  final String centerName;
  final Currency currency;
  final RateUnit defaultRateUnit;
  final List<Farmer> farmers;
  final List<Scale> scales;
  final List<Slip> slips;
  final List<Payout> payouts;

  /// The number the next slip gets. Only ever goes up, even past voids.
  final int nextSlipNo;

  Book copyWith({
    String? centerName,
    Currency? currency,
    RateUnit? defaultRateUnit,
    List<Farmer>? farmers,
    List<Scale>? scales,
    List<Slip>? slips,
    List<Payout>? payouts,
    int? nextSlipNo,
  }) => Book(
    centerName: centerName ?? this.centerName,
    currency: currency ?? this.currency,
    defaultRateUnit: defaultRateUnit ?? this.defaultRateUnit,
    farmers: farmers ?? this.farmers,
    scales: scales ?? this.scales,
    slips: slips ?? this.slips,
    payouts: payouts ?? this.payouts,
    nextSlipNo: nextSlipNo ?? this.nextSlipNo,
  );

  Farmer? farmerById(String id) {
    for (final f in farmers) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// Matches ignoring case and extra spaces, so "ramesh  k" finds "Ramesh K".
  Farmer? farmerByName(String name) {
    final key = normalise(name);
    for (final f in farmers) {
      if (normalise(f.name) == key) return f;
    }
    return null;
  }

  Scale? scaleById(String? id) {
    for (final s in scales) {
      if (s.id == id) return s;
    }
    return null;
  }

  Slip? slipById(String id) {
    for (final s in slips) {
      if (s.id == id) return s;
    }
    return null;
  }

  Book withFarmer(Farmer f) =>
      copyWith(farmers: _upsert(farmers, f, (x) => x.id == f.id));

  Book withScale(Scale s) =>
      copyWith(scales: _upsert(scales, s, (x) => x.id == s.id));

  /// Removes a scale only if no slip uses it; otherwise returns this book.
  Book withoutScale(String id) => slips.any((s) => s.scaleId == id)
      ? this
      : copyWith(scales: scales.where((s) => s.id != id).toList());

  /// Adds [slip] under the next gate slip number, whatever number it carries.
  Book withNewSlip(Slip slip) {
    if (farmerById(slip.farmerId) == null) {
      throw ArgumentError('unknown farmer ${slip.farmerId}');
    }
    final numbered = Slip(
      id: slip.id,
      no: nextSlipNo,
      at: slip.at,
      farmerId: slip.farmerId,
      lotCode: slip.lotCode.trim(),
      rateMinor: slip.rateMinor,
      rateUnit: slip.rateUnit,
      grossG: slip.grossG,
      tareG: slip.tareG,
      netOnSlipG: slip.netOnSlipG,
      bags: slip.bags,
      bagTareG: slip.bagTareG,
      otherDeductionG: slip.otherDeductionG,
      deductionReason: slip.deductionReason,
      commodity: slip.commodity,
      vehicleNo: slip.vehicleNo,
      scaleId: slip.scaleId,
      paperSlipNo: slip.paperSlipNo,
      photoPath: slip.photoPath,
      note: slip.note,
    );
    return copyWith(slips: [...slips, numbered], nextSlipNo: nextSlipNo + 1);
  }

  /// Voids a slip. It stays in the book and keeps its number, but stops
  /// counting toward lots and payouts. A reason is required.
  Book withVoidedSlip(String slipId, String reason, DateTime at) {
    if (reason.trim().isEmpty) throw ArgumentError('a void needs a reason');
    final slip = slipById(slipId);
    if (slip == null || slip.isVoid) return this;
    final next = slip.copyWith(
      voided: VoidMark(reason: reason.trim(), at: at),
    );
    return copyWith(slips: _upsert(slips, next, (x) => x.id == slipId));
  }

  Book withPhoto(String slipId, String path) {
    final slip = slipById(slipId);
    if (slip == null) return this;
    return copyWith(
      slips: _upsert(
        slips,
        slip.copyWith(photoPath: path),
        (x) => x.id == slipId,
      ),
    );
  }

  Book withPayout(Payout p) {
    if (farmerById(p.farmerId) == null) {
      throw ArgumentError('unknown farmer ${p.farmerId}');
    }
    return copyWith(payouts: [...payouts, p]);
  }

  Iterable<Slip> get liveSlips => slips.where((s) => !s.isVoid);

  /// Owed to the farmer from live slips.
  int earnedBy(String farmerId) => liveSlips
      .where((s) => s.farmerId == farmerId)
      .fold(0, (sum, s) => sum + s.amountMinor);

  int paidTo(String farmerId) => payouts
      .where((p) => p.farmerId == farmerId)
      .fold(0, (sum, p) => sum + p.amountMinor);

  /// Still owed to the farmer. Negative means an advance is outstanding.
  int balanceFor(String farmerId) => earnedBy(farmerId) - paidTo(farmerId);

  /// Total owed to all farmers, counting only positive balances: an advance
  /// to one farmer is not money owed to another.
  int get totalDue => farmers.fold(0, (sum, f) {
    final b = balanceFor(f.id);
    return b > 0 ? sum + b : sum;
  });

  /// Total advances outstanding (as a positive number).
  int get totalAdvance => farmers.fold(0, (sum, f) {
    final b = balanceFor(f.id);
    return b < 0 ? sum - b : sum;
  });

  /// Farmers with the most owed first, then by name.
  List<Farmer> farmersByBalance() {
    final list = [...farmers];
    list.sort((a, b) {
      final c = balanceFor(b.id).compareTo(balanceFor(a.id));
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  /// A farmer's slips and payouts, oldest first, with a running balance.
  /// Voided slips appear with zero effect so the gap in numbers is explained.
  List<StatementLine> statementFor(String farmerId) {
    // Same-time events keep book order (slips by number, then payouts),
    // because List.sort is not stable.
    final events =
        <({DateTime at, int order, Slip? slip, Payout? payout})>[
          for (final s in slips.where((s) => s.farmerId == farmerId))
            (at: s.at, order: s.no, slip: s, payout: null),
          for (final (i, p) in payouts.indexed.where(
            (e) => e.$2.farmerId == farmerId,
          ))
            (at: p.at, order: nextSlipNo + i, slip: null, payout: p),
        ]..sort((a, b) {
          final c = a.at.compareTo(b.at);
          return c != 0 ? c : a.order.compareTo(b.order);
        });

    var balance = 0;
    final lines = <StatementLine>[];
    for (final e in events) {
      final slip = e.slip;
      if (slip != null) {
        final credit = slip.isVoid ? 0 : slip.amountMinor;
        balance += credit;
        lines.add(
          StatementLine(
            at: e.at,
            text: slip.isVoid
                ? 'Slip #${slip.no} VOID — ${slip.voided!.reason}'
                : 'Slip #${slip.no} · lot ${slip.lotCode} · '
                      '${formatKg(slip.payableG)}',
            creditMinor: credit,
            debitMinor: 0,
            balanceMinor: balance,
            slip: slip,
          ),
        );
      } else {
        final p = e.payout!;
        balance -= p.amountMinor;
        final how = [p.mode, p.reference].where((x) => x.isNotEmpty).join(' ');
        lines.add(
          StatementLine(
            at: e.at,
            text: how.isEmpty ? 'Payout' : 'Payout · $how',
            creditMinor: 0,
            debitMinor: p.amountMinor,
            balanceMinor: balance,
            payout: p,
          ),
        );
      }
    }
    return lines;
  }

  /// One summary per lot (lot codes compared ignoring case and spacing),
  /// most recent lot first. Voided slips are left out.
  List<LotSummary> lotSummaries() {
    final groups = <String, List<Slip>>{};
    for (final s in liveSlips) {
      groups.putIfAbsent(normalise(s.lotCode), () => []).add(s);
    }
    final out = [
      for (final list in groups.values)
        LotSummary(
          lotCode: list.first.lotCode,
          slips: list.length,
          netG: list.fold(0, (a, s) => a + s.netG),
          deductionG: list.fold(0, (a, s) => a + s.totalDeductionG),
          payableG: list.fold(0, (a, s) => a + s.payableG),
          amountMinor: list.fold(0, (a, s) => a + s.amountMinor),
          farmerIds: {for (final s in list) s.farmerId},
          commodities: {
            for (final s in list)
              if (s.commodity.isNotEmpty) s.commodity,
          },
          first: list.map((s) => s.at).reduce((a, b) => a.isBefore(b) ? a : b),
          last: list.map((s) => s.at).reduce((a, b) => a.isAfter(b) ? a : b),
        ),
    ]..sort((a, b) => b.last.compareTo(a.last));
    return out;
  }

  /// Live slips on the calendar day of [day], newest first.
  List<Slip> slipsOn(DateTime day) {
    final key = dayKey(day);
    return liveSlips.where((s) => dayKey(s.at) == key).toList()
      ..sort((a, b) => b.no.compareTo(a.no));
  }

  /// A live slip with the same paper slip number on the same scale, if any:
  /// the usual sign that one weighment has been entered twice.
  Slip? duplicateOf({
    required String paperSlipNo,
    required String? scaleId,
    String? exceptId,
  }) {
    final key = normalise(paperSlipNo);
    if (key.isEmpty) return null;
    for (final s in liveSlips) {
      if (s.id != exceptId &&
          s.scaleId == scaleId &&
          normalise(s.paperSlipNo) == key) {
        return s;
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'format': 1,
    'centerName': centerName,
    'currency': currency.code,
    'defaultRateUnit': defaultRateUnit.code,
    'nextSlipNo': nextSlipNo,
    'farmers': [for (final f in farmers) f.toJson()],
    'scales': [for (final s in scales) s.toJson()],
    'slips': [for (final s in slips) s.toJson()],
    'payouts': [for (final p in payouts) p.toJson()],
  };

  /// Reads a stored book. Unusable records are skipped rather than failing
  /// the whole book; slips pointing at a missing farmer are kept (they are
  /// still money) and show up under an "unknown farmer" label.
  static Book fromJson(Object? raw) {
    if (raw is! Map) return Book.empty;
    List<T> list<T>(String key, T? Function(Object?) read) => [
      if (raw[key] is List)
        for (final item in raw[key] as List) ?read(item),
    ];
    final slips = list('slips', Slip.fromJson);
    final maxNo = slips.fold(0, (m, s) => s.no > m ? s.no : m);
    final stored = raw['nextSlipNo'] is int ? raw['nextSlipNo'] as int : 1;
    return Book(
      centerName: raw['centerName'] is String
          ? raw['centerName'] as String
          : '',
      currency: Currency.fromCode(raw['currency'] as String?),
      defaultRateUnit: RateUnit.fromCode(raw['defaultRateUnit'] as String?),
      farmers: list('farmers', Farmer.fromJson),
      scales: list('scales', Scale.fromJson),
      slips: slips,
      payouts: list('payouts', Payout.fromJson),
      // Never hand out a number already used, even if the counter was lost.
      nextSlipNo: stored > maxNo ? stored : maxNo + 1,
    );
  }
}

List<T> _upsert<T>(List<T> list, T item, bool Function(T) same) {
  final i = list.indexWhere(same);
  if (i < 0) return [...list, item];
  return [...list]..[i] = item;
}

/// Lower-case, single-spaced, trimmed: the key used to match names and codes.
String normalise(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// `2026-12-08` for the calendar day of [d].
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
