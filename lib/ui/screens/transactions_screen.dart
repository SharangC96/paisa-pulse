import 'package:material_ui/material_ui.dart';

import '../../models/transaction.dart';
import '../../services/format_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/add_edit_transaction_sheet.dart';
import '../widgets/transaction_tile.dart';

enum _LedgerFilter {
  all('All'),
  expenses('Expenses'),
  income('Income'),
  investments('Investments'),
  transfers('Self Transfers'),
  uncategorized('Untagged');

  const _LedgerFilter(this.label);
  final String label;
}

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _searchCtrl = TextEditingController();
  _LedgerFilter _filter = _LedgerFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ExpenseTransaction> _filtered() {
    final q = _query.trim().toLowerCase();
    return widget.controller.transactions.where((t) {
      final matchesFilter = switch (_filter) {
        _LedgerFilter.all => true,
        _LedgerFilter.expenses =>
          t.kind == TransactionKind.expense || t.kind == TransactionKind.refund,
        _LedgerFilter.income => t.kind == TransactionKind.income,
        _LedgerFilter.investments => t.kind == TransactionKind.investment,
        _LedgerFilter.transfers => t.kind == TransactionKind.selfTransfer,
        _LedgerFilter.uncategorized =>
          t.countsAsExpense && t.category == ExpenseCategory.uncategorized,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return t.merchant.toLowerCase().contains(q) ||
          t.category.label.toLowerCase().contains(q) ||
          t.channel.label.toLowerCase().contains(q) ||
          t.tags.any((tag) => tag.toLowerCase().contains(q)) ||
          (t.notes?.toLowerCase().contains(q) ?? false) ||
          (t.bankName?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _filtered();

    // Group by calendar day.
    final grouped = <DateTime, List<ExpenseTransaction>>{};
    for (final t in items) {
      final key = DateTime(t.timestamp.year, t.timestamp.month, t.timestamp.day);
      grouped.putIfAbsent(key, () => []).add(t);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Search merchant, #tag, bank, UPI…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _LedgerFilter.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final f = _LedgerFilter.values[idx];
              return ChoiceChip(
                label: Text(f.label),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No matching transactions.\nTry another filter or import SMS from SMS Hub.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  itemCount: days.length,
                  itemBuilder: (_, idx) {
                    final day = days[idx];
                    final dayTxns = grouped[day]!;
                    final daySpend = dayTxns
                        .where((t) => t.countsAsExpense)
                        .fold<double>(0, (s, t) => s + t.amount);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  FormatUtils.relativeDayLabel(day),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (daySpend > 0)
                                  Text(
                                    'Spent ${FormatUtils.currency(daySpend)}',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Card(
                            child: Column(
                              children: [
                                for (var i = 0; i < dayTxns.length; i++) ...[
                                  TransactionTile(
                                    transaction: dayTxns[i],
                                    onTap: () => showAddEditTransactionSheet(
                                      context,
                                      controller: widget.controller,
                                      existing: dayTxns[i],
                                    ),
                                  ),
                                  if (i < dayTxns.length - 1)
                                    Divider(
                                      height: 1,
                                      indent: 66,
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.4),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
