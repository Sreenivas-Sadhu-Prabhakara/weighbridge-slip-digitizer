import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../domain/book.dart';
import '../domain/money.dart';
import '../domain/slip_check.dart';
import '../domain/weight.dart';
import 'app_scope.dart';
import 'slip_screen.dart';
import 'widgets.dart';

/// The gate form: who, which lot, what the scale read, what is deducted, at
/// what rate. Every figure is re-checked as it is typed, and the slip can be
/// saved only when nothing blocking is left.
class SlipFormScreen extends StatefulWidget {
  const SlipFormScreen({super.key});

  @override
  State<SlipFormScreen> createState() => _SlipFormScreenState();
}

/// Stand-in id for a farmer typed for the first time; created on save.
const String _newFarmerId = '__new__';

class _SlipFormScreenState extends State<SlipFormScreen> {
  final Map<String, TextEditingController> _c = {
    for (final k in const [
      'farmer',
      'village',
      'lot',
      'commodity',
      'vehicle',
      'paperSlipNo',
      'gross',
      'tare',
      'net',
      'bags',
      'bagTare',
      'otherDeduction',
      'deductionReason',
      'rate',
      'note',
    ])
      k: TextEditingController(),
  };

  final FocusNode _farmerFocus = FocusNode();
  RateUnit? _unit;
  String? _scaleId;
  bool _scaleChosen = false;
  Uint8List? _photo;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final c in _c.values) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _farmerFocus.dispose();
    super.dispose();
  }

  String _t(String k) => _c[k]!.text;

  /// The book as the check should see it: with the typed farmer added if
  /// they are new, so a first-time farmer does not read as "no farmer".
  (Book, SlipDraft) _draft(Book book) {
    final name = _t('farmer').trim();
    final existing = name.isEmpty ? null : book.farmerByName(name);
    final checkBook = existing == null && name.isNotEmpty
        ? book.withFarmer(Farmer(id: _newFarmerId, name: name))
        : book;
    final draft = SlipDraft(
      farmerId: existing?.id ?? (name.isEmpty ? null : _newFarmerId),
      lotCode: _t('lot'),
      commodity: _t('commodity'),
      vehicleNo: _t('vehicle'),
      scaleId: _scaleId,
      paperSlipNo: _t('paperSlipNo'),
      gross: _t('gross'),
      tare: _t('tare'),
      net: _t('net'),
      bags: _t('bags'),
      bagTare: _t('bagTare'),
      otherDeduction: _t('otherDeduction'),
      deductionReason: _t('deductionReason'),
      rate: _t('rate'),
      rateUnit: _unit ?? book.defaultRateUnit,
      hasPhoto: _photo != null,
    );
    return (checkBook, draft);
  }

  Future<void> _takePhoto({required bool camera}) async {
    final device = StoreScope.deviceOf(context);
    try {
      final bytes = await device.pickPhoto(camera: camera);
      if (bytes != null && mounted) setState(() => _photo = bytes);
    } on Exception {
      if (mounted) {
        toast(context, 'Could not get a photo. Enter the figures by hand.');
      }
    }
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    var (_, draft) = _draft(store.book);
    if (draft.farmerId == _newFarmerId) {
      final f = await store.findOrAddFarmer(
        _t('farmer'),
        village: _t('village'),
      );
      draft = SlipDraft(
        farmerId: f.id,
        lotCode: draft.lotCode,
        commodity: draft.commodity,
        vehicleNo: draft.vehicleNo,
        scaleId: draft.scaleId,
        paperSlipNo: draft.paperSlipNo,
        gross: draft.gross,
        tare: draft.tare,
        net: draft.net,
        bags: draft.bags,
        bagTare: draft.bagTare,
        otherDeduction: draft.otherDeduction,
        deductionReason: draft.deductionReason,
        rate: draft.rate,
        rateUnit: draft.rateUnit,
        hasPhoto: draft.hasPhoto,
      );
    }
    final slip = await store.saveSlip(draft, photo: _photo, note: _t('note'));
    if (!mounted) return;
    setState(() => _saving = false);
    if (slip == null) {
      toast(context, 'Not saved: check the figures.');
      return;
    }
    nav.pushReplacement(
      MaterialPageRoute<void>(builder: (_) => SlipScreen(slipId: slip.id)),
    );
  }

  Widget _field(
    String key,
    String label, {
    bool number = false,
    bool decimal = true,
    String? hint,
    TextCapitalization caps = TextCapitalization.words,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: ValueKey(key),
      controller: _c[key],
      keyboardType: number
          ? TextInputType.numberWithOptions(decimal: decimal)
          : TextInputType.text,
      textCapitalization: number ? TextCapitalization.none : caps,
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  @override
  Widget build(BuildContext context) {
    final book = StoreScope.of(context).book;
    final c = book.currency;
    if (!_scaleChosen && book.scales.isNotEmpty) {
      _scaleId = book.scales.first.id;
      _scaleChosen = true;
    }
    final (checkBook, draft) = _draft(book);
    final check = checkSlip(draft, checkBook, DateTime.now());
    final unit = draft.rateUnit;
    String kg(int? g) => g == null ? '—' : formatKg(g, grouping: c.grouping);
    final name = _t('farmer').trim();
    final isNewFarmer = name.isNotEmpty && book.farmerByName(name) == null;

    return Scaffold(
      appBar: AppBar(title: Text('Slip #${book.nextSlipNo}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _section('Paper slip photo'),
          if (_photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(_photo!, height: 220, fit: BoxFit.contain),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('camera'),
                  onPressed: () => _takePhoto(camera: true),
                  icon: const Icon(Icons.photo_camera),
                  label: Text(_photo == null ? 'Photograph' : 'Retake'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _takePhoto(camera: false),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('From phone'),
                ),
              ),
            ],
          ),

          _section('Farmer and lot'),
          RawAutocomplete<Farmer>(
            textEditingController: _c['farmer'],
            focusNode: _farmerFocus,
            optionsBuilder: (v) {
              final q = normalise(v.text);
              if (q.isEmpty) return const Iterable<Farmer>.empty();
              return book.farmers.where(
                (f) =>
                    normalise(f.name) != q &&
                    (normalise(f.name).contains(q) ||
                        (f.code.isNotEmpty && normalise(f.code) == q)),
              );
            },
            displayStringForOption: (f) => f.name,
            fieldViewBuilder: (context, ctrl, focus, onSubmit) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                key: const ValueKey('farmer'),
                controller: ctrl,
                focusNode: focus,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Farmer name or code',
                  helperText: isNewFarmer ? 'New farmer — added on save' : null,
                ),
              ),
            ),
            optionsViewBuilder: (context, onSelected, options) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: 240,
                    maxWidth: 360,
                  ),
                  child: ListView(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    children: [
                      for (final f in options)
                        ListTile(
                          title: Text(f.label),
                          subtitle: f.code.isEmpty ? null : Text(f.code),
                          onTap: () => onSelected(f),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (isNewFarmer) _field('village', 'Village (new farmer)'),
          Row(
            children: [
              Expanded(
                child: _field(
                  'lot',
                  'Lot code',
                  caps: TextCapitalization.characters,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _field('commodity', 'Produce')),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _field(
                  'vehicle',
                  'Vehicle no.',
                  caps: TextCapitalization.characters,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _field('paperSlipNo', 'Kanta slip no.')),
            ],
          ),

          _section('Weighment (kg)'),
          if (book.scales.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String?>(
                key: const ValueKey('scale'),
                initialValue: _scaleId,
                decoration: const InputDecoration(labelText: 'Scale'),
                items: [
                  for (final s in book.scales)
                    DropdownMenuItem(value: s.id, child: Text(s.name)),
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Other / not listed'),
                  ),
                ],
                onChanged: (v) => setState(() => _scaleId = v),
              ),
            ),
          Row(
            children: [
              Expanded(child: _field('gross', 'Gross', number: true)),
              const SizedBox(width: 8),
              Expanded(child: _field('tare', 'Tare', number: true)),
            ],
          ),
          _field(
            'net',
            'Net on slip',
            number: true,
            hint: 'Only if the slip shows it, or has no gross/tare',
          ),

          _section('Deductions (kg)'),
          Row(
            children: [
              Expanded(
                child: _field(
                  'bags',
                  'Bags / crates',
                  number: true,
                  decimal: false,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _field('bagTare', 'Kg per empty bag', number: true),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _field(
                  'otherDeduction',
                  'Other deduction',
                  number: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _field('deductionReason', 'Reason')),
            ],
          ),
          Text(
            'Record only deductions agreed with the farmer and allowed where '
            'you trade — check current rules.',
            style: Theme.of(context).textTheme.bodySmall,
          ),

          _section('Agreed rate'),
          Row(
            children: [
              Expanded(
                child: _field('rate', 'Rate (${c.symbol})', number: true),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<RateUnit>(
                    key: const ValueKey('unit'),
                    initialValue: unit,
                    decoration: const InputDecoration(labelText: 'Per'),
                    items: [
                      for (final u in RateUnit.values)
                        DropdownMenuItem(value: u, child: Text(u.label)),
                    ],
                    isExpanded: true,
                    onChanged: (v) => setState(() => _unit = v),
                  ),
                ),
              ),
            ],
          ),
          _field('note', 'Note (optional)', caps: TextCapitalization.sentences),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FigureRow('Net', kg(check.netG)),
                  FigureRow(
                    'Deductions',
                    kg(check.bags * check.bagTareG + check.otherDeductionG),
                  ),
                  FigureRow('Payable weight', kg(check.payableG)),
                  FigureRow(
                    'Amount',
                    check.amountMinor == null
                        ? '—'
                        : formatMoney(check.amountMinor!, c),
                    strong: true,
                  ),
                  if (check.issues.isNotEmpty) ...[
                    const Divider(height: 24),
                    IssueList(check: check),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('save'),
            onPressed: check.isSaveable && !_saving ? _save : null,
            icon: const Icon(Icons.check),
            label: Text(
              check.warnings.isEmpty ? 'Save slip' : 'Save slip anyway',
            ),
          ),
        ],
      ),
    );
  }
}
