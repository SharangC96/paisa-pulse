import '../models/merchant_rule.dart';
import '../models/transaction.dart';

class TaggingResult {
  const TaggingResult({
    required this.category,
    required this.tags,
    this.kindOverride,
    this.matchedRuleLabel,
  });

  final ExpenseCategory category;
  final List<String> tags;
  final TransactionKind? kindOverride;
  final String? matchedRuleLabel;
}

class _CategoryRule {
  const _CategoryRule({
    required this.category,
    required this.pattern,
    this.extraTags = const [],
  });

  final ExpenseCategory category;
  final RegExp pattern;
  final List<String> extraTags;
}

/// Automatically categorizes and tags transactions using:
/// 1. User-defined / learned [MerchantRule]s (highest priority)
/// 2. Curated merchant, UPI VPA, and keyword taxonomy
/// 3. Contextual behavioral tags (`#weekend`, `#late-night`, `#high-value`, etc.)
class SmartTagger {
  const SmartTagger();

  static final List<_CategoryRule> _rules = [
    // Groceries BEFORE Food so Blinkit/Zepto/Instamart land in Groceries.
    _CategoryRule(
      category: ExpenseCategory.groceries,
      pattern: RegExp(
        r'\b(blinkit|grofers|zepto|instamart|swiggy\s*instamart|bigbasket|bbnow|dmart|d-mart|reliance\s*smart|jiomart|nature.?s\s*basket|more\s*megastore|supermarket|fresh|milk\s*basket|country\s*delight|kirana|licious|freshtohome|spencers|star\s*bazaar)\b',
        caseSensitive: false,
      ),
      extraTags: const ['groceries'],
    ),
    _CategoryRule(
      category: ExpenseCategory.subscriptions,
      pattern: RegExp(
        r'\b(netflix|spotify|prime\s*video|amazon\s*prime|youtube\s*premium|apple\.com\/bill|icloud|google\s*one|google\s*storage|chatgpt|openai|claude|anthropic|hotstar|jiohotstar|disney\+?\s*hotstar|sonyliv|zee5|notion|figma|github|microsoft\s*365|adobe|canva|linkedin\s*premium|audible)\b',
        caseSensitive: false,
      ),
      extraTags: const ['subscription', 'recurring'],
    ),
    _CategoryRule(
      category: ExpenseCategory.food,
      pattern: RegExp(
        r'\b(swiggy|zomato|eatsure|eatclub|magicpin|dineout|starbucks|third\s*wave|blue\s*tokai|cafe\s*coffee\s*day|ccd|domino|pizza\s*hut|mcdonald|kfc|burger\s*king|subway|haldiram|barbeque\s*nation|behrouz|faasos|oven\s*story|bikanervala|saravana|restaurant|cafe|bakery|bistro|tea|chai|coffee|dhaba|kitchen|dining|bar|brewery|pub|social)\b',
        caseSensitive: false,
      ),
      extraTags: const ['dining'],
    ),
    _CategoryRule(
      category: ExpenseCategory.travel,
      pattern: RegExp(
        r'\b(makemytrip|mmt|goibibo|cleartrip|easemytrip|yatra|ixigo|indigo|air\s*india|vistara|akasa|spicejet|airbnb|booking\.com|agoda|oyo|treebo|taj\s*hotel|marriott|hilton|hyatt|resort|flight|airlines|hostel|redbus|abhibus)\b',
        caseSensitive: false,
      ),
      extraTags: const ['travel'],
    ),
    _CategoryRule(
      category: ExpenseCategory.transport,
      pattern: RegExp(
        r'\b(uber|ola|rapido|namma\s*yatri|blusmart|indrive|meru|metro|bmrc|dmrc|irctc|railway|fastag|toll|hpcl|bpcl|iocl|indian\s*oil|bharat\s*petroleum|hindustan\s*petroleum|shell\s*fuel|petrol|diesel|fuel|parking|auto|cab|taxi|bounce|yulu|zoomcar|drivezy)\b',
        caseSensitive: false,
      ),
      extraTags: const ['commute'],
    ),
    _CategoryRule(
      category: ExpenseCategory.housing,
      pattern: RegExp(
        r'\b(nobroker|cred\s*rent|mygate|adda|housing\.com|rent|landlord|maintenance|society|brokerage|deposit|lease|plumber|electrician|urban\s*clap)\b',
        caseSensitive: false,
      ),
      extraTags: const ['housing'],
    ),
    _CategoryRule(
      category: ExpenseCategory.bills,
      pattern: RegExp(
        r'\b(bescom|tata\s*power|adani\s*electricity|mahavitaran|msedcl|electricity|airtel|jio|vodafone|vi\s*postpaid|bsnl|act\s*fibernet|hathway|broadband|wifi|internet|recharge|postpaid|prepaid|gas\s*bill|indane|hp\s*gas|bharat\s*gas|igl|mgl|water\s*bill|bwssb|dth|tata\s*play|bbps|utility|billdesk|insurance|lic|policybazaar|acko|digit\s*insurance)\b',
        caseSensitive: false,
      ),
      extraTags: const ['utility'],
    ),
    _CategoryRule(
      category: ExpenseCategory.health,
      pattern: RegExp(
        r'\b(apollo|1mg|tata\s*1mg|pharmeasy|netmeds|medplus|practo|cult\.?fit|cure\.?fit|gym|fitness|hospital|clinic|dental|pharmacy|chemist|diagnostic|thyrocare|lal\s*path|health|doctor|medical|opticals|lenskart)\b',
        caseSensitive: false,
      ),
      extraTags: const ['health'],
    ),
    _CategoryRule(
      category: ExpenseCategory.shopping,
      pattern: RegExp(
        r'\b(amazon|flipkart|myntra|ajio|nykaa|meesho|tatacliq|decathlon|croma|reliance\s*digital|vijay\s*sales|apple\s*store|uniqlo|zara|h&m|westside|pantaloons|shoppers\s*stop|ikea|pepperfry|urban\s*ladder|boat|noise|nike|adidas|puma|firstcry|bewakoof|snapdeal)\b',
        caseSensitive: false,
      ),
      extraTags: const ['shopping'],
    ),
    _CategoryRule(
      category: ExpenseCategory.entertainment,
      pattern: RegExp(
        r'\b(bookmyshow|pvr|inox|cinepolis|district\s*by\s*zomato|paytm\s*insider|steam|playstation|xbox|nintendo|concert|movie|cinema|theatre|bowling|arcade|club)\b',
        caseSensitive: false,
      ),
      extraTags: const ['entertainment'],
    ),
    _CategoryRule(
      category: ExpenseCategory.education,
      pattern: RegExp(
        r'\b(coursera|udemy|edx|upgrad|scaler|pluralsight|leetcode|kindl[e]|book|crossword|tuition|school|college|university|exam|certification|course|fees|library)\b',
        caseSensitive: false,
      ),
      extraTags: const ['education'],
    ),
    _CategoryRule(
      category: ExpenseCategory.personalCare,
      pattern: RegExp(
        r'\b(urban\s*company|salon|barber|spa|grooming|massage|haircut|skincare|cosmetics|sephora|mamaearth|plum|body\s*shop|laundry|dry\s*clean)\b',
        caseSensitive: false,
      ),
      extraTags: const ['personal-care'],
    ),
    _CategoryRule(
      category: ExpenseCategory.income,
      pattern: RegExp(
        r'\b(salary|payroll|dividend|interest\s*credited|bonus|stipend|reimbursement|freelance)\b',
        caseSensitive: false,
      ),
      extraTags: const ['income'],
    ),
  ];

  TaggingResult tag({
    required String merchant,
    required double amount,
    required PaymentChannel channel,
    required TransactionKind kind,
    required DateTime timestamp,
    required TransactionSource source,
    String? vpa,
    String? rawSms,
    ExpenseCategory? suggestedCategory,
    List<String> baseTags = const [],
    List<MerchantRule> customRules = const [],
  }) {
    final tags = <String>{...baseTags};
    ExpenseCategory category = suggestedCategory ?? ExpenseCategory.uncategorized;
    TransactionKind? kindOverride;
    String? matchedRuleLabel;

    final merchantLower = merchant.toLowerCase();
    final vpaLower = (vpa ?? '').toLowerCase();
    final smsLower = (rawSms ?? '').toLowerCase();

    // 1. User-learned custom rules always win.
    for (final rule in customRules) {
      final pat = rule.pattern.trim().toLowerCase();
      if (pat.isEmpty) continue;
      final matched = switch (rule.matchField) {
        RuleMatchField.merchant => merchantLower.contains(pat),
        RuleMatchField.vpa => vpaLower.contains(pat),
        RuleMatchField.smsBody => smsLower.contains(pat) || merchantLower.contains(pat),
      };
      if (matched) {
        category = rule.category;
        kindOverride = rule.kind;
        tags.addAll(rule.tags);
        tags.add('custom-rule');
        matchedRuleLabel = rule.pattern;
        break;
      }
    }

    // 2. Built-in rule taxonomy (skipped if already locked to investment/self-transfer or custom rule matched).
    if (matchedRuleLabel == null &&
        suggestedCategory == null &&
        kind != TransactionKind.investment &&
        kind != TransactionKind.selfTransfer) {
      final combined = '$merchant $vpa ${rawSms ?? ''}';
      for (final rule in _rules) {
        if (rule.pattern.hasMatch(combined)) {
          category = rule.category;
          tags.addAll(rule.extraTags);
          break;
        }
      }
    }

    // Handle delivery sub-tag for Swiggy/Zomato.
    if (RegExp(r'\b(swiggy|zomato|blinkit|zepto|instamart|bigbasket)\b', caseSensitive: false)
        .hasMatch(merchant)) {
      tags.add('delivery');
    }

    // Handle fuel sub-tag.
    if (RegExp(r'\b(hpcl|bpcl|iocl|indian\s*oil|shell|petrol|diesel|fuel)\b', caseSensitive: false)
        .hasMatch('$merchant ${rawSms ?? ''}')) {
      tags.add('fuel');
    }

    // 3. Payment channel tags.
    switch (channel) {
      case PaymentChannel.upi:
        tags.add('upi');
      case PaymentChannel.creditCard:
        tags.add('credit-card');
      case PaymentChannel.debitCard:
        tags.add('debit-card');
      case PaymentChannel.autoDebit:
        tags.add('auto-debit');
      case PaymentChannel.atm:
        tags.add('atm');
      case PaymentChannel.cash:
        tags.add('cash');
      default:
        break;
    }

    // 4. Contextual & behavioral tags.
    if (source != TransactionSource.manual) {
      tags.add('auto-parsed');
    }
    if (kind == TransactionKind.expense || kind == TransactionKind.refund) {
      if (timestamp.weekday == DateTime.friday ||
          timestamp.weekday == DateTime.saturday ||
          timestamp.weekday == DateTime.sunday) {
        tags.add('weekend');
      }
      if (timestamp.hour >= 22 || timestamp.hour < 4) {
        tags.add('late-night');
      }
      if (amount >= 5000) {
        tags.add('high-value');
      } else if (amount <= 250) {
        tags.add('small-ticket');
      }
    }

    return TaggingResult(
      category: category,
      tags: tags.toList()..sort(),
      kindOverride: kindOverride,
      matchedRuleLabel: matchedRuleLabel,
    );
  }
}
