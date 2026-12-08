import 'package:flutter/material.dart';

import '../domain/book.dart';
import '../domain/money.dart';
import '../domain/slip_text.dart';
import '../domain/weight.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// Centre name, currency, scales, exports and the delete button.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final t = Theme.of(context).textTheme;

    Future<void> export(String name, String content) async {
      final device = StoreScope.deviceOf(context);
      final path = await store.writeExport(name, content);
      if (path == null) {
        if (context.mounted) toast(context, 'Could not write the export file.');
        return;
      }
      await device.share(subject: name, text: name, filePaths: [path]);
    }

    final stamp = dayKey(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        TextFormField(
          key: const ValueKey('centerName'),
          initialValue: book.centerName,
          decoration: const InputDecoration(
            labelText: 'Collection centre / trader name (printed on slips)',
          ),
          onChanged: store.setCenterName,
        ),
        const SizedBox(height: 16),
        Text('Currency', style: t.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<Currency>(
          segments: const [
            ButtonSegment(value: Currency.inr, label: Text('₹ INR')),
            ButtonSegment(value: Currency.php, label: Text('₱ PHP')),
          ],
          selected: {book.currency},
          onSelectionChanged: (s) => store.setCurrency(s.first),
        ),
        const SizedBox(height: 16),
        Text('Rate usually quoted', style: t.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<RateUnit>(
          segments: [
            for (final u in RateUnit.values)
              ButtonSegment(value: u, label: Text('per ${u.code}')),
          ],
          selected: {book.defaultRateUnit},
          onSelectionChanged: (s) => store.setDefaultRateUnit(s.first),
        ),
        const Divider(height: 32),
        Text('Scales', style: t.titleMedium),
        Text(
          'Copy Max, Min, the scale interval (e) and the verification date '
          'from the data plate and the verification certificate. Readings are '
          'checked only against what you enter here.',
          style: t.bodySmall,
        ),
        for (final s in book.scales)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.name),
            subtitle: Text(_scaleSummary(s)),
            trailing: const Icon(Icons.edit),
            onTap: () => editScale(context, s),
          ),
        TextButton.icon(
          key: const ValueKey('addScale'),
          onPressed: () => editScale(context, null),
          icon: const Icon(Icons.add),
          label: const Text('Add scale'),
        ),
        const Divider(height: 32),
        Text('Export', style: t.titleMedium),
        Text(
          'The book lives only on this phone. Export regularly as a backup.',
          style: t.bodySmall,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => export('slips-$stamp.csv', slipsCsv(book)),
          icon: const Icon(Icons.table_chart),
          label: const Text('All slips (CSV)'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => export('payouts-$stamp.csv', payoutCsv(book)),
          icon: const Icon(Icons.account_balance_wallet),
          label: const Text('Payout ledger (CSV)'),
        ),
        const Divider(height: 32),
        TextButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Delete everything?'),
                content: const Text(
                  'Every slip, photo, farmer and payout on this phone will be '
                  'deleted. There is no other copy.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            );
            if (ok == true) await store.deleteEverything();
          },
          icon: const Icon(Icons.delete_forever),
          label: const Text('Delete all data on this phone'),
        ),
        const SizedBox(height: 8),
        Text(
          'Part of Open MSME. MIT licensed. No account, no server: '
          'nothing leaves this phone unless you share it.',
          style: t.bodySmall,
        ),
      ],
    );
  }

  static String _scaleSummary(Scale s) {
    final parts = [
      if (s.maxG > 0) 'Max ${formatKg(s.maxG)}',
      if (s.minG > 0) 'Min ${formatKg(s.minG)}',
      if (s.divisionG > 0) 'e = ${formatKg(s.divisionG)}',
      if (s.verifiedUntil != null)
        'verified to ${formatDate(s.verifiedUntil!)}',
    ];
    return parts.isEmpty ? 'No limits entered' : parts.join(' · ');
  }

  static Future<void> editScale(BuildContext context, Scale? existing) async {
    final store = StoreScope.read(context);
    String kg(int g) =>
        g == 0 ? '' : formatKg(g, unit: false).replaceAll(',', '');
    final c = {
      'name': TextEditingController(text: existing?.name ?? ''),
      'max': TextEditingController(text: kg(existing?.maxG ?? 0)),
      'min': TextEditingController(text: kg(existing?.minG ?? 0)),
      'e': TextEditingController(text: kg(existing?.divisionG ?? 0)),
      'until': TextEditingController(
        text: existing?.verifiedUntil == null
            ? ''
            : dayKey(existing!.verifiedUntil!),
      ),
      'cert': TextEditingController(text: existing?.certificate ?? ''),
    };
    const labels = {
      'name': 'Name (e.g. Gate weighbridge 60 t)',
      'max': 'Max capacity, kg',
      'min': 'Min capacity, kg',
      'e': 'Scale interval e, kg',
      'until': 'Verification valid until (YYYY-MM-DD)',
      'cert': 'Certificate / seal no.',
    };
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add scale' : 'Edit scale'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final k in labels.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    key: ValueKey('scale-$k'),
                    controller: c[k],
                    keyboardType: k == 'name' || k == 'cert'
                        ? TextInputType.text
                        : TextInputType.datetime,
                    decoration: InputDecoration(labelText: labels[k]),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('scaleSave'),
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!context.mounted || result == null) return;
    if (result == 'remove') {
      final removed = await store.removeScale(existing!.id);
      if (!removed && context.mounted) {
        toast(
          context,
          'This scale is on recorded slips and stays in the list.',
        );
      }
      return;
    }
    int? w(String k) => c[k]!.text.trim().isEmpty ? 0 : parseKg(c[k]!.text);
    final name = c['name']!.text.trim();
    final max = w('max'), min = w('min'), e = w('e');
    final untilText = c['until']!.text.trim();
    final until = untilText.isEmpty ? null : DateTime.tryParse(untilText);
    if (name.isEmpty ||
        max == null ||
        min == null ||
        e == null ||
        (untilText.isNotEmpty && until == null)) {
      toast(context, 'Not saved: check the name, weights and date.');
      return;
    }
    final scale = Scale(
      id: existing?.id ?? store.newId('sc'),
      name: name,
      maxG: max,
      minG: min,
      divisionG: e,
      verifiedUntil: until,
      certificate: c['cert']!.text.trim(),
    );
    await store.saveScale(scale);
  }
}
