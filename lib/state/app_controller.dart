import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/database_helper.dart';
import '../models/analytics_models.dart';
import '../models/merchant_rule.dart';
import '../models/raw_sms.dart';
import '../models/transaction.dart';
import '../models/user_account.dart';
import '../services/analytics_service.dart';
import '../services/classifier/category_classifier.dart';
import '../services/classifier/naive_bayes_classifier.dart';
import '../services/sample_data.dart';
import '../services/smart_tagger.dart';
import '../services/sms_bridge.dart';
import '../services/transaction_pipeline.dart';
import '../services/transfer_investment_detector.dart';

class ImportSummary {
  const ImportSummary({
    required this.scannedCount,
    required this.importedCount,
    required this.skippedCount,
    required this.duplicateCount,
    required this.transfersDetected,
    required this.investmentsDetected,
  });

  final int scannedCount;
  final int importedCount;
  final int skippedCount;
  final int duplicateCount;
  final int transfersDetected;
  final int investmentsDetected;
}

class AppController extends ChangeNotifier {
  AppController({
    DatabaseHelper? db,
    SmsBridge? smsBridge,
    TransactionPipeline? pipeline,
    AnalyticsService? analytics,
    TransferInvestmentDetector? detector,
    CategoryClassifier? fallbackClassifier,
  })  : db = db ?? DatabaseHelper(),
        smsBridge = smsBridge ?? SmsBridge(),
        _explicitPipeline = pipeline,
        pipeline = pipeline ??
            TransactionPipeline(
              tagger: SmartTagger(fallbackClassifier: fallbackClassifier),
            ),
        analytics = analytics ?? const AnalyticsService(),
        detector = detector ?? const TransferInvestmentDetector();

  final DatabaseHelper db;
  final SmsBridge smsBridge;
  final TransactionPipeline? _explicitPipeline;
  TransactionPipeline pipeline;
  final AnalyticsService analytics;
  final TransferInvestmentDetector detector;
  final _uuid = const Uuid();

  static const _prefMonthlyBudget = 'monthly_budget';
  static const _prefLastSmsSyncMs = 'last_sms_sync_ms';
  static const _prefAutoListenSms = 'auto_listen_sms';
  static const _prefUseMlClassifier = 'use_ml_classifier';
  static const _prefDarkMode = 'dark_mode_override'; // 'system', 'light', 'dark'

  SharedPreferences? _prefs;
  StreamSubscription<RawSmsMessage>? _smsSub;
  StreamSubscription<RawSmsMessage>? _deepLinkSub;

  bool isLoading = true;
  bool isSyncing = false;
  bool hasSmsPermission = false;
  bool autoListenSms = true;
  bool useMlClassifier = true;
  double monthlyBudget = 40000;
  DateTime? lastSmsSync;
  String themeModeKey = 'system';
  String? lastBannerMessage;

  List<ExpenseTransaction> transactions = [];
  List<UserAccount> userAccounts = [];
  List<MerchantRule> merchantRules = [];

  List<ClassifierMetadata> get activeClassifiers =>
      pipeline.tagger.buildChain(useFallback: useMlClassifier).activeMetadata;

  Future<void> initialize() async {
    isLoading = true;
    notifyListeners();

    _prefs = await SharedPreferences.getInstance();
    monthlyBudget = _prefs?.getDouble(_prefMonthlyBudget) ?? 40000;
    autoListenSms = _prefs?.getBool(_prefAutoListenSms) ?? true;
    useMlClassifier = _prefs?.getBool(_prefUseMlClassifier) ?? true;
    themeModeKey = _prefs?.getString(_prefDarkMode) ?? 'system';
    final syncMs = _prefs?.getInt(_prefLastSmsSyncMs);
    if (syncMs != null && syncMs > 0) {
      lastSmsSync = DateTime.fromMillisecondsSinceEpoch(syncMs);
    }

    // Load bundled pluggable Naive Bayes model if none was injected.
    if (_explicitPipeline == null && pipeline.tagger.fallbackClassifier == null) {
      final nbModel = await NaiveBayesModelClassifier.tryLoadAsset();
      if (nbModel != null) {
        pipeline = TransactionPipeline(
          tagger: SmartTagger(fallbackClassifier: nbModel),
        );
      }
    }

    await _reloadFromDb();

    hasSmsPermission = await smsBridge.hasSmsPermission();
    _attachStreams();

    // Check any cold-launch iOS Shortcut deep link or queued Android SMS.
    final initialLink = await smsBridge.getInitialDeepLinkSms();
    if (initialLink != null) {
      final summary = await ingestRawMessages([initialLink]);
      if (summary.importedCount > 0) {
        lastBannerMessage = 'Imported 1 transaction from Shortcut';
      }
    }
    if (hasSmsPermission) {
      final pending = await smsBridge.consumePendingIncomingSms();
      if (pending.isNotEmpty) {
        final summary = await ingestRawMessages(pending);
        if (summary.importedCount > 0) {
          lastBannerMessage =
              'Auto-imported ${summary.importedCount} new SMS transaction(s)';
        }
      }
    }

    isLoading = false;
    notifyListeners();
  }

  void _attachStreams() {
    _smsSub?.cancel();
    _smsSub = smsBridge.liveSmsStream().listen(
      (sms) async {
        if (!autoListenSms) return;
        final res = await ingestRawMessages([sms]);
        if (res.importedCount > 0) {
          lastBannerMessage = 'Detected new SMS transaction';
          notifyListeners();
        }
      },
      onError: (_) {},
    );

    _deepLinkSub?.cancel();
    _deepLinkSub = smsBridge.deepLinkSmsStream().listen(
      (sms) async {
        final res = await ingestRawMessages([sms]);
        if (res.importedCount > 0) {
          lastBannerMessage = 'Imported transaction via Shortcut link';
          notifyListeners();
        }
      },
      onError: (_) {},
    );
  }

  void clearBanner() {
    if (lastBannerMessage == null) return;
    lastBannerMessage = null;
    notifyListeners();
  }

  Future<void> _reloadFromDb() async {
    transactions = await db.getAllTransactions();
    userAccounts = await db.getUserAccounts();
    merchantRules = await db.getMerchantRules();
  }

  PeriodSummary getSummary(StatsPeriod period, DateTime anchor) {
    return analytics.summarize(
      allTransactions: transactions,
      period: period,
      anchor: anchor,
    );
  }

  // -------------------- SMS Sync & Import --------------------

  Future<bool> requestSmsPermission() async {
    final granted = await smsBridge.requestSmsPermission();
    hasSmsPermission = granted;
    notifyListeners();
    return granted;
  }

  Future<ImportSummary> syncAndroidInbox({int lookbackDays = 90}) async {
    isSyncing = true;
    notifyListeners();
    try {
      if (!hasSmsPermission) {
        final ok = await smsBridge.requestSmsPermission();
        hasSmsPermission = ok;
        if (!ok) {
          return const ImportSummary(
            scannedCount: 0,
            importedCount: 0,
            skippedCount: 0,
            duplicateCount: 0,
            transfersDetected: 0,
            investmentsDetected: 0,
          );
        }
      }

      final since = lastSmsSync?.subtract(const Duration(days: 2)) ??
          DateTime.now().subtract(Duration(days: lookbackDays));
      final messages = await smsBridge.readInboxMessages(since: since, limit: 800);
      final summary = await ingestRawMessages(messages);
      lastSmsSync = DateTime.now();
      await _prefs?.setInt(_prefLastSmsSyncMs, lastSmsSync!.millisecondsSinceEpoch);
      return summary;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  List<ImportPreviewItem> previewPastedText(String rawText) {
    final parsedList = pipeline.parser.parseBulk(rawText);
    final rawMsgs = parsedList.map((p) => p.raw).toList();
    final existingFps = transactions
        .map((t) => t.fingerprint)
        .whereType<String>()
        .toSet();
    return pipeline.previewMessages(
      rawMsgs,
      userAccounts: userAccounts,
      customRules: merchantRules,
      existingFingerprints: existingFps,
      useMlFallback: useMlClassifier,
    );
  }

  Future<ImportSummary> ingestRawMessages(List<RawSmsMessage> messages) async {
    if (messages.isEmpty) {
      return const ImportSummary(
        scannedCount: 0,
        importedCount: 0,
        skippedCount: 0,
        duplicateCount: 0,
        transfersDetected: 0,
        investmentsDetected: 0,
      );
    }

    final existingFps = await db.getExistingFingerprints();
    final previews = pipeline.previewMessages(
      messages,
      userAccounts: userAccounts,
      customRules: merchantRules,
      existingFingerprints: existingFps,
      useMlFallback: useMlClassifier,
    );

    final toInsert = <ExpenseTransaction>[];
    var skipped = 0;
    var duplicates = 0;
    var transfers = 0;
    var investments = 0;

    for (final item in previews) {
      if (!item.parsed.isTransaction || item.transaction == null) {
        skipped++;
        continue;
      }
      if (item.isDuplicate) {
        duplicates++;
        continue;
      }
      toInsert.add(item.transaction!);
      if (item.transaction!.kind == TransactionKind.selfTransfer) transfers++;
      if (item.transaction!.kind == TransactionKind.investment) investments++;
    }

    final insertedCount = await db.insertBatchIgnoringDuplicates(toInsert);
    await _runCrossAccountTransferPairing();
    await _reloadFromDb();
    notifyListeners();

    return ImportSummary(
      scannedCount: messages.length,
      importedCount: insertedCount,
      skippedCount: skipped,
      duplicateCount: duplicates,
      transfersDetected: transfers,
      investmentsDetected: investments,
    );
  }

  Future<ImportSummary> loadDemoData() async {
    isSyncing = true;
    notifyListeners();
    try {
      for (final acct in SampleData.sampleAccounts()) {
        await db.upsertUserAccount(acct);
      }
      await _reloadFromDb();
      return await ingestRawMessages(SampleData.sampleSmsBatch());
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  /// Cross-references all transactions in SQLite to pair internal transfers.
  Future<void> _runCrossAccountTransferPairing() async {
    final current = await db.getAllTransactions();
    final paired = detector.pairSelfTransfers(current);
    final changed = <ExpenseTransaction>[];
    for (var i = 0; i < current.length; i++) {
      if (current[i].kind != paired[i].kind ||
          current[i].pairedTransactionId != paired[i].pairedTransactionId) {
        changed.add(paired[i]);
      }
    }
    if (changed.isNotEmpty) {
      await db.updateBatch(changed);
    }
  }

  // -------------------- Manual CRUD & Learning Rules --------------------

  Future<void> saveTransaction(
    ExpenseTransaction txn, {
    bool learnRule = false,
  }) async {
    await db.upsertTransaction(txn);

    if (learnRule && txn.merchant.trim().length >= 2) {
      final existingRule = merchantRules.where(
        (r) =>
            r.pattern.toLowerCase() == txn.merchant.trim().toLowerCase() &&
            r.matchField == RuleMatchField.merchant,
      );
      final rule = MerchantRule(
        id: existingRule.isNotEmpty ? existingRule.first.id : _uuid.v4(),
        pattern: txn.merchant.trim(),
        matchField: RuleMatchField.merchant,
        category: txn.category,
        kind: txn.kind,
        tags: txn.tags
            .where((t) =>
                t != 'auto-parsed' &&
                t != 'weekend' &&
                t != 'late-night' &&
                t != 'high-value' &&
                t != 'small-ticket')
            .toList(),
        createdAt: DateTime.now(),
      );
      await db.upsertMerchantRule(rule);
    }

    await _runCrossAccountTransferPairing();
    await _reloadFromDb();
    notifyListeners();
  }

  Future<void> deleteTransaction(String id) async {
    await db.deleteTransaction(id);
    await _reloadFromDb();
    notifyListeners();
  }

  Future<void> reclassifyTransaction(
    ExpenseTransaction txn, {
    required TransactionKind kind,
    required ExpenseCategory category,
    bool learnRule = false,
  }) async {
    final updated = txn.copyWith(
      kind: kind,
      category: category,
      clearPairedTransactionId: kind != TransactionKind.selfTransfer,
      classificationReason: 'Updated by you',
      userOverridden: true,
    );
    await saveTransaction(updated, learnRule: learnRule);
  }

  Future<void> addUserAccount(UserAccount account) async {
    await db.upsertUserAccount(account);
    await _reloadFromDb();
    notifyListeners();
  }

  Future<void> deleteUserAccount(String id) async {
    await db.deleteUserAccount(id);
    await _reloadFromDb();
    notifyListeners();
  }

  Future<void> addMerchantRule(MerchantRule rule) async {
    await db.upsertMerchantRule(rule);
    await _reloadFromDb();
    notifyListeners();
  }

  Future<void> deleteMerchantRule(String id) async {
    await db.deleteMerchantRule(id);
    await _reloadFromDb();
    notifyListeners();
  }

  // -------------------- Settings & Export --------------------

  Future<void> setMonthlyBudget(double amount) async {
    monthlyBudget = amount.clamp(1000, 10000000);
    await _prefs?.setDouble(_prefMonthlyBudget, monthlyBudget);
    notifyListeners();
  }

  Future<void> setAutoListenSms(bool value) async {
    autoListenSms = value;
    await _prefs?.setBool(_prefAutoListenSms, value);
    notifyListeners();
  }

  Future<void> setUseMlClassifier(bool value) async {
    useMlClassifier = value;
    await _prefs?.setBool(_prefUseMlClassifier, value);
    notifyListeners();
  }

  Future<void> setThemeModeKey(String key) async {
    themeModeKey = key;
    await _prefs?.setString(_prefDarkMode, key);
    notifyListeners();
  }

  Future<BackupImportSummary> importJsonBackup(String jsonContent) async {
    final summary = await db.importFromJson(jsonContent);
    await _reloadFromDb();
    notifyListeners();
    return summary;
  }

  Future<File> writeExportFile({required bool asCsv}) async {
    final dir = await getApplicationDocumentsDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final filename = asCsv ? 'paisa_pulse_$ts.csv' : 'paisa_pulse_$ts.json';
    final file = File(p.join(dir.path, filename));
    final content = asCsv ? await db.exportAsCsv() : await db.exportAsJson();
    return file.writeAsString(content);
  }

  Future<void> clearAllData() async {
    await db.clearAllData();
    lastSmsSync = null;
    await _prefs?.remove(_prefLastSmsSyncMs);
    await _reloadFromDb();
    notifyListeners();
  }

  @override
  void dispose() {
    _smsSub?.cancel();
    _deepLinkSub?.cancel();
    db.close();
    super.dispose();
  }
}
