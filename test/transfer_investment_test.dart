import 'package:flutter_test/flutter_test.dart';
import 'package:paisa_pulse/models/merchant_rule.dart';
import 'package:paisa_pulse/models/raw_sms.dart';
import 'package:paisa_pulse/models/transaction.dart';
import 'package:paisa_pulse/models/user_account.dart';
import 'package:paisa_pulse/services/sample_data.dart';
import 'package:paisa_pulse/services/transaction_pipeline.dart';

void main() {
  const pipeline = TransactionPipeline();
  final accounts = SampleData.sampleAccounts();
  final now = DateTime(2026, 12, 20, 14, 0);

  group('Investment exclusion & self-transfer detection', () {
    test('classifies Groww / ICCL Mutual Fund SIP as investment', () {
      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body:
                'Rs.15,000.00 debited from A/c XX4321 towards ICCL Mutual Fund SIP via UPI Ref 612400112233. Groww.',
            timestamp: now,
          ),
        ],
        userAccounts: accounts,
        customRules: const [],
        existingFingerprints: const {},
      );

      final txn = preview.single.transaction!;
      expect(txn.kind, TransactionKind.investment);
      expect(txn.category, ExpenseCategory.investment);
      expect(txn.countsAsExpense, isFalse);
    });

    test('classifies Zerodha and Fixed Deposit as investment', () {
      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'AD-ICICIB',
            body:
                'Rs 10,000.00 debited from Acct XX8841 to Zerodha Broking via UPI Ref 111122223333.',
            timestamp: now,
          ),
          RawSmsMessage(
            sender: 'VM-SBIINB',
            body:
                'Your FD of INR 50,000.00 has been created from A/c XX4321. Fixed Deposit Ref FD12345.',
            timestamp: now,
          ),
        ],
        userAccounts: accounts,
        customRules: const [],
        existingFingerprints: const {},
      );

      for (final item in preview) {
        expect(item.transaction!.kind, TransactionKind.investment);
        expect(item.transaction!.countsAsExpense, isFalse);
      }
    });

    test('classifies CRED credit card bill payment as self-transfer', () {
      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body:
                'Rs.18,450.00 debited from A/c XX4321 towards CRED Club Credit Card Bill Payment Ref 612455667788.',
            timestamp: now,
          ),
        ],
        userAccounts: accounts,
        customRules: const [],
        existingFingerprints: const {},
      );

      final txn = preview.single.transaction!;
      expect(txn.kind, TransactionKind.selfTransfer);
      expect(txn.countsAsExpense, isFalse);
    });

    test('matches transfer to saved own account UPI VPA', () {
      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body:
                'Sent Rs.8,000.00 from HDFC A/c XX4321 to VPA sharang@okicici via UPI Ref 900112233445.',
            timestamp: now,
          ),
        ],
        userAccounts: accounts,
        customRules: const [],
        existingFingerprints: const {},
      );

      final txn = preview.single.transaction!;
      expect(txn.kind, TransactionKind.selfTransfer);
      expect(txn.countsAsExpense, isFalse);
    });

    test('pairs matching debit and credit between two different accounts', () {
      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body:
                'Rs.25,000.00 debited from A/c XX4321 on 16/12/2026 via IMPS Ref 612399881101 to A/c XX9999.',
            timestamp: now,
          ),
          RawSmsMessage(
            sender: 'AD-ICICIB',
            body:
                'ICICI Bank Acct XX9999 credited with Rs 25,000.00 on 16-12-2026; IMPS Ref 612399881101.',
            timestamp: now.add(const Duration(minutes: 2)),
          ),
        ],
        userAccounts: const [], // even without user-registered accounts!
        customRules: const [],
        existingFingerprints: const {},
      );

      final debit = preview[0].transaction!;
      final credit = preview[1].transaction!;
      expect(debit.kind, TransactionKind.selfTransfer);
      expect(credit.kind, TransactionKind.selfTransfer);
      expect(debit.pairedTransactionId, credit.id);
      expect(credit.pairedTransactionId, debit.id);
      expect(debit.countsAsExpense, isFalse);
      expect(credit.countsAsExpense, isFalse);
    });

    test('smart tagger categorizes Blinkit as groceries & Swiggy as food', () {
      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body: 'Rs.1,200 debited from A/c XX4321 to Blinkit via UPI Ref 123000111.',
            timestamp: now,
          ),
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body: 'Rs.480 debited from A/c XX4321 to Swiggy via UPI Ref 123000222.',
            timestamp: DateTime(2026, 12, 20, 23, 15),
          ),
        ],
        userAccounts: const [],
        customRules: const [],
        existingFingerprints: const {},
      );

      expect(preview[0].transaction!.category, ExpenseCategory.groceries);
      expect(preview[1].transaction!.category, ExpenseCategory.food);
      expect(preview[1].transaction!.tags, contains('late-night'));
    });

    test('custom learned merchant rule overrides default category', () {
      final customRule = MerchantRule(
        id: 'r1',
        pattern: 'Coffee House',
        matchField: RuleMatchField.merchant,
        category: ExpenseCategory.education,
        kind: TransactionKind.expense,
        tags: const ['office-perk'],
        createdAt: now,
      );

      final preview = pipeline.previewMessages(
        [
          RawSmsMessage(
            sender: 'VM-HDFCBK',
            body:
                'Rs.300 debited from A/c XX4321 at Coffee House via UPI Ref 555666777.',
            timestamp: now,
          ),
        ],
        userAccounts: const <UserAccount>[],
        customRules: [customRule],
        existingFingerprints: const {},
      );

      final txn = preview.single.transaction!;
      expect(txn.category, ExpenseCategory.education);
      expect(txn.tags, contains('office-perk'));
      expect(txn.tags, contains('custom-rule'));
    });
  });
}
