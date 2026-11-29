import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/session.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final mode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(padding: const EdgeInsets.only(bottom: Insets.xxl), children: [
        ContentWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(Insets.lg),
                  child: Row(children: [
                    MemberAvatar(user: me, size: 64),
                    const SizedBox(width: Insets.lg),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(me.name, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                        if (me.email != null) Text(me.email!, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
                        if (me.phone != null) Text(me.phone!, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
                      ]),
                    ),
                    IconButton.filledTonal(tooltip: 'Edit profile', icon: const Icon(AppIcons.edit), onPressed: () => _editProfile(context, ref, me)),
                  ]),
                ),
              ),
            ),
            const SectionHeader('Preferences'),
            GroupedCard(children: [
              ListTile(
                leading: const Icon(AppIcons.currency),
                title: const Text('Default currency'),
                subtitle: const Text('Used for totals and new groups'),
                trailing: DropdownButton<String>(
                  value: me.defaultCurrency,
                  underline: const SizedBox.shrink(),
                  items: [for (final c in CurrencyMeta.all.keys) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) async {
                    if (v == null) return;
                    try {
                      final u = await ref.read(repositoryProvider).updateMe(defaultCurrency: v);
                      ref.read(sessionProvider.notifier).updateUser(u);
                      refreshAll(ref);
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, Insets.md),
                child: Row(children: [
                  Icon(AppIcons.theme, color: context.colors.onSurfaceVariant),
                  const SizedBox(width: Insets.lg),
                  const Expanded(child: Text('Theme')),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded)),
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded)),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded)),
                    ],
                    selected: {mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
                  ),
                ]),
              ),
            ]),
            const SectionHeader('Money'),
            GroupedCard(children: [
              ListTile(
                leading: const Icon(AppIcons.repeat),
                title: const Text('Recurring expenses'),
                trailing: const Icon(AppIcons.chevron),
                onTap: () => context.push('/recurring'),
              ),
              ListTile(
                leading: const Icon(AppIcons.currency),
                title: const Text('Exchange rates'),
                subtitle: const Text('Used to convert totals between currencies'),
                trailing: const Icon(AppIcons.chevron),
                onTap: () => context.push('/rates'),
              ),
            ]),
            const SectionHeader('About'),
            GroupedCard(children: [
              ListTile(leading: const Icon(AppIcons.server), title: const Text('Server'), subtitle: SelectableText(Env.serverUrl)),
              const ListTile(leading: Icon(Icons.info_outline_rounded), title: Text('Settle Up'), subtitle: Text('Version 1.0.0 · local mini project')),
            ]),
            Padding(
              padding: const EdgeInsets.all(Insets.lg),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: context.colors.error),
                onPressed: () async {
                  final ok = await confirm(context, title: 'Log out?', message: 'You can log back in any time.', confirmLabel: 'Log out', destructive: false);
                  if (ok) await ref.read(sessionProvider.notifier).logout();
                },
                icon: const Icon(AppIcons.logout),
                label: const Text('Log out'),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _editProfile(BuildContext context, WidgetRef ref, AppUser me) async {
    final name = TextEditingController(text: me.name);
    String color = me.avatarColor;
    const colors = ['#00897B', '#5E35B1', '#E53935', '#FB8C00', '#3949AB', '#43A047', '#D81B60', '#6D4C41', '#00ACC1', '#7CB342'];

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Edit profile'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: Insets.lg),
              Text('Avatar colour', style: ctx.text.labelLarge),
              const SizedBox(height: Insets.sm),
              Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: [
                for (final c in colors)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setLocal(() => color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: hexColor(c),
                        shape: BoxShape.circle,
                        border: Border.all(color: color == c ? ctx.colors.onSurface : Colors.transparent, width: 3),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      final u = await ref.read(repositoryProvider).updateMe(name: name.text.trim().isEmpty ? null : name.text.trim(), avatarColor: color);
      ref.read(sessionProvider.notifier).updateUser(u);
      refreshAll(ref);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
