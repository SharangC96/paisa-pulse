import 'package:material_ui/material_ui.dart';

import '../../models/transaction.dart';
import '../../services/format_utils.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'category_icon.dart';

Future<void> showAddEditTransactionSheet(
  BuildContext context, {
  required AppController controller,
  ExpenseTransaction? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _AddEditTransactionSheet(
      controller: controller,
      existing: existing,
    ),
  );
}

class _AddEditTransactionSheet extends StatefulWidget {
  const _AddEditTransactionSheet({
    required this.controller,
    this.existing,
  });

  final AppController controller;
  final ExpenseTransaction? existing;

  @override
  State<_AddEditTransactionSheet> createState() =>
      _AddEditTransactionSheetState();
}

class _AddEditTransactionSheetState extends State<_AddEditTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _merchantCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _tagsCtrl;

  late TransactionKind _kind;
  late ExpenseCategory _category;
  late PaymentChannel _channel;
  late DateTime _timestamp;
  bool _manualCategoryChosen = false;
  bool _learnRule = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amountCtrl = TextEditingController(
      text: e != null
          ? (e.amount == e.amount.roundToDouble()
              ? e.amount.toStringAsFixed(0)
              : e.amount.toStringAsFixed(2))
          : '',
    );
    _merchantCtrl = TextEditingController(text: e?.merchant ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _tagsCtrl = TextEditingController(text: e?.tags.join(', ') ?? '');
    _kind = e?.kind ?? TransactionKind.expense;
    _category = e?.category ?? ExpenseCategory.uncategorized;
    _channel = e?.channel ?? PaymentChannel.upi;
    _timestamp = e?.timestamp ?? DateTime.now();
    _manualCategoryChosen = _isEditing;
    _merchantCtrl.addListener(_onMerchantChanged);
  }

  void _onMerchantChanged() {
    if (_manualCategoryChosen) return;
    final text = _merchantCtrl.text.trim();
    if (text.length < 3) return;
    final tagging = widget.controller.pipeline.tagger.tag(
      merchant: text,
      amount: double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0,
      channel: _channel,
      kind: _kind,
      timestamp: _timestamp,
      source: TransactionSource.manual,
      customRules: widget.controller.merchantRules,
      useMlFallback: widget.controller.useMlClassifier,
    );
    if (tagging.category != _category &&
        tagging.category != ExpenseCategory.uncategorized) {
      setState(() {
        _category = tagging.category;
        if (tagging.kindOverride != null) {
          _kind = tagging.kindOverride!;
        }
      });
    }
  }

  @override
  void dispose() {
    _merchantCtrl.removeListener(_onMerchantChanged);
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    _notesCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _timestamp,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_timestamp),
    );
    if (!mounted) return;
    setState(() {
      _timestamp = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _timestamp.hour,
        time?.minute ?? _timestamp.minute,
      );
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.parse(_amountCtrl.text.trim().replaceAll(',', ''));
    final isDebit = _kind == TransactionKind.expense ||
        _kind == TransactionKind.investment ||
        (_kind == TransactionKind.selfTransfer &&
            (widget.existing?.isDebit ?? true));
    final parsedTags = _tagsCtrl.text
        .split(',')
        .map((t) => t.trim().toLowerCase().replaceAll('#', ''))
        .where((t) => t.isNotEmpty)
        .toList();

    final ExpenseTransaction txn;
    if (_isEditing) {
      txn = widget.existing!.copyWith(
        amount: amount,
        isDebit: isDebit,
        kind: _kind,
        category: _category,
        merchant: _merchantCtrl.text.trim(),
        channel: _channel,
        timestamp: _timestamp,
        tags: parsedTags,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        clearPairedTransactionId: _kind != TransactionKind.selfTransfer,
        classificationReason: 'Edited by you',
        userOverridden: true,
      );
    } else {
      txn = widget.controller.pipeline.buildManual(
        amount: amount,
        isDebit: isDebit,
        kind: _kind,
        merchant: _merchantCtrl.text.trim(),
        channel: _channel,
        timestamp: _timestamp,
        selectedCategory: _category,
        notes: _notesCtrl.text.trim(),
        extraTags: parsedTags,
        customRules: widget.controller.merchantRules,
      );
    }

    await widget.controller.saveTransaction(txn, learnRule: _learnRule);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit Transaction' : 'Add Transaction',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_isEditing)
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline, color: AppTheme.expenseCoral),
                      onPressed: () async {
                        await widget.controller
                            .deleteTransaction(widget.existing!.id);
                        if (context.mounted) Navigator.pop(context);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Kind selector
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: TransactionKind.values.map((k) {
                    final selected = _kind == k;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(k.label),
                        selected: selected,
                        onSelected: (_) {
                          setState(() {
                            _kind = k;
                            if (k == TransactionKind.investment) {
                              _category = ExpenseCategory.investment;
                            } else if (k == TransactionKind.selfTransfer) {
                              _category = ExpenseCategory.selfTransfer;
                            } else if (k == TransactionKind.income) {
                              _category = ExpenseCategory.income;
                            }
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (_kind == TransactionKind.selfTransfer ||
                  _kind == TransactionKind.investment) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.investmentBlue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppTheme.investmentBlue,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _kind == TransactionKind.investment
                              ? 'Tracked separately in Wealth stats & excluded from expenses.'
                              : 'Excluded from expenses to prevent double-counting.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Amount
              TextFormField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(
                  labelText: 'Amount (₹)',
                  prefixText: '₹ ',
                ),
                validator: (val) {
                  final parsed =
                      double.tryParse((val ?? '').trim().replaceAll(',', ''));
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a valid amount';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Merchant
              TextFormField(
                controller: _merchantCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Merchant / Description',
                  hintText: 'e.g. Swiggy, Uber, Zerodha SIP',
                  helperText: !_manualCategoryChosen
                      ? 'Auto-tags category as you type'
                      : null,
                ),
                validator: (val) {
                  if ((val ?? '').trim().isEmpty) {
                    return 'Enter a merchant or note';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Category + Channel
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<ExpenseCategory>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: ExpenseCategory.values
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Row(
                                children: [
                                  Icon(
                                    iconForCategory(c),
                                    size: 16,
                                    color: Color(c.colorHex),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      c.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _category = val;
                            _manualCategoryChosen = true;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<PaymentChannel>(
                      initialValue: _channel,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Method'),
                      items: PaymentChannel.values
                          .map(
                            (ch) => DropdownMenuItem(
                              value: ch,
                              child: Text(ch.label, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _channel = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Date/time row
              OutlinedButton.icon(
                onPressed: _pickDateTime,
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(FormatUtils.dateTime(_timestamp)),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Tags & Notes
              TextFormField(
                controller: _tagsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tags (comma separated)',
                  hintText: 'office, dinner, split',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),

              if (widget.existing?.classificationReason != null ||
                  widget.existing?.rawSms != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.existing?.classificationReason != null)
                        Text(
                          'Detection: ${widget.existing!.classificationReason!}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (widget.existing?.rawSms != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          widget.existing!.rawSms!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Remember rule for future SMS'),
                subtitle: const Text(
                  'Auto-tag future messages from this merchant',
                ),
                value: _learnRule,
                onChanged: (v) => setState(() => _learnRule = v),
              ),

              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(_isEditing ? 'Save Changes' : 'Add Transaction'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
