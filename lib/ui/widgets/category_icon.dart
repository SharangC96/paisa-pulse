import 'package:material_ui/material_ui.dart';

import '../../models/transaction.dart';

IconData iconForCategory(ExpenseCategory category) {
  return switch (category) {
    ExpenseCategory.food => Icons.restaurant_rounded,
    ExpenseCategory.groceries => Icons.shopping_basket_rounded,
    ExpenseCategory.transport => Icons.directions_car_rounded,
    ExpenseCategory.shopping => Icons.shopping_bag_rounded,
    ExpenseCategory.bills => Icons.receipt_long_rounded,
    ExpenseCategory.subscriptions => Icons.autorenew_rounded,
    ExpenseCategory.health => Icons.favorite_rounded,
    ExpenseCategory.travel => Icons.flight_rounded,
    ExpenseCategory.housing => Icons.home_rounded,
    ExpenseCategory.entertainment => Icons.movie_rounded,
    ExpenseCategory.education => Icons.school_rounded,
    ExpenseCategory.personalCare => Icons.spa_rounded,
    ExpenseCategory.gifting => Icons.card_giftcard_rounded,
    ExpenseCategory.income => Icons.arrow_downward_rounded,
    ExpenseCategory.investment => Icons.trending_up_rounded,
    ExpenseCategory.selfTransfer => Icons.swap_horiz_rounded,
    ExpenseCategory.uncategorized => Icons.label_outline_rounded,
  };
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    super.key,
    required this.category,
    this.size = 42,
  });

  final ExpenseCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorHex);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        iconForCategory(category),
        color: color,
        size: size * 0.52,
      ),
    );
  }
}

class KindPill extends StatelessWidget {
  const KindPill({super.key, required this.kind});

  final TransactionKind kind;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (kind) {
      TransactionKind.selfTransfer => ('Transfer • Excluded', const Color(0xFF64748B)),
      TransactionKind.investment => ('Investment • Excluded', const Color(0xFF0284C7)),
      TransactionKind.income => ('Income', const Color(0xFF059669)),
      TransactionKind.refund => ('Refund', const Color(0xFF0D9488)),
      TransactionKind.expense => ('Expense', const Color(0xFFDC2626)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
