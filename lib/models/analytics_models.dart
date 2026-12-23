import 'transaction.dart';

enum StatsPeriod {
  weekly('Weekly'),
  monthly('Monthly');

  const StatsPeriod(this.label);
  final String label;
}

class TimeBucket {
  const TimeBucket({
    required this.label,
    required this.start,
    required this.end,
    required this.expenseTotal,
    required this.investmentTotal,
    required this.incomeTotal,
    required this.count,
  });

  final String label;
  final DateTime start;
  final DateTime end;
  final double expenseTotal;
  final double investmentTotal;
  final double incomeTotal;
  final int count;
}

class CategoryBreakdown {
  const CategoryBreakdown({
    required this.category,
    required this.amount,
    required this.percentage,
    required this.count,
    this.previousAmount = 0,
  });

  final ExpenseCategory category;
  final double amount;
  final double percentage;
  final int count;
  final double previousAmount;

  double? get deltaPercent {
    if (previousAmount <= 0) return null;
    return ((amount - previousAmount) / previousAmount) * 100;
  }
}

class ChannelBreakdown {
  const ChannelBreakdown({
    required this.channel,
    required this.amount,
    required this.percentage,
    required this.count,
  });

  final PaymentChannel channel;
  final double amount;
  final double percentage;
  final int count;
}

class MerchantStat {
  const MerchantStat({
    required this.merchant,
    required this.category,
    required this.amount,
    required this.count,
  });

  final String merchant;
  final ExpenseCategory category;
  final double amount;
  final int count;
}

class RecurringSubscription {
  const RecurringSubscription({
    required this.merchant,
    required this.category,
    required this.estimatedMonthlyAmount,
    required this.occurrences,
    required this.lastDate,
  });

  final String merchant;
  final ExpenseCategory category;
  final double estimatedMonthlyAmount;
  final int occurrences;
  final DateTime lastDate;
}

enum InsightTone { positive, warning, neutral, highlight }

class InsightItem {
  const InsightItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.tone,
  });

  final String id;
  final String title;
  final String subtitle;
  final String value;
  final InsightTone tone;
}

class PeriodSummary {
  const PeriodSummary({
    required this.period,
    required this.start,
    required this.end,
    required this.totalExpenses,
    required this.totalRefunds,
    required this.netExpenses,
    required this.previousNetExpenses,
    required this.totalIncome,
    required this.totalInvestments,
    required this.excludedTransfersTotal,
    required this.excludedTransfersCount,
    required this.investmentsCount,
    required this.expenseCount,
    required this.avgDailyExpense,
    required this.projectedMonthlyExpense,
    required this.noSpendDays,
    required this.longestNoSpendStreak,
    required this.weekendAvgSpend,
    required this.weekdayAvgSpend,
    required this.smallTicketTotal,
    required this.smallTicketCount,
    required this.lateNightTotal,
    required this.lateNightCount,
    required this.buckets,
    required this.categories,
    required this.channels,
    required this.topMerchants,
    required this.biggestExpense,
    required this.recurringSubscriptions,
    required this.insights,
    required this.monthlyTrend,
  });

  final StatsPeriod period;
  final DateTime start;
  final DateTime end;
  final double totalExpenses;
  final double totalRefunds;
  final double netExpenses;
  final double previousNetExpenses;
  final double totalIncome;
  final double totalInvestments;
  final double excludedTransfersTotal;
  final int excludedTransfersCount;
  final int investmentsCount;
  final int expenseCount;
  final double avgDailyExpense;
  final double? projectedMonthlyExpense;
  final int noSpendDays;
  final int longestNoSpendStreak;
  final double weekendAvgSpend;
  final double weekdayAvgSpend;
  final double smallTicketTotal;
  final int smallTicketCount;
  final double lateNightTotal;
  final int lateNightCount;
  final List<TimeBucket> buckets;
  final List<CategoryBreakdown> categories;
  final List<ChannelBreakdown> channels;
  final List<MerchantStat> topMerchants;
  final ExpenseTransaction? biggestExpense;
  final List<RecurringSubscription> recurringSubscriptions;
  final List<InsightItem> insights;
  final List<TimeBucket> monthlyTrend;

  double? get expenseDeltaPercent {
    if (previousNetExpenses <= 0) return null;
    return ((netExpenses - previousNetExpenses) / previousNetExpenses) * 100;
  }

  double get netCashflow => totalIncome - netExpenses - totalInvestments;

  double? get savingsAndInvestmentRate {
    if (totalIncome <= 0) return null;
    return ((totalIncome - netExpenses) / totalIncome) * 100;
  }
}
