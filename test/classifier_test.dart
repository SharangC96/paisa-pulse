import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paisa_pulse/models/merchant_rule.dart';
import 'package:paisa_pulse/models/transaction.dart';
import 'package:paisa_pulse/services/classifier/category_classifier.dart';
import 'package:paisa_pulse/services/classifier/naive_bayes_classifier.dart';
import 'package:paisa_pulse/services/smart_tagger.dart';

class _StubClassifier implements CategoryClassifier {
  @override
  String get id => 'stub_embedding';

  @override
  String get displayName => 'Stub Embedding';

  @override
  double get minConfidence => 0.6;

  @override
  ClassifierMetadata get metadata => const ClassifierMetadata(
        id: 'stub_embedding',
        displayName: 'Stub Embedding',
        version: '0.1',
      );

  @override
  CategoryPrediction? predict(ClassificationInput input) {
    if (input.merchant.toLowerCase().contains('mycustomvendor')) {
      return const CategoryPrediction(
        category: ExpenseCategory.education,
        confidence: 0.88,
        sourceId: 'stub_embedding',
        reason: 'Stub match',
        suggestedTags: ['stub-ml'],
      );
    }
    return null;
  }
}

void main() {
  late NaiveBayesModelClassifier model;
  final now = DateTime(2026, 12, 23, 14, 0);

  setUpAll(() {
    final jsonStr = File('assets/models/txn_classifier_v1.json').readAsStringSync();
    model = NaiveBayesModelClassifier.fromJsonString(jsonStr);
  });

  test('loads trained model metadata and active sparse weights', () {
    expect(model.id, 'paisa_pulse_nb_v1');
    expect(model.classes.length, 14);
    expect(model.weights.length, greaterThan(1000));
    expect(model.cvAccuracy, greaterThan(0.55));
  });

  test('classifies unseen Indian merchant strings accurately', () {
    final cases = <String, ExpenseCategory>{
      'Kaveri Provisions Mart': ExpenseCategory.groceries,
      'Vijetha Super Store': ExpenseCategory.groceries,
      'Meghana Biryani House': ExpenseCategory.food,
      'Anand Hair Studio': ExpenseCategory.personalCare,
      'Tumbledry Garment Care': ExpenseCategory.personalCare,
      'Royal Orchid Heritage Stay': ExpenseCategory.travel,
      'Narayana Speciality Hospital': ExpenseCategory.health,
      'Mahanagar Piped Utility': ExpenseCategory.bills,
      'Allen Coaching Institute': ExpenseCategory.education,
      'Wedding Shagun Gift Box': ExpenseCategory.gifting,
      'Diwali Dry Fruit Hamper': ExpenseCategory.gifting,
    };

    for (final entry in cases.entries) {
      final pred = model.predict(
        ClassificationInput(
          merchant: entry.key,
          channel: PaymentChannel.upi,
          kind: TransactionKind.expense,
        ),
      );
      expect(
        pred?.category,
        entry.value,
        reason: 'Expected ${entry.key} -> ${entry.value.name}, got ${pred?.category.name} (${pred?.confidence})',
      );
      expect(pred!.suggestedTags, contains('ml-tagged'));
    }
  });

  test('abstains on unknown gibberish merchant strings', () {
    final pred = model.predict(
      const ClassificationInput(
        merchant: 'XYZ98765',
        channel: PaymentChannel.upi,
        kind: TransactionKind.expense,
      ),
    );
    expect(pred, isNull);
  });

  test('never overrides investment or self-transfer transactions', () {
    final inv = model.predict(
      const ClassificationInput(
        merchant: 'Swiggy Biryani',
        channel: PaymentChannel.upi,
        kind: TransactionKind.investment,
      ),
    );
    final transfer = model.predict(
      const ClassificationInput(
        merchant: 'Swiggy Biryani',
        channel: PaymentChannel.upi,
        kind: TransactionKind.selfTransfer,
      ),
    );
    expect(inv, isNull);
    expect(transfer, isNull);
  });

  test('SmartTagger enforces Learned -> Rules -> ML priority and respects toggle', () {
    final tagger = SmartTagger(fallbackClassifier: model);

    // 1. ML fallback runs when rules don't match "Vijetha Provisions"
    final mlResult = tagger.tag(
      merchant: 'Vijetha Provisions',
      amount: 450,
      channel: PaymentChannel.upi,
      kind: TransactionKind.expense,
      timestamp: now,
      source: TransactionSource.smsAndroid,
    );
    expect(mlResult.category, ExpenseCategory.groceries);
    expect(mlResult.classifierId, 'paisa_pulse_nb_v1');
    expect(mlResult.tags, contains('ml-tagged'));

    // 2. Disabling ML fallback returns uncategorized
    final noMlResult = tagger.tag(
      merchant: 'Vijetha Provisions',
      amount: 450,
      channel: PaymentChannel.upi,
      kind: TransactionKind.expense,
      timestamp: now,
      source: TransactionSource.smsAndroid,
      useMlFallback: false,
    );
    expect(noMlResult.category, ExpenseCategory.uncategorized);

    // 3. Learned rule beats both rules and ML
    final learnedResult = tagger.tag(
      merchant: 'Vijetha Provisions',
      amount: 450,
      channel: PaymentChannel.upi,
      kind: TransactionKind.expense,
      timestamp: now,
      source: TransactionSource.smsAndroid,
      customRules: [
        MerchantRule(
          id: 'r1',
          pattern: 'Vijetha',
          matchField: RuleMatchField.merchant,
          category: ExpenseCategory.shopping,
          kind: TransactionKind.expense,
          createdAt: now,
        ),
      ],
    );
    expect(learnedResult.category, ExpenseCategory.shopping);
    expect(learnedResult.classifierId, 'learned_rules');
  });

  test('ClassifierChain cleanly accepts any pluggable CategoryClassifier', () {
    final tagger = SmartTagger(fallbackClassifier: _StubClassifier());
    final res = tagger.tag(
      merchant: 'MyCustomVendor Pay',
      amount: 999,
      channel: PaymentChannel.upi,
      kind: TransactionKind.expense,
      timestamp: now,
      source: TransactionSource.smsAndroid,
    );
    expect(res.category, ExpenseCategory.education);
    expect(res.classifierId, 'stub_embedding');
    expect(res.tags, contains('stub-ml'));
  });

  test('RuleTaxonomyClassifier tags FNP and shagun as gifting ahead of shopping', () {
    final tagger = SmartTagger(fallbackClassifier: model);
    final fnp = tagger.tag(
      merchant: 'Ferns N Petals',
      amount: 1299,
      channel: PaymentChannel.upi,
      kind: TransactionKind.expense,
      timestamp: now,
      source: TransactionSource.smsAndroid,
    );
    expect(fnp.category, ExpenseCategory.gifting);
    expect(fnp.tags, contains('gifting'));
  });
}
