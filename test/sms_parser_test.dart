import 'package:flutter_test/flutter_test.dart';
import 'package:paisa_pulse/models/raw_sms.dart';
import 'package:paisa_pulse/models/transaction.dart';
import 'package:paisa_pulse/services/sms_parser.dart';

void main() {
  const parser = SmsParser();
  final baseTime = DateTime(2026, 12, 20, 14, 30);

  group('SmsParser transaction detection', () {
    test('parses HDFC UPI debit SMS accurately', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VM-HDFCBK',
          body:
              'Sent Rs.540.50 from HDFC Bank A/c XX4321 to VPA swiggy@okaxis via UPI Ref 612501334411. Avl Bal Rs.12,340.00.',
          timestamp: baseTime,
        ),
      );

      expect(res.isTransaction, isTrue);
      expect(res.amount, closeTo(540.50, 0.001));
      expect(res.isDebit, isTrue);
      expect(res.channel, PaymentChannel.upi);
      expect(res.bankName, 'HDFC');
      expect(res.accountLast4, '4321');
      expect(res.vpa, 'swiggy@okaxis');
      expect(res.referenceId, '612501334411');
      expect(res.availableBalance, closeTo(12340.00, 0.001));
      expect(res.fingerprint, isNotNull);
    });

    test('parses Axis credit card spend SMS', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'AX-AXISBK',
          body:
              'INR 2,150.00 spent on Axis Bank Credit Card XX9012 at HPCL FUEL STATION on 20-12-2026. Avl Limit INR 2,08,000.',
          timestamp: baseTime,
        ),
      );

      expect(res.isTransaction, isTrue);
      expect(res.amount, closeTo(2150.0, 0.001));
      expect(res.isDebit, isTrue);
      expect(res.channel, PaymentChannel.creditCard);
      expect(res.bankName, 'Axis');
      expect(res.accountLast4, '9012');
      expect(res.merchant?.toLowerCase(), contains('hpcl'));
    });

    test('parses refund credit SMS with refund hint', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'AX-AXISBK',
          body:
              'INR 499.00 refunded to Axis Bank Credit Card XX9012 from AMAZON.IN. Ref 612501223300.',
          timestamp: baseTime,
        ),
      );

      expect(res.isTransaction, isTrue);
      expect(res.isDebit, isFalse);
      expect(res.isRefundHint, isTrue);
      expect(res.amount, closeTo(499.0, 0.001));
    });

    test('parses IMPS bank transfer credit SMS', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'AD-ICICIB',
          body:
              'ICICI Bank Acct XX8841 credited with Rs 25,000.00 on 16-12-2026; IMPS Ref 612399881101 from HDFC XX4321.',
          timestamp: baseTime,
        ),
      );

      expect(res.isTransaction, isTrue);
      expect(res.isDebit, isFalse);
      expect(res.channel, PaymentChannel.bankTransfer);
      expect(res.bankName, 'ICICI');
      expect(res.accountLast4, '8841');
      expect(res.amount, closeTo(25000.0, 0.001));
    });
  });

  group('SmsParser spam & non-transaction filtering', () {
    test('skips OTP verification messages', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VM-HDFCBK',
          body:
              '482910 is your OTP for transaction of Rs. 2,499 at Amazon. Do not share with anyone.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
      expect(res.skipReason, contains('OTP'));
    });

    test('skips promotional loan offers', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'JD-AXISBK',
          body:
              'Pre-approved Instant Loan of Rs.5,00,000 just for you! Apply now. T&C apply.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('skips upcoming bill reminder notices', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VK-SBICRD',
          body:
              'Reminder: Total amount due on SBI Card XX1122 is Rs.12,300.00 due date 29-12-2026.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('skips upcoming auto-debit warning even if word debited appears', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VM-HDFCBK',
          body:
              'Your account XX4321 will be debited Rs.649.00 on 28-12-2026 for Netflix mandate.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('skips declined transactions', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'AX-AXISBK',
          body:
              'Transaction of Rs.4,500 on Credit Card XX9012 was declined due to insufficient limit.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('produces identical fingerprints for same reference ID', () {
      final a = parser.parse(
        RawSmsMessage(
          sender: 'VM-HDFCBK',
          body: 'Rs.500 debited from A/c XX4321 to Swiggy Ref 9988776655.',
          timestamp: baseTime,
        ),
      );
      final b = parser.parse(
        RawSmsMessage(
          sender: 'HDFCBANK',
          body: 'INR 500.00 debited A/c XX4321 Swiggy UPI Ref 9988776655.',
          timestamp: baseTime,
        ),
      );
      expect(a.fingerprint, equals(b.fingerprint));
    });

    test('parseBulk splits multiple SMS messages separated by blank lines', () {
      final results = parser.parseBulk(
        'VM-HDFCBK: Rs.540 debited from A/c XX4321 to Swiggy via UPI.\n\n'
        'JD-AXISBK: Pre-approved loan of Rs.5,00,000! Apply now.\n\n'
        'AD-ICICIB: Rs.10,000 debited from Acct XX8841 to Zerodha Broking.',
      );
      expect(results.length, 3);
      expect(results[0].isTransaction, isTrue);
      expect(results[1].isTransaction, isFalse);
      expect(results[2].isTransaction, isTrue);
    });

    test('skips loan offer SMS even when it says credited and mentions A/c', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VM-HDFCBK',
          body:
              'Congrats! Pre-approved personal loan of Rs.5,00,000! Get funds credited to A/c XX4321 in 5 mins. Apply now.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('skips voucher and offer promos containing sent/worth/off/T&C', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'JM-SWIGGY',
          body:
              'Sent you a voucher worth Rs.500! Flat 50% off on orders. Use code SAVE50. T&C apply.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('skips EMI marketing SMS with interest rate and shortlink', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'AX-BAJAJF',
          body:
              'Get loan up to Rs.3,00,000 at 10.49% p.a. Zero processing fee. EMI starting at Rs.3,999. Click https://bit.ly/abc123',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('skips TRAI DLT promotional headers ending with -P', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'AD-HDFCBK-P',
          body: 'Rs.1,000 debited from A/c XX4321 via UPI Ref 123456789.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
      expect(res.skipReason, contains('-P'));
    });

    test('skips debit/credit-like text with no account, card, rail, or ref context', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VK-BRANDS',
          body: 'You paid Rs.999 for great style? Check out our new collection today!',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isFalse);
    });

    test('still parses genuine Home Loan EMI auto-debit with A/c and Ref', () {
      final res = parser.parse(
        RawSmsMessage(
          sender: 'VM-HDFCBK',
          body:
              'Rs.34,500.00 debited from A/c XX4321 towards Home Loan EMI on 05-12-2026. Ref 612300998877. Avl Bal Rs.1,10,000.',
          timestamp: baseTime,
        ),
      );
      expect(res.isTransaction, isTrue);
      expect(res.amount, closeTo(34500.0, 0.001));
      expect(res.isDebit, isTrue);
    });
  });
}
