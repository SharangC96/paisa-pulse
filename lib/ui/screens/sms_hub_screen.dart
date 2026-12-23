import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/raw_sms.dart';
import '../../models/transaction.dart';
import '../../services/format_utils.dart';
import '../../services/sms_bridge.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/category_icon.dart';

class SmsHubScreen extends StatefulWidget {
  const SmsHubScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SmsHubScreen> createState() => _SmsHubScreenState();
}

class _SmsHubScreenState extends State<SmsHubScreen> {
  final _pasteCtrl = TextEditingController();
  List<ImportPreviewItem> _preview = const [];

  @override
  void dispose() {
    _pasteCtrl.dispose();
    super.dispose();
  }

  void _runPreview() {
    final text = _pasteCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _preview = const []);
      return;
    }
    setState(() {
      _preview = widget.controller.previewPastedText(text);
    });
  }

  Future<void> _importPreviewed() async {
    final msgs = _preview
        .where((p) => p.parsed.isTransaction && !p.isDuplicate)
        .map((p) => p.raw)
        .toList();
    if (msgs.isEmpty) return;

    final res = await widget.controller.ingestRawMessages(msgs);
    if (!mounted) return;
    _pasteCtrl.clear();
    setState(() => _preview = const []);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported ${res.importedCount} • excluded ${res.transfersDetected} transfer(s) & ${res.investmentsDetected} investment(s)',
        ),
      ),
    );
  }

  Future<void> _scanAndroidInbox() async {
    final res = await widget.controller.syncAndroidInbox();
    if (!mounted) return;
    if (!widget.controller.hasSmsPermission) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('SMS permission was denied. Enable it in Settings to scan inbox.'),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Scanned ${res.scannedCount} SMS • added ${res.importedCount} • '
          'skipped ${res.skippedCount} OTP/spam • ${res.duplicateCount} dupes',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;
    final supportsDirect = ctrl.smsBridge.supportsDirectSmsRead;
    final readyCount =
        _preview.where((p) => p.parsed.isTransaction && !p.isDuplicate).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        // Android Direct SMS Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppTheme.seedEmerald.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.sms_rounded,
                        color: AppTheme.seedEmerald,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            supportsDirect
                                ? 'Android SMS Inbox Sync'
                                : 'Direct SMS Sync (Android)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            supportsDirect
                                ? (ctrl.lastSmsSync != null
                                    ? 'Last synced ${FormatUtils.dateTime(ctrl.lastSmsSync!)}'
                                    : 'Tap to scan bank, card & UPI alerts')
                                : 'iOS blocks direct SMS inbox access — use Shortcuts or Paste below',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (supportsDirect) ...[
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-detect incoming SMS'),
                    subtitle: const Text('Listens locally on-device for bank & UPI alerts'),
                    value: ctrl.autoListenSms,
                    onChanged: ctrl.setAutoListenSms,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: ctrl.isSyncing ? null : _scanAndroidInbox,
                      icon: ctrl.isSyncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync_rounded),
                      label: Text(
                        ctrl.hasSmsPermission
                            ? 'Scan SMS Inbox Now'
                            : 'Grant Permission & Scan SMS',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // iOS Shortcuts Automation Guide Card
        Card(
          child: ExpansionTile(
            initiallyExpanded: ctrl.smsBridge.isIos,
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.investmentBlue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.apple_rounded,
                color: AppTheme.investmentBlue,
              ),
            ),
            title: const Text(
              'iOS Auto-Import via Apple Shortcuts',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            subtitle: const Text(
              'Automatically forward bank SMS on iPhone',
              style: TextStyle(fontSize: 12),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(
                '1. Open the iOS Shortcuts app → Automation → + → Message.\n'
                '2. Set "Message Contains" to words like "debited", "credited", or "spent".\n'
                '3. Choose Run Immediately (no confirmation needed).\n'
                '4. Add action: URL Encode → Shortcut Input (Message Content).\n'
                '5. Add action: Open URL → paste the template below + append the encoded text.',
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        SmsBridge.iosShortcutTemplateUrl,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy template',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(
                          const ClipboardData(
                            text: SmsBridge.iosShortcutTemplateUrl,
                          ),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied Shortcut URL template')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Paste / Bulk SMS Importer
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paste & Parse SMS (Android & iOS)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Paste one or multiple bank, credit card, or UPI messages separated by blank lines. OTPs, promos & reminders are filtered out automatically.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pasteCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText:
                        'VM-HDFCBK: Rs.540.00 debited from A/c XX4321 to Swiggy via UPI Ref 123456789.\n\n'
                        'AD-ICICIB: Rs.15,000 debited towards Zerodha Broking SIP.',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _runPreview,
                      icon: const Icon(Icons.preview_rounded, size: 18),
                      label: const Text('Preview Parse'),
                    ),
                    const SizedBox(width: 8),
                    if (readyCount > 0)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _importPreviewed,
                          icon: const Icon(Icons.download_done_rounded, size: 18),
                          label: Text('Import $readyCount'),
                        ),
                      ),
                  ],
                ),
                if (_preview.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  for (final item in _preview) _PreviewRow(item: item),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Demo SMS Pack loader
        Card(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bolt_rounded, color: Color(0xFF7C3AED)),
            ),
            title: const Text(
              'Load Sample Indian Bank SMS Pack',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            subtitle: const Text(
              'Tests HDFC, ICICI, Axis, Swiggy, Zerodha, Groww SIP, FD, CRED CC bill, paired self-transfer & OTP spam',
              style: TextStyle(fontSize: 12),
            ),
            trailing: ctrl.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow_rounded),
            onTap: ctrl.isSyncing
                ? null
                : () async {
                    final res = await ctrl.loadDemoData();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Loaded ${res.importedCount} • skipped ${res.skippedCount} spam/OTP • '
                          '${res.duplicateCount} dupes • excluded ${res.transfersDetected} transfers & ${res.investmentsDetected} investments',
                        ),
                      ),
                    );
                  },
          ),
        ),
      ],
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.item});

  final ImportPreviewItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!item.parsed.isTransaction || item.transaction == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            const Icon(Icons.block_rounded, size: 18, color: AppTheme.transferSlate),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Skipped • ${item.parsed.skipReason ?? "Not a txn"}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final t = item.transaction!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          CategoryBadge(category: t.category, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        t.merchant,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    if (item.isDuplicate) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppTheme.warningAmber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Duplicate',
                          style: TextStyle(fontSize: 9, color: AppTheme.warningAmber),
                        ),
                      ),
                    ] else if (t.kind != TransactionKind.expense) ...[
                      const SizedBox(width: 6),
                      KindPill(kind: t.kind),
                    ],
                  ],
                ),
                Text(
                  '${t.category.label} • ${t.channel.label}'
                  '${t.classificationReason != null ? " • ${t.classificationReason}" : ""}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            FormatUtils.currency(t.amount),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
