import '../models/merchant_rule.dart';
import '../models/transaction.dart';
import 'classifier/category_classifier.dart';

class TaggingResult {
  const TaggingResult({
    required this.category,
    required this.tags,
    this.kindOverride,
    this.matchedRuleLabel,
    this.classifierId,
    this.confidence = 1.0,
  });

  final ExpenseCategory category;
  final List<String> tags;
  final TransactionKind? kindOverride;
  final String? matchedRuleLabel;
  final String? classifierId;
  final double confidence;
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

/// Pluggable classifier wrapping user-defined / learned [MerchantRule]s.
class LearnedRulesClassifier implements CategoryClassifier {
  const LearnedRulesClassifier();

  @override
  String get id => 'learned_rules';

  @override
  String get displayName => 'Your Learned Rules';

  @override
  double get minConfidence => 1.0;

  @override
  ClassifierMetadata get metadata => const ClassifierMetadata(
        id: 'learned_rules',
        displayName: 'Your Learned Rules',
        version: 'local',
        details: 'Highest priority — remembers your manual corrections',
      );

  @override
  CategoryPrediction? predict(ClassificationInput input) {
    final merchantLower = input.merchant.toLowerCase();
    final vpaLower = (input.vpa ?? '').toLowerCase();
    final smsLower = (input.rawSms ?? '').toLowerCase();

    for (final rule in input.customRules) {
      final pat = rule.pattern.trim().toLowerCase();
      if (pat.isEmpty) continue;
      final matched = switch (rule.matchField) {
        RuleMatchField.merchant => merchantLower.contains(pat),
        RuleMatchField.vpa => vpaLower.contains(pat),
        RuleMatchField.smsBody =>
          smsLower.contains(pat) || merchantLower.contains(pat),
      };
      if (matched) {
        return CategoryPrediction(
          category: rule.category,
          confidence: 1.0,
          sourceId: id,
          reason: 'Matched your rule "${rule.pattern}"',
          suggestedTags: [...rule.tags, 'custom-rule'],
          kindOverride: rule.kind,
        );
      }
    }
    return null;
  }
}

/// Pluggable deterministic classifier backed by curated Indian merchant regexes.
class RuleTaxonomyClassifier implements CategoryClassifier {
  const RuleTaxonomyClassifier();

  @override
  String get id => 'rule_taxonomy';

  @override
  String get displayName => 'Rule Engine';

  @override
  double get minConfidence => 0.8;

  @override
  ClassifierMetadata get metadata => const ClassifierMetadata(
        id: 'rule_taxonomy',
        displayName: 'Rule Engine',
        version: '1.0',
        details: 'Fast regex & keyword taxonomy for Indian banks & UPI',
      );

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
      category: ExpenseCategory.gifting,
      pattern: RegExp(
        r'\b(gifting|gifts?|ferns\s*n\s*petals|fnp|igp\.com|\bigp\b|floweraura|winni|archies|bouquet|florist|flowers?|hamper|gift\s*card|gift\s*voucher|greeting\s*card|shagun|sagan|rakhi|wedding\s*gift|birthday\s*gift|anniversary\s*gift|diwali\s*gift|secret\s*santa|personalized\s*gift|custom\s*gift|chumbak|propshop24|the\s*gift\s*studio|gyftr|woohoo|qwikcilver)\b',
        caseSensitive: false,
      ),
      extraTags: const ['gifting'],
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
        r'\b(salary|payroll|dividend|interest\s*credited|bonus|stipend|reimbursement)\b',
        caseSensitive: false,
      ),
      extraTags: const ['income'],
    ),
  ];

  @override
  CategoryPrediction? predict(ClassificationInput input) {
    if (input.kind == TransactionKind.investment ||
        input.kind == TransactionKind.selfTransfer) {
      return null;
    }

    final combined = '${input.merchant} ${input.vpa ?? ''} ${input.rawSms ?? ''}';
    for (final rule in _rules) {
      if (rule.pattern.hasMatch(combined)) {
        return CategoryPrediction(
          category: rule.category,
          confidence: 0.92,
          sourceId: id,
          reason: 'Matched rule taxonomy (${rule.category.label})',
          suggestedTags: rule.extraTags,
        );
      }
    }
    return null;
  }
}

/// Automatically categorizes and tags transactions using a pluggable
/// [ClassifierChain]:
/// 1. [LearnedRulesClassifier] (user-defined / learned rules — highest priority)
/// 2. [RuleTaxonomyClassifier] (curated Indian merchant regex taxonomy)
/// 3. Optional fallback [CategoryClassifier] (e.g. [NaiveBayesModelClassifier],
///    LiteRT embedding model, Gemini Nano on Pixel 9+, etc.)
/// Plus contextual behavioral tags (`#upi`, `#credit-card`, `#weekend`, etc.).
class SmartTagger {
  const SmartTagger({this.fallbackClassifier});

  /// Optional pluggable ML / AI classifier invoked only when learned rules and
  /// the deterministic rule engine abstain.
  final CategoryClassifier? fallbackClassifier;

  ClassifierChain buildChain({bool useFallback = true}) {
    return ClassifierChain([
      const LearnedRulesClassifier(),
      const RuleTaxonomyClassifier(),
      if (useFallback && fallbackClassifier != null) fallbackClassifier!,
    ]);
  }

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
    bool useMlFallback = true,
  }) {
    final tags = <String>{...baseTags};
    ExpenseCategory category = suggestedCategory ?? ExpenseCategory.uncategorized;
    TransactionKind? kindOverride;
    String? matchedRuleLabel;
    String? classifierId;
    double confidence = 1.0;

    final input = ClassificationInput(
      merchant: merchant,
      channel: channel,
      kind: kind,
      vpa: vpa,
      rawSms: rawSms,
      amount: amount,
      customRules: customRules,
    );

    // 1. User-learned rules always win (even over suggestedCategory).
    final learned = const LearnedRulesClassifier().predict(input);
    if (learned != null) {
      category = learned.category;
      kindOverride = learned.kindOverride;
      tags.addAll(learned.suggestedTags);
      matchedRuleLabel = learned.reason;
      classifierId = learned.sourceId;
      confidence = learned.confidence;
    } else if (suggestedCategory == null &&
        kind != TransactionKind.investment &&
        kind != TransactionKind.selfTransfer) {
      // 2. Deterministic rule engine -> 3. Optional pluggable ML fallback.
      final prediction = ClassifierChain([
        const RuleTaxonomyClassifier(),
        if (useMlFallback && fallbackClassifier != null) fallbackClassifier!,
      ]).classify(input);

      if (prediction != null) {
        category = prediction.category;
        kindOverride = prediction.kindOverride;
        tags.addAll(prediction.suggestedTags);
        classifierId = prediction.sourceId;
        confidence = prediction.confidence;
        if (prediction.sourceId != 'rule_taxonomy') {
          matchedRuleLabel = prediction.reason;
        }
      }
    }

    // Handle delivery sub-tag for Swiggy/Zomato.
    if (RegExp(r'\b(swiggy|zomato|blinkit|zepto|instamart|bigbasket)\b',
            caseSensitive: false)
        .hasMatch(merchant)) {
      tags.add('delivery');
    }

    // Handle fuel sub-tag.
    if (RegExp(r'\b(hpcl|bpcl|iocl|indian\s*oil|shell|petrol|diesel|fuel)\b',
            caseSensitive: false)
        .hasMatch('$merchant ${rawSms ?? ''}')) {
      tags.add('fuel');
    }

    // Payment channel tags.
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

    // Contextual & behavioral tags.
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
      classifierId: classifierId,
      confidence: confidence,
    );
  }
}
