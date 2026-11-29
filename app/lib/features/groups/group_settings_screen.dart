import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/person_dialog.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/session.dart';
import 'create_group_screen.dart';
import 'groups_screen.dart';

class GroupSettingsScreen extends ConsumerWidget {
  const GroupSettingsScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(groupDetailProvider(groupId));
    final me = ref.watch(currentUserProvider);

    Future<void> run(Future<void> Function() action, {String? done}) async {
      try {
        await action();
        refreshAll(ref);
        if (done != null && context.mounted) showSnack(context, done);
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Group settings')),
      body: AsyncBody<GroupDetail>(
        value: detail,
        onRetry: () => ref.invalidate(groupDetailProvider(groupId)),
        builder: (d) {
          final g = d.group;
          final amAdmin = d.members.any((m) => m.user.id == me.id && m.isAdmin);
          final repo = ref.read(repositoryProvider);
          return RefreshableList(
            onRefresh: () async => ref.invalidate(groupDetailProvider(groupId)),
            children: [
              const SizedBox(height: Insets.sm),
              GroupedCard(children: [
                ListTile(
                  leading: GroupAvatar(group: g, size: 40),
                  title: Text(g.name, style: context.text.titleMedium),
                  subtitle: Text(groupTypeLabels[g.type] ?? g.type),
                  trailing: const Icon(AppIcons.edit),
                  onTap: () async {
                    final name = await _prompt(context, 'Rename group', g.name);
                    if (name != null && name.isNotEmpty) await run(() => repo.updateGroup(g.id, {'name': name}), done: 'Group renamed');
                  },
                ),
                ListTile(
                  leading: Icon(AppIcons.forGroupType(g.type)),
                  title: const Text('Group type'),
                  trailing: DropdownButton<String>(
                    value: g.type,
                    underline: const SizedBox.shrink(),
                    items: [for (final e in groupTypeLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => run(() => repo.updateGroup(g.id, {'type': v})),
                  ),
                ),
                ListTile(
                  leading: const Icon(AppIcons.currency),
                  title: const Text('Default currency'),
                  trailing: DropdownButton<String>(
                    value: g.defaultCurrency,
                    underline: const SizedBox.shrink(),
                    items: [for (final c in CurrencyMeta.all.keys) DropdownMenuItem(value: c, child: Text(c))],
                    onChanged: (v) => run(() => repo.updateGroup(g.id, {'defaultCurrency': v})),
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(AppIcons.simplify),
                  title: const Text('Simplify group debts'),
                  subtitle: const Text('Fewer payments – everyone still ends up even'),
                  value: g.simplifyDebts,
                  onChanged: (v) => run(() => repo.updateGroup(g.id, {'simplifyDebts': v})),
                ),
              ]),
              SectionHeader('Members (${d.members.length})',
                  trailing: TextButton.icon(
                    icon: const Icon(AppIcons.addPerson, size: 18),
                    label: const Text('Add'),
                    onPressed: () => _addMember(context, ref, d, run),
                  )),
              GroupedCard(children: [
                for (final m in d.members)
                  ListTile(
                    leading: MemberAvatar(user: m.user),
                    title: Text(m.user.id == me.id ? '${m.user.name} (you)' : m.user.name),
                    subtitle: Text([if (m.isAdmin) 'Admin', if (m.user.isGuest) 'Guest', if (m.user.contact.isNotEmpty && !m.user.isGuest) m.user.contact].join(' · ')),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      BalanceText(balances: m.balances, compact: true),
                      if ((amAdmin || m.user.id == me.id) && m.balances.isEmpty && d.members.length > 1)
                        IconButton(
                          tooltip: m.user.id == me.id ? 'Leave group' : 'Remove',
                          icon: Icon(m.user.id == me.id ? AppIcons.logout : Icons.person_remove_rounded),
                          onPressed: () async {
                            final leaving = m.user.id == me.id;
                            final ok = await confirm(context,
                                title: leaving ? 'Leave group?' : 'Remove ${m.user.firstName}?',
                                message: leaving ? 'You will no longer see this group.' : 'They will be removed from ${g.name}.',
                                confirmLabel: leaving ? 'Leave' : 'Remove');
                            if (!ok) return;
                            await run(() => repo.removeMember(g.id, m.user.id));
                            if (leaving && context.mounted) context.go('/groups');
                          },
                        ),
                    ]),
                  ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
                child: Text('Members can only be removed once their balance in this group is settled.',
                    style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ),
              if (amAdmin) ...[
                const SectionHeader('Danger zone'),
                GroupedCard(children: [
                  ListTile(
                    leading: Icon(AppIcons.delete, color: context.colors.error),
                    title: Text('Delete group', style: TextStyle(color: context.colors.error)),
                    onTap: () async {
                      final ok = await confirm(context, title: 'Delete ${g.name}?', message: 'All expenses and payments in this group will be removed for everyone.');
                      if (!ok) return;
                      await run(() => repo.deleteGroup(g.id), done: 'Group deleted');
                      if (context.mounted) context.go('/groups');
                    },
                  ),
                ]),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _addMember(BuildContext context, WidgetRef ref, GroupDetail d, Future<void> Function(Future<void> Function(), {String? done}) run) async {
    final friends = (await ref.read(friendsProvider.future)).friends;
    final existing = d.members.map((m) => m.user.id).toSet();
    final candidates = friends.where((f) => !existing.contains(f.user.id)).toList();
    if (!context.mounted) return;
    final repo = ref.read(repositoryProvider);

    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: ListView(shrinkWrap: true, children: [
            Padding(padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.sm), child: Text('Add to ${d.group.name}', style: ctx.text.titleLarge)),
            ListTile(
              leading: const CircleAvatar(child: Icon(AppIcons.addPerson)),
              title: const Text('Someone new'),
              subtitle: const Text('By name, email or phone'),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            if (candidates.isNotEmpty) const SectionHeader('Friends'),
            for (final f in candidates)
              ListTile(leading: MemberAvatar(user: f.user), title: Text(f.user.name), subtitle: Text(f.user.contact), onTap: () => Navigator.pop(ctx, f.user)),
          ]),
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    if (picked is AppUser) {
      await run(() => repo.addMember(d.group.id, {'userId': picked.id}), done: '${picked.firstName} added');
    } else {
      final p = await showAddPersonDialog(context);
      if (p == null) return;
      await run(
        () => repo.addMember(d.group.id, {'name': p.name, if (p.email != null) 'email': p.email, if (p.phone != null) 'phone': p.phone}),
        done: '${p.name} added',
      );
    }
  }

  Future<String?> _prompt(BuildContext context, String title, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, onSubmitted: (v) => Navigator.pop(ctx, v.trim())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
  }
}
