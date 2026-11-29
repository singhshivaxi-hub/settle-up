import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  final List<ActivityItem> _more = [];
  DateTime? _cursor;
  bool _loadingMore = false;
  bool _exhausted = false;

  Future<void> _loadMore(DateTime before) async {
    setState(() => _loadingMore = true);
    try {
      final page = await ref.read(repositoryProvider).activity(before: _cursor ?? before, limit: 50);
      setState(() {
        _more.addAll(page.items);
        _cursor = page.nextBefore;
        _exhausted = page.nextBefore == null;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(activityProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: AsyncBody<ActivityPage>(
        value: data,
        onRetry: () => ref.invalidate(activityProvider),
        builder: (page) {
          final items = [...page.items, ..._more];
          final canLoadMore = page.nextBefore != null && !_exhausted;
          return RefreshableList(
            onRefresh: () async {
              setState(() {
                _more.clear();
                _cursor = null;
                _exhausted = false;
              });
              await ref.refresh(activityProvider.future);
            },
            children: [
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: Insets.xxl * 2),
                  child: EmptyState(icon: AppIcons.activity, title: 'No activity yet', message: 'Everything you and your friends add will show up here.'),
                )
              else ...[
                const SizedBox(height: Insets.sm),
                for (final a in items) _ActivityTile(item: a),
                if (canLoadMore)
                  Padding(
                    padding: const EdgeInsets.all(Insets.lg),
                    child: Center(
                      child: _loadingMore
                          ? const CircularProgressIndicator()
                          : OutlinedButton(onPressed: () => _loadMore(page.nextBefore!), child: const Text('Load older activity')),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item});
  final ActivityItem item;

  static const _icons = <String, IconData>{
    'GROUP_CREATED': Icons.group_add_rounded,
    'GROUP_UPDATED': Icons.edit_note_rounded,
    'GROUP_DELETED': Icons.group_remove_rounded,
    'MEMBER_ADDED': Icons.person_add_alt_1_rounded,
    'MEMBER_REMOVED': Icons.person_remove_rounded,
    'FRIEND_ADDED': Icons.person_add_rounded,
    'EXPENSE_ADDED': Icons.receipt_long_rounded,
    'EXPENSE_UPDATED': Icons.edit_rounded,
    'EXPENSE_DELETED': Icons.delete_outline_rounded,
    'SETTLEMENT_ADDED': Icons.handshake_rounded,
    'SETTLEMENT_DELETED': Icons.money_off_rounded,
    'COMMENT_ADDED': Icons.chat_bubble_outline_rounded,
  };

  String _amount() {
    final a = item.data['amountMinor'];
    final c = item.data['currency'];
    if (a is num && c is String) return MoneyFmt.format(a.toInt(), c);
    return '';
  }

  String _sentence() {
    final who = item.isMine ? 'You' : item.actor.name;
    final d = item.data;
    final group = d['groupName'] != null ? ' in "${d['groupName']}"' : '';
    final desc = d['description'] ?? 'an expense';
    switch (item.type) {
      case 'GROUP_CREATED':
        return '$who created the group "${d['groupName']}"';
      case 'GROUP_UPDATED':
        return '$who updated the group "${d['groupName']}"';
      case 'GROUP_DELETED':
        return '$who deleted the group "${d['groupName']}"';
      case 'MEMBER_ADDED':
        return '$who added ${d['memberName']} to "${d['groupName']}"';
      case 'MEMBER_REMOVED':
        return '$who removed ${d['memberName']} from "${d['groupName']}"';
      case 'FRIEND_ADDED':
        return item.isMine ? 'You added ${d['friendName']} as a friend' : '$who added you as a friend';
      case 'EXPENSE_ADDED':
        return '$who added "$desc"$group${(d['recurring'] == true) ? ' (recurring)' : ''}';
      case 'EXPENSE_UPDATED':
        return '$who updated "$desc"$group';
      case 'EXPENSE_DELETED':
        return '$who deleted "$desc"$group';
      case 'SETTLEMENT_ADDED':
        return '${d['fromName']} paid ${d['toName']}$group';
      case 'SETTLEMENT_DELETED':
        return '$who deleted a payment$group';
      case 'COMMENT_ADDED':
        return '$who commented on "$desc": "${d['comment']}"';
      default:
        return '$who did something';
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = _amount();
    final color = switch (item.type) {
      'EXPENSE_DELETED' || 'SETTLEMENT_DELETED' || 'GROUP_DELETED' => context.colors.error,
      'SETTLEMENT_ADDED' => context.money.owed,
      _ => context.colors.primary,
    };
    final canOpenExpense = item.expenseId != null && item.type != 'EXPENSE_DELETED';
    final canOpenGroup = item.groupId != null && item.type != 'GROUP_DELETED';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.xs),
      leading: Stack(clipBehavior: Clip.none, children: [
        MemberAvatar(user: item.actor, size: 42),
        Positioned(
          right: -4,
          bottom: -4,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: context.colors.surface, shape: BoxShape.circle),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(_icons[item.type] ?? AppIcons.activity, size: 12, color: Colors.white),
            ),
          ),
        ),
      ]),
      title: Text(_sentence(), maxLines: 3, overflow: TextOverflow.ellipsis),
      subtitle: Text([if (amount.isNotEmpty) amount, Dates.relative(item.createdAt)].join(' · ')),
      onTap: canOpenExpense
          ? () => context.push('/expense/${item.expenseId}')
          : canOpenGroup
              ? () => context.push('/group/${item.groupId}')
              : null,
    );
  }
}
