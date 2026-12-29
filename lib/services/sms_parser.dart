import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/raw_sms.dart';
import '../models/transaction.dart';

/// Parses raw Indian bank, credit card, and UPI SMS messages into structured
/// financial transactions while filtering out OTPs, promos, reminders, and
/// non-settlement alerts.
class SmsParser {
  const SmsParser();

  static final RegExp _otpOrAuthPattern = RegExp(
    r'\b(otp|one[\s-]?time[\s-]?password|verification\s*code|auth\s*code|login\s*code|cvv|mpin|tpin|upi\s*pin|secret\s*code|do\s*not\s*share)\b',
    caseSensitive: false,
  );

  static final RegExp _traiPromoSenderPattern = RegExp(
    r'-[pP]$',
  );

  static final RegExp _hardPromoPattern = RegExp(
    r'\b(pre[\s-]?approved|instant\s*(?:personal\s*)?loan|loan\s*(?:offer|approved|of\s*up\s*to|up\s*to|in\s*\d+\s*min)|get\s+(?:a\s+|an\s+|instant\s+|quick\s+)?(?:personal\s+|home\s+|business\s+|gold\s+|car\s+)?loan|avail\s*(?:now|loan|offer|your|up\s*to|instant)|eligible\s*(?:for|to\s*get)|qualify\s*for|sanctioned\s*up\s*to|disburs(?:al|ed\s*in\s*\d+)|credit\s*limit\s*(?:increase|enhancement|upgrade|offer)|upgrade\s*your\s*card|no[\s-]?cost\s*emi|zero\s*(?:processing\s*fee|down\s*payment|foreclosure|interest)|processing\s*fee|interest\s*(?:rate|@|starts?|starting)|p\.?\s*a\.?|tenure\s*up\s*to|emi\s*(?:starts?|starting|as\s*low\s*as|only)|apply\s*(?:now|here|online|today|in\s*\d+)|flat\s*\d+%\s*off|up\s*to\s*\d+%\s*off|flat\s*(?:inr|rs\.?|₹)\s*[\d,]+\s*off|(?:get|win|earn|save|grab|enjoy)\s+(?:up\s*to\s+|flat\s+)?(?:inr|rs\.?|₹)|worth\s*(?:inr|rs\.?|₹)|starting\s*(?:at|from)\s*(?:inr|rs\.?|₹)|just\s*(?:at|for)\s*(?:inr|rs\.?|₹)|only\s*(?:at\s+)?(?:inr|rs\.?|₹)|free\s*(?:gift|voucher|trial|membership|delivery)|special\s*offer|exclusive\s*(?:offer|deal)|limited\s*(?:time|period)|hurry|last\s*(?:day|chance)|valid\s*(?:till|until|upto|up\s*to)|offer\s*expires|don.?t\s*miss|miss\s*out|congratulations|congrats|you\s*have\s*won|lucky\s*(?:winner|draw)|unlock\s*now|claim\s*(?:now|your)|redeem\s*(?:now|your)|use\s*code|promo\s*code|coupon\s*code|cashback\s*offer|voucher\s*worth|discount\s*(?:of|up\s*to)|t&c\s*apply|t\s*&\s*c|terms\s*(?:and|&)\s*conditions|click\s*here|tap\s*here|download\s*(?:the\s*)?app|know\s*more|opt[\s-]?out|unsubscribe|to\s*stop\s*sms|credited\s*in\s*\d+\s*(?:min|sec|hr|hour)|get\s+.{0,24}\bcredited\b|reward\s*points?\s*(?:worth|expiring|ready))\b',
    caseSensitive: false,
  );

  static final RegExp _softPromoPattern = RegExp(
    r'\b(loan|offer|discount|voucher|coupon|borrow|credit\s*line|overdraft|shop\s*now|buy\s*now|book\s*now|order\s*now|recharge\s*now|explore\s*now|check\s*eligibility|exciting\s*rewards|mega\s*sale|festive\s*sale|big\s*sale|cashback\s*up\s*to|flat\s*cashback)\b',
    caseSensitive: false,
  );

  static final RegExp _urlPattern = RegExp(
    r'(?:https?:\/\/|www\.|bit\.ly\/|tinyurl\.com\/|rb\.gy\/|cutt\.ly\/|goo\.gl\/|amzn\.to\/|t\.co\/|wa\.me\/)',
    caseSensitive: false,
  );

  static final RegExp _settlementContextPattern = RegExp(
    r'(\b(?:a\/c|acct|account|card|xx+\d{3,4}|ending(?:\s*with|\s*in)?|upi|imps|neft|rtgs|pos|atm|nach|ecs|auto[\s-]?debit|si\s*debit|wallet|utr|rrn|ref(?:\s*no\.?|\s*id|\.?)|txn(?:\s*id|\s*no\.?)|avl\.?\s*bal|available\s*(?:bal|limit)|salary|payroll|dividend|fixed\s*deposit|recurring\s*deposit|term\s*deposit|\bfd\b|\brd\b|\bsip\b)\b|\*[xX\*]*\d{3,4}\b)',
    caseSensitive: false,
  );

  static final RegExp _strongSettlementProofPattern = RegExp(
    r'(?:a\/c|acct|account|card)\s*(?:no\.?|number|ending(?:\s*with|\s*in)?)?\s*[xX\*]*\d{3,4}\b|\b(?:utr|rrn|ref(?:\s*no\.?|\s*id))\s*[:#\-]?\s*[A-Za-z0-9]{6,22}\b|\b(?:avl\.?\s*bal|avbl\.?\s*bal|available\s*(?:balance|limit))\b',
    caseSensitive: false,
  );

  static final RegExp _failedPattern = RegExp(
    r'\b(declined|failed|unsuccessful|rejected|could\s*not\s*be\s*processed|insufficient\s*(?:funds|balance)|transaction\s*reversed\s*due\s*to\s*failure|blocked\s*due\s*to)\b',
    caseSensitive: false,
  );

  static final RegExp _reminderOnlyPattern = RegExp(
    r'\b(is\s*due\s*on|due\s*date|bill\s*generated|statement\s*generated|minimum\s*amount\s*due|total\s*amount\s*due|reminder|please\s*pay\s*by|will\s*be\s*debited|scheduled\s*for|upcoming\s*auto[\s-]?debit|e-?mandate\s*registered|mandate\s*created|request\s*received|collect\s*request)\b',
    caseSensitive: false,
  );

  static final RegExp _amountPattern = RegExp(
    r'(?:(?:inr|rs\.?|₹|rupees)\s*[:\-]?\s*)([\d,]+(?:\.\d{1,2})?)|([\d,]+(?:\.\d{1,2})?)\s*(?:inr|rs\.?|₹)',
    caseSensitive: false,
  );

  static final RegExp _debitKeywordPattern = RegExp(
    r'\b(debited|spent|paid|withdrawn|sent|deducted|charged|purchase(?:d)?|transferred\s*to|auto[\s-]?debited|pos\s*txn|txn\s*of|used\s*at|dr\.?\s*from|is\s*debited|invested|(?:fd|rd|fixed\s*deposit|recurring\s*deposit|term\s*deposit)\s+(?:of\s+(?:inr|rs\.?|₹)\s*[\d,]+(?:\.\d{1,2})?\s+)?(?:has\s*been\s*)?(?:created|booked|opened))\b',
    caseSensitive: false,
  );

  static final RegExp _creditKeywordPattern = RegExp(
    r'\b(credited|received|deposited|refund(?:ed)?|reversed|cashback\s*of|salary\s*credited|cr\.?\s*to|added\s*to|transferred\s*from)\b',
    caseSensitive: false,
  );

  static final RegExp _refundPattern = RegExp(
    r'\b(refund(?:ed)?|reversal|reversed|chargeback|cashback)\b',
    caseSensitive: false,
  );

  static final RegExp _balanceOnlyPattern = RegExp(
    r'\b(available\s*balance|avl\.?\s*bal|current\s*balance|closing\s*balance)\b',
    caseSensitive: false,
  );

  static final RegExp _balanceExtractPattern = RegExp(
    r'(?:avl\.?\s*bal(?:ance)?|avbl\.?\s*bal(?:ance)?|available\s*(?:bal(?:ance)?|limit)|bal(?:ance)?)\s*(?:is|:|-)?\s*(?:inr|rs\.?|₹)?\s*([\d,]+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _accountLast4Pattern = RegExp(
    r'(?:a\/c|acct|account|card|xx+|ending(?:\s*with|\s*in)?|\*{2,})\s*(?:no\.?|number|ending(?:\s*with|\s*in)?)?\s*[xX\*]*(\d{3,4})\b',
    caseSensitive: false,
  );

  static final RegExp _vpaPattern = RegExp(
    r'\b([a-zA-Z0-9._\-]{2,}@[a-zA-Z][a-zA-Z0-9]{1,20})\b',
  );

  static final RegExp _refPattern = RegExp(
    r'(?:utr|ref(?:\s*no\.?|\s*id|\.?)|rrn|txn(?:\s*id|\s*no\.?)|upi\s*ref(?:\s*no\.?)?|imps\s*ref|neft\s*ref)\s*[:#\-]?\s*([A-Za-z0-9]{6,22})',
    caseSensitive: false,
  );

  static final RegExp _ccBillPaymentHintPattern = RegExp(
    r'\b(credit\s*card\s*(?:bill|payment|pymt)|cc\s*(?:bill|payment|pymt)|card\s*payment\s*received|payment\s*received\s*(?:for|towards)\s*(?:your\s*)?(?:credit\s*)?card|autopay\s*cc|cred\s*club|cheq)\b',
    caseSensitive: false,
  );

  static final Map<String, String> _bankHints = {
    'hdfc': 'HDFC',
    'icici': 'ICICI',
    'sbi': 'SBI',
    'axis': 'Axis',
    'kotak': 'Kotak',
    'idfc': 'IDFC First',
    'indusind': 'IndusInd',
    'yesbk': 'Yes Bank',
    'yes bank': 'Yes Bank',
    'pnb': 'PNB',
    'bob': 'Bank of Baroda',
    'baroda': 'Bank of Baroda',
    'canara': 'Canara',
    'cnrb': 'Canara',
    'federal': 'Federal Bank',
    'fedbnk': 'Federal Bank',
    'hsbc': 'HSBC',
    'citi': 'Citi',
    'amex': 'Amex',
    'rbl': 'RBL',
    'aubank': 'AU Bank',
    'onecard': 'OneCard',
    'slice': 'Slice',
    'jupiter': 'Jupiter',
    'fi money': 'Fi',
    'paytm': 'Paytm',
    'phonepe': 'PhonePe',
    'gpay': 'Google Pay',
    'amazonpay': 'Amazon Pay',
    'cred': 'CRED',
    'scb': 'Standard Chartered',
  };

  ParsedSmsResult parse(RawSmsMessage raw) {
    final body = raw.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (body.length < 12) {
      return ParsedSmsResult.skipped(raw: raw, reason: 'Message too short');
    }

    // 0. India TRAI DLT headers ending in "-P" are strictly promotional SMS.
    if (_traiPromoSenderPattern.hasMatch(raw.sender.trim())) {
      return ParsedSmsResult.skipped(
        raw: raw,
        reason: 'Promotional sender (-P)',
      );
    }

    // 1. Exclude OTP, hard promo/loan offers, failed, and reminder-only messages.
    if (_otpOrAuthPattern.hasMatch(body) &&
        !RegExp(r'\b(debited|spent|credited|paid)\b', caseSensitive: false)
            .hasMatch(body)) {
      return ParsedSmsResult.skipped(raw: raw, reason: 'OTP / verification code');
    }
    if (_failedPattern.hasMatch(body)) {
      return ParsedSmsResult.skipped(raw: raw, reason: 'Failed or declined txn');
    }

    // Always reject unambiguous marketing/loan/offer messages, even when they
    // contain amounts or verbs like "credited" / "sent" / "paid".
    if (_hardPromoPattern.hasMatch(body)) {
      return ParsedSmsResult.skipped(raw: raw, reason: 'Promotional / loan offer');
    }

    final hasDebit = _debitKeywordPattern.hasMatch(body);
    final hasCredit = _creditKeywordPattern.hasMatch(body);
    final isCcBillPayment = _ccBillPaymentHintPattern.hasMatch(body);
    final hasSettlementContext = _settlementContextPattern.hasMatch(body);
    final hasStrongProof = _strongSettlementProofPattern.hasMatch(body);

    // Reject soft promo/loan messages unless they carry concrete bank settlement proof
    // (e.g. a real Home Loan EMI debit with A/c XX1234 or Ref/UTR).
    if (_softPromoPattern.hasMatch(body) &&
        !(hasDebit && hasStrongProof) &&
        !(hasCredit && hasStrongProof)) {
      return ParsedSmsResult.skipped(raw: raw, reason: 'Promotional / loan offer');
    }

    if (_reminderOnlyPattern.hasMatch(body) && !hasDebit && !hasCredit) {
      return ParsedSmsResult.skipped(
        raw: raw,
        reason: 'Bill reminder or mandate notice',
      );
    }
    if (!hasDebit && !hasCredit) {
      if (_balanceOnlyPattern.hasMatch(body)) {
        return ParsedSmsResult.skipped(raw: raw, reason: 'Balance-only alert');
      }
      return ParsedSmsResult.skipped(
        raw: raw,
        reason: 'No debit/credit action detected',
      );
    }

    // Reject messages with marketing URLs when they lack real settlement proof.
    if (_urlPattern.hasMatch(body) && !hasStrongProof) {
      return ParsedSmsResult.skipped(
        raw: raw,
        reason: 'Promotional link without transaction proof',
      );
    }

    // Reject suspicious debit/credit alerts lacking any account, card, rail, ref, or balance context.
    if (!hasSettlementContext) {
      return ParsedSmsResult.skipped(
        raw: raw,
        reason: 'No account/card/UPI context (likely promo)',
      );
    }

    // Prevent "will be debited on..." future reminders even if debit word matched.
    if (RegExp(
      r'\b(will\s*be\s*(?:debited|charged|deducted|auto[\s-]?debited)|to\s*be\s*debited|scheduled\s*to\s*debit)\b',
      caseSensitive: false,
    ).hasMatch(body)) {
      return ParsedSmsResult.skipped(
        raw: raw,
        reason: 'Upcoming debit reminder',
      );
    }

    // 2. Extract amount (ignoring any balance figures).
    final amount = _extractPrimaryAmount(body);
    if (amount == null || amount <= 0) {
      return ParsedSmsResult.skipped(raw: raw, reason: 'Could not extract amount');
    }

    // 3. Determine direction (debit vs credit).
    final isDebit = _resolveIsDebit(body, hasDebit: hasDebit, hasCredit: hasCredit);
    final isRefundHint = !isDebit && _refundPattern.hasMatch(body);

    // 4. Extract metadata.
    final bankName = _detectBank(raw.sender, body);
    final channel = _detectChannel(body, raw.sender);
    final vpa = _extractVpa(body);
    final accountLast4 = _extractAccountLast4(body);
    final referenceId = _extractReferenceId(body);
    final availableBalance = _extractAvailableBalance(body);
    final merchant = _extractMerchant(body, vpa: vpa, isDebit: isDebit);
    final parsedTimestamp = _extractDateFromBody(body) ?? raw.timestamp;

    final adjustedRaw = RawSmsMessage(
      sender: raw.sender,
      body: raw.body,
      timestamp: parsedTimestamp,
      source: raw.source,
    );

    final fingerprint = computeFingerprint(
      sender: raw.sender,
      body: body,
      amount: amount,
      isDebit: isDebit,
      referenceId: referenceId,
      timestamp: parsedTimestamp,
    );

    double confidence = 0.72;
    if (bankName != null) confidence += 0.10;
    if (referenceId != null) confidence += 0.08;
    if (accountLast4 != null) confidence += 0.05;
    if (merchant != 'Unknown Merchant') confidence += 0.05;
    confidence = confidence.clamp(0.0, 0.99);

    return ParsedSmsResult.transaction(
      raw: adjustedRaw,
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
      isCreditCardBillHint: isCcBillPayment,
      isRefundHint: isRefundHint,
    );
  }

  /// Splits bulk pasted SMS text into individual message blocks and parses each.
  List<ParsedSmsResult> parseBulk(
    String text, {
    TransactionSource source = TransactionSource.smsPaste,
    DateTime? fallbackTime,
  }) {
    final now = fallbackTime ?? DateTime.now();
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const [];

    // Split by blank lines or separator lines (---).
    final chunks = trimmed
        .split(RegExp(r'(?:\r?\n\s*){2,}|^\s*-{3,}\s*$', multiLine: true))
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();

    final results = <ParsedSmsResult>[];
    for (final chunk in chunks) {
      String sender = 'IMPORT';
      String body = chunk;
      final senderLineMatch = RegExp(
        r'^([A-Z]{2}-[A-Z0-9]{4,12}|[A-Z0-9]{4,12})\s*[:\-]\s*(.+)$',
      ).firstMatch(chunk);
      if (senderLineMatch != null) {
        sender = senderLineMatch.group(1)!;
        body = senderLineMatch.group(2)!;
      }
      results.add(
        parse(
          RawSmsMessage(
            sender: sender,
            body: body,
            timestamp: now,
            source: source,
          ),
        ),
      );
    }
    return results;
  }

  double? _extractPrimaryAmount(String body) {
    final matches = _amountPattern.allMatches(body).toList();
    if (matches.isEmpty) return null;

    // Prefer the first currency match that does NOT immediately follow "bal"/"limit".
    for (final match in matches) {
      final prefixStart = (match.start - 20).clamp(0, body.length);
      final prefix = body.substring(prefixStart, match.start).toLowerCase();
      if (RegExp(r'(bal|balance|limit|avl|avbl|min\s*due|total\s*due)\s*[:\-]?\s*$')
          .hasMatch(prefix)) {
        continue;
      }
      final rawNumber = (match.group(1) ?? match.group(2) ?? '').replaceAll(',', '');
      final parsed = double.tryParse(rawNumber);
      if (parsed != null && parsed > 0) return parsed;
    }

    // Fallback to first match.
    final fallback = (matches.first.group(1) ?? matches.first.group(2) ?? '')
        .replaceAll(',', '');
    return double.tryParse(fallback);
  }

  bool _resolveIsDebit(
    String body, {
    required bool hasDebit,
    required bool hasCredit,
  }) {
    if (hasDebit && !hasCredit) return true;
    if (hasCredit && !hasDebit) return false;

    // Both keywords appear (e.g., "debited from A/c XX1234 and credited to merchant VPA"):
    // pick the action that describes the user's account movement first.
    if (RegExp(
      r'\b(payment\s*of.*received|credited\s*to\s*your|refund.*credited|salary.*credited)\b',
      caseSensitive: false,
    ).hasMatch(body)) {
      return false;
    }
    final debitIdx = _debitKeywordPattern.firstMatch(body)?.start ?? 999999;
    final creditIdx = _creditKeywordPattern.firstMatch(body)?.start ?? 999999;
    return debitIdx <= creditIdx;
  }

  PaymentChannel _detectChannel(String body, String sender) {
    final lower = body.toLowerCase();
    final senderLower = sender.toLowerCase();
    if (lower.contains('credit card') ||
        lower.contains('cc ending') ||
        lower.contains('cc xx') ||
        RegExp(r'\bcard\s+(?:ending|no\.?|xx|\*+).*?\blimit\b').hasMatch(lower) ||
        lower.contains('spent on card') ||
        lower.contains('spent using card') ||
        lower.contains('available limit') ||
        lower.contains('avl lmt') ||
        senderLower.contains('card') ||
        senderLower.contains('amex') ||
        senderLower.contains('onecrd')) {
      return PaymentChannel.creditCard;
    }
    if (lower.contains('upi') ||
        _vpaPattern.hasMatch(body) ||
        lower.contains('gpay') ||
        lower.contains('phonepe') ||
        lower.contains('bhim')) {
      return PaymentChannel.upi;
    }
    if (lower.contains('atm') || lower.contains('cash wdl') || lower.contains('withdrawn')) {
      return PaymentChannel.atm;
    }
    if (lower.contains('debit card') || lower.contains('pos')) {
      return PaymentChannel.debitCard;
    }
    if (lower.contains('auto-debit') ||
        lower.contains('auto debit') ||
        lower.contains('nach') ||
        lower.contains('ecs') ||
        lower.contains('mandate') ||
        lower.contains('si debit')) {
      return PaymentChannel.autoDebit;
    }
    if (lower.contains('imps') ||
        lower.contains('neft') ||
        lower.contains('rtgs') ||
        lower.contains('fund transfer') ||
        lower.contains('transferred')) {
      return PaymentChannel.bankTransfer;
    }
    if (lower.contains('netbanking') || lower.contains('net banking')) {
      return PaymentChannel.netBanking;
    }
    if (lower.contains('wallet') ||
        lower.contains('paytm wallet') ||
        lower.contains('amazon pay balance')) {
      return PaymentChannel.wallet;
    }
    return PaymentChannel.other;
  }

  String? _detectBank(String sender, String body) {
    final senderLower = sender.toLowerCase();
    for (final entry in _bankHints.entries) {
      if (senderLower.contains(entry.key)) return entry.value;
    }

    final bodyLower = body.toLowerCase();
    String? earliestBank;
    int earliestIndex = bodyLower.length + 1;
    for (final entry in _bankHints.entries) {
      final idx = bodyLower.indexOf(entry.key);
      if (idx != -1 && idx < earliestIndex) {
        earliestIndex = idx;
        earliestBank = entry.value;
      }
    }
    return earliestBank;
  }

  String? _extractVpa(String body) {
    final match = _vpaPattern.firstMatch(body);
    if (match == null) return null;
    final candidate = match.group(1)!;
    // Ignore email addresses on common web domains.
    if (RegExp(r'@(gmail|yahoo|outlook|hotmail|icloud|proton)\.com$', caseSensitive: false)
        .hasMatch(candidate)) {
      return null;
    }
    return candidate.toLowerCase();
  }

  String? _extractAccountLast4(String body) {
    final match = _accountLast4Pattern.firstMatch(body);
    return match?.group(1);
  }

  String? _extractReferenceId(String body) {
    final match = _refPattern.firstMatch(body);
    return match?.group(1);
  }

  double? _extractAvailableBalance(String body) {
    final match = _balanceExtractPattern.firstMatch(body);
    if (match == null) return null;
    return double.tryParse(match.group(1)!.replaceAll(',', ''));
  }

  String _extractMerchant(
    String body, {
    required String? vpa,
    required bool isDebit,
  }) {
    final patterns = <RegExp>[
      // "at SWIGGY*BANGALORE on", "at Amazon.in.", "at Starbucks India;"
      RegExp(
        r'\bat\s+([A-Za-z0-9&._\-\/\*\s]{2,36}?)(?=\s+(?:on|for|via|ref|utr|avl|bal|using|from|dt|date|not\s+you|if\s+not|call)\b|[.,;]|$)',
        caseSensitive: false,
      ),
      // "towards CRED Club", "towards Zerodha Broking"
      RegExp(
        r'\btowards\s+([A-Za-z0-9&._\-\/\s]{2,36}?)(?=\s+(?:on|via|ref|utr|avl|bal|from|using|with|not\s+you)\b|[.,;]|$)',
        caseSensitive: false,
      ),
      // "Info: UPI/12345/SWIGGY" or "Info- NEFT*ACME TECH"
      RegExp(
        r'\binfo\s*[:\-]\s*([A-Za-z0-9&._\-\/\*\s]{2,42}?)(?=\s+(?:on|ref|utr|avl|bal|if\s+not)\b|[.,;]|$)',
        caseSensitive: false,
      ),
      // "to VPA name@okaxis (Name)" or "to MERCHANT NAME"
      RegExp(
        r'\b(?:to|paid\s+to|trf\s+to)\s+(?:vpa\s+)?([A-Za-z0-9&._\-@\s]{2,38}?)(?=\s+(?:on|for|via|ref|utr|avl|bal|from|upi|not\s+you|if\s+not)\b|[.,;()]|$)',
        caseSensitive: false,
      ),
      // "from EMPLOYER PVT LTD" (credits)
      if (!isDebit)
        RegExp(
          r'\bfrom\s+([A-Za-z0-9&._\-@\s]{2,38}?)(?=\s+(?:on|for|via|ref|utr|avl|bal|to|into|upi|if\s+not)\b|[.,;()]|$)',
          caseSensitive: false,
        ),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(body);
      if (match != null) {
        final cleaned = _cleanMerchant(match.group(1)!);
        if (cleaned.length >= 2 && !_isNoiseMerchant(cleaned)) {
          return cleaned;
        }
      }
    }

    if (vpa != null) {
      return _beautifyVpa(vpa);
    }

    if (RegExp(r'\bsalary\b', caseSensitive: false).hasMatch(body)) {
      return 'Salary';
    }
    if (RegExp(r'\batm\b', caseSensitive: false).hasMatch(body)) {
      return 'ATM Withdrawal';
    }
    return 'Unknown Merchant';
  }

  String _cleanMerchant(String raw) {
    var m = raw.trim();
    // Strip leading UPI/reference tokens like "UPI/32132145/Swiggy"
    if (m.contains('/')) {
      final parts = m
          .split('/')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty && !RegExp(r'^\d{4,}$').hasMatch(p))
          .where((p) => !RegExp(r'^(upi|p2m|p2a|dr|cr|neft|imps|rtgs)$', caseSensitive: false).hasMatch(p))
          .toList();
      if (parts.isNotEmpty) {
        m = parts.last;
      }
    }
    // Strip leading "NEFT*" or "BIL*"
    m = m.replaceAll(RegExp(r'^(?:neft|imps|rtgs|upi|bil|ach|pos)[\*\-\s]+', caseSensitive: false), '');
    // Replace trailing asterisks or noise
    m = m.replaceAll(RegExp(r'\*+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    // Strip leading "a/c" or "acct"
    m = m.replaceAll(RegExp(r'^(?:a\/c|acct|account)\s*', caseSensitive: false), '').trim();
    // Strip dangling separators
    m = m.replaceAll(RegExp(r'^[\-\s:]+|[\-\s:]+$'), '');
    if (m.isEmpty) return '';
    // Title-case ALL-CAPS merchant names for readability.
    if (m == m.toUpperCase() && m.length > 3 && !RegExp(r'^(HDFC|ICICI|SBI|CRED|ATM|UPI|NPS|PPF|SIP|KFC|PVR|INOX|DMART)$').hasMatch(m)) {
      m = m
          .split(' ')
          .map((w) => w.isEmpty
              ? w
              : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
          .join(' ');
    }
    return m;
  }

  bool _isNoiseMerchant(String candidate) {
    final lower = candidate.toLowerCase();
    return RegExp(
      r'^(your|a\/c|acct|account|rs|inr|sms|bank|card|upi|vpa|self|the|this|date|dt|ref|utr|avl|bal|\d{1,3})$',
    ).hasMatch(lower) ||
        RegExp(r'^[x\*]+\d{3,4}$').hasMatch(lower);
  }

  String _beautifyVpa(String vpa) {
    final handle = vpa.split('@').first;
    final cleaned = handle
        .replaceAll(RegExp(r'[._\-]+'), ' ')
        .replaceAll(RegExp(r'\d{5,}'), '')
        .trim();
    if (cleaned.isEmpty) return vpa;
    return cleaned
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  DateTime? _extractDateFromBody(String body) {
    // Matches dd-mm-yy, dd/mm/yyyy, dd-MMM-yy, dd MMM yyyy
    final numDate = RegExp(
      r'\b(\d{1,2})[\-/](\d{1,2})[\-/](\d{2,4})\b',
    ).firstMatch(body);
    if (numDate != null) {
      final d = int.tryParse(numDate.group(1)!);
      final m = int.tryParse(numDate.group(2)!);
      var y = int.tryParse(numDate.group(3)!);
      if (d != null && m != null && y != null && d >= 1 && d <= 31 && m >= 1 && m <= 12) {
        if (y < 100) y += 2000;
        if (y >= 2018 && y <= 2035) {
          return DateTime(y, m, d, 12, 0);
        }
      }
    }

    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    final wordDate = RegExp(
      r'\b(\d{1,2})[\-\s](Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*[\-\s,]*(\d{2,4})?\b',
      caseSensitive: false,
    ).firstMatch(body);
    if (wordDate != null) {
      final d = int.tryParse(wordDate.group(1)!);
      final m = months[wordDate.group(2)!.toLowerCase().substring(0, 3)];
      var y = int.tryParse(wordDate.group(3) ?? '') ?? DateTime.now().year;
      if (d != null && m != null && d >= 1 && d <= 31) {
        if (y < 100) y += 2000;
        return DateTime(y, m, d, 12, 0);
      }
    }
    return null;
  }

  String computeFingerprint({
    required String sender,
    required String body,
    required double amount,
    required bool isDebit,
    required String? referenceId,
    required DateTime timestamp,
  }) {
    final dayKey =
        '${timestamp.year}-${timestamp.month.toString().padLeft(2, '0')}-${timestamp.day.toString().padLeft(2, '0')}';
    final basis = (referenceId != null && referenceId.isNotEmpty)
        ? 'ref|${referenceId.toUpperCase()}|${amount.toStringAsFixed(2)}|${isDebit ? 'D' : 'C'}'
        : 'msg|${sender.toUpperCase()}|$dayKey|${amount.toStringAsFixed(2)}|${isDebit ? 'D' : 'C'}|${body.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim()}';
    return sha256.convert(utf8.encode(basis)).toString().substring(0, 24);
  }
}
