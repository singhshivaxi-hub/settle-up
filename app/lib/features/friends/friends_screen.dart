import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/person_dialog.dart';
import '../../core/widgets/summary_card.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

enum _Filter { all, owesMe, iOwe }

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  _Filter _filter = _Filter.all;

  Future<void> _addFriend() async {
    final p = await showAddPersonDialog(context, title: 'Add friend');
    if (p == null) return;
    try {
      final u = await ref.read(repositoryProvider).addFriend(name: p.name, email: p.email, phone: p.phone);
      refreshAll(ref);
      if (mounted) showSnack(context, u.isGuest ? '${u.name} added as a guest' : '${u.name} added');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(friendsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          IconButton(tooltip: 'Add friend', icon: const Icon(AppIcons.addPerson), onPressed: _addFriend),
          const SizedBox(width: Insets.xs),
        ],
      ),
      body: AsyncBody<FriendsOverview>(
        value: data,
        onRetry: () => ref.invalidate(friendsProvider),
        builder: (o) {
          final list = o.friends.where((f) {
            final t = f.total.amountMinor;
            return switch (_filter) { _Filter.all => true, _Filter.owesMe => t > 0, _Filter.iOwe => t < 0 };
          }).toList();
          return RefreshableList(
            onRefresh: () async {
              await ref.refresh(friendsProvider.future);
            },
            children: [
              BalanceSummaryCard(overview: o),
              Padding(
                padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, Insets.sm),
                child: SegmentedButton<_Filter>(
                  segments: const [
                    ButtonSegment(value: _Filter.all, label: Text('All')),
                    ButtonSegment(value: _Filter.owesMe, label: Text('Owe you')),
                    ButtonSegment(value: _Filter.iOwe, label: Text('You owe')),
                  ],
                  selected: {_filter},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
              ),
              if (o.friends.isEmpty)
                EmptyState(
                  icon: AppIcons.friends,
                  title: 'No friends yet',
                  message: 'Add friends to split expenses outside of groups.',
                  action: FilledButton.icon(onPressed: _addFriend, icon: const Icon(AppIcons.addPerson), label: const Text('Add a friend')),
                )
              else if (list.isEmpty)
                const EmptyState(icon: AppIcons.check, title: 'Nothing here', message: 'No one matches this filter.')
              else
                GroupedCard(children: [for (final f in list) _FriendTile(friend: f)]),
            ],
          );
        },
      ),
    );
  }
}

class _FriendTile extends StatelessWidget {
  const _FriendTile({required this.friend});
  final FriendSummary friend;

  @override
  Widget build(BuildContext context) {
    final u = friend.user;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.xs),
      onTap: () => context.push('/friend/${u.id}'),
      leading: MemberAvatar(user: u, size: 44),
      title: Text(u.name, style: context.text.titleSmall),
      subtitle: Text(u.isGuest ? 'Guest' : u.contact, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: BalanceText(balances: friend.balances, subject: u.firstName),
    );
  }
}
