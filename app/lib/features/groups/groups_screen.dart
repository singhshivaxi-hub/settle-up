import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/summary_card.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

/// Colour for a group derived from its name (stable across sessions).
Color groupColor(BuildContext context, String name) {
  const palette = [Color(0xFF0E9F8A), Color(0xFF5E35B1), Color(0xFFE65100), Color(0xFF1E88E5), Color(0xFFD81B60), Color(0xFF43A047), Color(0xFF6D4C41)];
  return palette[name.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length];
}

class GroupAvatar extends StatelessWidget {
  const GroupAvatar({super.key, required this.group, this.size = 48});
  final Group group;
  final double size;

  @override
  Widget build(BuildContext context) => IconBadge(icon: AppIcons.forGroupType(group.type), size: size, color: groupColor(context, group.name));
}

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    final overview = ref.watch(friendsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Groups'),
        actions: [
          IconButton(tooltip: 'New group', icon: const Icon(Icons.group_add_rounded), onPressed: () => context.push('/group/new')),
          const SizedBox(width: Insets.xs),
        ],
      ),
      body: AsyncBody<List<GroupSummary>>(
        value: groups,
        onRetry: () => ref.invalidate(groupsProvider),
        builder: (list) => RefreshableList(
          onRefresh: () async {
            ref.invalidate(friendsProvider);
            await ref.refresh(groupsProvider.future);
          },
          children: [
            if (overview.valueOrNull != null) BalanceSummaryCard(overview: overview.valueOrNull!),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Insets.xxl),
                child: EmptyState(
                  icon: AppIcons.groups,
                  title: 'No groups yet',
                  message: 'Create a group for your trip, flat or anything you share.',
                  action: FilledButton.icon(onPressed: () => context.push('/group/new'), icon: const Icon(AppIcons.add), label: const Text('Start a group')),
                ),
              )
            else ...[
              const SectionHeader('Your groups'),
              for (final g in list) _GroupCard(summary: g),
              Padding(
                padding: const EdgeInsets.all(Insets.lg),
                child: OutlinedButton.icon(onPressed: () => context.push('/group/new'), icon: const Icon(Icons.group_add_rounded), label: const Text('Start a new group')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.summary});
  final GroupSummary summary;

  @override
  Widget build(BuildContext context) {
    final g = summary.group;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.xs),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/group/${g.id}'),
          child: Padding(
            padding: const EdgeInsets.all(Insets.md),
            child: Row(children: [
              GroupAvatar(group: g, size: 52),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(g.name, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: Insets.xs),
                  Row(children: [
                    AvatarStack(users: summary.members, total: summary.memberCount, size: 22),
                    const SizedBox(width: Insets.xs),
                    Text('${summary.memberCount} members', style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
                  ]),
                ]),
              ),
              BalanceText(balances: summary.myBalances),
            ]),
          ),
        ),
      ),
    );
  }
}
