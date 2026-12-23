import 'package:flutter_test/flutter_test.dart';
import 'package:paisa_pulse/data/database_helper.dart';
import 'package:paisa_pulse/models/merchant_rule.dart';
import 'package:paisa_pulse/models/transaction.dart';
import 'package:paisa_pulse/models/user_account.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<DatabaseHelper> openInMemoryHelper() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: DatabaseHelper.createSchema,
      ),
    );
    return DatabaseHelper(database: db);
  }

  test('deduplicates SMS transactions by fingerprint and exports CSV/JSON', () async {
    final helper = await openInMemoryHelper();
    addTearDown(helper.close);

    final txn1 = ExpenseTransaction(
      id: 't1',
      amount: 540,
      isDebit: true,
      kind: TransactionKind.expense,
      category: ExpenseCategory.food,
      merchant: 'Swiggy',
      channel: PaymentChannel.upi,
      source: TransactionSource.smsAndroid,
      timestamp: DateTime(2026, 12, 20, 12, 30),
      fingerprint: 'fp_unique_1',
      tags: const ['upi', 'delivery'],
    );
    final dup = txn1.copyWith(id: 't2'); // same fingerprint

    final inserted = await helper.insertBatchIgnoringDuplicates([txn1, dup]);
    expect(inserted, 1);

    final all = await helper.getAllTransactions();
    expect(all.length, 1);
    expect(all.first.merchant, 'Swiggy');

    await helper.upsertUserAccount(
      const UserAccount(
        id: 'a1',
        label: 'HDFC Savings',
        bankName: 'HDFC',
        last4: '4321',
        upiVpa: 'me@okhdfcbank',
      ),
    );
    await helper.upsertMerchantRule(
      MerchantRule(
        id: 'r1',
        pattern: 'Swiggy',
        matchField: RuleMatchField.merchant,
        category: ExpenseCategory.food,
        kind: TransactionKind.expense,
        createdAt: DateTime(2026, 12, 20),
      ),
    );

    final csv = await helper.exportAsCsv();
    expect(csv, contains('Swiggy'));
    expect(csv, contains('Food & Dining'));

    final json = await helper.exportAsJson();
    expect(json, contains('fp_unique_1'));
    expect(json, contains('HDFC Savings'));
  });
}
