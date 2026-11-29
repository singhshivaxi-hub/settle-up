import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(recurringProvider);
    final cats = ref.watch(categoryMapProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring expenses')),
      body: AsyncBody<List<RecurringItem>>(
        value: data,
        onRetry: () => ref.invalidate(recurringProvider),
        builder: (list) => RefreshableList(
          onRefresh: () async {
            await ref.refresh(recurringProvider.future);
          },
          children: [
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: Insets.xxl * 2),
                child: EmptyState(
                  icon: AppIcons.repeat,
                  title: 'No recurring expenses',
                  message: 'When adding an expense, set "Repeat" to monthly or weekly – rent, subscriptions, bills.',
                ),
              )
            else ...[
              const SizedBox(height: Insets.sm),
              GroupedCard(children: [
                for (final r in list)
                  ListTile(
                    leading: CategoryBadge(category: cats[r.categoryId] ?? Category.fallback, size: 40),
                    title: Text(r.description),
                    subtitle: Text(
                      '${MoneyFmt.format(r.amountMinor, r.currency)} · ${r.frequency.toLowerCase()}'
                      '${r.groupName != null ? ' · ${r.groupName}' : ''}\nNext: ${Dates.full(r.nextRunAt)}',
                    ),
                    isThreeLine: true,
                    trailing: TextButton(
                      onPressed: () async {
                        final ok = await confirm(context, title: 'Stop repeating?', message: 'Past expenses stay. No new ones will be created.', confirmLabel: 'Stop');
                        if (!ok) return;
                        try {
                          await ref.read(repositoryProvider).stopRecurring(r.id);
                          refreshAll(ref);
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
                      child: const Text('Stop'),
                    ),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
