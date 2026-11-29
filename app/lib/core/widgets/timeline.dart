import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import 'common.dart';

/// Month-grouped list of expenses and payments (used by group & friend screens).
class TimelineSection extends ConsumerWidget {
  const TimelineSection({super.key, required this.items, required this.meId, required this.nameOf, this.showGroup = false});

  final List<TimelineItem> items;
  final String meId;
  final String Function(String userId) nameOf;
  final bool showGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoryMapProvider);
    final children = <Widget>[];
    String? currentMonth;
    for (final it in items) {
      final m = Dates.month(it.date);
      if (m != currentMonth) {
        currentMonth = m;
        children.add(SectionHeader(m));
      }
      children.add(it.isExpense
          ? _ExpenseTile(item: it, meId: meId, nameOf: nameOf, category: cats[it.categoryId] ?? Category.fallback, showGroup: showGroup)
          : _PaymentTile(item: it, meId: meId, nameOf: nameOf, showGroup: showGroup));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

class _DateColumn extends StatelessWidget {
  const _DateColumn(this.date);
  final DateTime date;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 34,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(Dates.monthShort(date).toUpperCase(), style: context.text.labelSmall?.copyWith(color: context.colors.onSurfaceVariant)),
          Text('${date.day}', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        ]),
      );
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.item, required this.meId, required this.nameOf, required this.category, required this.showGroup});
  final TimelineItem item;
  final String meId;
  final String Function(String) nameOf;
  final Category category;
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    final payers = item.payers.where((p) => p.amountMinor > 0).toList();
    final total = MoneyFmt.format(item.amountMinor, item.currency);
    final paidBy = payers.length == 1
        ? '${payers.first.userId == meId ? 'You' : nameOf(payers.first.userId)} paid $total'
        : '${payers.length} people paid $total';
    final subtitle = showGroup && item.groupName != null ? '$paidBy · ${item.groupName}' : paidBy;

    Widget trailing;
    if (!item.involved) {
      trailing = Text('not involved', style: context.text.labelSmall?.copyWith(color: context.money.settled));
    } else if (item.myNetMinor == 0) {
      trailing = Text('no balance', style: context.text.labelSmall?.copyWith(color: context.money.settled));
    } else {
      final lent = item.myNetMinor > 0;
      final color = lent ? context.money.owed : context.money.owe;
      trailing = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Text(lent ? 'you lent' : 'you borrowed', style: context.text.labelSmall?.copyWith(color: color)),
        Text(MoneyFmt.format(item.myNetMinor, item.currency), style: context.text.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
      ]);
    }

    return ListTile(
      onTap: () => context.push('/expense/${item.id}'),
      leading: Row(mainAxisSize: MainAxisSize.min, children: [
        _DateColumn(item.date),
        const SizedBox(width: Insets.sm),
        CategoryBadge(category: category, size: 40),
      ]),
      title: Row(children: [
        Flexible(child: Text(item.description, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (item.hasReceipt) ...[const SizedBox(width: Insets.xs), Icon(Icons.attach_file_rounded, size: 14, color: context.colors.onSurfaceVariant)],
      ]),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing,
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.item, required this.meId, required this.nameOf, required this.showGroup});
  final TimelineItem item;
  final String meId;
  final String Function(String) nameOf;
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    String who(String? id) => id == meId ? 'You' : nameOf(id ?? '');
    final toName = item.toUserId == meId ? 'you' : nameOf(item.toUserId ?? '');
    final amount = MoneyFmt.format(item.amountMinor, item.currency);
    final mine = item.fromUserId == meId || item.toUserId == meId;
    final color = item.toUserId == meId ? context.money.owed : (item.fromUserId == meId ? context.money.owe : context.money.settled);

    return ListTile(
      leading: Row(mainAxisSize: MainAxisSize.min, children: [
        _DateColumn(item.date),
        const SizedBox(width: Insets.sm),
        IconBadge(icon: AppIcons.paymentMethod[item.method] ?? AppIcons.payment, size: 40, color: context.money.owed),
      ]),
      title: Text('${who(item.fromUserId)} paid $toName $amount', maxLines: 2),
      subtitle: Text(
        [if (item.method != null) item.method!.toUpperCase(), if (item.note != null && item.note!.isNotEmpty) item.note!, if (showGroup && item.groupName != null) item.groupName!]
            .join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: mine ? Icon(AppIcons.check, color: color, size: 20) : null,
    );
  }
}
