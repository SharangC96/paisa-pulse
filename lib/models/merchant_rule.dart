import 'transaction.dart';

enum RuleMatchField {
  merchant('Merchant'),
  vpa('UPI VPA'),
  smsBody('SMS Text');

  const RuleMatchField(this.label);
  final String label;

  static RuleMatchField fromStorage(String? value) {
    return RuleMatchField.values.firstWhere(
      (f) => f.name == value,
      orElse: () => RuleMatchField.merchant,
    );
  }
}

class MerchantRule {
  const MerchantRule({
    required this.id,
    required this.pattern,
    required this.matchField,
    required this.category,
    required this.kind,
    this.tags = const [],
    required this.createdAt,
  });

  final String id;
  final String pattern;
  final RuleMatchField matchField;
  final ExpenseCategory category;
  final TransactionKind kind;
  final List<String> tags;
  final DateTime createdAt;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'pattern': pattern,
      'match_field': matchField.name,
      'category': category.name,
      'kind': kind.storageValue,
      'tags': tags.join(','),
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory MerchantRule.fromMap(Map<String, Object?> map) {
    final rawTags = (map['tags'] as String?) ?? '';
    return MerchantRule(
      id: map['id']! as String,
      pattern: map['pattern']! as String,
      matchField: RuleMatchField.fromStorage(map['match_field'] as String?),
      category: ExpenseCategory.fromStorage(map['category'] as String?),
      kind: TransactionKind.fromStorage(map['kind'] as String?),
      tags: rawTags
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at']! as int),
    );
  }
}
