import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import 'models/models.dart';

// Reference data (kept alive for the session)
final categoriesProvider = FutureProvider<List<Category>>((ref) => ref.watch(repositoryProvider).categories());

final categoryMapProvider = Provider<Map<String, Category>>((ref) {
  final list = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
  return {for (final c in list) c.id: c};
});

final currenciesProvider = FutureProvider<List<CurrencyRate>>((ref) => ref.watch(repositoryProvider).currencies());

// Screens data
final friendsProvider = FutureProvider.autoDispose<FriendsOverview>((ref) => ref.watch(repositoryProvider).friends());

final friendDetailProvider = FutureProvider.autoDispose.family<FriendDetail, String>((ref, id) => ref.watch(repositoryProvider).friend(id));

final groupsProvider = FutureProvider.autoDispose<List<GroupSummary>>((ref) => ref.watch(repositoryProvider).groups());

final groupDetailProvider = FutureProvider.autoDispose.family<GroupDetail, String>((ref, id) => ref.watch(repositoryProvider).group(id));

final groupTimelineProvider =
    FutureProvider.autoDispose.family<List<TimelineItem>, String>((ref, id) => ref.watch(repositoryProvider).groupTimeline(id));

final expenseProvider = FutureProvider.autoDispose.family<ExpenseDetail, String>((ref, id) => ref.watch(repositoryProvider).expense(id));

final activityProvider = FutureProvider.autoDispose<ActivityPage>((ref) => ref.watch(repositoryProvider).activity(limit: 50));

typedef InsightsQuery = ({int months, String? groupId});
final insightsProvider =
    FutureProvider.autoDispose.family<Insights, InsightsQuery>((ref, q) => ref.watch(repositoryProvider).insights(months: q.months, groupId: q.groupId));

final recurringProvider = FutureProvider.autoDispose<List<RecurringItem>>((ref) => ref.watch(repositoryProvider).recurring());

/// After any write, refresh every screen that shows balances.
void refreshAll(WidgetRef ref) {
  ref.invalidate(friendsProvider);
  ref.invalidate(friendDetailProvider);
  ref.invalidate(groupsProvider);
  ref.invalidate(groupDetailProvider);
  ref.invalidate(groupTimelineProvider);
  ref.invalidate(expenseProvider);
  ref.invalidate(activityProvider);
  ref.invalidate(insightsProvider);
  ref.invalidate(recurringProvider);
}
