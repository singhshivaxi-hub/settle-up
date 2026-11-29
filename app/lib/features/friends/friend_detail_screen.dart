import 'package:flutter/material.dart';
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
import '../groups/groups_screen.dart';

class FriendDetailScreen extends ConsumerWidget {
  const FriendDetailScreen({super.key, required this.friendId});
  final String friendId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(friendDetailProvider(friendId));
    final me = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(data.valueOrNull?.user.name ?? 'Friend'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v != 'remove') return;
              final ok = await confirm(context, title: 'Remove friend?', message: 'You can only remove friends you are settled up with.', confirmLabel: 'Remove');
              if (!ok) return;
              try {
                await ref.read(repositoryProvider).removeFriend(friendId);
                refreshAll(ref);
                if (context.mounted) context.pop();
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove friend'))],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'friend-add-expense',
        onPressed: () => context.push('/expense/new?friendId=$friendId'),
        icon: const Icon(AppIcons.addExpense),
        label: const Text('Add expense'),
      ),
      body: AsyncBody<FriendDetail>(
        value: data,
        onRetry: () => ref.invalidate(friendDetailProvider(friendId)),
        builder: (f) => RefreshableList(
          onRefresh: () async {
            await ref.refresh(friendDetailProvider(friendId).future);
          },
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(Insets.lg),
                  child: Column(children: [
                    MemberAvatar(user: f.user, size: 72),
                    const SizedBox(height: Insets.md),
                    Text(f.user.name, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    if (f.user.contact.isNotEmpty) Text(f.user.contact, style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
                    const SizedBox(height: Insets.md),
                    BalanceText(balances: f.balances, subject: f.user.firstName, align: CrossAxisAlignment.center),
                    const SizedBox(height: Insets.lg),
                    Wrap(spacing: Insets.sm, runSpacing: Insets.sm, alignment: WrapAlignment.center, children: [
                      FilledButton.icon(
                        onPressed: f.balances.isEmpty ? null : () => context.push('/settle?friendId=$friendId'),
                        icon: const Icon(AppIcons.settle),
                        label: const Text('Settle up'),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
            if (f.sharedGroups.isNotEmpty || f.nonGroupBalances.isNotEmpty) ...[
              const SectionHeader('Balances by group'),
              GroupedCard(children: [
                for (final g in f.sharedGroups)
                  ListTile(
                    leading: GroupAvatar(group: Group(id: g.id, name: g.name, type: g.type, simplifyDebts: true, defaultCurrency: 'INR', createdById: ''), size: 36),
                    title: Text(g.name),
                    trailing: BalanceText(balances: g.balances, subject: f.user.firstName),
                    onTap: () => context.push('/group/${g.id}'),
                  ),
                if (f.nonGroupBalances.isNotEmpty)
                  ListTile(
                    leading: const IconBadge(icon: AppIcons.friends, size: 36),
                    title: const Text('Non-group expenses'),
                    trailing: BalanceText(balances: f.nonGroupBalances, subject: f.user.firstName),
                  ),
              ]),
            ],
            if (f.balances.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
                child: Text(
                  'In ${me.defaultCurrency} that is about ${MoneyFmt.format(f.total.amountMinor, f.total.currency)} '
                  '${f.total.amountMinor >= 0 ? 'owed to you' : 'you owe'} (using your exchange rates).',
                  style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
                ),
              ),
            if (f.items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: Insets.xl),
                child: EmptyState(icon: AppIcons.addExpense, title: 'Nothing shared yet', message: 'Expenses you share with this friend will show up here.'),
              )
            else
              TimelineSection(
                items: f.items,
                meId: me.id,
                showGroup: true,
                nameOf: (id) => f.people[id]?.firstName ?? 'Someone',
              ),
          ],
        ),
      ),
    );
  }
}
