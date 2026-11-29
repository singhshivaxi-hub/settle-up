import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/timeline.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/session.dart';
import 'groups_screen.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(groupDetailProvider(groupId));
    final timeline = ref.watch(groupTimelineProvider(groupId));
    final me = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(detail.valueOrNull?.group.name ?? 'Group'),
        actions: [
          IconButton(tooltip: 'Export CSV', icon: const Icon(AppIcons.export), onPressed: () => _export(context, ref)),
          IconButton(tooltip: 'Group settings', icon: const Icon(AppIcons.settings), onPressed: () => context.push('/group/$groupId/settings')),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'group-add-expense',
        onPressed: () => context.push('/expense/new?groupId=$groupId'),
        icon: const Icon(AppIcons.addExpense),
        label: const Text('Add expense'),
      ),
      body: AsyncBody<GroupDetail>(
        value: detail,
        onRetry: () => ref.invalidate(groupDetailProvider(groupId)),
        builder: (d) => RefreshableList(
          onRefresh: () async {
            ref.invalidate(groupTimelineProvider(groupId));
            await ref.refresh(groupDetailProvider(groupId).future);
          },
          children: [
            _Header(detail: d, meId: me.id),
            _Actions(detail: d, groupId: groupId),
            if (d.transfers.isNotEmpty) _SuggestedTransfers(detail: d, meId: me.id),
            ...timeline.when<List<Widget>>(
              data: (items) => items.isEmpty
                  ? [
                      const Padding(
                        padding: EdgeInsets.only(top: Insets.xl),
                        child: EmptyState(icon: AppIcons.addExpense, title: 'No expenses yet', message: 'Tap "Add expense" to record the first one.'),
                      ),
                    ]
                  : [TimelineSection(items: items, meId: me.id, nameOf: (id) => d.user(id)?.firstName ?? 'Someone')],
              loading: () => [const Padding(padding: EdgeInsets.all(Insets.xxl), child: Center(child: CircularProgressIndicator()))],
              error: (e, _) => [ErrorView(error: e, onRetry: () => ref.invalidate(groupTimelineProvider(groupId)))],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    try {
      final csv = await ref.read(repositoryProvider).exportGroupCsv(groupId);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Export as CSV'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(csv, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            FilledButton.icon(
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: csv));
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  showSnack(context, 'CSV copied – paste it into Sheets or Excel');
                }
              },
            ),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.detail, required this.meId});
  final GroupDetail detail;
  final String meId;

  @override
  Widget build(BuildContext context) {
    final g = detail.group;
    final others = detail.members.where((m) => m.user.id != meId && m.balances.isNotEmpty).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Insets.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GroupAvatar(group: g, size: 56),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(g.name, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  Text('${detail.members.length} members · ${detail.expenseCount} expenses',
                      style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
                ]),
              ),
              BalanceText(balances: detail.myBalances),
            ]),
            if (others.isNotEmpty) ...[
              const SizedBox(height: Insets.md),
              const Divider(),
              const SizedBox(height: Insets.sm),
              for (final m in others.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    MemberAvatar(user: m.user, size: 22),
                    const SizedBox(width: Insets.sm),
                    Expanded(child: _memberLine(context, m)),
                  ]),
                ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _memberLine(BuildContext context, GroupMember m) {
    final parts = m.balances.map((b) {
      final gets = b.amountMinor > 0;
      return TextSpan(children: [
        TextSpan(text: gets ? ' gets back ' : ' owes '),
        TextSpan(
          text: MoneyFmt.format(b.amountMinor, b.currency),
          style: TextStyle(color: gets ? context.money.owed : context.money.owe, fontWeight: FontWeight.w600),
        ),
      ]);
    });
    return Text.rich(
      TextSpan(style: context.text.bodyMedium, children: [TextSpan(text: m.user.firstName, style: const TextStyle(fontWeight: FontWeight.w600)), ...parts]),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.detail, required this.groupId});
  final GroupDetail detail;
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final spent = detail.spent.map((m) => MoneyFmt.format(m.amountMinor, m.currency)).join(' + ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
      child: Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: [
        FilledButton.tonalIcon(onPressed: () => context.push('/settle?groupId=$groupId'), icon: const Icon(AppIcons.settle), label: const Text('Settle up')),
        ActionChip(
          avatar: const Icon(AppIcons.insights, size: 18),
          label: Text(spent.isEmpty ? 'Total ₹0' : 'Total $spent'),
          onPressed: () => _showTotals(context),
        ),
        if (detail.group.simplifyDebts)
          const Chip(avatar: Icon(AppIcons.simplify, size: 18), label: Text('Simplified debts')),
      ]),
    );
  }

  void _showTotals(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Group spending', style: ctx.text.titleLarge),
            const SizedBox(height: Insets.lg),
            for (final m in detail.spent)
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Total spent'), trailing: Text(MoneyFmt.format(m.amountMinor, m.currency), style: ctx.text.titleMedium)),
            for (final m in detail.myShare)
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Your share'), trailing: Text(MoneyFmt.format(m.amountMinor, m.currency), style: ctx.text.titleMedium)),
            const SizedBox(height: Insets.sm),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/insights');
              },
              icon: const Icon(AppIcons.insights),
              label: const Text('Open insights'),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SuggestedTransfers extends StatelessWidget {
  const _SuggestedTransfers({required this.detail, required this.meId});
  final GroupDetail detail;
  final String meId;

  @override
  Widget build(BuildContext context) {
    final mine = detail.transfers.where((t) => t.from == meId || t.to == meId).toList();
    if (mine.isEmpty) return const SizedBox.shrink();
    String name(String id) => id == meId ? 'You' : (detail.user(id)?.firstName ?? 'Someone');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(detail.group.simplifyDebts ? 'Suggested payments' : 'Who owes whom'),
      GroupedCard(children: [
        for (final t in mine)
          ListTile(
            leading: Icon(t.from == meId ? Icons.north_east_rounded : Icons.south_west_rounded, color: t.from == meId ? context.money.owe : context.money.owed),
            title: Text('${name(t.from)} → ${t.to == meId ? 'you' : name(t.to)}'),
            trailing: Text(MoneyFmt.format(t.amountMinor, t.currency), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            onTap: () => context.push('/settle?groupId=${detail.group.id}'),
          ),
      ]),
    ]);
  }
}
