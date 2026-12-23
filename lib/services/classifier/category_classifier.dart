import '../../models/merchant_rule.dart';
import '../../models/transaction.dart';

/// Normalized input passed to any pluggable [CategoryClassifier].
class ClassificationInput {
  const ClassificationInput({
    required this.merchant,
    required this.channel,
    required this.kind,
    this.vpa,
    this.rawSms,
    this.amount = 0,
    this.customRules = const [],
  });

  final String merchant;
  final PaymentChannel channel;
  final TransactionKind kind;
  final String? vpa;
  final String? rawSms;
  final double amount;
  final List<MerchantRule> customRules;
}

/// Prediction returned by a pluggable [CategoryClassifier].
class CategoryPrediction {
  const CategoryPrediction({
    required this.category,
    required this.confidence,
    required this.sourceId,
    required this.reason,
    this.suggestedTags = const [],
    this.kindOverride,
  });

  final ExpenseCategory category;
  final double confidence;
  final String sourceId;
  final String reason;
  final List<String> suggestedTags;
  final TransactionKind? kindOverride;
}

/// Metadata surfaced in Settings so users can inspect the active model.
class ClassifierMetadata {
  const ClassifierMetadata({
    required this.id,
    required this.displayName,
    required this.version,
    this.details,
  });

  final String id;
  final String displayName;
  final String version;
  final String? details;
}

/// Pluggable contract for transaction category classifiers.
///
/// Implementations can be deterministic rules, user-learned rules, a local
/// trained ML model ([NaiveBayesModelClassifier]), or a future OS-native /
/// embedding provider (e.g. LiteRT embeddings, Gemini Nano on Pixel 9+, or
/// Apple Foundation Models on iOS).
abstract interface class CategoryClassifier {
  String get id;
  String get displayName;
  double get minConfidence;
  ClassifierMetadata get metadata;

  CategoryPrediction? predict(ClassificationInput input);
}

/// Runs a prioritized list of pluggable [CategoryClassifier]s and returns the
/// first prediction whose confidence meets or exceeds the classifier threshold.
class ClassifierChain {
  const ClassifierChain(this.classifiers);

  final List<CategoryClassifier> classifiers;

  CategoryPrediction? classify(ClassificationInput input) {
    for (final classifier in classifiers) {
      final prediction = classifier.predict(input);
      if (prediction != null &&
          prediction.category != ExpenseCategory.uncategorized &&
          prediction.confidence >= classifier.minConfidence) {
        return prediction;
      }
    }
    return null;
  }

  List<ClassifierMetadata> get activeMetadata =>
      classifiers.map((c) => c.metadata).toList();
}
