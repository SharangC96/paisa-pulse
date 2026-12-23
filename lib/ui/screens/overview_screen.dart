import 'package:material_ui/material_ui.dart';

import '../../models/analytics_models.dart';
import '../../models/transaction.dart';
import '../../services/format_utils.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/add_edit_transaction_sheet.dart';
import '../widgets/category_icon.dart';
import '../widgets/transaction_tile.dart';

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({
    super.key,
    required this.controller,
    required this.onNavigateTab,
  });

  final AppController controller;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final monthSummary = controller.getSummary(StatsPeriod.monthly, now);
    final weekSummary = controller.getSummary(StatsPeriod.weekly, now);
    final budgetRatio = controller.monthlyBudget > 0
        ? (monthSummary.netExpenses / controller.monthlyBudget).clamp(0.0, 1.5)
        : 0.0;
    final overBudget = monthSummary.netExpenses > controller.monthlyBudget;
    final uncategorizedCount = controller.transactions
        .where(
          (t) =>
              t.countsAsExpense &&
              t.category == ExpenseCategory.uncategorized,
        )
        .length;
    final recent = controller.transactions.take(7).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        // Live banner notification (e.g., new SMS ingested)
        if (controller.lastBannerMessage != null) ...[
          MaterialBanner(
            backgroundColor: AppTheme.seedEmerald.withValues(alpha: 0.12),
            leading: const Icon(Icons.auto_awesome_rounded, color: AppTheme.seedEmerald),
            content: Text(controller.lastBannerMessage!),
            actions: [
              TextButton(
                onPressed: controller.clearBanner,
                child: const Text('Dismiss'),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // Hero Monthly Summary Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F766E), Color(0xFF115E59)],
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F766E).withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${FormatUtils.monthYear(now)} Spend',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'This week ${FormatUtils.currency(weekSummary.netExpenses)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                FormatUtils.currency(monthSummary.netExpenses),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Budget ${FormatUtils.currency(controller.monthlyBudget)} • '
                '${overBudget ? "Over by ${FormatUtils.currency(monthSummary.netExpenses - controller.monthlyBudget)}" : "${FormatUtils.currency(controller.monthlyBudget - monthSummary.netExpenses)} left"}',
                style: TextStyle(
                  color: overBudget ? const Color(0xFFFDE68A) : Colors.white70,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: budgetRatio.clamp(0.0, 1.0),
                  minHeight: 7,
                  backgroundColor: Colors.white24,
                  color: overBudget
                      ? const Color(0xFFFBBF24)
                      : const Color(0xFF5EEAD4),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _HeroMetric(
                      label: 'Income',
                      value: FormatUtils.compactCurrency(monthSummary.totalIncome),
                      icon: Icons.arrow_downward_rounded,
                    ),
                  ),
                  Expanded(
                    child: _HeroMetric(
                      label: 'Invested',
                      value: FormatUtils.compactCurrency(monthSummary.totalInvestments),
                      icon: Icons.trending_up_rounded,
                    ),
                  ),
                  Expanded(
                    child: _HeroMetric(
                      label: 'Excluded',
                      value: FormatUtils.compactCurrency(
                        monthSummary.excludedTransfersTotal,
                      ),
                      icon: Icons.swap_horiz_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Quick Actions Row
        Row(
          children: [
            Expanded(
              child: _QuickActionCard(
                icon: controller.smsBridge.supportsDirectSmsRead
                    ? Icons.sms_rounded
                    : Icons.content_paste_go_rounded,
                label: controller.smsBridge.supportsDirectSmsRead
                    ? 'Scan SMS'
                    : 'Import SMS',
                color: AppTheme.seedEmerald,
                onTap: () => onNavigateTab(3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickActionCard(
                icon: Icons.add_circle_outline_rounded,
                label: 'Add Expense',
                color: AppTheme.investmentBlue,
                onTap: () => showAddEditTransactionSheet(
                  context,
                  controller: controller,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickActionCard(
                icon: Icons.insights_rounded,
                label: 'Insights',
                color: const Color(0xFF7C3AED),
                onTap: () => onNavigateTab(2),
              ),
            ),
          ],
        ),

        // Smart Status Callouts
        if (monthSummary.excludedTransfersCount > 0 ||
            monthSummary.investmentsCount > 0) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppTheme.investmentBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: AppTheme.investmentBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Smart Exclusion Active',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${monthSummary.investmentsCount} investment(s) (${FormatUtils.currency(monthSummary.totalInvestments)}) and '
                          '${monthSummary.excludedTransfersCount} self-transfer(s) (${FormatUtils.currency(monthSummary.excludedTransfersTotal)}) excluded from expenses.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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

        if (uncategorizedCount > 0) ...[
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.label_important_outline_rounded,
                  color: AppTheme.warningAmber),
              title: Text(
                '$uncategorizedCount expense${uncategorizedCount == 1 ? '' : 's'} need tagging',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              subtitle: const Text(
                'Tag once & Paisa Pulse remembers it for future SMS',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onNavigateTab(1),
            ),
          ),
        ],

        // Empty state CTA with 1-tap Demo SMS pack
        if (controller.transactions.isEmpty) ...[
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 46,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Welcome to Paisa Pulse',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Scan your Android SMS inbox, paste Indian bank/UPI messages (works on iOS too), add manually, or load a sample SMS pack to explore auto-tagging & transfer pairing.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: controller.isSyncing
                            ? null
                            : () async {
                                final res = await controller.loadDemoData();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Loaded ${res.importedCount} txns • skipped ${res.skippedCount} OTP/spam • excluded ${res.transfersDetected} transfers & ${res.investmentsDetected} investments',
                                      ),
                                    ),
                                  );
                                }
                              },
                        icon: const Icon(Icons.bolt_rounded),
                        label: const Text('Load Demo SMS'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => onNavigateTab(3),
                        child: const Text('SMS Hub'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          // Top Categories Strip
          if (monthSummary.categories.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Top Categories',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton(
                  onPressed: () => onNavigateTab(2),
                  child: const Text('See Stats'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 100,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: monthSummary.categories.take(6).length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final item = monthSummary.categories[idx];
                  return SizedBox(
                    width: 126,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                CategoryBadge(category: item.category, size: 30),
                                Text(
                                  '${item.percentage.toStringAsFixed(0)}%',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.category.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  FormatUtils.currency(item.amount),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          // Recent Activity
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Activity',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextButton(
                onPressed: () => onNavigateTab(1),
                child: const Text('View All'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < recent.length; i++) ...[
                  TransactionTile(
                    transaction: recent[i],
                    showDate: true,
                    onTap: () => showAddEditTransactionSheet(
                      context,
                      controller: controller,
                      existing: recent[i],
                    ),
                  ),
                  if (i < recent.length - 1)
                    Divider(
                      height: 1,
                      indent: 66,
                      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
