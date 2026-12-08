import 'package:weighslip/domain/book.dart';
import 'package:weighslip/domain/money.dart';
import 'package:weighslip/domain/slip_check.dart';
import 'package:weighslip/domain/weight.dart';

final DateTime day = DateTime(2026, 12, 8, 9, 30);

const ramesh = Farmer(
  id: 'f1',
  name: 'Ramesh K',
  village: 'Hosur',
  code: 'M-17',
);
const lakshmi = Farmer(id: 'f2', name: 'Lakshmi', village: 'Kolar');

final bridge = Scale(
  id: 's1',
  name: 'Gate weighbridge 60 t',
  maxG: 60000000,
  minG: 200000,
  divisionG: 10000,
  verifiedUntil: DateTime(2027, 3, 31),
  certificate: 'VC/2026/118',
);

Book baseBook() => Book(
  centerName: 'Hosur Farmers Collection Centre',
  farmers: const [ramesh, lakshmi],
  scales: [bridge],
);

/// The worked example: maize on a truck, in jute bags, per quintal.
const SlipDraft maizeDraft = SlipDraft(
  farmerId: 'f1',
  lotCode: 'MZ-1208',
  commodity: 'Maize',
  vehicleNo: 'ka05ab1234',
  scaleId: 's1',
  paperSlipNo: '4471',
  gross: '12460',
  tare: '7180',
  bags: '88',
  bagTare: '0.6',
  rate: '2225',
  rateUnit: RateUnit.quintal,
  hasPhoto: true,
);

Slip slip({
  String id = 'x1',
  String farmerId = 'f1',
  String lot = 'MZ-1208',
  int gross = 12460000,
  int tare = 7180000,
  int rate = 222500,
  RateUnit unit = RateUnit.quintal,
  DateTime? at,
  String paper = '',
  String? scaleId,
}) => Slip(
  id: id,
  no: 0,
  at: at ?? day,
  farmerId: farmerId,
  lotCode: lot,
  grossG: gross,
  tareG: tare,
  rateMinor: rate,
  rateUnit: unit,
  paperSlipNo: paper,
  scaleId: scaleId,
);

Payout payout(String id, String farmerId, int minor, {DateTime? at}) =>
    Payout(id: id, farmerId: farmerId, at: at ?? day, amountMinor: minor);

const Currency inr = Currency.inr;
