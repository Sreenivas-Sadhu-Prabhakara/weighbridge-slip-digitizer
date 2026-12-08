import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../domain/slip_text.dart';
import '../domain/weight.dart';
import 'app_scope.dart';
import 'farmer_screen.dart';
import 'widgets.dart';

/// One saved slip: its figures, the paper-slip photo, print/share, void.
class SlipScreen extends StatelessWidget {
  const SlipScreen({required this.slipId, super.key});

  final String slipId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final slip = book.slipById(slipId);
    if (slip == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This slip is no longer in the book.')),
      );
    }
    final c = book.currency;
    final farmer = book.farmerById(slip.farmerId);
    final scale = book.scaleById(slip.scaleId);
    String kg(int g) => formatKg(g, grouping: c.grouping);
    final t = Theme.of(context).textTheme;

    Future<void> share() async {
      final device = StoreScope.deviceOf(context);
      final photo = slip.photoPath;
      await device.share(
        subject: 'Weighment slip #${slip.no}',
        text: slipText(slip, book),
        filePaths: photo != null && photo.startsWith('/') ? [photo] : const [],
      );
    }

    Future<void> voidIt() async {
      final reason = await askReason(
        context,
        title: 'Void slip #${slip.no}?',
        label: 'Reason (required)',
        action: 'Void',
      );
      if (reason == null) return;
      await store.voidSlip(slip.id, reason);
      if (context.mounted) toast(context, 'Slip #${slip.no} voided.');
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Slip #${slip.no}${slip.isVoid ? ' (VOID)' : ''}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (slip.isVoid)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.block),
                title: const Text('Voided — not counted in lots or payouts'),
                subtitle: Text(
                  '${slip.voided!.reason} · ${formatDateTime(slip.voided!.at)}',
                ),
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(farmer?.label ?? 'Unknown farmer', style: t.titleLarge),
            subtitle: Text(
              [
                'Lot ${slip.lotCode}',
                if (slip.commodity.isNotEmpty) slip.commodity,
                formatDateTime(slip.at),
              ].join(' · '),
            ),
            trailing: farmer == null ? null : const Icon(Icons.chevron_right),
            onTap: farmer == null
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FarmerScreen(farmerId: farmer.id),
                    ),
                  ),
          ),
          if (slip.vehicleNo.isNotEmpty) FigureRow('Vehicle', slip.vehicleNo),
          if (scale != null) FigureRow('Scale', scale.name),
          if (slip.paperSlipNo.isNotEmpty)
            FigureRow('Kanta slip no.', slip.paperSlipNo),
          const Divider(height: 24),
          if (slip.grossG != null) FigureRow('Gross', kg(slip.grossG!)),
          if (slip.tareG != null) FigureRow('Tare', kg(slip.tareG!)),
          FigureRow(
            slip.grossG == null ? 'Net (from slip)' : 'Net',
            kg(slip.netG),
          ),
          if (slip.bagDeductionG > 0)
            FigureRow(
              'Bags ${slip.bags} × ${kg(slip.bagTareG)}',
              '−${kg(slip.bagDeductionG)}',
            ),
          if (slip.otherDeductionG > 0)
            FigureRow(
              'Less: ${slip.deductionReason}',
              '−${kg(slip.otherDeductionG)}',
            ),
          FigureRow('Payable weight', kg(slip.payableG)),
          FigureRow(
            'Rate',
            '${formatMoney(slip.rateMinor, c)} / ${slip.rateUnit.code}',
          ),
          FigureRow('Amount', formatMoney(slip.amountMinor, c), strong: true),
          if (slip.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(slip.note),
          ],
          const Divider(height: 24),
          if (slip.photoPath != null)
            SlipPhoto(path: slip.photoPath!)
          else
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.no_photography_outlined),
              title: Text('No photo of the paper slip'),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('share'),
            onPressed: share,
            icon: const Icon(Icons.print),
            label: const Text('Print or share slip'),
          ),
          const SizedBox(height: 8),
          if (!slip.isVoid)
            OutlinedButton.icon(
              key: const ValueKey('void'),
              onPressed: voidIt,
              icon: const Icon(Icons.block),
              label: const Text('Void this slip'),
            ),
        ],
      ),
    );
  }
}
