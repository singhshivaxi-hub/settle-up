import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_icons.dart';

/// Responsive app shell: bottom navigation on phones, navigation rail on wide screens.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _destinations = [
    (icon: AppIcons.groups, label: 'Groups'),
    (icon: AppIcons.friends, label: 'Friends'),
    (icon: AppIcons.activity, label: 'Activity'),
    (icon: AppIcons.insights, label: 'Insights'),
    (icon: AppIcons.account, label: 'Account'),
  ];

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final showFab = shell.currentIndex <= 2;
    final fab = FloatingActionButton.extended(
      heroTag: 'add-expense',
      onPressed: () => context.push('/expense/new'),
      icon: const Icon(AppIcons.addExpense),
      label: const Text('Add expense'),
    );

    if (width >= 840) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            extended: width >= 1100,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            labelType: width >= 1100 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: width >= 1100
                  ? fab
                  : FloatingActionButton(
                      heroTag: 'add-expense-rail',
                      onPressed: () => context.push('/expense/new'),
                      child: const Icon(AppIcons.addExpense),
                    ),
            ),
            destinations: [
              for (final d in _destinations) NavigationRailDestination(icon: Icon(d.icon), label: Text(d.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: shell),
        ]),
      );
    }

    return Scaffold(
      body: shell,
      floatingActionButton: showFab ? fab : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: _go,
        destinations: [
          for (final d in _destinations) NavigationDestination(icon: Icon(d.icon), label: d.label),
        ],
      ),
    );
  }
}
