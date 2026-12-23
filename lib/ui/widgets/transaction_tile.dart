import 'package:material_ui/material_ui.dart';

import '../../models/transaction.dart';
import '../../services/format_utils.dart';
import '../theme/app_theme.dart';
import 'category_icon.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.onTap,
    this.showDate = false,
  });

  final ExpenseTransaction transaction;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isExcluded = transaction.isExcludedTransferOrInvestment;
    final amountColor = switch (transaction.kind) {
      TransactionKind.income => AppTheme.incomeGreen,
      TransactionKind.refund => AppTheme.seedEmerald,
      TransactionKind.investment => AppTheme.investmentBlue,
      TransactionKind.selfTransfer => AppTheme.transferSlate,
      TransactionKind.expense => theme.colorScheme.onSurface,
    };
    final prefix = transaction.isDebit ? '-' : '+';
    final metaParts = <String>[
      transaction.category.label,
      transaction.channel.label,
      if (transaction.accountDisplay.isNotEmpty) transaction.accountDisplay,
      showDate
          ? FormatUtils.dateTime(transaction.timestamp)
          : FormatUtils.time(transaction.timestamp),
    ];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CategoryBadge(category: transaction.category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          transaction.merchant,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isExcluded
                                ? theme.colorScheme.onSurface.withValues(alpha: 0.78)
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (transaction.kind == TransactionKind.selfTransfer ||
                          transaction.kind == TransactionKind.investment ||
                          transaction.kind == TransactionKind.refund) ...[
                        const SizedBox(width: 6),
                        KindPill(kind: transaction.kind),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    metaParts.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (transaction.tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      children: transaction.tags
                          .where((t) => t != 'auto-parsed')
                          .take(3)
                          .map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                '#$tag',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$prefix${FormatUtils.currency(transaction.amount, showDecimals: true)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: amountColor,
                    decoration: transaction.kind == TransactionKind.selfTransfer
                        ? TextDecoration.lineThrough
                        : null,
                    decorationColor: AppTheme.transferSlate.withValues(alpha: 0.6),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (transaction.pairedTransactionId != null)
                  const Text(
                    'Paired',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppTheme.transferSlate,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
