import 'package:flutter_test/flutter_test.dart';
import 'package:paisa_pulse/models/analytics_models.dart';
import 'package:paisa_pulse/models/transaction.dart';
import 'package:paisa_pulse/services/analytics_service.dart';

void main() {
  const analytics = AnalyticsService();
  final now = DateTime(2026, 12, 23, 12, 0);

  ExpenseTransaction makeTxn({
    required String id,
    required double amount,
    required TransactionKind kind,
    required DateTime timestamp,
    bool isDebit = true,
    ExpenseCategory category = ExpenseCategory.food,
    String merchant = 'Swiggy',
    String? pairedId,
  }) {
    return ExpenseTransaction(
      id: id,
      amount: amount,
      isDebit: isDebit,
      kind: kind,
      category: category,
      merchant: merchant,
      channel: PaymentChannel.upi,
      source: TransactionSource.smsAndroid,
      timestamp: timestamp,
      pairedTransactionId: pairedId,
    );
  }

  test('strictly excludes investments and self-transfers from expense totals', () {
    final txns = [
      makeTxn(id: '1', amount: 1000, kind: TransactionKind.expense, timestamp: DateTime(2026, 12, 22, 13, 0)),
      makeTxn(id: '2', amount: 250, kind: TransactionKind.expense, timestamp: DateTime(2026, 12, 21, 23, 30), merchant: 'Zomato'),
      makeTxn(id: '3', amount: 200, kind: TransactionKind.refund, isDebit: false, timestamp: DateTime(2026, 12, 22, 15, 0)),
      makeTxn(id: '4', amount: 15000, kind: TransactionKind.investment, category: ExpenseCategory.investment, merchant: 'Groww SIP', timestamp: DateTime(2026, 12, 15, 10, 0)),
      makeTxn(id: '5', amount: 25000, kind: TransactionKind.selfTransfer, isDebit: true, category: ExpenseCategory.selfTransfer, merchant: 'ICICI Transfer', pairedId: '6', timestamp: DateTime(2026, 12, 16, 10, 0)),
      makeTxn(id: '6', amount: 25000, kind: TransactionKind.selfTransfer, isDebit: false, category: ExpenseCategory.selfTransfer, merchant: 'HDFC Transfer', pairedId: '5', timestamp: DateTime(2026, 12, 16, 10, 2)),
      makeTxn(id: '7', amount: 100000, kind: TransactionKind.income, isDebit: false, category: ExpenseCategory.income, merchant: 'Salary', timestamp: DateTime(2026, 12, 1, 9, 0)),
    ];

    final summary = analytics.summarize(
      allTransactions: txns,
      period: StatsPeriod.monthly,
      anchor: now,
      nowOverride: now,
    );

    expect(summary.totalExpenses, 1250);
    expect(summary.totalRefunds, 200);
    expect(summary.netExpenses, 1050);
    expect(summary.totalInvestments, 15000);
    expect(summary.investmentsCount, 1);
    // Paired transfer counted once (not ₹50,000!)
    expect(summary.excludedTransfersTotal, 25000);
    expect(summary.excludedTransfersCount, 1);
    expect(summary.totalIncome, 100000);
    expect(summary.lateNightCount, 1);
    expect(summary.lateNightTotal, 250);
    expect(summary.insights.any((i) => i.id == 'transfers_excluded'), isTrue);
    expect(summary.insights.any((i) => i.id == 'investments'), isTrue);
  });

  test('computes weekly summary buckets for Monday-Sunday week', () {
    final txns = [
      makeTxn(id: 'w1', amount: 400, kind: TransactionKind.expense, timestamp: DateTime(2026, 12, 21, 12, 0)), // Mon
      makeTxn(id: 'w2', amount: 600, kind: TransactionKind.expense, timestamp: DateTime(2026, 12, 23, 12, 0)), // Wed
      makeTxn(id: 'w3', amount: 900, kind: TransactionKind.expense, timestamp: DateTime(2026, 12, 10, 12, 0)), // Outside week
    ];

    final summary = analytics.summarize(
      allTransactions: txns,
      period: StatsPeriod.weekly,
      anchor: now,
      nowOverride: now,
    );

    expect(summary.buckets.length, 7);
    expect(summary.netExpenses, 1000);
    expect(summary.expenseCount, 2);
  });
}
