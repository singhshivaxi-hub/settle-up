import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/session.dart';

class ExpenseDetailScreen extends ConsumerStatefulWidget {
  const ExpenseDetailScreen({super.key, required this.expenseId});
  final String expenseId;

  @override
  ConsumerState<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends ConsumerState<ExpenseDetailScreen> {
  final _comment = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _delete(ExpenseDetail e) async {
    final ok = await confirm(context, title: 'Delete expense?', message: '"${e.description}" will be removed for everyone involved.');
    if (!ok) return;
    try {
      await ref.read(repositoryProvider).deleteExpense(e.id);
      refreshAll(ref);
      if (mounted) {
        context.pop();
        showSnack(context, 'Expense deleted');
      }
    } catch (err) {
      if (mounted) showError(context, err);
    }
  }

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(repositoryProvider).addComment(widget.expenseId, text);
      _comment.clear();
      ref.invalidate(expenseProvider(widget.expenseId));
      ref.invalidate(activityProvider);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(expenseProvider(widget.expenseId));
    final me = ref.watch(currentUserProvider);
    final e = data.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense'),
        actions: [
          if (e != null) ...[
            IconButton(tooltip: 'Edit', icon: const Icon(AppIcons.edit), onPressed: () => context.push('/expense/${e.id}/edit')),
            IconButton(tooltip: 'Delete', icon: const Icon(AppIcons.delete), onPressed: () => _delete(e)),
          ],
        ],
      ),
      body: AsyncBody<ExpenseDetail>(
        value: data,
        onRetry: () => ref.invalidate(expenseProvider(widget.expenseId)),
        builder: (e) => Column(children: [
          Expanded(
            child: RefreshableList(
              onRefresh: () async {
                await ref.refresh(expenseProvider(widget.expenseId).future);
              },
              padding: const EdgeInsets.only(bottom: Insets.xl),
              children: [
                _Header(e: e),
                const SectionHeader('Paid by'),
                GroupedCard(children: [
                  for (final p in e.payers)
                    ListTile(
                      leading: MemberAvatar(user: p.user, size: 36),
                      title: Text(p.user.id == me.id ? 'You' : p.user.name),
                      trailing: Text(MoneyFmt.format(p.amountMinor, e.currency), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                ]),
                SectionHeader('Split ${_splitLabel(e.splitType)}'),
                GroupedCard(children: [
                  for (final s in e.splits.where((s) => s.owedMinor > 0))
                    ListTile(
                      leading: MemberAvatar(user: s.user, size: 36),
                      title: Text(s.user.id == me.id ? 'You' : s.user.name),
                      subtitle: s.shareValue == null ? null : Text(e.splitType == 'PERCENT' ? '${_fmtNum(s.shareValue!)}%' : '${_fmtNum(s.shareValue!)} share(s)'),
                      trailing: Text(
                        '${s.user.id == me.id ? 'owe' : 'owes'} ${MoneyFmt.format(s.owedMinor, e.currency)}',
                        style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                ]),
                if (e.recurring != null && e.recurring!.active) ...[
                  const SectionHeader('Repeats'),
                  GroupedCard(children: [
                    ListTile(
                      leading: const Icon(AppIcons.repeat),
                      title: Text('${e.recurring!.frequency[0]}${e.recurring!.frequency.substring(1).toLowerCase()}'),
                      subtitle: Text('Next on ${Dates.full(e.recurring!.nextRunAt)}'),
                      trailing: TextButton(
                        onPressed: () async {
                          try {
                            await ref.read(repositoryProvider).stopRecurring(e.recurring!.id);
                            refreshAll(ref);
                          } catch (err) {
                            if (context.mounted) showError(context, err);
                          }
                        },
                        child: const Text('Stop'),
                      ),
                    ),
                  ]),
                ],
                if (e.notes != null && e.notes!.isNotEmpty) ...[
                  const SectionHeader('Notes'),
                  GroupedCard(children: [ListTile(leading: const Icon(AppIcons.notes), title: Text(e.notes!))]),
                ],
                if (e.receiptUrl != null) ...[
                  SectionHeader('Receipt',
                      trailing: TextButton(
                        onPressed: () async {
                          try {
                            await ref.read(repositoryProvider).deleteReceipt(e.id);
                            ref.invalidate(expenseProvider(e.id));
                          } catch (err) {
                            if (context.mounted) showError(context, err);
                          }
                        },
                        child: const Text('Remove'),
                      )),
                  _Receipt(url: Env.resolve(e.receiptUrl!)),
                ],
                SectionHeader('Comments (${e.comments.length})'),
                if (e.comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                    child: Text('No comments yet.', style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
                  )
                else
                  for (final c in e.comments) _CommentBubble(comment: c, mine: c.user.id == me.id),
              ],
            ),
          ),
          _composer(),
        ]),
      ),
    );
  }

  Widget _composer() => SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(color: context.colors.surfaceContainer, border: Border(top: BorderSide(color: context.colors.outlineVariant))),
          padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.sm, Insets.sm),
          child: ContentWidth(
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _comment,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Add a comment', isDense: true),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: Insets.sm),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(AppIcons.send),
              ),
            ]),
          ),
        ),
      );

  static String _splitLabel(String t) => switch (t) {
        'EQUAL' => 'equally',
        'EXACT' => 'by exact amounts',
        'PERCENT' => 'by percentage',
        'SHARES' => 'by shares',
        _ => '',
      };

  static String _fmtNum(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

class _Header extends StatelessWidget {
  const _Header({required this.e});
  final ExpenseDetail e;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Insets.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CategoryBadge(category: e.category, size: 56),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.description, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  Text(MoneyFmt.format(e.amountMinor, e.currency), style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
            const SizedBox(height: Insets.md),
            Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: [
              Chip(avatar: const Icon(AppIcons.calendar, size: 16), label: Text(Dates.full(e.date))),
              Chip(avatar: Icon(AppIcons.forCategory(e.category.icon), size: 16), label: Text(e.category.name)),
              if (e.groupName != null)
                ActionChip(avatar: const Icon(AppIcons.groups, size: 16), label: Text(e.groupName!), onPressed: () => context.push('/group/${e.groupId}')),
            ]),
            const SizedBox(height: Insets.sm),
            Text(
              'Added by ${e.createdBy.name} on ${Dates.dayTime(e.createdAt)}'
              '${e.updatedBy != null ? '\nUpdated by ${e.updatedBy!.name} on ${Dates.dayTime(e.updatedAt)}' : ''}',
              style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final isPdf = url.toLowerCase().endsWith('.pdf');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.lg),
        child: isPdf
            ? Card(child: ListTile(leading: const Icon(Icons.picture_as_pdf_rounded), title: const Text('PDF receipt'), subtitle: SelectableText(url)))
            : GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => Dialog(
                    child: InteractiveViewer(child: Image.network(url)),
                  ),
                ),
                child: Image.network(
                  url,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 120,
                    color: context.colors.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: const Icon(Icons.broken_image_rounded),
                  ),
                ),
              ),
      ),
    );
  }
}

class _CommentBubble extends StatelessWidget {
  const _CommentBubble({required this.comment, required this.mine});
  final Comment comment;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final bubble = Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: Insets.sm),
        decoration: BoxDecoration(
          color: mine ? context.colors.primaryContainer : context.colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${mine ? 'You' : comment.user.firstName} · ${Dates.relative(comment.createdAt)}', style: context.text.labelSmall?.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(comment.body),
        ]),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.xs),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: mine
            ? [bubble]
            : [MemberAvatar(user: comment.user, size: 28), const SizedBox(width: Insets.sm), bubble],
      ),
    );
  }
}
