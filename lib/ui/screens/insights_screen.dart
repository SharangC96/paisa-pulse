import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/analytics_models.dart';
import '../../services/format_utils.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/category_icon.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  StatsPeriod _period = StatsPeriod.monthly;
  int _offset = 0; // 0 = current week/month, -1 = previous, etc.

  DateTime _anchorDate() {
    final now = DateTime.now();
    if (_period == StatsPeriod.weekly) {
      return now.add(Duration(days: _offset * 7));
    }
    return DateTime(now.year, now.month + _offset, 1);
  }

  String _periodTitle(PeriodSummary s) {
    if (_period == StatsPeriod.monthly) {
      return FormatUtils.monthYear(s.start);
    }
    return '${FormatUtils.shortDate(s.start)} – ${FormatUtils.shortDate(s.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = widget.controller.getSummary(_period, _anchorDate());

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        // Weekly / Monthly segmented toggle
        SegmentedButton<StatsPeriod>(
          segments: const [
            ButtonSegment(
              value: StatsPeriod.weekly,
              label: Text('Weekly'),
              icon: Icon(Icons.view_week_rounded),
            ),
            ButtonSegment(
              value: StatsPeriod.monthly,
              label: Text('Monthly'),
              icon: Icon(Icons.calendar_month_rounded),
            ),
          ],
          selected: {_period},
          onSelectionChanged: (selection) {
            setState(() {
              _period = selection.first;
              _offset = 0;
            });
          },
        ),
        const SizedBox(height: 10),

        // Period switcher
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () => setState(() => _offset--),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Text(
              _periodTitle(summary),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            IconButton(
              onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Summary KPI Grid
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Net Expenses',
                value: FormatUtils.currency(summary.netExpenses),
                sub: summary.expenseDeltaPercent == null
                    ? '${summary.expenseCount} txns'
                    : '${summary.expenseDeltaPercent! <= 0 ? "" : "+"}${summary.expenseDeltaPercent!.toStringAsFixed(0)}% vs prev',
                color: AppTheme.expenseCoral,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Avg / Day',
                value: FormatUtils.currency(summary.avgDailyExpense),
                sub: '${summary.noSpendDays} no-spend days',
                color: AppTheme.seedEmerald,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Investments',
                value: FormatUtils.currency(summary.totalInvestments),
                sub: 'Excluded • ${summary.investmentsCount} txn(s)',
                color: AppTheme.investmentBlue,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Self Transfers',
                value: FormatUtils.currency(summary.excludedTransfersTotal),
                sub: 'Excluded • ${summary.excludedTransfersCount} txn(s)',
                color: AppTheme.transferSlate,
              ),
            ),
          ],
        ),

        // Spending Bar Chart
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _period == StatsPeriod.weekly
                      ? 'Daily Spend (This Week)'
                      : 'Weekly Breakdown',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 190,
                  child: _SpendBarChart(buckets: summary.buckets),
                ),
              ],
            ),
          ),
        ),

        // Category Donut + Ranked List
        if (summary.categories.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Spending by Category',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 185,
                    child: PieChart(
                      PieChartData(
                        centerSpaceRadius: 48,
                        sectionsSpace: 2,
                        sections: summary.categories.take(6).map((c) {
                          return PieChartSectionData(
                            color: Color(c.category.colorHex),
                            value: c.amount,
                            radius: 36,
                            title: c.percentage >= 8
                                ? '${c.percentage.toStringAsFixed(0)}%'
                                : '',
                            titleStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final c in summary.categories) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          CategoryBadge(category: c.category, size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.category.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: (c.percentage / 100).clamp(0.0, 1.0),
                                    minHeight: 5,
                                    backgroundColor: theme
                                        .colorScheme.surfaceContainerHighest,
                                    color: Color(c.category.colorHex),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                FormatUtils.currency(c.amount),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                c.deltaPercent == null
                                    ? '${c.count} txn'
                                    : '${c.deltaPercent! <= 0 ? "" : "+"}${c.deltaPercent!.toStringAsFixed(0)}%',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: c.deltaPercent == null
                                      ? theme.colorScheme.onSurfaceVariant
                                      : (c.deltaPercent! <= 0
                                          ? AppTheme.incomeGreen
                                          : AppTheme.expenseCoral),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],

        // Payment Channel Split
        if (summary.channels.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Payment Channels',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final ch in summary.channels)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 96,
                            child: Text(
                              ch.channel.label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: LinearProgressIndicator(
                                value: (ch.percentage / 100).clamp(0.0, 1.0),
                                minHeight: 8,
                                backgroundColor:
                                    theme.colorScheme.surfaceContainerHighest,
                                color: AppTheme.seedEmerald,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 78,
                            child: Text(
                              FormatUtils.currency(ch.amount),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],

        // Interesting Insights Section
        if (summary.insights.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Interesting Insights',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in summary.insights) ...[
            _InsightCard(item: item),
            const SizedBox(height: 8),
          ],
        ],

        // 6-Month Trend
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '6-Month Expense Trend',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 170,
                  child: _SpendBarChart(
                    buckets: summary.monthlyTrend,
                    barColor: AppTheme.investmentBlue,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Top Merchants Leaderboard
        if (summary.topMerchants.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Top Merchants',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final m in summary.topMerchants)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CategoryBadge(category: m.category, size: 34),
                      title: Text(
                        m.merchant,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${m.count} txn • ${m.category.label}'),
                      trailing: Text(
                        FormatUtils.currency(m.amount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpendBarChart extends StatelessWidget {
  const _SpendBarChart({
    required this.buckets,
    this.barColor = AppTheme.seedEmerald,
  });

  final List<TimeBucket> buckets;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxVal = buckets.fold<double>(
      100,
      (m, b) => b.expenseTotal > m ? b.expenseTotal : m,
    );

    return BarChart(
      BarChartData(
        maxY: maxVal * 1.2,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (val, meta) {
                if (val == 0) return const SizedBox.shrink();
                return Text(
                  FormatUtils.compactCurrency(val),
                  style: TextStyle(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (idx < 0 || idx >= buckets.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    buckets[idx].label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: List.generate(buckets.length, (idx) {
          final b = buckets[idx];
          return BarChartGroupData(
            x: idx,
            barRods: [
              BarChartRodData(
                toY: b.expenseTotal,
                width: buckets.length <= 5 ? 24 : 16,
                color: b.expenseTotal > 0
                    ? barColor
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.item});

  final InsightItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, icon) = switch (item.tone) {
      InsightTone.positive => (AppTheme.incomeGreen, Icons.check_circle_outline_rounded),
      InsightTone.warning => (AppTheme.warningAmber, Icons.trending_up_rounded),
      InsightTone.highlight => (AppTheme.investmentBlue, Icons.auto_awesome_rounded),
      InsightTone.neutral => (AppTheme.transferSlate, Icons.lightbulb_outline_rounded),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              item.value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
