import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/account_screen.dart';
import '../../features/account/exchange_rates_screen.dart';
import '../../features/account/recurring_screen.dart';
import '../../features/activity/activity_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/phone_login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/session.dart';
import '../../features/auth/splash_screen.dart';
import '../../features/expense/add_edit_expense_screen.dart';
import '../../features/expense/expense_detail_screen.dart';
import '../../features/friends/friend_detail_screen.dart';
import '../../features/friends/friends_screen.dart';
import '../../features/groups/create_group_screen.dart';
import '../../features/groups/group_detail_screen.dart';
import '../../features/groups/group_settings_screen.dart';
import '../../features/groups/groups_screen.dart';
import '../../features/insights/insights_screen.dart';
import '../../features/settle/settle_up_screen.dart';
import '../../features/shell/home_shell.dart';

final _rootKey = GlobalKey<NavigatorState>();

/// Bridges Riverpod session changes into go_router's refreshListenable.
class _SessionListenable extends ChangeNotifier {
  void notify() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _SessionListenable();
  ref.listen(sessionProvider, (_, __) => listenable.notify());
  ref.onDispose(listenable.dispose);

  const authRoutes = {'/login', '/register', '/phone'};

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/groups',
    refreshListenable: listenable,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final loc = state.matchedLocation;
      if (session.isLoading && !session.hasValue) return loc == '/splash' ? null : '/splash';
      final signedIn = session.valueOrNull != null;
      if (!signedIn) return authRoutes.contains(loc) ? null : '/login';
      if (authRoutes.contains(loc) || loc == '/splash') return '/groups';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
      GoRoute(path: '/phone', builder: (_, __) => const PhoneLoginScreen()),

      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/groups', builder: (_, __) => const GroupsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/friends', builder: (_, __) => const FriendsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/activity', builder: (_, __) => const ActivityScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/insights', builder: (_, __) => const InsightsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/account', builder: (_, __) => const AccountScreen())]),
        ],
      ),

      // Full-screen pages (pushed above the shell)
      GoRoute(parentNavigatorKey: _rootKey, path: '/group/new', builder: (_, __) => const CreateGroupScreen()),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/group/:id',
        builder: (_, s) => GroupDetailScreen(groupId: s.pathParameters['id']!),
        routes: [
          GoRoute(parentNavigatorKey: _rootKey, path: 'settings', builder: (_, s) => GroupSettingsScreen(groupId: s.pathParameters['id']!)),
        ],
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/friend/:id', builder: (_, s) => FriendDetailScreen(friendId: s.pathParameters['id']!)),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/expense/new',
        builder: (_, s) => AddEditExpenseScreen(
          groupId: s.uri.queryParameters['groupId'],
          friendId: s.uri.queryParameters['friendId'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/expense/:id',
        builder: (_, s) => ExpenseDetailScreen(expenseId: s.pathParameters['id']!),
        routes: [
          GoRoute(parentNavigatorKey: _rootKey, path: 'edit', builder: (_, s) => AddEditExpenseScreen(expenseId: s.pathParameters['id']!)),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/settle',
        builder: (_, s) => SettleUpScreen(groupId: s.uri.queryParameters['groupId'], friendId: s.uri.queryParameters['friendId']),
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/rates', builder: (_, __) => const ExchangeRatesScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/recurring', builder: (_, __) => const RecurringScreen()),
    ],
  );
});
