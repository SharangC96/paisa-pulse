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

  test('deleting an SMS transaction remembers its fingerprint so re-sync skips it', () async {
    final helper = await openInMemoryHelper();
    addTearDown(helper.close);

    final promoTxn = ExpenseTransaction(
      id: 'promo-1',
      amount: 50000,
      isDebit: true,
      kind: TransactionKind.expense,
      category: ExpenseCategory.uncategorized,
      merchant: 'Some Promo',
      channel: PaymentChannel.other,
      source: TransactionSource.smsAndroid,
      timestamp: DateTime(2026, 12, 22, 10, 0),
      fingerprint: 'fp_deleted_promo',
    );

    await helper.insertBatchIgnoringDuplicates([promoTxn]);
    expect((await helper.getAllTransactions()).length, 1);

    await helper.deleteTransaction('promo-1');
    expect(await helper.getAllTransactions(), isEmpty);
    expect(await helper.getDismissedFingerprintCount(), 1);
    expect(await helper.getExistingFingerprints(), contains('fp_deleted_promo'));

    await helper.clearDismissedFingerprints();
    expect(await helper.getDismissedFingerprintCount(), 0);
  });

  test('upgrades v1 schema cleanly to v2 with dismissed_fingerprints table', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (d, _) async {
          await d.execute('CREATE TABLE transactions (id TEXT PRIMARY KEY, fingerprint TEXT UNIQUE)');
          await d.execute('CREATE TABLE user_accounts (id TEXT PRIMARY KEY)');
          await d.execute('CREATE TABLE merchant_rules (id TEXT PRIMARY KEY)');
          await DatabaseHelper.upgradeSchema(d, 1, 2);
        },
      ),
    );
    final helper = DatabaseHelper(database: db);
    addTearDown(helper.close);

    expect(await helper.getDismissedFingerprintCount(), 0);
  });

  test('round-trips JSON export/import and skips duplicate transactions', () async {
    final helper = await openInMemoryHelper();
    addTearDown(helper.close);

    final txn = ExpenseTransaction(
      id: 'bk-1',
      amount: 1299,
      isDebit: true,
      kind: TransactionKind.expense,
      category: ExpenseCategory.gifting,
      merchant: 'Ferns N Petals',
      channel: PaymentChannel.upi,
      source: TransactionSource.smsAndroid,
      timestamp: DateTime(2026, 12, 24, 18, 0),
      fingerprint: 'fp_bk_1',
      tags: const ['gifting', 'upi'],
    );
    final dismissed = txn.copyWith(id: 'bk-del', fingerprint: 'fp_bk_del');
    await helper.insertBatchIgnoringDuplicates([txn, dismissed]);
    await helper.deleteTransaction('bk-del');
    await helper.upsertUserAccount(
      const UserAccount(
        id: 'a-bk',
        label: 'ICICI Savings',
        bankName: 'ICICI',
        last4: '8841',
      ),
    );
    await helper.upsertMerchantRule(
      MerchantRule(
        id: 'r-bk',
        pattern: 'FNP',
        matchField: RuleMatchField.merchant,
        category: ExpenseCategory.gifting,
        kind: TransactionKind.expense,
        createdAt: DateTime(2026, 12, 24),
      ),
    );

    final backupJson = await helper.exportAsJson();
    await helper.clearAllData();
    expect(await helper.getAllTransactions(), isEmpty);
    expect(await helper.getDismissedFingerprintCount(), 0);

    final restored = await helper.importFromJson(backupJson);
    expect(restored.transactionsImported, 1);
    expect(restored.transactionsSkipped, 0);
    expect(restored.accountsImported, 1);
    expect(restored.rulesImported, 1);
    expect(restored.dismissedImported, 1);

    final secondPass = await helper.importFromJson(backupJson);
    expect(secondPass.transactionsImported, 0);
    expect(secondPass.transactionsSkipped, 1);
  });

  test('rejects invalid JSON backup payload cleanly', () async {
    final helper = await openInMemoryHelper();
    addTearDown(helper.close);

    expect(
      () => helper.importFromJson('{"foo":"bar"}'),
      throwsA(isA<FormatException>()),
    );
  });
}
