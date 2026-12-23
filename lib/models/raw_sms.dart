import 'transaction.dart';

class RawSmsMessage {
  const RawSmsMessage({
    required this.sender,
    required this.body,
    required this.timestamp,
    this.source = TransactionSource.smsPaste,
  });

  final String sender;
  final String body;
  final DateTime timestamp;
  final TransactionSource source;
}

class ParsedSmsResult {
  const ParsedSmsResult._({
    required this.isTransaction,
    required this.raw,
    this.skipReason,
    this.amount,
    this.isDebit,
    this.channel = PaymentChannel.other,
    this.merchant,
    this.vpa,
    this.accountLast4,
    this.bankName,
    this.referenceId,
    this.availableBalance,
    this.fingerprint,
    this.confidence = 0.0,
    this.isCreditCardBillHint = false,
    this.isRefundHint = false,
  });

  factory ParsedSmsResult.skipped({
    required RawSmsMessage raw,
    required String reason,
  }) {
    return ParsedSmsResult._(
      isTransaction: false,
      raw: raw,
      skipReason: reason,
    );
  }

  factory ParsedSmsResult.transaction({
    required RawSmsMessage raw,
    required double amount,
    required bool isDebit,
    required PaymentChannel channel,
    required String merchant,
    required String fingerprint,
    String? vpa,
    String? accountLast4,
    String? bankName,
    String? referenceId,
    double? availableBalance,
    double confidence = 0.85,
    bool isCreditCardBillHint = false,
    bool isRefundHint = false,
  }) {
    return ParsedSmsResult._(
      isTransaction: true,
      raw: raw,
      amount: amount,
      isDebit: isDebit,
      channel: channel,
      merchant: merchant,
      vpa: vpa,
      accountLast4: accountLast4,
      bankName: bankName,
      referenceId: referenceId,
      availableBalance: availableBalance,
      fingerprint: fingerprint,
      confidence: confidence,
      isCreditCardBillHint: isCreditCardBillHint,
      isRefundHint: isRefundHint,
    );
  }

  final bool isTransaction;
  final RawSmsMessage raw;
  final String? skipReason;
  final double? amount;
  final bool? isDebit;
  final PaymentChannel channel;
  final String? merchant;
  final String? vpa;
  final String? accountLast4;
  final String? bankName;
  final String? referenceId;
  final double? availableBalance;
  final String? fingerprint;
  final double confidence;
  final bool isCreditCardBillHint;
  final bool isRefundHint;
}

class ClassificationDecision {
  const ClassificationDecision({
    required this.kind,
    required this.suggestedCategory,
    required this.reason,
    required this.confidence,
    this.extraTags = const [],
  });

  final TransactionKind kind;
  final ExpenseCategory? suggestedCategory;
  final String reason;
  final double confidence;
  final List<String> extraTags;
}

class ImportPreviewItem {
  const ImportPreviewItem({
    required this.raw,
    required this.parsed,
    this.transaction,
    this.isDuplicate = false,
  });

  final RawSmsMessage raw;
  final ParsedSmsResult parsed;
  final ExpenseTransaction? transaction;
  final bool isDuplicate;
}
