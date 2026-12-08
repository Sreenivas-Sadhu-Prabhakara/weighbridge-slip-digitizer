/// Checking a slip before it goes into the book.
///
/// The form hands over exactly what the gate clerk typed; this file decides
/// what the weights, deductions and amount are, what is wrong (blocks the
/// save) and what is merely worth a second look (a warning the clerk can
/// accept). It is the reconciliation the paper slip never had.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'book.dart';
import 'money.dart';
import 'weight.dart';

/// Everything the gate form collects, as typed.
class SlipDraft {
  const SlipDraft({
    this.farmerId,
    this.lotCode = '',
    this.commodity = '',
    this.vehicleNo = '',
    this.scaleId,
    this.paperSlipNo = '',
    this.gross = '',
    this.tare = '',
    this.net = '',
    this.bags = '',
    this.bagTare = '',
    this.otherDeduction = '',
    this.deductionReason = '',
    this.rate = '',
    this.rateUnit = RateUnit.quintal,
    this.hasPhoto = false,
  });

  final String? farmerId;
  final String lotCode;
  final String commodity;
  final String vehicleNo;
  final String? scaleId;
  final String paperSlipNo;

  /// Kilograms, as typed.
  final String gross;
  final String tare;
  final String net;

  /// Whole number of bags/crates, as typed.
  final String bags;

  /// Kilograms per empty bag/crate, as typed.
  final String bagTare;

  /// Kilograms, as typed.
  final String otherDeduction;
  final String deductionReason;

  /// Minor-unit amount per [rateUnit], as typed in major units.
  final String rate;
  final RateUnit rateUnit;
  final bool hasPhoto;
}

/// What can be wrong with a draft. [blocking] issues stop the save.
enum SlipIssue {
  noFarmer(true, 'Choose the farmer.'),
  noLot(true, 'Enter the lot code.'),
  badGross(true, 'Gross is not a weight in kg.'),
  badTare(true, 'Tare is not a weight in kg.'),
  badNet(true, 'Net is not a weight in kg.'),
  noWeights(true, 'Enter gross and tare, or the net from the slip.'),
  grossWithoutTare(true, 'Gross needs a tare (or clear it and enter the net).'),
  tareWithoutGross(true, 'Tare needs a gross (or clear it and enter the net).'),
  tareNotBelowGross(true, 'Tare must be less than gross.'),
  netMismatch(
    true,
    'Net on the slip does not equal gross − tare. Re-read the slip; clear '
    'the net to use gross − tare.',
  ),
  badBags(true, 'Bags must be a whole number.'),
  badBagTare(true, 'Bag weight is not a weight in kg.'),
  bagTareWithoutBags(true, 'Enter how many bags the bag weight applies to.'),
  badDeduction(true, 'Other deduction is not a weight in kg.'),
  deductionWithoutReason(true, 'Say why the other deduction is taken.'),
  deductionsExceedNet(true, 'Deductions leave nothing to pay for.'),
  badRate(true, 'Enter the agreed rate.'),
  amountTooLarge(true, 'The amount is too large for one slip.'),
  unknownScale(true, 'That scale is no longer in the list.'),

  grossOffDivision(false, 'Gross is not a multiple of the scale interval.'),
  tareOffDivision(false, 'Tare is not a multiple of the scale interval.'),
  netOffDivision(false, 'Net is not a multiple of the scale interval.'),
  overMax(false, 'Reading is above the scale\'s Max capacity.'),
  underMin(false, 'Reading is below the scale\'s Min capacity.'),
  verificationExpired(false, 'The scale\'s verification date has passed.'),
  verificationDueSoon(
    false,
    'The scale\'s verification runs out within 30 days.',
  ),
  duplicatePaperSlip(false, 'This paper slip number is already in the book.'),
  netOnly(false, 'Only the net is recorded; gross and tare are not on file.'),
  noPhoto(false, 'No photo of the paper slip.');

  const SlipIssue(this.blocking, this.message);
  final bool blocking;
  final String message;
}

/// The result of checking a draft: derived figures and every issue found.
class SlipCheck {
  const SlipCheck({
    required this.issues,
    this.grossG,
    this.tareG,
    this.netOnSlipG,
    this.netG,
    this.bags = 0,
    this.bagTareG = 0,
    this.otherDeductionG = 0,
    this.payableG,
    this.rateMinor,
    this.amountMinor,
    this.duplicate,
  });

  final List<SlipIssue> issues;
  final int? grossG;
  final int? tareG;
  final int? netOnSlipG;

  /// The net that will be used: gross − tare if both read, else slip net.
  final int? netG;
  final int bags;
  final int bagTareG;
  final int otherDeductionG;
  final int? payableG;
  final int? rateMinor;
  final int? amountMinor;

  /// The earlier slip with the same paper slip number, if any.
  final Slip? duplicate;

  List<SlipIssue> get errors => issues.where((i) => i.blocking).toList();
  List<SlipIssue> get warnings => issues.where((i) => !i.blocking).toList();
  bool get isSaveable => errors.isEmpty;
}

bool _blank(String s) => s.trim().isEmpty;

/// Checks [draft] against [book] as of [now].
SlipCheck checkSlip(SlipDraft draft, Book book, DateTime now) {
  final issues = <SlipIssue>[];

  if (draft.farmerId == null || book.farmerById(draft.farmerId!) == null) {
    issues.add(SlipIssue.noFarmer);
  }
  if (_blank(draft.lotCode)) issues.add(SlipIssue.noLot);

  Scale? scale;
  if (draft.scaleId != null) {
    scale = book.scaleById(draft.scaleId);
    if (scale == null) issues.add(SlipIssue.unknownScale);
  }

  // --- Weights --------------------------------------------------------------
  int? read(String raw, SlipIssue bad) {
    if (_blank(raw)) return null;
    final g = parseKg(raw);
    if (g == null) issues.add(bad);
    return g;
  }

  final gross = read(draft.gross, SlipIssue.badGross);
  final tare = read(draft.tare, SlipIssue.badTare);
  final slipNet = read(draft.net, SlipIssue.badNet);
  final anyBad = issues.any(
    (i) =>
        i == SlipIssue.badGross ||
        i == SlipIssue.badTare ||
        i == SlipIssue.badNet,
  );

  int? net;
  if (!anyBad) {
    if (gross != null && tare != null) {
      if (tare >= gross) {
        issues.add(SlipIssue.tareNotBelowGross);
      } else {
        net = gross - tare;
        if (slipNet != null && slipNet != net) {
          issues.add(SlipIssue.netMismatch);
        }
      }
    } else if (gross != null) {
      issues.add(SlipIssue.grossWithoutTare);
    } else if (tare != null) {
      issues.add(SlipIssue.tareWithoutGross);
    } else if (slipNet != null && slipNet > 0) {
      net = slipNet;
      issues.add(SlipIssue.netOnly);
    } else {
      issues.add(SlipIssue.noWeights);
    }
  }

  // --- Instrument checks: only against what the operator entered ------------
  if (scale != null) {
    final e = scale.divisionG;
    if (e > 0) {
      if (gross != null && gross % e != 0) {
        issues.add(SlipIssue.grossOffDivision);
      }
      if (tare != null && tare % e != 0) issues.add(SlipIssue.tareOffDivision);
      if (gross == null && slipNet != null && slipNet % e != 0) {
        issues.add(SlipIssue.netOffDivision);
      }
    }
    final readings = [?gross, ?tare, if (gross == null) ?slipNet];
    if (scale.maxG > 0 && readings.any((r) => r > scale!.maxG)) {
      issues.add(SlipIssue.overMax);
    }
    if (scale.minG > 0 && readings.any((r) => r < scale!.minG)) {
      issues.add(SlipIssue.underMin);
    }
    final until = scale.verifiedUntil;
    if (until != null) {
      final today = DateTime(now.year, now.month, now.day);
      final last = DateTime(until.year, until.month, until.day);
      if (today.isAfter(last)) {
        issues.add(SlipIssue.verificationExpired);
      } else if (last.difference(today).inDays < 30) {
        issues.add(SlipIssue.verificationDueSoon);
      }
    }
  }

  // --- Deductions -----------------------------------------------------------
  var bags = 0;
  if (!_blank(draft.bags)) {
    final b = int.tryParse(draft.bags.trim());
    if (b == null || b < 0 || b > 100000) {
      issues.add(SlipIssue.badBags);
    } else {
      bags = b;
    }
  }
  final bagTare = read(draft.bagTare, SlipIssue.badBagTare) ?? 0;
  if (bagTare > 0 && bags == 0 && !issues.contains(SlipIssue.badBags)) {
    issues.add(SlipIssue.bagTareWithoutBags);
  }
  final other = read(draft.otherDeduction, SlipIssue.badDeduction) ?? 0;
  if (other > 0 && _blank(draft.deductionReason)) {
    issues.add(SlipIssue.deductionWithoutReason);
  }

  int? payable;
  if (net != null) {
    payable = net - bags * bagTare - other;
    if (payable <= 0) {
      issues.add(SlipIssue.deductionsExceedNet);
      payable = null;
    }
  }

  // --- Rate and amount ------------------------------------------------------
  final rate = parseMoney(draft.rate);
  if (rate == null || rate == 0) issues.add(SlipIssue.badRate);
  int? amount;
  if (payable != null && rate != null && rate > 0) {
    amount = amountFor(payable, rate, draft.rateUnit);
    if (amount > maxAmountMinor) issues.add(SlipIssue.amountTooLarge);
  }

  // --- Reconciliation -------------------------------------------------------
  final duplicate = book.duplicateOf(
    paperSlipNo: draft.paperSlipNo,
    scaleId: draft.scaleId,
  );
  if (duplicate != null) issues.add(SlipIssue.duplicatePaperSlip);
  if (!draft.hasPhoto) issues.add(SlipIssue.noPhoto);

  return SlipCheck(
    issues: issues,
    grossG: gross,
    tareG: tare,
    netOnSlipG: gross == null ? slipNet : null,
    netG: net,
    bags: bags,
    bagTareG: bagTare,
    otherDeductionG: other,
    payableG: payable,
    rateMinor: rate,
    amountMinor: amount,
    duplicate: duplicate,
  );
}

/// Builds the [Slip] a saveable check describes, or `null` if it is not
/// saveable. The book assigns the gate slip number when it is added.
Slip? slipFromCheck({
  required SlipCheck check,
  required SlipDraft draft,
  required String id,
  required DateTime at,
  String? photoPath,
  String note = '',
}) {
  if (!check.isSaveable) return null;
  return Slip(
    id: id,
    no: 0,
    at: at,
    farmerId: draft.farmerId!,
    lotCode: draft.lotCode.trim(),
    commodity: draft.commodity.trim(),
    vehicleNo: draft.vehicleNo.trim().toUpperCase(),
    scaleId: draft.scaleId,
    paperSlipNo: draft.paperSlipNo.trim(),
    grossG: check.grossG,
    tareG: check.tareG,
    netOnSlipG: check.netOnSlipG,
    bags: check.bags,
    bagTareG: check.bagTareG,
    otherDeductionG: check.otherDeductionG,
    deductionReason: check.otherDeductionG > 0
        ? draft.deductionReason.trim()
        : '',
    rateMinor: check.rateMinor!,
    rateUnit: draft.rateUnit,
    photoPath: photoPath,
    note: note.trim(),
  );
}
