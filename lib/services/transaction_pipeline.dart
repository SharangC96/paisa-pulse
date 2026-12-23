import 'package:uuid/uuid.dart';

import '../models/merchant_rule.dart';
import '../models/raw_sms.dart';
import '../models/transaction.dart';
import '../models/user_account.dart';
import 'smart_tagger.dart';
import 'sms_parser.dart';
import 'transfer_investment_detector.dart';

class TransactionPipeline {
  const TransactionPipeline({
    this.parser = const SmsParser(),
    this.detector = const TransferInvestmentDetector(),
    this.tagger = const SmartTagger(),
    this.uuid = const Uuid(),
  });

  final SmsParser parser;
  final TransferInvestmentDetector detector;
  final SmartTagger tagger;
  final Uuid uuid;

  /// Converts a batch of raw SMS messages into preview items (including skipped
  /// spam/OTP messages and duplicate detection against [existingFingerprints]).
  List<ImportPreviewItem> previewMessages(
    List<RawSmsMessage> messages, {
    required List<UserAccount> userAccounts,
    required List<MerchantRule> customRules,
    required Set<String> existingFingerprints,
    bool useMlFallback = true,
  }) {
    final seenInBatch = <String>{};
    final items = <ImportPreviewItem>[];
    final createdTransactions = <ExpenseTransaction>[];

    for (final raw in messages) {
      final parsed = parser.parse(raw);
      if (!parsed.isTransaction) {
        items.add(ImportPreviewItem(raw: raw, parsed: parsed));
        continue;
      }

      final fp = parsed.fingerprint!;
      final isDuplicate =
          existingFingerprints.contains(fp) || seenInBatch.contains(fp);
      seenInBatch.add(fp);

      final txn = _buildTransaction(
        parsed: parsed,
        userAccounts: userAccounts,
        customRules: customRules,
        useMlFallback: useMlFallback,
      );
      createdTransactions.add(txn);
      items.add(
        ImportPreviewItem(
          raw: raw,
          parsed: parsed,
          transaction: txn,
          isDuplicate: isDuplicate,
        ),
      );
    }

    // Run intra-batch transfer pairing so previews reflect paired transfers too.
    final pairedMap = {
      for (final t in detector.pairSelfTransfers(createdTransactions)) t.id: t,
    };

    return items
        .map((item) {
          if (item.transaction == null) return item;
          return ImportPreviewItem(
            raw: item.raw,
            parsed: item.parsed,
            transaction: pairedMap[item.transaction!.id] ?? item.transaction,
            isDuplicate: item.isDuplicate,
          );
        })
        .toList();
  }

  /// Auto-tags and returns a complete [ExpenseTransaction] from a manual form entry.
  ExpenseTransaction buildManual({
    required double amount,
    required bool isDebit,
    required TransactionKind kind,
    required String merchant,
    required PaymentChannel channel,
    required DateTime timestamp,
    required List<MerchantRule> customRules,
    ExpenseCategory? selectedCategory,
    String? notes,
    String? bankName,
    String? accountLast4,
    List<String> extraTags = const [],
    String? id,
    bool useMlFallback = true,
  }) {
    final tagging = tagger.tag(
      merchant: merchant,
      amount: amount,
      channel: channel,
      kind: kind,
      timestamp: timestamp,
      source: TransactionSource.manual,
      suggestedCategory: selectedCategory,
      baseTags: extraTags,
      customRules: customRules,
      useMlFallback: useMlFallback,
    );

    return ExpenseTransaction(
      id: id ?? uuid.v4(),
      amount: amount,
      isDebit: isDebit,
      kind: kind,
      category: selectedCategory ?? tagging.category,
      merchant: merchant.trim(),
      channel: channel,
      source: TransactionSource.manual,
      timestamp: timestamp,
      tags: tagging.tags,
      bankName: bankName?.trim().isEmpty ?? true ? null : bankName?.trim(),
      accountLast4:
          accountLast4?.trim().isEmpty ?? true ? null : accountLast4?.trim(),
      notes: notes?.trim().isEmpty ?? true ? null : notes?.trim(),
      classificationReason: 'Added manually',
      userOverridden: true,
    );
  }

  ExpenseTransaction _buildTransaction({
    required ParsedSmsResult parsed,
    required List<UserAccount> userAccounts,
    required List<MerchantRule> customRules,
    bool useMlFallback = true,
  }) {
    final decision = detector.classifyParsed(
      parsed,
      userAccounts: userAccounts,
    );
    final tagging = tagger.tag(
      merchant: parsed.merchant ?? 'Unknown Merchant',
      amount: parsed.amount!,
      channel: parsed.channel,
      kind: decision.kind,
      timestamp: parsed.raw.timestamp,
      source: parsed.raw.source,
      vpa: parsed.vpa,
      rawSms: parsed.raw.body,
      suggestedCategory: decision.suggestedCategory,
      baseTags: decision.extraTags,
      customRules: customRules,
      useMlFallback: useMlFallback,
    );

    final finalKind = tagging.kindOverride ?? decision.kind;
    final reason = tagging.matchedRuleLabel ?? decision.reason;
    final confidence = tagging.classifierId == 'learned_rules'
        ? 1.0
        : (tagging.classifierId != null &&
                tagging.classifierId != 'rule_taxonomy'
            ? tagging.confidence
            : decision.confidence);

    return ExpenseTransaction(
      id: uuid.v4(),
      amount: parsed.amount!,
      isDebit: parsed.isDebit ?? true,
      kind: finalKind,
      category: tagging.category,
      merchant: parsed.merchant ?? 'Unknown Merchant',
      channel: parsed.channel,
      source: parsed.raw.source,
      timestamp: parsed.raw.timestamp,
      tags: tagging.tags,
      bankName: parsed.bankName,
      accountLast4: parsed.accountLast4,
      vpa: parsed.vpa,
      referenceId: parsed.referenceId,
      availableBalance: parsed.availableBalance,
      rawSms: parsed.raw.body,
      smsSender: parsed.raw.sender,
      fingerprint: parsed.fingerprint,
      classificationReason: reason,
      classificationConfidence: confidence,
    );
  }
}
