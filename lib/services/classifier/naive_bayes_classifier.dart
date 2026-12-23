import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../models/transaction.dart';
import 'category_classifier.dart';

/// Pure-Dart sparse Multinomial Naive Bayes classifier loaded from
/// `assets/models/txn_classifier_v1.json` (trained via `ml/train_classifier.py`).
///
/// Zero native dependencies, ~175 KB footprint, < 0.1 ms per inference on
/// Android (including Pixel 7) and iOS.
class NaiveBayesModelClassifier implements CategoryClassifier {
  NaiveBayesModelClassifier._({
    required this.modelId,
    required this.version,
    required this.trainedAt,
    required this.trainingSamples,
    required this.cvAccuracy,
    required this.cvMacroF1,
    required this.temperature,
    required this.classes,
    required this.logPriors,
    required this.weights,
    this.minConfidence = 0.55,
  });

  static const String defaultAssetPath = 'assets/models/txn_classifier_v1.json';

  final String modelId;
  final String version;
  final String trainedAt;
  final int trainingSamples;
  final double cvAccuracy;
  final double cvMacroF1;
  final double temperature;
  final List<String> classes;
  final Map<String, double> logPriors;
  final Map<String, Map<String, double>> weights;

  @override
  final double minConfidence;

  @override
  String get id => modelId;

  @override
  String get displayName => 'On-Device NB Model';

  @override
  ClassifierMetadata get metadata => ClassifierMetadata(
        id: modelId,
        displayName: displayName,
        version: version,
        details:
            '${(cvAccuracy * 100).toStringAsFixed(1)}% CV acc • ${weights.length} features • $trainingSamples samples',
      );

  static final RegExp _tokenRe = RegExp(r'[a-z0-9]+');
  static final Set<String> _noiseTokens = {
    'pvt', 'ltd', 'limited', 'private', 'india', 'ind', 'inc', 'llp',
    'upi', 'ref', 'utr', 'txn', 'inr', 'rs', 'debited', 'credited',
    'spent', 'paid', 'from', 'bank', 'account', 'card', 'avl', 'bal',
    'the', 'and', 'for', 'with', 'via', 'com', 'net', 'org', 'co',
    'blr', 'mum', 'del', 'hyd', 'chn', 'pun', 'ggn', 'noi', 'ok',
    'bangalore', 'bengaluru', 'mumbai', 'delhi', 'hyderabad', 'chennai',
    'pune', 'kolkata', 'gurgaon', 'gurugram', 'noida', 'jaipur',
  };

  /// Loads the bundled model asset from Flutter's [rootBundle].
  static Future<NaiveBayesModelClassifier?> tryLoadAsset({
    String assetPath = defaultAssetPath,
    double minConfidence = 0.55,
  }) async {
    try {
      final rawJson = await rootBundle.loadString(assetPath);
      return NaiveBayesModelClassifier.fromJsonString(
        rawJson,
        minConfidence: minConfidence,
      );
    } catch (_) {
      return null;
    }
  }

  /// Parses a JSON model string (also useful in pure Dart tests).
  factory NaiveBayesModelClassifier.fromJsonString(
    String jsonString, {
    double minConfidence = 0.55,
  }) {
    final map = jsonDecode(jsonString) as Map<String, dynamic>;
    final rawPriors = map['log_priors'] as Map<String, dynamic>;
    final rawWeights = map['weights'] as Map<String, dynamic>;

    final parsedPriors = <String, double>{
      for (final e in rawPriors.entries) e.key: (e.value as num).toDouble(),
    };

    final parsedWeights = <String, Map<String, double>>{};
    for (final entry in rawWeights.entries) {
      final clsMap = entry.value as Map<String, dynamic>;
      parsedWeights[entry.key] = {
        for (final ce in clsMap.entries) ce.key: (ce.value as num).toDouble(),
      };
    }

    return NaiveBayesModelClassifier._(
      modelId: (map['model_id'] as String?) ?? 'paisa_pulse_nb_v1',
      version: (map['version'] as String?) ?? '1.0.0',
      trainedAt: (map['trained_at'] as String?) ?? '',
      trainingSamples: (map['training_samples'] as int?) ?? 0,
      cvAccuracy: (map['cv_accuracy'] as num?)?.toDouble() ?? 0.0,
      cvMacroF1: (map['cv_macro_f1'] as num?)?.toDouble() ?? 0.0,
      temperature: (map['temperature'] as num?)?.toDouble() ?? 6.0,
      classes: (map['classes'] as List<dynamic>).cast<String>(),
      logPriors: parsedPriors,
      weights: parsedWeights,
      minConfidence: minConfidence,
    );
  }

  @override
  CategoryPrediction? predict(ClassificationInput input) {
    // Only predict for regular expenses (never override investments/self-transfers).
    if (input.kind == TransactionKind.investment ||
        input.kind == TransactionKind.selfTransfer) {
      return null;
    }

    final features = extractFeatures(
      merchant: input.merchant,
      vpa: input.vpa,
      channel: input.channel.storageValue,
    );
    if (features.isEmpty) return null;

    final scores = <String, double>{
      for (final c in classes) c: logPriors[c] ?? 0.0,
    };

    var matchedFeatureCount = 0;
    for (final feat in features) {
      final deltaMap = weights[feat];
      if (deltaMap == null) continue;
      matchedFeatureCount++;
      for (final entry in deltaMap.entries) {
        final c = entry.key;
        if (scores.containsKey(c)) {
          scores[c] = scores[c]! + entry.value;
        }
      }
    }

    // Abstain immediately when zero informative features matched.
    if (matchedFeatureCount == 0) return null;

    final temp = temperature <= 0 ? 1.0 : temperature;
    final scaled = <String, double>{
      for (final e in scores.entries) e.key: e.value / temp,
    };
    final maxScore = scaled.values.reduce(math.max);
    final exps = <String, double>{
      for (final e in scaled.entries) e.key: math.exp(e.value - maxScore),
    };
    final totalExp = exps.values.reduce((a, b) => a + b);
    if (totalExp <= 0) return null;

    String? bestClass;
    double bestProb = -1;
    for (final e in exps.entries) {
      final p = e.value / totalExp;
      if (p > bestProb) {
        bestProb = p;
        bestClass = e.key;
      }
    }

    if (bestClass == null || bestProb < minConfidence) return null;
    final category = ExpenseCategory.fromStorage(bestClass);
    if (category == ExpenseCategory.uncategorized) return null;

    return CategoryPrediction(
      category: category,
      confidence: bestProb,
      sourceId: id,
      reason:
          'On-device ML (${(bestProb * 100).round()}% confidence)',
      suggestedTags: const ['ml-tagged'],
    );
  }

  /// Mirrors `extract_features()` in `ml/train_classifier.py` exactly.
  static List<String> extractFeatures({
    required String merchant,
    String? vpa,
    String? channel,
  }) {
    final norm = _normalizeText(merchant);
    final words = _tokenRe
        .allMatches(norm)
        .map((m) => m.group(0)!)
        .where((w) => w.length >= 2 && !_noiseTokens.contains(w))
        .toList();

    final feats = <String>[];

    // Word unigrams (3x)
    for (final w in words) {
      feats.add('w:$w');
      feats.add('w:$w');
      feats.add('w:$w');
    }

    // Word bigrams (2x)
    for (var i = 0; i < words.length - 1; i++) {
      final bg = 'b:${words[i]}_${words[i + 1]}';
      feats.add(bg);
      feats.add(bg);
    }

    // Word-bounded char n-grams (3, 4, 5)
    final digitsOnly = RegExp(r'^\d+$');
    for (final w in words) {
      if (digitsOnly.hasMatch(w) || w.length < 3) continue;
      final padded = '<$w>';
      for (final n in const [3, 4, 5]) {
        if (padded.length >= n) {
          for (var i = 0; i <= padded.length - n; i++) {
            feats.add('c:${padded.substring(i, i + n)}');
          }
        }
      }
    }

    // VPA local handle tokens (2x)
    if (vpa != null && vpa.trim().isNotEmpty) {
      final local = vpa.toLowerCase().split('@').first;
      for (final m in _tokenRe.allMatches(local)) {
        final w = m.group(0)!;
        if (w.length >= 3 && !_noiseTokens.contains(w) && !digitsOnly.hasMatch(w)) {
          feats.add('v:$w');
          feats.add('v:$w');
        }
      }
    }

    // Strong channel signals only (matches Python trainer).
    final ch = (channel ?? '').toLowerCase().trim();
    if (ch == 'auto_debit' || ch == 'bank_transfer' || ch == 'net_banking') {
      feats.add('ch:$ch');
    }

    return feats;
  }

  static String _normalizeText(String text) {
    var out = text.toLowerCase();
    out = out.replaceAllMapped(RegExp(r'@([a-z0-9]+)'), (m) => ' vpa_${m.group(1)} ');
    out = out.replaceAll(RegExp(r'\d{5,}'), ' ');
    out = out.replaceAll(RegExp(r'[^a-z0-9_]+'), ' ');
    return out.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
