import '../models/raw_sms.dart';
import '../models/transaction.dart';
import '../models/user_account.dart';

/// Detects whether a transaction is:
/// 1. An investment (SIP, mutual fund, Zerodha, Groww, FD, PPF, NPS, etc.)
/// 2. A self-transfer (between own bank accounts or credit card bill payments)
/// 3. A normal expense, income, or refund
///
/// Also supports counterpart debit/credit pair matching across the user's
/// accounts so both legs of a bank transfer are linked and excluded.
class TransferInvestmentDetector {
  const TransferInvestmentDetector();

  static final RegExp _investmentPlatformPattern = RegExp(
    r'\b(zerodha|groww|upstox|angel\s*one|angel\s*broking|kuvera|coin\s*by\s*zerodha|paytm\s*money|et\s*money|indmoney|smallcase|scripbox|mfcentral|cams|kfintech|iccl|indian\s*clearing|nse\s*clearing|bse\s*star|bse\s*mf|cdsl|nsdl|ach\s*mf|nippon\s*india\s*mf|hdfc\s*mf|icici\s*pru\s*mf|sbi\s*mf|axis\s*mf|ppfas|parag\s*parikh|mirae\s*asset|motilal\s*oswal|quant\s*mf|navi\s*mf|dsp\s*mf|kotak\s*mf|fi\s*jump|jar\s*app|gullak)\b',
    caseSensitive: false,
  );

  static final RegExp _investmentKeywordPattern = RegExp(
    r'\b(sip\s*(?:installment|debit|order|of)?|mutual\s*fund|nav\s*of|units\s*allotted|folio\s*no|demat|equity|etf|sovereign\s*gold|sgb|digital\s*gold|ppf|epf|vpf|nps\s*(?:tier|contribution)?|fixed\s*deposit|fd\s*(?:created|opened|booked)|recurring\s*deposit|rd\s*(?:installment|debit)|term\s*deposit|g-?sec|treasury\s*bill|bonds?|stock\s*purchase|elss|liquiloans|wint\s*wealth)\b',
    caseSensitive: false,
  );

  static final RegExp _explicitSelfTransferPattern = RegExp(
    r'\b(self\s*transfer|own\s*account|linked\s*account|between\s*own|internal\s*transfer|trf\s*to\s*self|to\s*self)\b',
    caseSensitive: false,
  );

  static final RegExp _ccBillPaymentPattern = RegExp(
    r'\b(credit\s*card\s*(?:bill|payment|pymt)|cc\s*(?:bill|payment|pymt)|card\s*payment\s*received|autopay\s*cc|billdesk\s*cc|cred\.club|cred\s*club|cheq\s*pay|pay\s*credit\s*card|hdfc\s*cc\s*pay|icici\s*cc\s*pay|axis\s*cc\s*pay|sbi\s*card\s*pay)\b',
    caseSensitive: false,
  );

  static final RegExp _salaryOrIncomePattern = RegExp(
    r'\b(salary|payroll|dividend|interest\s*credited|int\.?\s*pd|bonus\s*credited|stipend|reimbursement)\b',
    caseSensitive: false,
  );

  ClassificationDecision classifyParsed(
    ParsedSmsResult parsed, {
    required List<UserAccount> userAccounts,
  }) {
    final body = parsed.raw.body;
    final merchant = (parsed.merchant ?? '').toLowerCase();
    final vpa = (parsed.vpa ?? '').toLowerCase();
    final combined = '$body $merchant $vpa';

    // 1. Investment detection (checked early so brokers/SIPs never count as expenses).
    final invPlatform = _investmentPlatformPattern.firstMatch(combined);
    final invKeyword = _investmentKeywordPattern.firstMatch(combined);
    if (invPlatform != null || invKeyword != null) {
      final matched = invPlatform?.group(0) ?? invKeyword!.group(0)!;
      final isFdOrRd = RegExp(r'\b(fd|fixed\s*deposit|rd|recurring\s*deposit|ppf|nps)\b', caseSensitive: false)
          .hasMatch(combined);
      return ClassificationDecision(
        kind: TransactionKind.investment,
        suggestedCategory: ExpenseCategory.investment,
        reason: 'Detected investment pattern ("$matched") — excluded from expenses',
        confidence: invPlatform != null ? 0.96 : 0.88,
        extraTags: [
          'investment',
          if (isFdOrRd) 'deposit',
          if (combined.toLowerCase().contains('sip')) 'sip',
          if (combined.toLowerCase().contains('mutual fund') ||
              combined.toLowerCase().contains('iccl'))
            'mutual-fund',
        ],
      );
    }

    // 2. Credit card bill payment detection (avoids double counting CC spends + bill payment).
    if (parsed.isCreditCardBillHint || _ccBillPaymentPattern.hasMatch(combined)) {
      return const ClassificationDecision(
        kind: TransactionKind.selfTransfer,
        suggestedCategory: ExpenseCategory.selfTransfer,
        reason: 'Credit card bill payment — excluded to avoid double-counting',
        confidence: 0.95,
        extraTags: ['cc-bill', 'self-transfer'],
      );
    }

    // 3. Explicit self-transfer keywords.
    if (_explicitSelfTransferPattern.hasMatch(combined)) {
      return const ClassificationDecision(
        kind: TransactionKind.selfTransfer,
        suggestedCategory: ExpenseCategory.selfTransfer,
        reason: 'SMS indicates transfer to own/linked account',
        confidence: 0.94,
        extraTags: ['self-transfer'],
      );
    }

    // 4. Match counterparty against user's configured own accounts, VPAs, or name aliases.
    final ownMatch = _matchOwnAccountCounterparty(
      parsed: parsed,
      userAccounts: userAccounts,
    );
    if (ownMatch != null) {
      return ClassificationDecision(
        kind: TransactionKind.selfTransfer,
        suggestedCategory: ExpenseCategory.selfTransfer,
        reason: ownMatch,
        confidence: 0.92,
        extraTags: const ['self-transfer', 'own-account'],
      );
    }

    // 5. Credits: refund vs income.
    if (!(parsed.isDebit ?? true)) {
      if (parsed.isRefundHint) {
        return const ClassificationDecision(
          kind: TransactionKind.refund,
          suggestedCategory: null,
          reason: 'Detected refund/reversal credit',
          confidence: 0.90,
          extraTags: ['refund'],
        );
      }
      if (_salaryOrIncomePattern.hasMatch(combined)) {
        return const ClassificationDecision(
          kind: TransactionKind.income,
          suggestedCategory: ExpenseCategory.income,
          reason: 'Detected salary / income credit',
          confidence: 0.92,
          extraTags: ['income'],
        );
      }
      return const ClassificationDecision(
        kind: TransactionKind.income,
        suggestedCategory: ExpenseCategory.income,
        reason: 'Incoming credit transaction',
        confidence: 0.75,
        extraTags: ['credit'],
      );
    }

    // 6. Standard outgoing expense.
    return const ClassificationDecision(
      kind: TransactionKind.expense,
      suggestedCategory: null,
      reason: 'Outgoing spend',
      confidence: 0.85,
    );
  }

  /// Checks if the SMS transfers money *to* one of the user's other saved
  /// accounts (different from the source account sending the SMS).
  String? _matchOwnAccountCounterparty({
    required ParsedSmsResult parsed,
    required List<UserAccount> userAccounts,
  }) {
    if (userAccounts.isEmpty) return null;
    final bodyLower = parsed.raw.body.toLowerCase();
    final merchantLower = (parsed.merchant ?? '').toLowerCase();
    final vpaLower = (parsed.vpa ?? '').toLowerCase();

    for (final account in userAccounts) {
      final isSameSourceLast4 = account.last4 != null &&
          account.last4!.isNotEmpty &&
          account.last4 == parsed.accountLast4;

      // Match destination UPI VPA.
      if (account.upiVpa != null && account.upiVpa!.isNotEmpty) {
        final acctVpa = account.upiVpa!.toLowerCase();
        if (vpaLower == acctVpa || bodyLower.contains(acctVpa)) {
          return 'Transferred to your saved UPI ID (${account.upiVpa})';
        }
      }

      // Match destination account last 4 digits (must differ from source account).
      if (account.last4 != null && account.last4!.isNotEmpty && !isSameSourceLast4) {
        final last4 = RegExp.escape(account.last4!);
        final toAccountPattern = RegExp(
          '(?:to|into|trf\\s*to|credited\\s*to|beneficiary)[^.;]{0,36}\\b[xX\\*]*$last4\\b',
          caseSensitive: false,
        );
        if (toAccountPattern.hasMatch(bodyLower)) {
          return 'Matched your own account ${account.label} (••${account.last4})';
        }
      }

      // Match holder name alias in merchant/beneficiary for transfers.
      if (parsed.channel == PaymentChannel.upi ||
          parsed.channel == PaymentChannel.bankTransfer ||
          parsed.channel == PaymentChannel.netBanking) {
        for (final alias in account.holderAliases) {
          final norm = alias.trim().toLowerCase();
          if (norm.length >= 4 &&
              (merchantLower.contains(norm) ||
                  RegExp('\\b(?:to|from)\\s+[^.;]{0,20}${RegExp.escape(norm)}',
                          caseSensitive: false)
                      .hasMatch(bodyLower))) {
            return 'Beneficiary matches your alias "$alias"';
          }
        }
      }
    }
    return null;
  }

  /// Cross-references debits and credits to detect internal transfers between
  /// two different accounts of the user within [window] (default 48 hours).
  ///
  /// Returns an updated list where newly matched pairs are linked via
  /// `pairedTransactionId` and marked as [TransactionKind.selfTransfer].
  List<ExpenseTransaction> pairSelfTransfers(
    List<ExpenseTransaction> transactions, {
    Duration window = const Duration(hours: 48),
  }) {
    final mutable = List<ExpenseTransaction>.from(transactions);
    final usedIndices = <int>{};

    for (var i = 0; i < mutable.length; i++) {
      final a = mutable[i];
      if (usedIndices.contains(i)) continue;
      if (a.userOverridden) continue;
      if (!a.isDebit) continue;
      if (a.kind == TransactionKind.investment) continue;
      if (a.pairedTransactionId != null) continue;
      if (!_isTransferEligibleChannel(a.channel)) continue;

      int? bestMatchIdx;
      Duration? bestDiff;

      for (var j = 0; j < mutable.length; j++) {
        if (i == j || usedIndices.contains(j)) continue;
        final b = mutable[j];
        if (b.userOverridden) continue;
        if (b.isDebit) continue; // need opposite direction
        if (b.kind == TransactionKind.investment ||
            b.kind == TransactionKind.refund) {
          continue;
        }
        if (b.pairedTransactionId != null) continue;
        if (!_isTransferEligibleChannel(b.channel)) continue;

        // Exact amount match (within ₹0.01).
        if ((a.amount - b.amount).abs() > 0.01) continue;

        // Must be within time window.
        final diff = a.timestamp.difference(b.timestamp).abs();
        if (diff > window) continue;

        // Must appear to be different accounts/banks (avoid matching accidental
        // same-account refund reversals when neither mentions another bank).
        final hasDistinctLast4 = a.accountLast4 != null &&
            b.accountLast4 != null &&
            a.accountLast4 != b.accountLast4;
        final hasDistinctBank = a.bankName != null &&
            b.bankName != null &&
            a.bankName!.toLowerCase() != b.bankName!.toLowerCase();
        final sameUtr = a.referenceId != null &&
            b.referenceId != null &&
            a.referenceId!.toUpperCase() == b.referenceId!.toUpperCase();

        if (!hasDistinctLast4 && !hasDistinctBank && !sameUtr) {
          continue;
        }

        if (bestDiff == null || diff < bestDiff) {
          bestDiff = diff;
          bestMatchIdx = j;
        }
      }

      if (bestMatchIdx != null) {
        final b = mutable[bestMatchIdx];
        final diffMinutes = bestDiff!.inMinutes;
        final timing = diffMinutes < 60
            ? '${diffMinutes == 0 ? 1 : diffMinutes}m'
            : '${bestDiff.inHours}h';

        final mergedTagsA = {...a.tags, 'self-transfer', 'auto-paired'}.toList();
        final mergedTagsB = {...b.tags, 'self-transfer', 'auto-paired'}.toList();

        mutable[i] = a.copyWith(
          kind: TransactionKind.selfTransfer,
          category: ExpenseCategory.selfTransfer,
          pairedTransactionId: b.id,
          tags: mergedTagsA,
          classificationReason:
              'Paired with matching credit in ${b.accountDisplay.isEmpty ? "another account" : b.accountDisplay} within $timing',
          classificationConfidence: 0.96,
        );
        mutable[bestMatchIdx] = b.copyWith(
          kind: TransactionKind.selfTransfer,
          category: ExpenseCategory.selfTransfer,
          pairedTransactionId: a.id,
          tags: mergedTagsB,
          classificationReason:
              'Paired with matching debit from ${a.accountDisplay.isEmpty ? "another account" : a.accountDisplay} within $timing',
          classificationConfidence: 0.96,
        );
        usedIndices.add(i);
        usedIndices.add(bestMatchIdx);
      }
    }

    return mutable;
  }

  bool _isTransferEligibleChannel(PaymentChannel channel) {
    return channel == PaymentChannel.upi ||
        channel == PaymentChannel.bankTransfer ||
        channel == PaymentChannel.netBanking ||
        channel == PaymentChannel.creditCard ||
        channel == PaymentChannel.other;
  }
}
