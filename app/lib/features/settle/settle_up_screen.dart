import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/session.dart';

/// Settle up within a group (suggested transfers) or with a friend (per-currency balances).
class SettleUpScreen extends ConsumerWidget {
  const SettleUpScreen({super.key, this.groupId, this.friendId});
  final String? groupId;
  final String? friendId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settle up')),
      body: groupId != null ? _groupBody(context, ref, me) : _friendBody(context, ref, me),
    );
  }

  Widget _groupBody(BuildContext context, WidgetRef ref, AppUser me) {
    final detail = ref.watch(groupDetailProvider(groupId!));
    return AsyncBody<GroupDetail>(
      value: detail,
      onRetry: () => ref.invalidate(groupDetailProvider(groupId!)),
      builder: (d) {
        final people = d.members.map((m) => m.user).toList();
        final mine = d.transfers.where((t) => t.from == me.id || t.to == me.id).toList();
        final others = d.transfers.where((t) => t.from != me.id && t.to != me.id).toList();
        return _body(
          context,
          ref,
          me: me,
          people: people,
          mine: mine,
          others: others,
          groupId: groupId,
          defaultCurrency: d.group.defaultCurrency,
          subtitle: d.group.simplifyDebts ? 'Debts are simplified to the fewest payments.' : 'Showing who owes whom directly.',
        );
      },
    );
  }

  Widget _friendBody(BuildContext context, WidgetRef ref, AppUser me) {
    final detail = ref.watch(friendDetailProvider(friendId!));
    return AsyncBody<FriendDetail>(
      value: detail,
      onRetry: () => ref.invalidate(friendDetailProvider(friendId!)),
      builder: (f) {
        final transfers = [
          for (final b in f.balances)
            b.amountMinor > 0
                ? Transfer(from: f.user.id, to: me.id, amountMinor: b.amountMinor, currency: b.currency)
                : Transfer(from: me.id, to: f.user.id, amountMinor: -b.amountMinor, currency: b.currency),
        ];
        return _body(
          context,
          ref,
          me: me,
          people: [me, f.user],
          mine: transfers,
          others: const [],
          groupId: null,
          defaultCurrency: me.defaultCurrency,
          subtitle: 'Covers everything you share with ${f.user.firstName}, across groups.',
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref, {
    required AppUser me,
    required List<AppUser> people,
    required List<Transfer> mine,
    required List<Transfer> others,
    required String? groupId,
    required String defaultCurrency,
    required String subtitle,
  }) {
    AppUser? find(String id) => people.where((p) => p.id == id).firstOrNull;
    String name(String id) => id == me.id ? 'You' : (find(id)?.firstName ?? 'Someone');

    Widget tile(Transfer t) {
      final from = find(t.from);
      final to = find(t.to);
      final iPay = t.from == me.id;
      final color = iPay ? context.money.owe : (t.to == me.id ? context.money.owed : context.colors.onSurface);
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.xs),
        leading: SizedBox(
          width: 76,
          child: Row(children: [
            if (from != null) MemberAvatar(user: from, size: 32),
            Icon(AppIcons.arrowRight, size: 14, color: context.colors.onSurfaceVariant),
            if (to != null) MemberAvatar(user: to, size: 32),
          ]),
        ),
        title: Text('${name(t.from)} ${iPay ? 'pay' : 'pays'} ${t.to == me.id ? 'you' : name(t.to)}'),
        subtitle: Text(MoneyFmt.format(t.amountMinor, t.currency), style: context.text.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
        trailing: FilledButton.tonal(
          onPressed: () => _record(context, ref, people: people, groupId: groupId, initial: t, me: me),
          child: const Text('Record'),
        ),
      );
    }

    return ListView(padding: const EdgeInsets.only(bottom: Insets.xxl), children: [
      ContentWidth(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
            child: Text(subtitle, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
          ),
          if (mine.isEmpty && others.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: Insets.xxl),
              child: EmptyState(icon: AppIcons.check, title: "You're all settled up!", message: 'No payments are needed right now.'),
            ),
          if (mine.isNotEmpty) ...[
            const SectionHeader('Your payments'),
            GroupedCard(children: [for (final t in mine) tile(t)]),
          ],
          if (others.isNotEmpty) ...[
            const SectionHeader('Between others'),
            GroupedCard(children: [for (final t in others) tile(t)]),
          ],
          Padding(
            padding: const EdgeInsets.all(Insets.lg),
            child: OutlinedButton.icon(
              onPressed: () => _record(
                context,
                ref,
                people: people,
                groupId: groupId,
                me: me,
                initial: Transfer(from: me.id, to: people.firstWhere((p) => p.id != me.id, orElse: () => me).id, amountMinor: 0, currency: defaultCurrency),
              ),
              icon: const Icon(AppIcons.payment),
              label: const Text('Record a different payment'),
            ),
          ),
        ]),
      ),
    ]);
  }

  Future<void> _record(BuildContext context, WidgetRef ref, {required List<AppUser> people, required String? groupId, required Transfer initial, required AppUser me}) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaymentSheet(people: people, groupId: groupId, initial: initial, meId: me.id),
    );
    if (ok == true && context.mounted) {
      refreshAll(ref);
      showSnack(context, 'Payment recorded');
      // Group screen stays open (it refreshes) so more payments can be recorded.
      if (groupId == null && context.canPop()) context.pop();
    }
  }
}

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet({required this.people, required this.groupId, required this.initial, required this.meId});
  final List<AppUser> people;
  final String? groupId;
  final Transfer initial;
  final String meId;

  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  late String _from = widget.initial.from;
  late String _to = widget.initial.to;
  late String _currency = widget.initial.currency;
  late final _amount = TextEditingController(text: widget.initial.amountMinor > 0 ? MoneyFmt.toInput(widget.initial.amountMinor, widget.initial.currency) : '');
  final _note = TextEditingController();
  String _method = 'upi';
  bool _saving = false;

  static const _methods = {'cash': 'Cash', 'upi': 'UPI', 'bank': 'Bank', 'card': 'Card', 'other': 'Other'};

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = MoneyFmt.parse(_amount.text, _currency);
    if (amount == null || amount <= 0) return showSnack(context, 'Enter an amount', error: true);
    if (_from == _to) return showSnack(context, 'Payer and receiver must be different', error: true);
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).recordPayment(
            groupId: widget.groupId,
            fromUserId: _from,
            toUserId: _to,
            amountMinor: amount,
            currency: _currency,
            method: _method,
            note: _note.text.trim(),
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  DropdownButtonFormField<String> _personField(String label, String value, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final p in widget.people)
            DropdownMenuItem(
              value: p.id,
              child: Row(children: [MemberAvatar(user: p, size: 24), const SizedBox(width: Insets.sm), Text(p.id == widget.meId ? 'You' : p.name)]),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Record a payment', style: context.text.titleLarge),
            const SizedBox(height: Insets.lg),
            Row(children: [
              Expanded(child: _personField('From', _from, (v) => setState(() => _from = v))),
              const Padding(padding: EdgeInsets.symmetric(horizontal: Insets.sm), child: Icon(AppIcons.arrowRight)),
              Expanded(child: _personField('To', _to, (v) => setState(() => _to = v))),
            ]),
            const SizedBox(height: Insets.md),
            Row(children: [
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  value: _currency,
                  decoration: const InputDecoration(labelText: 'Currency'),
                  items: [for (final c in CurrencyMeta.all.keys) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setState(() => _currency = v ?? _currency),
                ),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: TextField(
                  controller: _amount,
                  autofocus: widget.initial.amountMinor == 0,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  decoration: InputDecoration(labelText: 'Amount', prefixText: CurrencyMeta.of(_currency).symbol),
                ),
              ),
            ]),
            const SizedBox(height: Insets.md),
            Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: [
              for (final m in _methods.entries)
                ChoiceChip(
                  avatar: Icon(AppIcons.paymentMethod[m.key], size: 18),
                  label: Text(m.value),
                  selected: _method == m.key,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _method = m.key),
                ),
            ]),
            const SizedBox(height: Insets.md),
            TextField(controller: _note, decoration: const InputDecoration(labelText: 'Note (optional)', prefixIcon: Icon(AppIcons.notes))),
            const SizedBox(height: Insets.xl),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(AppIcons.check),
              label: const Text('Save payment'),
            ),
            const SizedBox(height: Insets.sm),
            Text(
              'This only records the payment – send the money via your usual app (UPI, bank, cash).',
              style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ]),
        ),
      ),
    );
  }
}
