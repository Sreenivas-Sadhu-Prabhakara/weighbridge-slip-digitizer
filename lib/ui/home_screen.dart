import 'package:flutter/material.dart';

import '../domain/book.dart';
import '../domain/money.dart';
import '../domain/slip_text.dart';
import '../domain/weight.dart';
import 'app_scope.dart';
import 'farmer_screen.dart';
import 'settings_screen.dart';
import 'slip_form_screen.dart';
import 'slip_screen.dart';
import 'theme.dart';

/// Four tabs: today's slips at the gate, farmers and what they are owed,
/// lots, and settings.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    const titles = ['Today at the gate', 'Farmers', 'Lots', 'Settings'];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _tab == 0 && book.centerName.isNotEmpty
              ? book.centerName
              : titles[_tab],
        ),
      ),
      body: Column(
        children: [
          if (!store.isPersistent || store.saveError != null)
            MaterialBanner(
              content: Text(
                store.saveError ??
                    'This phone gave the app no storage: nothing will be '
                        'kept after it closes.',
              ),
              actions: const [SizedBox.shrink()],
            ),
          Expanded(
            child: switch (_tab) {
              0 => const _TodayTab(),
              1 => const _FarmersTab(),
              2 => const _LotsTab(),
              _ => const SettingsScreen(),
            },
          ),
        ],
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              key: const ValueKey('newSlip'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SlipFormScreen()),
              ),
              icon: const Icon(Icons.add),
              label: const Text('New slip'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.scale), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.people), label: 'Farmers'),
          NavigationDestination(icon: Icon(Icons.inventory_2), label: 'Lots'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

class _TodayTab extends StatelessWidget {
  const _TodayTab();

  @override
  Widget build(BuildContext context) {
    final book = StoreScope.of(context).book;
    final c = book.currency;
    final today = book.slipsOn(DateTime.now());
    final t = Theme.of(context).textTheme;
    final payable = today.fold(0, (a, s) => a + s.payableG);
    final amount = today.fold(0, (a, s) => a + s.amountMinor);
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              _Stat('Slips today', '${today.length}'),
              _Stat('Payable today', formatKg(payable, grouping: c.grouping)),
              _Stat('Value today', formatMoney(amount, c)),
              _Stat('Owed to farmers', formatMoney(book.totalDue, c)),
            ],
          ),
        ),
        const Divider(),
        if (today.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              book.slips.isEmpty
                  ? 'No slips yet. Tap "New slip" when the first load '
                        'crosses the weighbridge.'
                  : 'No slips today yet.',
              style: t.bodyLarge,
            ),
          ),
        for (final s in today) _SlipTile(slip: s),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodyMedium),
        Text(value, style: t.titleLarge),
      ],
    );
  }
}

class _SlipTile extends StatelessWidget {
  const _SlipTile({required this.slip});
  final Slip slip;

  @override
  Widget build(BuildContext context) {
    final book = StoreScope.of(context).book;
    final c = book.currency;
    final farmer = book.farmerById(slip.farmerId);
    return ListTile(
      leading: CircleAvatar(child: Text('${slip.no}')),
      title: Text(farmer?.name ?? 'Unknown farmer'),
      subtitle: Text(
        'Lot ${slip.lotCode} · ${formatKg(slip.payableG, grouping: c.grouping)}'
        ' · ${formatDateTime(slip.at).substring(12)}',
      ),
      trailing: Text(
        formatMoney(slip.amountMinor, c),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => SlipScreen(slipId: slip.id)),
      ),
    );
  }
}

class _FarmersTab extends StatelessWidget {
  const _FarmersTab();

  @override
  Widget build(BuildContext context) {
    final book = StoreScope.of(context).book;
    final c = book.currency;
    final scheme = Theme.of(context).colorScheme;
    final farmers = book.farmersByBalance();
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              _Stat('Owed to farmers', formatMoney(book.totalDue, c)),
              _Stat('Advances out', formatMoney(book.totalAdvance, c)),
            ],
          ),
        ),
        const Divider(),
        if (farmers.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Farmers are added from the slip form.'),
          ),
        for (final f in farmers)
          () {
            final bal = book.balanceFor(f.id);
            return ListTile(
              title: Text(f.label),
              subtitle: Text(
                bal < 0
                    ? 'Advance ${formatMoney(-bal, c)}'
                    : bal == 0
                    ? 'Settled'
                    : 'Due',
              ),
              trailing: Text(
                formatMoney(bal < 0 ? -bal : bal, c),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppTheme.balanceInk(bal, scheme),
                ),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FarmerScreen(farmerId: f.id),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

class _LotsTab extends StatelessWidget {
  const _LotsTab();

  @override
  Widget build(BuildContext context) {
    final book = StoreScope.of(context).book;
    final c = book.currency;
    String kg(int g) => formatKg(g, grouping: c.grouping);
    final lots = book.lotSummaries();
    if (lots.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Lots appear here once slips are recorded.'),
      );
    }
    return ListView(
      children: [
        for (final l in lots)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lot ${l.lotCode}'
                    '${l.commodities.isEmpty ? '' : ' · ${l.commodities.join(', ')}'}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${l.slips} slip${l.slips == 1 ? '' : 's'} · '
                    '${l.farmerIds.length} farmer${l.farmerIds.length == 1 ? '' : 's'} · '
                    '${formatDate(l.first)}'
                    '${dayKey(l.first) == dayKey(l.last) ? '' : ' – ${formatDate(l.last)}'}',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Net ${kg(l.netG)} − deductions ${kg(l.deductionG)} = '
                    'payable ${kg(l.payableG)}',
                  ),
                  Text(
                    'Value ${formatMoney(l.amountMinor, c)} · average '
                    '${formatMoney(l.avgRatePerKgMinor, c)}/kg',
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
