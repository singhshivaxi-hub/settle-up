import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

Future<Category?> showCategoryPicker(BuildContext context, {String? selectedId}) {
  return showModalBottomSheet<Category>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _CategorySheet(selectedId: selectedId),
  );
}

class _CategorySheet extends ConsumerWidget {
  const _CategorySheet({this.selectedId});
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.md), child: Text('Category', style: context.text.titleLarge)),
          Flexible(
            child: AsyncBody<List<Category>>(
              value: cats,
              onRetry: () => ref.invalidate(categoriesProvider),
              builder: (list) => GridView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.lg),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 104, mainAxisExtent: 96, crossAxisSpacing: Insets.sm, mainAxisSpacing: Insets.sm),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final c = list[i];
                  final selected = c.id == selectedId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(Radii.md),
                    onTap: () => Navigator.pop(context, c),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(color: selected ? context.colors.primary : Colors.transparent, width: 2),
                      ),
                      padding: const EdgeInsets.all(Insets.xs),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        CategoryBadge(category: c, size: 44),
                        const SizedBox(height: Insets.xs),
                        Text(c.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: context.text.labelSmall),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

Future<String?> showCurrencyPicker(BuildContext context, {required String selected}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.sm), child: Text('Currency', style: ctx.text.titleLarge)),
          for (final c in CurrencyMeta.all.values)
            ListTile(
              leading: CircleAvatar(child: Text(c.symbol.trim(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
              title: Text(c.name),
              subtitle: Text(c.code),
              trailing: c.code == selected ? Icon(Icons.check_rounded, color: ctx.colors.primary) : null,
              onTap: () => Navigator.pop(ctx, c.code),
            ),
        ]),
      ),
    ),
  );
}
