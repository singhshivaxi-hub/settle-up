import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

/// Manual FX table (units per 1 USD). No live rates in local mode – edit as needed.
class ExchangeRatesScreen extends ConsumerWidget {
  const ExchangeRatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(currenciesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Exchange rates')),
      body: AsyncBody<List<CurrencyRate>>(
        value: data,
        onRetry: () => ref.invalidate(currenciesProvider),
        builder: (list) => RefreshableList(
          onRefresh: () async {
            await ref.refresh(currenciesProvider.future);
          },
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, Insets.md),
              child: Text(
                'Rates are "units per 1 USD". They are only used to show combined totals – balances are always kept in the original currency.',
                style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
              ),
            ),
            GroupedCard(children: [
              for (final c in list)
                ListTile(
                  leading: CircleAvatar(child: Text(c.symbol.trim(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  title: Text('${c.code} · ${c.name}'),
                  subtitle: Text('1 USD = ${c.usdRate} ${c.code}'),
                  trailing: c.code == 'USD' ? null : const Icon(Icons.edit_rounded, size: 20),
                  onTap: c.code == 'USD' ? null : () => _edit(context, ref, c),
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, CurrencyRate c) async {
    final ctrl = TextEditingController(text: c.usdRate.toString());
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${c.code} rate'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Units of ${c.code} per 1 USD'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.trim())), child: const Text('Save')),
        ],
      ),
    );
    if (value == null || value <= 0) return;
    try {
      await ref.read(repositoryProvider).updateRate(c.code, value);
      ref.invalidate(currenciesProvider);
      refreshAll(ref);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
