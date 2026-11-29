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

const groupTypeLabels = {'TRIP': 'Trip', 'HOME': 'Home', 'COUPLE': 'Couple', 'OTHER': 'Other'};

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _name = TextEditingController();
  String _type = 'TRIP';
  String? _currency;
  bool _simplify = true;
  final Set<String> _selected = {};
  final List<NewPerson> _newPeople = [];
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Give your group a name', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final me = ref.read(currentUserProvider);
      final g = await ref.read(repositoryProvider).createGroup(
            name: _name.text.trim(),
            type: _type,
            currency: _currency ?? me.defaultCurrency,
            simplifyDebts: _simplify,
            members: [
              for (final id in _selected) {'userId': id},
              for (final p in _newPeople) {'name': p.name, if (p.email != null) 'email': p.email, if (p.phone != null) 'phone': p.phone},
            ],
          );
      refreshAll(ref);
      if (mounted) context.pushReplacement('/group/${g.id}');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = ref.watch(friendsProvider).valueOrNull?.friends ?? const <FriendSummary>[];
    final me = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('New group'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Insets.sm),
            child: FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Create')),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: Insets.xxl), children: [
        ContentWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.all(Insets.lg),
              child: TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                style: context.text.titleLarge,
                decoration: InputDecoration(hintText: 'Group name', prefixIcon: Icon(AppIcons.forGroupType(_type))),
              ),
            ),
            const SectionHeader('Type', padding: EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.sm)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
              child: Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: [
                for (final e in groupTypeLabels.entries)
                  ChoiceChip(
                    avatar: Icon(AppIcons.forGroupType(e.key), size: 18),
                    label: Text(e.value),
                    selected: _type == e.key,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _type = e.key),
                  ),
              ]),
            ),
            const SectionHeader('Settings'),
            GroupedCard(children: [
              ListTile(
                leading: const Icon(AppIcons.currency),
                title: const Text('Default currency'),
                trailing: DropdownButton<String>(
                  value: _currency ?? me.defaultCurrency,
                  underline: const SizedBox.shrink(),
                  items: [for (final c in CurrencyMeta.all.keys) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setState(() => _currency = v),
                ),
              ),
              SwitchListTile(
                secondary: const Icon(AppIcons.simplify),
                title: const Text('Simplify group debts'),
                subtitle: const Text('Combine debts to minimise the number of payments'),
                value: _simplify,
                onChanged: (v) => setState(() => _simplify = v),
              ),
            ]),
            SectionHeader('Members (${_selected.length + _newPeople.length + 1})',
                trailing: TextButton.icon(
                  onPressed: () async {
                    final p = await showAddPersonDialog(context, title: 'Add someone new');
                    if (p != null) setState(() => _newPeople.add(p));
                  },
                  icon: const Icon(AppIcons.addPerson, size: 18),
                  label: const Text('New person'),
                )),
            GroupedCard(children: [
              ListTile(leading: MemberAvatar(user: me), title: Text('${me.name} (you)'), trailing: const Icon(AppIcons.check)),
              for (final p in _newPeople)
                ListTile(
                  leading: const CircleAvatar(child: Icon(AppIcons.guest)),
                  title: Text(p.name),
                  subtitle: Text(p.email ?? p.phone ?? 'Guest'),
                  trailing: IconButton(icon: const Icon(AppIcons.close), onPressed: () => setState(() => _newPeople.remove(p))),
                ),
              for (final f in friends)
                CheckboxListTile(
                  secondary: MemberAvatar(user: f.user),
                  title: Text(f.user.name),
                  subtitle: Text(f.user.contact),
                  value: _selected.contains(f.user.id),
                  onChanged: (v) => setState(() => v == true ? _selected.add(f.user.id) : _selected.remove(f.user.id)),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}
