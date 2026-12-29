import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../models/merchant_rule.dart';
import '../../models/transaction.dart';
import '../../models/user_account.dart';
import '../../services/format_utils.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  Future<void> _editBudget(BuildContext context) async {
    final ctrl = TextEditingController(
      text: controller.monthlyBudget.toStringAsFixed(0),
    );
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Monthly Expense Budget'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            prefixText: '₹ ',
            labelText: 'Target amount',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim().replaceAll(',', ''));
              if (val != null && val >= 1000) Navigator.pop(ctx, val);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) {
      await controller.setMonthlyBudget(result);
    }
  }

  Future<void> _showAddAccountDialog(BuildContext context) async {
    final labelCtrl = TextEditingController();
    final bankCtrl = TextEditingController();
    final last4Ctrl = TextEditingController();
    final vpaCtrl = TextEditingController();
    final aliasCtrl = TextEditingController();
    var type = AccountType.savings;

    final saved = await showDialog<UserAccount>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Own Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Label (e.g. HDFC Salary)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: bankCtrl,
                  decoration: const InputDecoration(labelText: 'Bank Name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: last4Ctrl,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Last 4 digits (optional)',
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: vpaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Own UPI VPA (optional)',
                    hintText: 'you@okhdfcbank',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: aliasCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Name alias in transfers',
                    hintText: 'e.g. Sharang',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<AccountType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Account Type'),
                  items: AccountType.values
                      .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => type = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (labelCtrl.text.trim().isEmpty ||
                    bankCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(
                  ctx,
                  UserAccount(
                    id: const Uuid().v4(),
                    label: labelCtrl.text.trim(),
                    bankName: bankCtrl.text.trim(),
                    last4: last4Ctrl.text.trim().isEmpty
                        ? null
                        : last4Ctrl.text.trim(),
                    upiVpa: vpaCtrl.text.trim().isEmpty
                        ? null
                        : vpaCtrl.text.trim(),
                    holderAliases: aliasCtrl.text
                        .split(',')
                        .map((a) => a.trim())
                        .where((a) => a.isNotEmpty)
                        .toList(),
                    accountType: type,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    labelCtrl.dispose();
    bankCtrl.dispose();
    last4Ctrl.dispose();
    vpaCtrl.dispose();
    aliasCtrl.dispose();
    if (saved != null) {
      await controller.addUserAccount(saved);
    }
  }

  Future<void> _showAddRuleDialog(BuildContext context) async {
    final patCtrl = TextEditingController();
    final tagsCtrl = TextEditingController();
    var category = ExpenseCategory.food;
    var kind = TransactionKind.expense;
    var field = RuleMatchField.merchant;

    final saved = await showDialog<MerchantRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New Auto-Tag Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: patCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Contains text',
                    hintText: 'e.g. Blue Tokai, zerodha',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<RuleMatchField>(
                  initialValue: field,
                  decoration: const InputDecoration(labelText: 'Match field'),
                  items: RuleMatchField.values
                      .map((f) => DropdownMenuItem(value: f, child: Text(f.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => field = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<TransactionKind>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Classify as'),
                  items: TransactionKind.values
                      .map((k) => DropdownMenuItem(value: k, child: Text(k.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => kind = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<ExpenseCategory>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: ExpenseCategory.values
                      .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => category = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: tagsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tags (comma separated)',
                    hintText: 'coffee, work',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (patCtrl.text.trim().isEmpty) return;
                Navigator.pop(
                  ctx,
                  MerchantRule(
                    id: const Uuid().v4(),
                    pattern: patCtrl.text.trim(),
                    matchField: field,
                    category: category,
                    kind: kind,
                    tags: tagsCtrl.text
                        .split(',')
                        .map((t) => t.trim().toLowerCase())
                        .where((t) => t.isNotEmpty)
                        .toList(),
                    createdAt: DateTime.now(),
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    patCtrl.dispose();
    tagsCtrl.dispose();
    if (saved != null) {
      await controller.addMerchantRule(saved);
    }
  }

  Future<void> _export(BuildContext context, {required bool asCsv}) async {
    final file = await controller.writeExportFile(asCsv: asCsv);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Paisa Pulse ${asCsv ? "CSV" : "JSON"} export',
      ),
    );
  }

  Future<void> _runImport(BuildContext context, String jsonText) async {
    try {
      final summary = await controller.importJsonBackup(jsonText);
      if (!context.mounted) return;
      final skippedNote = summary.transactionsSkipped > 0
          ? ' (${summary.transactionsSkipped} duplicate(s) skipped)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${summary.transactionsImported} txn(s)$skippedNote, '
            '${summary.accountsImported} account(s), ${summary.rulesImported} rule(s)',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }

  Future<void> _importJson(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Import JSON Backup',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Restores transactions, accounts, rules, and dismissed SMS. Existing duplicates are skipped safely.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            ListTile(
              leading: const Icon(
                Icons.file_open_rounded,
                color: AppTheme.seedEmerald,
              ),
              title: const Text('Choose .json File'),
              subtitle: const Text('Pick your exported Paisa Pulse backup file'),
              onTap: () => Navigator.pop(ctx, 'file'),
            ),
            ListTile(
              leading: const Icon(
                Icons.content_paste_rounded,
                color: AppTheme.investmentBlue,
              ),
              title: const Text('Paste JSON Text'),
              subtitle: const Text('Paste backup contents manually'),
              onTap: () => Navigator.pop(ctx, 'paste'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (choice == null || !context.mounted) return;

    if (choice == 'file') {
      try {
        final files = await FilePicker.pickFiles(
          dialogTitle: 'Select Paisa Pulse JSON backup',
          type: FileType.any,
        );
        if (files.isEmpty || !context.mounted) return;
        final content = await files.first.xFile.readAsString();
        if (!context.mounted) return;
        await _runImport(context, content);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read file: $e')),
        );
      }
      return;
    }

    // Paste JSON fallback
    final pasteCtrl = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste JSON Backup'),
        content: TextField(
          controller: pasteCtrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: '{"app":"paisa_pulse","transactions":[...]}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, pasteCtrl.text.trim()),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    pasteCtrl.dispose();
    if (pasted != null && pasted.isNotEmpty && context.mounted) {
      await _runImport(context, pasted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        // General Preferences
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.flag_rounded, color: AppTheme.seedEmerald),
                title: const Text('Monthly Expense Budget'),
                subtitle: Text(FormatUtils.currency(controller.monthlyBudget)),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () => _editBudget(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: const Text('Appearance'),
                trailing: DropdownButton<String>(
                  value: controller.themeModeKey,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 'system', child: Text('System')),
                    DropdownMenuItem(value: 'light', child: Text('Light')),
                    DropdownMenuItem(value: 'dark', child: Text('Dark')),
                  ],
                  onChanged: (v) {
                    if (v != null) controller.setThemeModeKey(v);
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Pluggable Smart Classifier Chain
        Text(
          'Smart Classifier Engine',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Card(
          child: Column(
            children: [
              SwitchListTile.adaptive(
                secondary: const Icon(
                  Icons.psychology_rounded,
                  color: AppTheme.investmentBlue,
                ),
                title: const Text('On-Device ML Fallback'),
                subtitle: const Text(
                  'Classifies unseen merchants locally when rules abstain',
                  style: TextStyle(fontSize: 12),
                ),
                value: controller.useMlClassifier,
                onChanged: controller.setUseMlClassifier,
              ),
              const Divider(height: 1),
              for (var i = 0; i < controller.activeClassifiers.length; i++) ...[
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 12,
                    backgroundColor:
                        AppTheme.seedEmerald.withValues(alpha: 0.14),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.seedEmerald,
                      ),
                    ),
                  ),
                  title: Text(
                    controller.activeClassifiers[i].displayName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  subtitle: Text(
                    controller.activeClassifiers[i].details ??
                        'v${controller.activeClassifiers[i].version}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Text(
                    'v${controller.activeClassifiers[i].version}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (i < controller.activeClassifiers.length - 1)
                  const Divider(height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        // My Own Accounts (used for smart self-transfer detection)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'My Accounts (Self-Transfer Detection)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddAccountDialog(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        Card(
          child: controller.userAccounts.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Add your bank accounts, credit card last-4 digits, and UPI VPAs so transfers between your own accounts are automatically excluded from expenses.',
                    style: TextStyle(fontSize: 12),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < controller.userAccounts.length; i++) ...[
                      ListTile(
                        leading: const Icon(Icons.account_balance_rounded,
                            color: AppTheme.investmentBlue),
                        title: Text(controller.userAccounts[i].label),
                        subtitle: Text([
                          controller.userAccounts[i].bankName,
                          if (controller.userAccounts[i].last4 != null)
                            '••${controller.userAccounts[i].last4}',
                          if (controller.userAccounts[i].upiVpa != null)
                            controller.userAccounts[i].upiVpa!,
                        ].join(' • ')),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () => controller
                              .deleteUserAccount(controller.userAccounts[i].id),
                        ),
                      ),
                      if (i < controller.userAccounts.length - 1)
                        const Divider(height: 1),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 18),

        // Learned / Custom Auto-Tag Rules
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Custom Auto-Tag Rules',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddRuleDialog(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        Card(
          child: controller.merchantRules.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No custom rules yet. Whenever you edit a transaction and toggle "Remember rule for future SMS", it appears here.',
                    style: TextStyle(fontSize: 12),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < controller.merchantRules.length; i++) ...[
                      ListTile(
                        leading: const Icon(Icons.rule_rounded,
                            color: AppTheme.seedEmerald),
                        title: Text(
                          '"${controller.merchantRules[i].pattern}"',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${controller.merchantRules[i].matchField.label} → '
                          '${controller.merchantRules[i].kind.label} (${controller.merchantRules[i].category.label})',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () => controller
                              .deleteMerchantRule(controller.merchantRules[i].id),
                        ),
                      ),
                      if (i < controller.merchantRules.length - 1)
                        const Divider(height: 1),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 18),

        // Data & Privacy (100% offline local SQLite)
        Text(
          'Local Data & Privacy',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Card(
          child: Column(
            children: [
              const ListTile(
                leading: Icon(Icons.lock_outline_rounded,
                    color: AppTheme.incomeGreen),
                title: Text('100% On-Device SQLite'),
                subtitle: Text(
                  'Your bank SMS & transactions never leave this phone. Zero cloud servers or trackers.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('Export CSV'),
                onTap: () => _export(context, asCsv: true),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.code_rounded),
                title: const Text('Export JSON Backup'),
                onTap: () => _export(context, asCsv: false),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.restore_rounded,
                  color: AppTheme.seedEmerald,
                ),
                title: const Text('Import JSON Backup'),
                subtitle: const Text(
                  'Restore transactions, accounts & rules from a backup file',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () => _importJson(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined,
                    color: AppTheme.expenseCoral),
                title: const Text(
                  'Clear All Local Data',
                  style: TextStyle(color: AppTheme.expenseCoral),
                ),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Clear all data?'),
                      content: const Text(
                        'This deletes all transactions, saved accounts, and custom rules from this device.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.expenseCoral,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete All'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await controller.clearAllData();
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
