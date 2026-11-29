import 'package:flutter/material.dart';

import '../../data/models/models.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

/// "Overall, you are owed ₹X" header with owed / owe breakdown.
class BalanceSummaryCard extends StatelessWidget {
  const BalanceSummaryCard({super.key, required this.overview});
  final FriendsOverview overview;

  @override
  Widget build(BuildContext context) {
    final net = overview.net;
    final c = overview.currency;
    final headline = net == 0
        ? 'You are all settled up'
        : net > 0
            ? 'Overall, you are owed'
            : 'Overall, you owe';
    final color = net == 0 ? context.colors.onSurface : (net > 0 ? context.money.owed : context.money.owe);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, Insets.sm),
      child: Card(
        color: context.colors.primaryContainer.withValues(alpha: 0.45),
        child: Padding(
          padding: const EdgeInsets.all(Insets.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(headline, style: context.text.titleSmall?.copyWith(color: context.colors.onSurfaceVariant)),
            if (net != 0)
              Text(MoneyFmt.format(net, c), style: context.text.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.w800)),
            const SizedBox(height: Insets.md),
            Row(children: [
              Expanded(child: _Stat(label: 'You are owed', value: MoneyFmt.format(overview.owedToYou, c), color: context.money.owed)),
              Container(width: 1, height: 32, color: context.colors.outlineVariant),
              Expanded(child: _Stat(label: 'You owe', value: MoneyFmt.format(overview.youOwe, c), color: context.money.owe)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: context.text.labelSmall?.copyWith(color: context.colors.onSurfaceVariant)),
          Text(value, style: context.text.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
        ]),
      );
}
