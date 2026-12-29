enum TransactionKind {
  expense,
  income,
  selfTransfer,
  investment,
  refund;

  String get storageValue {
    return switch (this) {
      TransactionKind.expense => 'expense',
      TransactionKind.income => 'income',
      TransactionKind.selfTransfer => 'self_transfer',
      TransactionKind.investment => 'investment',
      TransactionKind.refund => 'refund',
    };
  }

  String get label {
    return switch (this) {
      TransactionKind.expense => 'Expense',
      TransactionKind.income => 'Income',
      TransactionKind.selfTransfer => 'Self Transfer',
      TransactionKind.investment => 'Investment',
      TransactionKind.refund => 'Refund',
    };
  }

  bool get isExcludedFromExpenses =>
      this == TransactionKind.selfTransfer ||
      this == TransactionKind.investment ||
      this == TransactionKind.income;

  static TransactionKind fromStorage(String? value) {
    return switch (value) {
      'income' => TransactionKind.income,
      'self_transfer' => TransactionKind.selfTransfer,
      'investment' => TransactionKind.investment,
      'refund' => TransactionKind.refund,
      _ => TransactionKind.expense,
    };
  }
}

enum PaymentChannel {
  upi,
  creditCard,
  debitCard,
  bankTransfer,
  netBanking,
  atm,
  wallet,
  autoDebit,
  cash,
  other;

  String get storageValue {
    return switch (this) {
      PaymentChannel.upi => 'upi',
      PaymentChannel.creditCard => 'credit_card',
      PaymentChannel.debitCard => 'debit_card',
      PaymentChannel.bankTransfer => 'bank_transfer',
      PaymentChannel.netBanking => 'net_banking',
      PaymentChannel.atm => 'atm',
      PaymentChannel.wallet => 'wallet',
      PaymentChannel.autoDebit => 'auto_debit',
      PaymentChannel.cash => 'cash',
      PaymentChannel.other => 'other',
    };
  }

  String get label {
    return switch (this) {
      PaymentChannel.upi => 'UPI',
      PaymentChannel.creditCard => 'Credit Card',
      PaymentChannel.debitCard => 'Debit Card',
      PaymentChannel.bankTransfer => 'Bank Transfer',
      PaymentChannel.netBanking => 'Net Banking',
      PaymentChannel.atm => 'ATM',
      PaymentChannel.wallet => 'Wallet',
      PaymentChannel.autoDebit => 'Auto-Debit',
      PaymentChannel.cash => 'Cash',
      PaymentChannel.other => 'Other',
    };
  }

  static PaymentChannel fromStorage(String? value) {
    return switch (value) {
      'upi' => PaymentChannel.upi,
      'credit_card' => PaymentChannel.creditCard,
      'debit_card' => PaymentChannel.debitCard,
      'bank_transfer' => PaymentChannel.bankTransfer,
      'net_banking' => PaymentChannel.netBanking,
      'atm' => PaymentChannel.atm,
      'wallet' => PaymentChannel.wallet,
      'auto_debit' => PaymentChannel.autoDebit,
      'cash' => PaymentChannel.cash,
      _ => PaymentChannel.other,
    };
  }
}

enum TransactionSource {
  smsAndroid,
  smsIosShortcut,
  smsPaste,
  manual,
  demo;

  String get storageValue {
    return switch (this) {
      TransactionSource.smsAndroid => 'sms_android',
      TransactionSource.smsIosShortcut => 'sms_ios_shortcut',
      TransactionSource.smsPaste => 'sms_paste',
      TransactionSource.manual => 'manual',
      TransactionSource.demo => 'demo',
    };
  }

  String get label {
    return switch (this) {
      TransactionSource.smsAndroid => 'Android SMS',
      TransactionSource.smsIosShortcut => 'iOS Shortcut',
      TransactionSource.smsPaste => 'SMS Import',
      TransactionSource.manual => 'Manual',
      TransactionSource.demo => 'Demo',
    };
  }

  static TransactionSource fromStorage(String? value) {
    return switch (value) {
      'sms_android' => TransactionSource.smsAndroid,
      'sms_ios_shortcut' => TransactionSource.smsIosShortcut,
      'sms_paste' => TransactionSource.smsPaste,
      'demo' => TransactionSource.demo,
      _ => TransactionSource.manual,
    };
  }
}

enum ExpenseCategory {
  food('Food & Dining', 0xFFEA580C),
  groceries('Groceries', 0xFF16A34A),
  transport('Transport & Fuel', 0xFF2563EB),
  shopping('Shopping', 0xFF9333EA),
  bills('Bills & Utilities', 0xFF0891B2),
  subscriptions('Subscriptions', 0xFFDB2777),
  health('Health & Wellness', 0xFFDC2626),
  travel('Travel & Stay', 0xFF4F46E5),
  housing('Rent & Housing', 0xFF7C3AED),
  entertainment('Entertainment', 0xFFD97706),
  education('Education', 0xFF0D9488),
  personalCare('Personal Care', 0xFFEC4899),
  gifting('Gifting', 0xFFF43F5E),
  income('Income & Salary', 0xFF059669),
  investment('Investments', 0xFF0284C7),
  selfTransfer('Self Transfer', 0xFF64748B),
  uncategorized('Uncategorized', 0xFF94A3B8);

  const ExpenseCategory(this.label, this.colorHex);

  final String label;
  final int colorHex;

  static ExpenseCategory fromStorage(String? value) {
    return ExpenseCategory.values.firstWhere(
      (c) => c.name == value,
      orElse: () => ExpenseCategory.uncategorized,
    );
  }
}

class ExpenseTransaction {
  const ExpenseTransaction({
    required this.id,
    required this.amount,
    required this.isDebit,
    required this.kind,
    required this.category,
    required this.merchant,
    required this.channel,
    required this.source,
    required this.timestamp,
    this.tags = const [],
    this.bankName,
    this.accountLast4,
    this.vpa,
    this.referenceId,
    this.availableBalance,
    this.rawSms,
    this.smsSender,
    this.fingerprint,
    this.notes,
    this.pairedTransactionId,
    this.classificationReason,
    this.classificationConfidence = 1.0,
    this.userOverridden = false,
  });

  final String id;
  final double amount;
  final bool isDebit;
  final TransactionKind kind;
  final ExpenseCategory category;
  final String merchant;
  final PaymentChannel channel;
  final TransactionSource source;
  final DateTime timestamp;
  final List<String> tags;
  final String? bankName;
  final String? accountLast4;
  final String? vpa;
  final String? referenceId;
  final double? availableBalance;
  final String? rawSms;
  final String? smsSender;
  final String? fingerprint;
  final String? notes;
  final String? pairedTransactionId;
  final String? classificationReason;
  final double classificationConfidence;
  final bool userOverridden;

  /// Whether this record counts toward spending totals.
  bool get countsAsExpense => kind == TransactionKind.expense && isDebit;

  /// Whether this record reduces spending totals in net expense calculations.
  bool get countsAsRefund => kind == TransactionKind.refund && !isDebit;

  /// Whether this record is intentionally excluded from expenses (transfers/investments).
  bool get isExcludedTransferOrInvestment =>
      kind == TransactionKind.selfTransfer || kind == TransactionKind.investment;

  String get accountDisplay {
    final parts = <String>[];
    if (bankName != null && bankName!.isNotEmpty) parts.add(bankName!);
    if (accountLast4 != null && accountLast4!.isNotEmpty) {
      parts.add('••$accountLast4');
    }
    return parts.join(' ');
  }

  ExpenseTransaction copyWith({
    String? id,
    double? amount,
    bool? isDebit,
    TransactionKind? kind,
    ExpenseCategory? category,
    String? merchant,
    PaymentChannel? channel,
    TransactionSource? source,
    DateTime? timestamp,
    List<String>? tags,
    String? bankName,
    String? accountLast4,
    String? vpa,
    String? referenceId,
    double? availableBalance,
    String? rawSms,
    String? smsSender,
    String? fingerprint,
    String? notes,
    String? pairedTransactionId,
    bool clearPairedTransactionId = false,
    String? classificationReason,
    double? classificationConfidence,
    bool? userOverridden,
  }) {
    return ExpenseTransaction(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      isDebit: isDebit ?? this.isDebit,
      kind: kind ?? this.kind,
      category: category ?? this.category,
      merchant: merchant ?? this.merchant,
      channel: channel ?? this.channel,
      source: source ?? this.source,
      timestamp: timestamp ?? this.timestamp,
      tags: tags ?? this.tags,
      bankName: bankName ?? this.bankName,
      accountLast4: accountLast4 ?? this.accountLast4,
      vpa: vpa ?? this.vpa,
      referenceId: referenceId ?? this.referenceId,
      availableBalance: availableBalance ?? this.availableBalance,
      rawSms: rawSms ?? this.rawSms,
      smsSender: smsSender ?? this.smsSender,
      fingerprint: fingerprint ?? this.fingerprint,
      notes: notes ?? this.notes,
      pairedTransactionId: clearPairedTransactionId
          ? null
          : (pairedTransactionId ?? this.pairedTransactionId),
      classificationReason: classificationReason ?? this.classificationReason,
      classificationConfidence:
          classificationConfidence ?? this.classificationConfidence,
      userOverridden: userOverridden ?? this.userOverridden,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'amount': amount,
      'is_debit': isDebit ? 1 : 0,
      'kind': kind.storageValue,
      'category': category.name,
      'merchant': merchant,
      'channel': channel.storageValue,
      'source': source.storageValue,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'tags': tags.join(','),
      'bank_name': bankName,
      'account_last4': accountLast4,
      'vpa': vpa,
      'reference_id': referenceId,
      'available_balance': availableBalance,
      'raw_sms': rawSms,
      'sms_sender': smsSender,
      'fingerprint': fingerprint,
      'notes': notes,
      'paired_transaction_id': pairedTransactionId,
      'classification_reason': classificationReason,
      'classification_confidence': classificationConfidence,
      'user_overridden': userOverridden ? 1 : 0,
    };
  }

  factory ExpenseTransaction.fromMap(Map<String, Object?> map) {
    final rawTags = (map['tags'] as String?) ?? '';
    return ExpenseTransaction(
      id: map['id']! as String,
      amount: (map['amount']! as num).toDouble(),
      isDebit: (map['is_debit'] as int? ?? 1) == 1,
      kind: TransactionKind.fromStorage(map['kind'] as String?),
      category: ExpenseCategory.fromStorage(map['category'] as String?),
      merchant: (map['merchant'] as String?) ?? 'Unknown',
      channel: PaymentChannel.fromStorage(map['channel'] as String?),
      source: TransactionSource.fromStorage(map['source'] as String?),
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp']! as int),
      tags: rawTags
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(),
      bankName: map['bank_name'] as String?,
      accountLast4: map['account_last4'] as String?,
      vpa: map['vpa'] as String?,
      referenceId: map['reference_id'] as String?,
      availableBalance: (map['available_balance'] as num?)?.toDouble(),
      rawSms: map['raw_sms'] as String?,
      smsSender: map['sms_sender'] as String?,
      fingerprint: map['fingerprint'] as String?,
      notes: map['notes'] as String?,
      pairedTransactionId: map['paired_transaction_id'] as String?,
      classificationReason: map['classification_reason'] as String?,
      classificationConfidence:
          (map['classification_confidence'] as num?)?.toDouble() ?? 1.0,
      userOverridden: (map['user_overridden'] as int? ?? 0) == 1,
    );
  }
}
