import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _months = 6;
  String? _groupId;

  @override
  Widget build(BuildContext context) {
    final q = (months: _months, groupId: _groupId);
    final data = ref.watch(insightsProvider(q));
    final groups = ref.watch(groupsProvider).valueOrNull ?? const <GroupSummary>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: RefreshableList(
        onRefresh: () async {
          await ref.refresh(insightsProvider(q).future);
        },
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, 0),
            child: Wrap(spacing: Insets.md, runSpacing: Insets.md, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 3, label: Text('3M')),
                  ButtonSegment(value: 6, label: Text('6M')),
                  ButtonSegment(value: 12, label: Text('1Y')),
                ],
                selected: {_months},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _months = s.first),
              ),
              DropdownButton<String?>(
                value: _groupId,
                borderRadius: BorderRadius.circular(Radii.md),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('All expenses')),
                  for (final g in groups) DropdownMenuItem<String?>(value: g.group.id, child: Text(g.group.name)),
                ],
                onChanged: (v) => setState(() => _groupId = v),
              ),
            ]),
          ),
          data.when(
            skipLoadingOnRefresh: true,
            loading: () => const Padding(padding: EdgeInsets.all(Insets.xxl * 2), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(insightsProvider(q))),
            data: (i) => _content(context, i),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Insights i) {
    if (i.totalSpend == 0) {
      return const Padding(
        padding: EdgeInsets.only(top: Insets.xxl),
        child: EmptyState(icon: AppIcons.insights, title: 'No spending in this period', message: 'Add some expenses and your insights will appear here.'),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, 0),
        child: Row(children: [
          Expanded(child: _StatCard(label: 'Your share', value: MoneyFmt.format(i.myShare, i.currency), icon: AppIcons.pie)),
          const SizedBox(width: Insets.sm),
          Expanded(child: _StatCard(label: 'You paid', value: MoneyFmt.format(i.iPaid, i.currency), icon: AppIcons.payment)),
          const SizedBox(width: Insets.sm),
          Expanded(child: _StatCard(label: 'Group total', value: MoneyFmt.format(i.totalSpend, i.currency, compact: true), icon: AppIcons.groups)),
        ]),
      ),
      const SectionHeader('Your share by month'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Insets.md, Insets.xl, Insets.md, Insets.md),
            child: SizedBox(height: 200, child: _MonthlyBars(insights: i)),
          ),
        ),
      ),
      const SectionHeader('By category'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(Insets.lg),
            child: _CategoryBreakdown(insights: i),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Insets.xl, Insets.md, Insets.xl, 0),
        child: Text(
          'Amounts are converted to ${i.currency} using your exchange-rate table (Account → Exchange rates).',
          style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
        ),
      ),
    ]);
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(Insets.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: context.colors.primary),
            const SizedBox(height: Insets.sm),
            Text(label, style: context.text.labelSmall?.copyWith(color: context.colors.onSurfaceVariant)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      );
}

class _MonthlyBars extends StatelessWidget {
  const _MonthlyBars({required this.insights});
  final Insights insights;

  @override
  Widget build(BuildContext context) {
    final months = insights.byMonth;
    final maxY = months.fold<int>(0, (m, e) => e.amountMinor > m ? e.amountMinor : m).toDouble();
    final color = context.colors.primary;
    return BarChart(
      BarChartData(
        maxY: maxY == 0 ? 1 : maxY * 1.15,
        alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= months.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(Dates.monthShort(months[i].month), style: context.text.labelSmall),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => context.colors.inverseSurface,
            getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
              MoneyFmt.format(months[group.x].amountMinor, insights.currency),
              TextStyle(color: context.colors.onInverseSurface, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < months.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: months[i].amountMinor.toDouble(),
                color: color,
                width: months.length > 8 ? 12 : 22,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              ),
            ]),
        ],
      ),
    );
  }
}

class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({required this.insights});
  final Insights insights;

  @override
  Widget build(BuildContext context) {
    final cats = insights.byCategory;
    final total = cats.fold<int>(0, (a, c) => a + c.amountMinor);
    if (total == 0) return const Text('No category data');
    final top = cats.take(6).toList();
    final rest = cats.skip(6).fold<int>(0, (a, c) => a + c.amountMinor);

    final sections = [
      for (final c in top)
        PieChartSectionData(value: c.amountMinor.toDouble(), color: hexColor(c.category.color), radius: 26, showTitle: false),
      if (rest > 0) PieChartSectionData(value: rest.toDouble(), color: context.colors.outlineVariant, radius: 26, showTitle: false),
    ];

    final chart = SizedBox(
      width: 170,
      height: 170,
      child: Stack(alignment: Alignment.center, children: [
        PieChart(PieChartData(sections: sections, centerSpaceRadius: 56, sectionsSpace: 2)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Total', style: context.text.labelSmall?.copyWith(color: context.colors.onSurfaceVariant)),
          Text(MoneyFmt.format(total, insights.currency, compact: true), style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ]),
      ]),
    );

    final legend = Column(children: [
      for (final c in cats)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Insets.xs),
          child: Row(children: [
            CategoryBadge(category: c.category, size: 30),
            const SizedBox(width: Insets.sm),
            Expanded(child: Text(c.category.name, overflow: TextOverflow.ellipsis)),
            Text('${(c.amountMinor * 100 / total).toStringAsFixed(0)}%', style: context.text.labelMedium?.copyWith(color: context.colors.onSurfaceVariant)),
            const SizedBox(width: Insets.md),
            Text(MoneyFmt.format(c.amountMinor, insights.currency), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          ]),
        ),
    ]);

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth > 560) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [chart, const SizedBox(width: Insets.xl), Expanded(child: legend)]);
      }
      return Column(children: [chart, const SizedBox(height: Insets.lg), legend]);
    });
  }
}
