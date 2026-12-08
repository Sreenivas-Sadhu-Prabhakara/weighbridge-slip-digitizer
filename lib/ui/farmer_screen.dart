import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../domain/slip_text.dart';
import 'app_scope.dart';
import 'slip_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// A farmer's payout account: every slip and payout with a running balance,
/// a way to record a payout, and a statement to share.
class FarmerScreen extends StatelessWidget {
  const FarmerScreen({required this.farmerId, super.key});

  final String farmerId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final farmer = book.farmerById(farmerId);
    if (farmer == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This farmer is no longer in the book.'),
        ),
      );
    }
    final c = book.currency;
    final balance = book.balanceFor(farmer.id);
    final lines = book.statementFor(farmer.id).reversed.toList();
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(farmer.name),
        actions: [
          IconButton(
            tooltip: 'Edit farmer',
            icon: const Icon(Icons.edit),
            onPressed: () => _editFarmer(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (farmer.village.isNotEmpty || farmer.code.isNotEmpty)
                  Text(
                    [
                      farmer.village,
                      farmer.code,
                    ].where((x) => x.isNotEmpty).join(' · '),
                  ),
                const SizedBox(height: 8),
                Text(
                  balance < 0 ? 'Advance outstanding' : 'Balance due',
                  style: t.bodyLarge,
                ),
                Text(
                  formatMoney(balance < 0 ? -balance : balance, c),
                  key: const ValueKey('balance'),
                  style: t.headlineMedium?.copyWith(
                    color: AppTheme.balanceInk(balance, scheme),
                  ),
                ),
                Text(
                  'Earned ${formatMoney(book.earnedBy(farmer.id), c)} · '
                  'paid ${formatMoney(book.paidTo(farmer.id), c)}',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('payout'),
                  onPressed: () => _recordPayout(context, balance),
                  icon: const Icon(Icons.payments),
                  label: const Text('Record payout'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => StoreScope.deviceOf(context).share(
                    subject: 'Statement — ${farmer.name}',
                    text: statementText(farmer, book),
                  ),
                  icon: const Icon(Icons.share),
                  label: const Text('Share statement'),
                ),
              ],
            ),
          ),
          const Divider(),
          if (lines.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No slips or payouts yet.'),
            ),
          for (final l in lines)
            ListTile(
              title: Text(l.text),
              subtitle: Text(
                '${formatDateTime(l.at)} · balance '
                '${formatMoney(l.balanceMinor, c)}',
              ),
              trailing: Text(
                l.creditMinor > 0
                    ? '+${formatMoney(l.creditMinor, c)}'
                    : l.debitMinor > 0
                    ? '−${formatMoney(l.debitMinor, c)}'
                    : '—',
                style: t.titleMedium,
              ),
              onTap: l.slip == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SlipScreen(slipId: l.slip!.id),
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Future<void> _recordPayout(BuildContext context, int balance) async {
    final store = StoreScope.read(context);
    final amount = TextEditingController(
      text: balance > 0 ? minorToDecimal(balance) : '',
    );
    final mode = TextEditingController(text: 'Cash');
    final ref = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record payout'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('payAmount'),
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount (${store.book.currency.symbol})',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: mode,
                decoration: const InputDecoration(
                  labelText: 'Mode (cash, UPI, bank, GCash…)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ref,
                decoration: const InputDecoration(
                  labelText: 'Reference / UTR (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('payConfirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Record'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final minor = parseMoney(amount.text);
    final p = minor == null || minor == 0
        ? null
        : await store.addPayout(
            farmerId: farmerId,
            amountMinor: minor,
            mode: mode.text,
            reference: ref.text,
          );
    if (context.mounted) {
      toast(
        context,
        p == null ? 'Not recorded: enter an amount.' : 'Payout recorded.',
      );
    }
  }

  Future<void> _editFarmer(BuildContext context) async {
    final store = StoreScope.read(context);
    final farmer = store.book.farmerById(farmerId);
    if (farmer == null) return;
    final c = {
      'name': TextEditingController(text: farmer.name),
      'village': TextEditingController(text: farmer.village),
      'phone': TextEditingController(text: farmer.phone),
      'code': TextEditingController(text: farmer.code),
    };
    const labels = {
      'name': 'Name',
      'village': 'Village',
      'phone': 'Phone',
      'code': 'Member / supplier code',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Farmer'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final k in labels.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: c[k],
                    decoration: InputDecoration(labelText: labels[k]),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || c['name']!.text.trim().isEmpty) return;
    await store.saveFarmer(
      farmer.copyWith(
        name: c['name']!.text.trim(),
        village: c['village']!.text.trim(),
        phone: c['phone']!.text.trim(),
        code: c['code']!.text.trim(),
      ),
    );
  }
}
