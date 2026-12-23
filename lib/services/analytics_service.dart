import 'package:intl/intl.dart';

import '../models/analytics_models.dart';
import '../models/transaction.dart';
import 'format_utils.dart';

/// Computes weekly/monthly spending statistics, category & channel splits,
/// 6-month trends, recurring subscriptions, and behavioral insights while
/// strictly excluding self-transfers and investment transactions from expenses.
class AnalyticsService {
  const AnalyticsService();

  ({DateTime start, DateTime end}) periodBounds(
    StatsPeriod period,
    DateTime anchor,
  ) {
    final day = DateTime(anchor.year, anchor.month, anchor.day);
    if (period == StatsPeriod.weekly) {
      // Monday-start week.
      final start = day.subtract(Duration(days: day.weekday - 1));
      final end = DateTime(start.year, start.month, start.day + 6, 23, 59, 59, 999);
      return (start: start, end: end);
    } else {
      final start = DateTime(anchor.year, anchor.month, 1);
      final end = DateTime(anchor.year, anchor.month + 1, 0, 23, 59, 59, 999);
      return (start: start, end: end);
    }
  }

  ({DateTime start, DateTime end}) previousPeriodBounds(
    StatsPeriod period,
    DateTime currentStart,
  ) {
    if (period == StatsPeriod.weekly) {
      final prevStart = currentStart.subtract(const Duration(days: 7));
      final prevEnd = DateTime(
        prevStart.year,
        prevStart.month,
        prevStart.day + 6,
        23,
        59,
        59,
        999,
      );
      return (start: prevStart, end: prevEnd);
    } else {
      final prevStart = DateTime(currentStart.year, currentStart.month - 1, 1);
      final prevEnd = DateTime(currentStart.year, currentStart.month, 0, 23, 59, 59, 999);
      return (start: prevStart, end: prevEnd);
    }
  }

  PeriodSummary summarize({
    required List<ExpenseTransaction> allTransactions,
    required StatsPeriod period,
    required DateTime anchor,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final bounds = periodBounds(period, anchor);
    final prevBounds = previousPeriodBounds(period, bounds.start);

    final currentTxns = _inRange(allTransactions, bounds.start, bounds.end);
    final prevTxns = _inRange(allTransactions, prevBounds.start, prevBounds.end);

    double totalExpenses = 0;
    double totalRefunds = 0;
    double totalIncome = 0;
    double totalInvestments = 0;
    double excludedTransfersTotal = 0;
    int excludedTransfersCount = 0;
    int investmentsCount = 0;
    int expenseCount = 0;

    final categoryTotals = <ExpenseCategory, double>{};
    final categoryCounts = <ExpenseCategory, int>{};
    final channelTotals = <PaymentChannel, double>{};
    final channelCounts = <PaymentChannel, int>{};
    final merchantMap = <String, ({double amount, int count, ExpenseCategory cat})>{};
    final dailySpend = <DateTime, double>{};

    ExpenseTransaction? biggestExpense;
    double smallTicketTotal = 0;
    int smallTicketCount = 0;
    double lateNightTotal = 0;
    int lateNightCount = 0;

    for (final t in currentTxns) {
      if (t.countsAsExpense) {
        totalExpenses += t.amount;
        expenseCount++;
        categoryTotals[t.category] = (categoryTotals[t.category] ?? 0) + t.amount;
        categoryCounts[t.category] = (categoryCounts[t.category] ?? 0) + 1;
        channelTotals[t.channel] = (channelTotals[t.channel] ?? 0) + t.amount;
        channelCounts[t.channel] = (channelCounts[t.channel] ?? 0) + 1;

        final mKey = t.merchant.trim();
        final prevM = merchantMap[mKey];
        merchantMap[mKey] = (
          amount: (prevM?.amount ?? 0) + t.amount,
          count: (prevM?.count ?? 0) + 1,
          cat: t.category,
        );

        final dayKey = DateTime(t.timestamp.year, t.timestamp.month, t.timestamp.day);
        dailySpend[dayKey] = (dailySpend[dayKey] ?? 0) + t.amount;

        if (biggestExpense == null || t.amount > biggestExpense.amount) {
          biggestExpense = t;
        }
        if (t.amount < 300) {
          smallTicketTotal += t.amount;
          smallTicketCount++;
        }
        if (t.timestamp.hour >= 22 || t.timestamp.hour < 4) {
          lateNightTotal += t.amount;
          lateNightCount++;
        }
      } else if (t.countsAsRefund) {
        totalRefunds += t.amount;
      } else if (t.kind == TransactionKind.income && !t.isDebit) {
        totalIncome += t.amount;
      } else if (t.kind == TransactionKind.investment) {
        totalInvestments += t.amount;
        investmentsCount++;
      } else if (t.kind == TransactionKind.selfTransfer) {
        // Count outgoing side once when paired to avoid doubling transfer totals.
        if (t.isDebit || t.pairedTransactionId == null) {
          excludedTransfersTotal += t.amount;
          excludedTransfersCount++;
        }
      }
    }

    final netExpenses = (totalExpenses - totalRefunds).clamp(0.0, double.infinity);

    // Previous period totals for delta comparison.
    double prevExpenses = 0;
    double prevRefunds = 0;
    final prevCategoryTotals = <ExpenseCategory, double>{};
    for (final t in prevTxns) {
      if (t.countsAsExpense) {
        prevExpenses += t.amount;
        prevCategoryTotals[t.category] =
            (prevCategoryTotals[t.category] ?? 0) + t.amount;
      } else if (t.countsAsRefund) {
        prevRefunds += t.amount;
      }
    }
    final prevNetExpenses = (prevExpenses - prevRefunds).clamp(0.0, double.infinity);

    // Elapsed days within period (for accurate averages & projections).
    final totalDaysInPeriod =
        DateTime(bounds.end.year, bounds.end.month, bounds.end.day)
                .difference(DateTime(bounds.start.year, bounds.start.month, bounds.start.day))
                .inDays +
            1;
    final effectiveToday = DateTime(now.year, now.month, now.day);
    final int elapsedDays;
    if (effectiveToday.isBefore(bounds.start)) {
      elapsedDays = 1;
    } else if (effectiveToday.isAfter(bounds.end)) {
      elapsedDays = totalDaysInPeriod;
    } else {
      elapsedDays = effectiveToday.difference(bounds.start).inDays + 1;
    }

    final avgDailyExpense = elapsedDays > 0 ? netExpenses / elapsedDays : 0.0;
    double? projectedMonthlyExpense;
    if (period == StatsPeriod.monthly &&
        !effectiveToday.isAfter(bounds.end) &&
        !effectiveToday.isBefore(bounds.start) &&
        elapsedDays > 0) {
      projectedMonthlyExpense = (netExpenses / elapsedDays) * totalDaysInPeriod;
    }

    // No-spend days & weekend vs weekday burn across elapsed days.
    int noSpendDays = 0;
    int currentStreak = 0;
    int longestStreak = 0;
    double weekendSpend = 0;
    int weekendDays = 0;
    double weekdaySpend = 0;
    int weekdayDays = 0;

    for (var i = 0; i < elapsedDays; i++) {
      final d = DateTime(bounds.start.year, bounds.start.month, bounds.start.day + i);
      final spend = dailySpend[d] ?? 0;
      if (spend <= 0) {
        noSpendDays++;
        currentStreak++;
        if (currentStreak > longestStreak) longestStreak = currentStreak;
      } else {
        currentStreak = 0;
      }
      if (d.weekday == DateTime.friday ||
          d.weekday == DateTime.saturday ||
          d.weekday == DateTime.sunday) {
        weekendSpend += spend;
        weekendDays++;
      } else {
        weekdaySpend += spend;
        weekdayDays++;
      }
    }

    final weekendAvgSpend = weekendDays > 0 ? weekendSpend / weekendDays : 0.0;
    final weekdayAvgSpend = weekdayDays > 0 ? weekdaySpend / weekdayDays : 0.0;

    // Breakdowns.
    final categories = categoryTotals.entries
        .map(
          (e) => CategoryBreakdown(
            category: e.key,
            amount: e.value,
            percentage: totalExpenses > 0 ? (e.value / totalExpenses) * 100 : 0,
            count: categoryCounts[e.key] ?? 0,
            previousAmount: prevCategoryTotals[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final channels = channelTotals.entries
        .map(
          (e) => ChannelBreakdown(
            channel: e.key,
            amount: e.value,
            percentage: totalExpenses > 0 ? (e.value / totalExpenses) * 100 : 0,
            count: channelCounts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final topMerchants = merchantMap.entries
        .map(
          (e) => MerchantStat(
            merchant: e.key,
            category: e.value.cat,
            amount: e.value.amount,
            count: e.value.count,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final buckets = _buildBuckets(
      txns: currentTxns,
      period: period,
      start: bounds.start,
      totalDays: totalDaysInPeriod,
    );

    final monthlyTrend = _buildSixMonthTrend(allTransactions, anchor);
    final recurring = detectRecurringSubscriptions(allTransactions);

    final insights = _generateInsights(
      period: period,
      netExpenses: netExpenses,
      prevNetExpenses: prevNetExpenses,
      totalIncome: totalIncome,
      totalInvestments: totalInvestments,
      investmentsCount: investmentsCount,
      excludedTransfersTotal: excludedTransfersTotal,
      excludedTransfersCount: excludedTransfersCount,
      expenseCount: expenseCount,
      noSpendDays: noSpendDays,
      longestStreak: longestStreak,
      weekendAvgSpend: weekendAvgSpend,
      weekdayAvgSpend: weekdayAvgSpend,
      smallTicketTotal: smallTicketTotal,
      smallTicketCount: smallTicketCount,
      lateNightTotal: lateNightTotal,
      lateNightCount: lateNightCount,
      projectedMonthlyExpense: projectedMonthlyExpense,
      topMerchants: topMerchants,
      biggestExpense: biggestExpense,
      categories: categories,
      recurring: recurring,
    );

    return PeriodSummary(
      period: period,
      start: bounds.start,
      end: bounds.end,
      totalExpenses: totalExpenses,
      totalRefunds: totalRefunds,
      netExpenses: netExpenses,
      previousNetExpenses: prevNetExpenses,
      totalIncome: totalIncome,
      totalInvestments: totalInvestments,
      excludedTransfersTotal: excludedTransfersTotal,
      excludedTransfersCount: excludedTransfersCount,
      investmentsCount: investmentsCount,
      expenseCount: expenseCount,
      avgDailyExpense: avgDailyExpense,
      projectedMonthlyExpense: projectedMonthlyExpense,
      noSpendDays: noSpendDays,
      longestNoSpendStreak: longestStreak,
      weekendAvgSpend: weekendAvgSpend,
      weekdayAvgSpend: weekdayAvgSpend,
      smallTicketTotal: smallTicketTotal,
      smallTicketCount: smallTicketCount,
      lateNightTotal: lateNightTotal,
      lateNightCount: lateNightCount,
      buckets: buckets,
      categories: categories,
      channels: channels,
      topMerchants: topMerchants.take(6).toList(),
      biggestExpense: biggestExpense,
      recurringSubscriptions: recurring,
      insights: insights,
      monthlyTrend: monthlyTrend,
    );
  }

  /// Detects recurring expenses/subscriptions based on repeated merchant names
  /// with consistent amounts (~20% tolerance) or explicit subscription tags.
  List<RecurringSubscription> detectRecurringSubscriptions(
    List<ExpenseTransaction> allTransactions,
  ) {
    final grouped = <String, List<ExpenseTransaction>>{};
    for (final t in allTransactions) {
      if (!t.countsAsExpense) continue;
      final key = t.merchant.trim().toLowerCase();
      if (key.isEmpty || key == 'unknown merchant') continue;
      grouped.putIfAbsent(key, () => []).add(t);
    }

    final results = <RecurringSubscription>[];
    for (final entry in grouped.entries) {
      final list = entry.value..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final latest = list.last;
      final isTaggedSub = latest.category == ExpenseCategory.subscriptions ||
          latest.tags.contains('subscription') ||
          latest.channel == PaymentChannel.autoDebit;

      if (isTaggedSub && list.isNotEmpty) {
        results.add(
          RecurringSubscription(
            merchant: latest.merchant,
            category: latest.category,
            estimatedMonthlyAmount: latest.amount,
            occurrences: list.length,
            lastDate: latest.timestamp,
          ),
        );
        continue;
      }

      if (list.length >= 2) {
        final avg = list.map((e) => e.amount).reduce((a, b) => a + b) / list.length;
        final consistentAmount =
            list.every((e) => (e.amount - avg).abs() <= avg * 0.15);
        final spanDays = list.last.timestamp.difference(list.first.timestamp).inDays;
        final avgGap = spanDays / (list.length - 1);
        if (consistentAmount && avgGap >= 20 && avgGap <= 40) {
          results.add(
            RecurringSubscription(
              merchant: latest.merchant,
              category: latest.category,
              estimatedMonthlyAmount: avg,
              occurrences: list.length,
              lastDate: latest.timestamp,
            ),
          );
        }
      }
    }

    results.sort((a, b) => b.estimatedMonthlyAmount.compareTo(a.estimatedMonthlyAmount));
    return results;
  }

  List<TimeBucket> _buildBuckets({
    required List<ExpenseTransaction> txns,
    required StatsPeriod period,
    required DateTime start,
    required int totalDays,
  }) {
    if (period == StatsPeriod.weekly) {
      final fmt = DateFormat('E');
      return List.generate(7, (idx) {
        final dStart = DateTime(start.year, start.month, start.day + idx);
        final dEnd = DateTime(dStart.year, dStart.month, dStart.day, 23, 59, 59, 999);
        return _bucketFor(fmt.format(dStart).substring(0, 2), dStart, dEnd, txns);
      });
    } else {
      // Group month into ~4–5 clean week buckets (1-7, 8-14, 15-21, 22-28, 29+).
      final buckets = <TimeBucket>[];
      var day = 1;
      var weekNum = 1;
      while (day <= totalDays) {
        final endDay = (day + 6).clamp(1, totalDays);
        final bStart = DateTime(start.year, start.month, day);
        final bEnd = DateTime(start.year, start.month, endDay, 23, 59, 59, 999);
        buckets.add(_bucketFor('W$weekNum', bStart, bEnd, txns));
        day += 7;
        weekNum++;
      }
      return buckets;
    }
  }

  List<TimeBucket> _buildSixMonthTrend(
    List<ExpenseTransaction> allTransactions,
    DateTime anchor,
  ) {
    final results = <TimeBucket>[];
    for (var offset = 5; offset >= 0; offset--) {
      final mStart = DateTime(anchor.year, anchor.month - offset, 1);
      final mEnd = DateTime(mStart.year, mStart.month + 1, 0, 23, 59, 59, 999);
      results.add(_bucketFor(FormatUtils.shortMonth(mStart), mStart, mEnd, allTransactions));
    }
    return results;
  }

  TimeBucket _bucketFor(
    String label,
    DateTime start,
    DateTime end,
    List<ExpenseTransaction> txns,
  ) {
    double exp = 0;
    double inv = 0;
    double inc = 0;
    int count = 0;
    for (final t in txns) {
      if (t.timestamp.isBefore(start) || t.timestamp.isAfter(end)) continue;
      if (t.countsAsExpense) {
        exp += t.amount;
        count++;
      } else if (t.kind == TransactionKind.investment) {
        inv += t.amount;
      } else if (t.kind == TransactionKind.income && !t.isDebit) {
        inc += t.amount;
      }
    }
    return TimeBucket(
      label: label,
      start: start,
      end: end,
      expenseTotal: exp,
      investmentTotal: inv,
      incomeTotal: inc,
      count: count,
    );
  }

  List<InsightItem> _generateInsights({
    required StatsPeriod period,
    required double netExpenses,
    required double prevNetExpenses,
    required double totalIncome,
    required double totalInvestments,
    required int investmentsCount,
    required double excludedTransfersTotal,
    required int excludedTransfersCount,
    required int expenseCount,
    required int noSpendDays,
    required int longestStreak,
    required double weekendAvgSpend,
    required double weekdayAvgSpend,
    required double smallTicketTotal,
    required int smallTicketCount,
    required double lateNightTotal,
    required int lateNightCount,
    required double? projectedMonthlyExpense,
    required List<MerchantStat> topMerchants,
    required ExpenseTransaction? biggestExpense,
    required List<CategoryBreakdown> categories,
    required List<RecurringSubscription> recurring,
  }) {
    final insights = <InsightItem>[];
    final periodWord = period == StatsPeriod.weekly ? 'week' : 'month';

    if (prevNetExpenses > 0) {
      final diff = netExpenses - prevNetExpenses;
      final pct = (diff / prevNetExpenses * 100).abs().toStringAsFixed(0);
      if (diff <= 0) {
        insights.add(
          InsightItem(
            id: 'delta',
            title: 'Spending down vs last $periodWord',
            subtitle:
                'You saved ${FormatUtils.currency(diff.abs())} compared to the previous $periodWord.',
            value: '-$pct%',
            tone: InsightTone.positive,
          ),
        );
      } else {
        insights.add(
          InsightItem(
            id: 'delta',
            title: 'Higher spend than last $periodWord',
            subtitle:
                'Up ${FormatUtils.currency(diff)} from ${FormatUtils.currency(prevNetExpenses)} last $periodWord.',
            value: '+$pct%',
            tone: InsightTone.warning,
          ),
        );
      }
    }

    if (excludedTransfersCount > 0) {
      insights.add(
        InsightItem(
          id: 'transfers_excluded',
          title: 'Double-counting prevented',
          subtitle:
              'Excluded $excludedTransfersCount self-transfer${excludedTransfersCount == 1 ? '' : 's'} / CC bill payment${excludedTransfersCount == 1 ? '' : 's'} from expenses.',
          value: FormatUtils.currency(excludedTransfersTotal),
          tone: InsightTone.highlight,
        ),
      );
    }

    if (totalInvestments > 0) {
      final ratio = totalIncome > 0
          ? ' (${(totalInvestments / totalIncome * 100).toStringAsFixed(0)}% of income)'
          : '';
      insights.add(
        InsightItem(
          id: 'investments',
          title: 'Wealth building tracked separately',
          subtitle:
              '$investmentsCount investment txn${investmentsCount == 1 ? '' : 's'} excluded from expenses$ratio.',
          value: FormatUtils.currency(totalInvestments),
          tone: InsightTone.positive,
        ),
      );
    }

    if (projectedMonthlyExpense != null && netExpenses > 0) {
      insights.add(
        InsightItem(
          id: 'projection',
          title: 'Projected month-end spend',
          subtitle: 'Based on your current daily pace (excluding investments & transfers).',
          value: FormatUtils.currency(projectedMonthlyExpense),
          tone: InsightTone.neutral,
        ),
      );
    }

    if (weekendAvgSpend > 0 && weekdayAvgSpend > 0) {
      final ratio = weekendAvgSpend / weekdayAvgSpend;
      if (ratio >= 1.25) {
        insights.add(
          InsightItem(
            id: 'weekend_burn',
            title: 'Weekend spender alert',
            subtitle:
                'Fri–Sun avg ${FormatUtils.currency(weekendAvgSpend)}/day vs ${FormatUtils.currency(weekdayAvgSpend)}/day on weekdays.',
            value: '${ratio.toStringAsFixed(1)}×',
            tone: InsightTone.warning,
          ),
        );
      } else {
        insights.add(
          InsightItem(
            id: 'weekend_burn',
            title: 'Balanced weekly rhythm',
            subtitle:
                'Weekend avg ${FormatUtils.currency(weekendAvgSpend)} vs weekday ${FormatUtils.currency(weekdayAvgSpend)}.',
            value: '${ratio.toStringAsFixed(1)}×',
            tone: InsightTone.positive,
          ),
        );
      }
    }

    if (topMerchants.isNotEmpty) {
      final top = topMerchants.first;
      insights.add(
        InsightItem(
          id: 'top_merchant',
          title: 'Top merchant: ${top.merchant}',
          subtitle:
              '${top.count} transaction${top.count == 1 ? '' : 's'} in ${top.category.label}.',
          value: FormatUtils.currency(top.amount),
          tone: InsightTone.neutral,
        ),
      );
    }

    if (noSpendDays > 0) {
      insights.add(
        InsightItem(
          id: 'no_spend',
          title: '$noSpendDays no-spend day${noSpendDays == 1 ? '' : 's'}',
          subtitle: 'Longest streak without spending: $longestStreak day${longestStreak == 1 ? '' : 's'}.',
          value: '${longestStreak}d streak',
          tone: InsightTone.positive,
        ),
      );
    }

    if (smallTicketCount >= 3) {
      final pct = expenseCount > 0
          ? (smallTicketCount / expenseCount * 100).toStringAsFixed(0)
          : '0';
      insights.add(
        InsightItem(
          id: 'small_ticket',
          title: 'Small-ticket creep (< ₹300)',
          subtitle:
              '$smallTicketCount small spends ($pct% of your orders) quietly add up.',
          value: FormatUtils.currency(smallTicketTotal),
          tone: InsightTone.neutral,
        ),
      );
    }

    if (lateNightCount > 0) {
      insights.add(
        InsightItem(
          id: 'late_night',
          title: 'Late-night spending (10 PM–4 AM)',
          subtitle:
              '$lateNightCount transaction${lateNightCount == 1 ? '' : 's'} happened late at night.',
          value: FormatUtils.currency(lateNightTotal),
          tone: InsightTone.warning,
        ),
      );
    }

    if (recurring.isNotEmpty) {
      final totalSub = recurring.fold<double>(
        0,
        (sum, r) => sum + r.estimatedMonthlyAmount,
      );
      insights.add(
        InsightItem(
          id: 'subscriptions',
          title: 'Recurring commitments',
          subtitle:
              '${recurring.length} detected subscription${recurring.length == 1 ? '' : 's'} (${recurring.take(2).map((e) => e.merchant).join(', ')}).',
          value: '${FormatUtils.currency(totalSub)}/mo',
          tone: InsightTone.highlight,
        ),
      );
    }

    if (biggestExpense != null) {
      insights.add(
        InsightItem(
          id: 'biggest',
          title: 'Biggest expense',
          subtitle:
              '${biggestExpense.merchant} on ${FormatUtils.shortDate(biggestExpense.timestamp)}.',
          value: FormatUtils.currency(biggestExpense.amount),
          tone: InsightTone.neutral,
        ),
      );
    }

    if (categories.isNotEmpty && categories.first.percentage >= 35) {
      final topCat = categories.first;
      insights.add(
        InsightItem(
          id: 'dominant_category',
          title: '${topCat.category.label} leads your budget',
          subtitle:
              'Accounts for ${topCat.percentage.toStringAsFixed(0)}% of your ${periodWord}ly expenses.',
          value: FormatUtils.currency(topCat.amount),
          tone: InsightTone.highlight,
        ),
      );
    }

    return insights;
  }

  List<ExpenseTransaction> _inRange(
    List<ExpenseTransaction> txns,
    DateTime start,
    DateTime end,
  ) {
    return txns
        .where((t) => !t.timestamp.isBefore(start) && !t.timestamp.isAfter(end))
        .toList();
  }
}
