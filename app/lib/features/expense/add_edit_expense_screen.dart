import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/session.dart';
import 'pickers.dart';

const _splitLabels = {'EQUAL': 'Equally', 'EXACT': 'Exact', 'PERCENT': 'Percent', 'SHARES': 'Shares'};
const _splitIcons = {
  'EQUAL': Icons.drag_handle_rounded,
  'EXACT': Icons.pin_rounded,
  'PERCENT': Icons.percent_rounded,
  'SHARES': Icons.pie_chart_outline_rounded,
};
const _repeatLabels = {null: 'Never', 'WEEKLY': 'Weekly', 'MONTHLY': 'Monthly', 'YEARLY': 'Yearly'};

/// Add a new expense (optionally pre-scoped to a group or friend) or edit an existing one.
class AddEditExpenseScreen extends ConsumerStatefulWidget {
  const AddEditExpenseScreen({super.key, this.expenseId, this.groupId, this.friendId});
  final String? expenseId;
  final String? groupId;
  final String? friendId;

  bool get isEdit => expenseId != null;

  @override
  ConsumerState<AddEditExpenseScreen> createState() => _AddEditExpenseScreenState();
}

class _AddEditExpenseScreenState extends ConsumerState<AddEditExpenseScreen> {
  final _description = TextEditingController();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  final Map<String, TextEditingController> _splitCtrls = {};
  final Map<String, TextEditingController> _payCtrls = {};

  bool _initializing = true;
  Object? _initError;
  bool _saving = false;

  String? _groupId;
  List<AppUser> _people = []; // candidates (group members, or me + chosen friends)
  final Set<String> _included = {}; // who shares the expense
  Category _category = Category.fallback;
  String _currency = 'INR';
  DateTime _date = DateTime.now();
  String _splitType = 'EQUAL';
  String? _payerId; // null => multiple payers
  String? _repeat;
  XFile? _receipt;
  String? _existingReceipt;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_description, _amount, _notes, ..._splitCtrls.values, ..._payCtrls.values]) {
      c.dispose();
    }
    super.dispose();
  }

  AppUser get _me => ref.read(currentUserProvider);

  TextEditingController _ctrl(Map<String, TextEditingController> m, String id) => m.putIfAbsent(id, TextEditingController.new);

  // ---------------------------------------------------------------- init
  Future<void> _init() async {
    final repo = ref.read(repositoryProvider);
    try {
      _currency = _me.defaultCurrency;
      _payerId = _me.id;
      if (widget.isEdit) {
        final e = await repo.expense(widget.expenseId!);
        _description.text = e.description;
        _currency = e.currency;
        _amount.text = MoneyFmt.toInput(e.amountMinor, e.currency);
        _notes.text = e.notes ?? '';
        _category = e.category;
        _date = e.date;
        _splitType = e.splitType;
        _existingReceipt = e.receiptUrl;
        _groupId = e.groupId;
        if (e.groupId != null) {
          _people = (await repo.group(e.groupId!)).members.map((m) => m.user).toList();
        } else {
          final map = <String, AppUser>{for (final p in e.payers) p.user.id: p.user, for (final s in e.splits) s.user.id: s.user};
          _people = map.values.toList();
        }
        _included
          ..clear()
          ..addAll(e.splits.where((s) => s.owedMinor > 0 || (s.shareValue ?? 0) > 0 || e.splitType == 'EQUAL').map((s) => s.user.id));
        for (final s in e.splits) {
          final v = switch (e.splitType) {
            'EXACT' => MoneyFmt.toInput(s.owedMinor, e.currency),
            'PERCENT' || 'SHARES' => _num(s.shareValue ?? 0),
            _ => '',
          };
          _ctrl(_splitCtrls, s.user.id).text = v;
        }
        final payers = e.payers.where((p) => p.amountMinor > 0).toList();
        if (payers.length == 1) {
          _payerId = payers.first.user.id;
        } else {
          _payerId = null;
          for (final p in payers) {
            _ctrl(_payCtrls, p.user.id).text = MoneyFmt.toInput(p.amountMinor, e.currency);
          }
        }
      } else if (widget.groupId != null) {
        await _selectGroup(widget.groupId);
      } else {
        _people = [_me];
        if (widget.friendId != null) {
          final f = await repo.friend(widget.friendId!);
          _people.add(f.user);
        }
        _included
          ..clear()
          ..addAll(_people.map((p) => p.id));
      }
    } catch (e) {
      _initError = e;
    }
    if (mounted) setState(() => _initializing = false);
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _selectGroup(String? id) async {
    if (id == null) {
      setState(() {
        _groupId = null;
        _people = [_me];
        _included
          ..clear()
          ..add(_me.id);
        _payerId = _me.id;
      });
      return;
    }
    final d = await ref.read(repositoryProvider).group(id);
    setState(() {
      _groupId = id;
      _people = d.members.map((m) => m.user).toList();
      _included
        ..clear()
        ..addAll(_people.map((p) => p.id));
      _payerId = _me.id;
      if (!widget.isEdit) _currency = d.group.defaultCurrency;
    });
  }

  // ---------------------------------------------------------------- derived values
  int? get _amountMinor => MoneyFmt.parse(_amount.text, _currency);

  List<AppUser> get _participants => _people.where((p) => _included.contains(p.id)).toList();

  int _sumMinor(Map<String, TextEditingController> m, Iterable<String> ids) =>
      ids.fold(0, (a, id) => a + (MoneyFmt.parse(m[id]?.text ?? '', _currency) ?? 0));

  double _sumNum(Iterable<String> ids) => ids.fold(0.0, (a, id) => a + (double.tryParse(_splitCtrls[id]?.text ?? '') ?? 0));

  /// Human-readable validation of the current split; null when valid.
  String? get _splitProblem {
    final amount = _amountMinor ?? 0;
    final ids = _participants.map((p) => p.id);
    if (_participants.isEmpty) return 'Choose at least one person to split with';
    switch (_splitType) {
      case 'EXACT':
        final left = amount - _sumMinor(_splitCtrls, ids);
        return left == 0 ? null : '${MoneyFmt.format(left, _currency)} ${left > 0 ? 'left' : 'over'}';
      case 'PERCENT':
        final left = 100 - _sumNum(ids);
        return left.abs() < 0.01 ? null : '${left.abs().toStringAsFixed(2)}% ${left > 0 ? 'left' : 'over'}';
      case 'SHARES':
        return _sumNum(ids) > 0 ? null : 'Enter at least one share';
      default:
        return null;
    }
  }

  String? get _payerProblem {
    if (_payerId != null) return null;
    final left = (_amountMinor ?? 0) - _sumMinor(_payCtrls, _people.map((p) => p.id));
    return left == 0 ? null : 'Paid amounts: ${MoneyFmt.format(left, _currency)} ${left > 0 ? 'left' : 'over'}';
  }

  // ---------------------------------------------------------------- save
  Future<void> _save() async {
    final amount = _amountMinor;
    if (_description.text.trim().isEmpty) return showSnack(context, 'Add a description', error: true);
    if (amount == null || amount <= 0) return showSnack(context, 'Enter an amount', error: true);
    if (_groupId == null && _participants.length < 2) return showSnack(context, 'Add at least one friend to split with', error: true);
    final problem = _splitProblem ?? _payerProblem;
    if (problem != null) return showSnack(context, problem, error: true);

    final splits = _participants.map((p) {
      final raw = _splitCtrls[p.id]?.text ?? '';
      return <String, dynamic>{
        'userId': p.id,
        if (_splitType == 'EXACT') 'value': MoneyFmt.parse(raw, _currency) ?? 0,
        if (_splitType == 'PERCENT' || _splitType == 'SHARES') 'value': double.tryParse(raw) ?? 0,
      };
    }).toList();
    final payers = _payerId != null
        ? [
            {'userId': _payerId, 'amountMinor': amount}
          ]
        : [
            for (final p in _people)
              if ((MoneyFmt.parse(_payCtrls[p.id]?.text ?? '', _currency) ?? 0) > 0)
                {'userId': p.id, 'amountMinor': MoneyFmt.parse(_payCtrls[p.id]!.text, _currency)}
          ];

    final body = <String, dynamic>{
      'groupId': _groupId,
      'description': _description.text.trim(),
      'amountMinor': amount,
      'currency': _currency,
      'categoryId': _category.id,
      'date': _date.toUtc().toIso8601String(),
      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      'splitType': _splitType,
      'payers': payers,
      'splits': splits,
      if (!widget.isEdit) 'repeat': _repeat,
    };

    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    try {
      final saved = widget.isEdit ? await repo.updateExpense(widget.expenseId!, body) : await repo.createExpense(body);
      if (_receipt != null) {
        try {
          await repo.uploadReceipt(saved.id, await _receipt!.readAsBytes(), _receipt!.name);
        } catch (e) {
          if (mounted) showSnack(context, 'Saved, but the receipt failed to upload: $e', error: true);
        }
      }
      refreshAll(ref);
      if (!mounted) return;
      if (widget.isEdit) {
        context.pop();
      } else {
        context.pushReplacement('/expense/${saved.id}');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickReceipt() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('Take a photo'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1800, imageQuality: 80);
      if (f != null) setState(() => _receipt = f);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not open the camera/gallery: $e', error: true);
    }
  }

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEdit ? 'Edit expense' : 'Add expense'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Insets.sm),
            child: FilledButton(
              onPressed: _saving || _initializing ? null : _save,
              child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
            ),
          ),
        ],
      ),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : _initError != null
              ? ErrorView(error: _initError!)
              : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                  ContentWidth(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _withSection(),
                      _mainCard(),
                      _paidBySection(),
                      _splitSection(),
                      _moreSection(),
                    ]),
                  ),
                ]),
    );
  }

  Widget _withSection() {
    final groups = ref.watch(groupsProvider).valueOrNull ?? const <GroupSummary>[];
    final friends = ref.watch(friendsProvider).valueOrNull?.friends ?? const <FriendSummary>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('With'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        child: DropdownButtonFormField<String?>(
          value: _groupId,
          isExpanded: true,
          decoration: const InputDecoration(prefixIcon: Icon(AppIcons.groups), labelText: 'Group'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('No group – split with friends')),
            for (final g in groups) DropdownMenuItem<String?>(value: g.group.id, child: Text(g.group.name, overflow: TextOverflow.ellipsis)),
            // keep the current value valid while the groups list is loading
            if (_groupId != null && groups.every((g) => g.group.id != _groupId)) DropdownMenuItem<String?>(value: _groupId, child: const Text('This group')),
          ],
          onChanged: widget.isEdit
              ? null
              : (v) async {
                  try {
                    await _selectGroup(v);
                  } catch (e) {
                    if (mounted) showError(context, e);
                  }
                },
        ),
      ),
      if (_groupId == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
          child: Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: [
            for (final f in friends)
              FilterChip(
                avatar: MemberAvatar(user: f.user, size: 24),
                label: Text(f.user.firstName),
                selected: _people.any((p) => p.id == f.user.id),
                onSelected: widget.isEdit
                    ? null
                    : (sel) => setState(() {
                          if (sel) {
                            _people.add(f.user);
                            _included.add(f.user.id);
                          } else {
                            _people.removeWhere((p) => p.id == f.user.id);
                            _included.remove(f.user.id);
                            if (_payerId == f.user.id) _payerId = _me.id;
                          }
                        }),
              ),
            if (friends.isEmpty) Text('Add friends from the Friends tab to split outside groups.', style: context.text.bodySmall),
          ]),
        ),
    ]);
  }

  Widget _mainCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Insets.lg),
          child: Column(children: [
            Row(children: [
              InkWell(
                borderRadius: BorderRadius.circular(Radii.md),
                onTap: () async {
                  final c = await showCategoryPicker(context, selectedId: _category.id);
                  if (c != null) setState(() => _category = c);
                },
                child: Tooltip(message: _category.name, child: CategoryBadge(category: _category, size: 52)),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: TextField(
                  controller: _description,
                  autofocus: !widget.isEdit,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Enter a description'),
                ),
              ),
            ]),
            const SizedBox(height: Insets.md),
            Row(children: [
              SizedBox(
                width: 52,
                height: 52,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(52, 52)),
                  onPressed: () async {
                    final c = await showCurrencyPicker(context, selected: _currency);
                    if (c != null) setState(() => _currency = c);
                  },
                  child: Text(CurrencyMeta.of(_currency).symbol.trim(), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  decoration: InputDecoration(hintText: '0.00', suffixText: _currency),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _paidBySection() {
    final multi = _payerId == null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Paid by'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        child: DropdownButtonFormField<String>(
          value: multi ? '__multi__' : _payerId,
          isExpanded: true,
          decoration: const InputDecoration(prefixIcon: Icon(AppIcons.payment)),
          items: [
            for (final p in _people) DropdownMenuItem(value: p.id, child: Text(p.id == _me.id ? 'You' : p.name)),
            if (_people.length > 1) const DropdownMenuItem(value: '__multi__', child: Text('Multiple people')),
          ],
          onChanged: (v) => setState(() => _payerId = v == '__multi__' ? null : v),
        ),
      ),
      if (multi) ...[
        const SizedBox(height: Insets.sm),
        GroupedCard(children: [
          for (final p in _people)
            ListTile(
              leading: MemberAvatar(user: p, size: 32),
              title: Text(p.id == _me.id ? 'You' : p.name),
              trailing: SizedBox(
                width: 120,
                child: TextField(
                  controller: _ctrl(_payCtrls, p.id),
                  textAlign: TextAlign.end,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(isDense: true, hintText: '0', prefixText: CurrencyMeta.of(_currency).symbol),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
        ]),
        _hint(_payerProblem),
      ],
    ]);
  }

  Widget _splitSection() {
    final amount = _amountMinor ?? 0;
    final parts = _participants;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Split'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        child: SegmentedButton<String>(
          segments: [
            for (final e in _splitLabels.entries) ButtonSegment(value: e.key, label: Text(e.value), icon: Icon(_splitIcons[e.key])),
          ],
          selected: {_splitType},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _splitType = s.first),
        ),
      ),
      const SizedBox(height: Insets.sm),
      GroupedCard(children: [
        for (final p in _people) _splitRow(p, amount, parts.length),
      ]),
      _hint(_splitProblem, ok: _splitType == 'EQUAL' && parts.isNotEmpty && amount > 0 ? '${MoneyFmt.format(amount ~/ parts.length, _currency)} per person' : null),
    ]);
  }

  Widget _splitRow(AppUser p, int amount, int count) {
    final included = _included.contains(p.id);
    final name = p.id == _me.id ? 'You' : p.name;
    final checkbox = Checkbox(
      value: included,
      onChanged: (v) => setState(() => v == true ? _included.add(p.id) : _included.remove(p.id)),
    );
    if (_splitType == 'EQUAL') {
      return ListTile(
        leading: MemberAvatar(user: p, size: 32),
        title: Text(name),
        subtitle: included && count > 0 && amount > 0 ? Text(MoneyFmt.format(amount ~/ count, _currency)) : null,
        trailing: checkbox,
        onTap: () => setState(() => included ? _included.remove(p.id) : _included.add(p.id)),
      );
    }
    final suffix = switch (_splitType) { 'PERCENT' => '%', 'SHARES' => 'shares', _ => null };
    String? preview;
    if (included && amount > 0 && (_splitType == 'PERCENT' || _splitType == 'SHARES')) {
      final ids = _participants.map((x) => x.id);
      final v = double.tryParse(_splitCtrls[p.id]?.text ?? '') ?? 0;
      final total = _splitType == 'PERCENT' ? 100.0 : _sumNum(ids);
      if (total > 0) preview = MoneyFmt.format((amount * v / total).round(), _currency);
    }
    return ListTile(
      leading: Row(mainAxisSize: MainAxisSize.min, children: [checkbox, MemberAvatar(user: p, size: 32)]),
      title: Text(name),
      subtitle: preview == null ? null : Text(preview),
      trailing: SizedBox(
        width: 120,
        child: TextField(
          enabled: included,
          controller: _ctrl(_splitCtrls, p.id),
          textAlign: TextAlign.end,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            isDense: true,
            hintText: '0',
            prefixText: _splitType == 'EXACT' ? CurrencyMeta.of(_currency).symbol : null,
            suffixText: suffix,
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
    );
  }

  Widget _hint(String? problem, {String? ok}) {
    final text = problem ?? ok;
    if (text == null) return const SizedBox(height: Insets.sm);
    final color = problem != null ? context.colors.error : context.money.owed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.xl, Insets.sm, Insets.xl, 0),
      child: Row(children: [
        Icon(problem != null ? AppIcons.error : AppIcons.check, size: 16, color: color),
        const SizedBox(width: Insets.xs),
        Text(text, style: context.text.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _moreSection() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Details'),
      GroupedCard(children: [
        ListTile(
          leading: const Icon(AppIcons.calendar),
          title: const Text('Date'),
          trailing: Text(Dates.full(_date)),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 365)));
            if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
          },
        ),
        if (!widget.isEdit)
          ListTile(
            leading: const Icon(AppIcons.repeat),
            title: const Text('Repeat'),
            trailing: DropdownButton<String?>(
              value: _repeat,
              underline: const SizedBox.shrink(),
              items: [for (final e in _repeatLabels.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _repeat = v),
            ),
          ),
        ListTile(
          leading: const Icon(AppIcons.receipt),
          title: Text(_receipt != null ? 'Receipt: ${_receipt!.name}' : (_existingReceipt != null ? 'Replace receipt' : 'Add receipt photo')),
          trailing: _receipt != null
              ? IconButton(icon: const Icon(AppIcons.close), onPressed: () => setState(() => _receipt = null))
              : const Icon(AppIcons.chevron),
          onTap: _pickReceipt,
        ),
        Padding(
          padding: const EdgeInsets.all(Insets.md),
          child: TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(hintText: 'Notes (optional)', prefixIcon: Icon(AppIcons.notes)),
          ),
        ),
      ]),
    ]);
  }
}
