import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/merchant_rule.dart';
import '../models/transaction.dart';
import '../models/user_account.dart';

class BackupImportSummary {
  const BackupImportSummary({
    required this.transactionsImported,
    required this.transactionsSkipped,
    required this.accountsImported,
    required this.rulesImported,
    required this.dismissedImported,
  });

  final int transactionsImported;
  final int transactionsSkipped;
  final int accountsImported;
  final int rulesImported;
  final int dismissedImported;
}

class DatabaseHelper {
  DatabaseHelper({Database? database}) : _db = database;

  static const _dbName = 'paisa_pulse.db';
  static const _dbVersion = 2;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, _dbName);
    _db = await openDatabase(
      path,
      version: _dbVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
    return _db!;
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        amount REAL NOT NULL,
        is_debit INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL,
        category TEXT NOT NULL,
        merchant TEXT NOT NULL,
        channel TEXT NOT NULL,
        source TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        tags TEXT NOT NULL DEFAULT '',
        bank_name TEXT,
        account_last4 TEXT,
        vpa TEXT,
        reference_id TEXT,
        available_balance REAL,
        raw_sms TEXT,
        sms_sender TEXT,
        fingerprint TEXT UNIQUE,
        notes TEXT,
        paired_transaction_id TEXT,
        classification_reason TEXT,
        classification_confidence REAL NOT NULL DEFAULT 1.0,
        user_overridden INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_transactions_timestamp ON transactions(timestamp DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_kind ON transactions(kind)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_category ON transactions(category)',
    );

    await db.execute('''
      CREATE TABLE user_accounts (
        id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        bank_name TEXT NOT NULL,
        last4 TEXT,
        upi_vpa TEXT,
        holder_aliases TEXT NOT NULL DEFAULT '',
        account_type TEXT NOT NULL DEFAULT 'savings'
      )
    ''');

    await db.execute('''
      CREATE TABLE merchant_rules (
        id TEXT PRIMARY KEY,
        pattern TEXT NOT NULL,
        match_field TEXT NOT NULL,
        category TEXT NOT NULL,
        kind TEXT NOT NULL,
        tags TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');

    await _createDismissedTable(db);
  }

  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createDismissedTable(db);
    }
  }

  static Future<void> _createDismissedTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS dismissed_fingerprints (
        fingerprint TEXT PRIMARY KEY,
        dismissed_at INTEGER NOT NULL
      )
    ''');
  }

  // -------------------- Transactions --------------------

  Future<List<ExpenseTransaction>> getAllTransactions() async {
    final db = await database;
    final rows = await db.query('transactions', orderBy: 'timestamp DESC');
    return rows.map(ExpenseTransaction.fromMap).toList();
  }

  /// Returns all fingerprints from both active transactions AND previously
  /// deleted SMS transactions so re-syncing never brings deleted spam back.
  Future<Set<String>> getExistingFingerprints() async {
    final db = await database;
    final activeRows = await db.query(
      'transactions',
      columns: ['fingerprint'],
      where: 'fingerprint IS NOT NULL',
    );
    final dismissedRows = await db.query(
      'dismissed_fingerprints',
      columns: ['fingerprint'],
    );
    return {
      ...activeRows.map((r) => r['fingerprint'] as String?).whereType<String>(),
      ...dismissedRows
          .map((r) => r['fingerprint'] as String?)
          .whereType<String>(),
    };
  }

  Future<int> getDismissedFingerprintCount() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM dismissed_fingerprints',
    );
    return (rows.first['cnt'] as int?) ?? 0;
  }

  Future<void> clearDismissedFingerprints() async {
    final db = await database;
    await db.delete('dismissed_fingerprints');
  }

  Future<void> upsertTransaction(ExpenseTransaction txn) async {
    final db = await database;
    await db.insert(
      'transactions',
      txn.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Inserts non-duplicate transactions and returns the number inserted.
  Future<int> insertBatchIgnoringDuplicates(
    List<ExpenseTransaction> txns,
  ) async {
    final db = await database;
    var inserted = 0;
    await db.transaction((txnDb) async {
      for (final item in txns) {
        final rowId = await txnDb.insert(
          'transactions',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (rowId > 0) inserted++;
      }
    });
    return inserted;
  }

  Future<void> updateBatch(List<ExpenseTransaction> txns) async {
    if (txns.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final item in txns) {
      batch.update(
        'transactions',
        item.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteTransaction(String id) async {
    final db = await database;
    await db.transaction((txnDb) async {
      // Remember SMS fingerprint so deleting a promo/spam item keeps it gone on re-sync.
      final existing = await txnDb.query(
        'transactions',
        columns: ['fingerprint'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final fp = existing.first['fingerprint'] as String?;
        if (fp != null && fp.isNotEmpty) {
          await txnDb.insert(
            'dismissed_fingerprints',
            {
              'fingerprint': fp,
              'dismissed_at': DateTime.now().millisecondsSinceEpoch,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }

      await txnDb.delete('transactions', where: 'id = ?', whereArgs: [id]);
      // Unlink any counterpart pointing at this deleted record.
      await txnDb.update(
        'transactions',
        {'paired_transaction_id': null},
        where: 'paired_transaction_id = ?',
        whereArgs: [id],
      );
    });
  }

  // -------------------- User Accounts --------------------

  Future<List<UserAccount>> getUserAccounts() async {
    final db = await database;
    final rows = await db.query('user_accounts', orderBy: 'bank_name ASC');
    return rows.map(UserAccount.fromMap).toList();
  }

  Future<void> upsertUserAccount(UserAccount account) async {
    final db = await database;
    await db.insert(
      'user_accounts',
      account.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteUserAccount(String id) async {
    final db = await database;
    await db.delete('user_accounts', where: 'id = ?', whereArgs: [id]);
  }

  // -------------------- Merchant Rules --------------------

  Future<List<MerchantRule>> getMerchantRules() async {
    final db = await database;
    final rows = await db.query('merchant_rules', orderBy: 'created_at DESC');
    return rows.map(MerchantRule.fromMap).toList();
  }

  Future<void> upsertMerchantRule(MerchantRule rule) async {
    final db = await database;
    await db.insert(
      'merchant_rules',
      rule.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMerchantRule(String id) async {
    final db = await database;
    await db.delete('merchant_rules', where: 'id = ?', whereArgs: [id]);
  }

  // -------------------- Utility & Exports --------------------

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((t) async {
      await t.delete('transactions');
      await t.delete('user_accounts');
      await t.delete('merchant_rules');
      await t.delete('dismissed_fingerprints');
    });
  }

  Future<String> exportAsJson() async {
    final txns = await getAllTransactions();
    final accounts = await getUserAccounts();
    final rules = await getMerchantRules();
    final db = await database;
    final dismissedRows = await db.query('dismissed_fingerprints');
    return const JsonEncoder.withIndent('  ').convert({
      'exported_at': DateTime.now().toIso8601String(),
      'app': 'paisa_pulse',
      'version': 2,
      'transactions': txns.map((t) => t.toMap()).toList(),
      'user_accounts': accounts.map((a) => a.toMap()).toList(),
      'merchant_rules': rules.map((r) => r.toMap()).toList(),
      'dismissed_fingerprints': dismissedRows,
    });
  }

  /// Restores a Paisa Pulse JSON backup into SQLite without duplicating
  /// transactions that already exist by ID or SMS fingerprint.
  Future<BackupImportSummary> importFromJson(String jsonContent) async {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup file must be a JSON object.');
    }

    final rawTxns = decoded['transactions'];
    final rawAccounts = decoded['user_accounts'];
    final rawRules = decoded['merchant_rules'];
    final rawDismissed = decoded['dismissed_fingerprints'];

    if (rawTxns == null &&
        rawAccounts == null &&
        rawRules == null &&
        rawDismissed == null) {
      throw const FormatException(
        'Not a valid Paisa Pulse backup (missing transactions/accounts/rules).',
      );
    }

    var txnsImported = 0;
    var txnsSkipped = 0;
    var accountsImported = 0;
    var rulesImported = 0;
    var dismissedImported = 0;

    final db = await database;
    await db.transaction((txnDb) async {
      if (rawAccounts is List) {
        for (final item in rawAccounts) {
          if (item is Map) {
            final acct = UserAccount.fromMap(Map<String, Object?>.from(item));
            await txnDb.insert(
              'user_accounts',
              acct.toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            accountsImported++;
          }
        }
      }

      if (rawRules is List) {
        for (final item in rawRules) {
          if (item is Map) {
            final rule = MerchantRule.fromMap(Map<String, Object?>.from(item));
            await txnDb.insert(
              'merchant_rules',
              rule.toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            rulesImported++;
          }
        }
      }

      if (rawDismissed is List) {
        for (final item in rawDismissed) {
          String? fp;
          int ts = DateTime.now().millisecondsSinceEpoch;
          if (item is String && item.isNotEmpty) {
            fp = item;
          } else if (item is Map) {
            fp = item['fingerprint'] as String?;
            ts = (item['dismissed_at'] as num?)?.toInt() ?? ts;
          }
          if (fp != null && fp.isNotEmpty) {
            final rowId = await txnDb.insert(
              'dismissed_fingerprints',
              {'fingerprint': fp, 'dismissed_at': ts},
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (rowId > 0) dismissedImported++;
          }
        }
      }

      if (rawTxns is List) {
        for (final item in rawTxns) {
          if (item is Map) {
            final txn =
                ExpenseTransaction.fromMap(Map<String, Object?>.from(item));
            final rowId = await txnDb.insert(
              'transactions',
              txn.toMap(),
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (rowId > 0) {
              txnsImported++;
            } else {
              txnsSkipped++;
            }
          }
        }
      }
    });

    return BackupImportSummary(
      transactionsImported: txnsImported,
      transactionsSkipped: txnsSkipped,
      accountsImported: accountsImported,
      rulesImported: rulesImported,
      dismissedImported: dismissedImported,
    );
  }

  Future<String> exportAsCsv() async {
    final txns = await getAllTransactions();
    final buf = StringBuffer();
    buf.writeln(
      'Date,Merchant,Type,Direction,Category,Amount,Channel,Bank,AccountLast4,VPA,ReferenceID,Tags,Source,Notes',
    );
    String esc(String? value) {
      final v = (value ?? '').replaceAll('"', '""');
      return '"$v"';
    }

    for (final t in txns) {
      buf.writeln([
        esc(t.timestamp.toIso8601String()),
        esc(t.merchant),
        esc(t.kind.label),
        esc(t.isDebit ? 'Debit' : 'Credit'),
        esc(t.category.label),
        t.amount.toStringAsFixed(2),
        esc(t.channel.label),
        esc(t.bankName),
        esc(t.accountLast4),
        esc(t.vpa),
        esc(t.referenceId),
        esc(t.tags.join(';')),
        esc(t.source.label),
        esc(t.notes),
      ].join(','));
    }
    return buf.toString();
  }

  Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}
