import '../models/raw_sms.dart';
import '../models/transaction.dart';
import '../models/user_account.dart';

/// Realistic Indian bank, credit card, and UPI SMS messages (including OTPs,
/// promotional spam, self-transfer pairs, CC bill payments, and investments)
/// for testing the parser and exploring the app right away.
class SampleData {
  SampleData._();

  static List<UserAccount> sampleAccounts() => const [
        UserAccount(
          id: 'acct-hdfc',
          label: 'HDFC Savings',
          bankName: 'HDFC',
          last4: '4321',
          upiVpa: 'sharang@okhdfcbank',
          holderAliases: ['Sharang'],
          accountType: AccountType.savings,
        ),
        UserAccount(
          id: 'acct-icici',
          label: 'ICICI Savings',
          bankName: 'ICICI',
          last4: '8841',
          upiVpa: 'sharang@okicici',
          holderAliases: ['Sharang'],
          accountType: AccountType.savings,
        ),
        UserAccount(
          id: 'acct-axis-cc',
          label: 'Axis Atlas CC',
          bankName: 'Axis',
          last4: '9012',
          accountType: AccountType.creditCard,
        ),
      ];

  static List<RawSmsMessage> sampleSmsBatch({DateTime? nowOverride}) {
    final now = nowOverride ?? DateTime.now();
    DateTime daysAgo(int days, {int hour = 13, int minute = 15}) {
      final d = now.subtract(Duration(days: days));
      return DateTime(d.year, d.month, d.day, hour, minute);
    }

    return [
      // Salary credit
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'INR 1,45,000.00 credited to A/c XX4321 on ${daysAgo(18).day}-${daysAgo(18).month}-${daysAgo(18).year} from ACME TECH INDIA PVT LTD towards SALARY. Avl Bal: INR 2,18,450.25.',
        timestamp: daysAgo(18, hour: 10, minute: 5),
        source: TransactionSource.demo,
      ),
      // Self-transfer pair: HDFC -> ICICI
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.25,000.00 debited from A/c XX4321 on ${daysAgo(16).day}/${daysAgo(16).month}/${daysAgo(16).year} via IMPS Ref 612399881101 to A/c XX8841. Avl bal Rs.1,93,450.25.',
        timestamp: daysAgo(16, hour: 11, minute: 20),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AD-ICICIB',
        body:
            'ICICI Bank Acct XX8841 credited with Rs 25,000.00 on ${daysAgo(16).day}-${daysAgo(16).month}-${daysAgo(16).year}; IMPS Ref 612399881101 from HDFC XX4321. Avl bal Rs.64,120.00.',
        timestamp: daysAgo(16, hour: 11, minute: 22),
        source: TransactionSource.demo,
      ),
      // Investments (must be excluded from expenses!)
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Dear Customer, Rs.15,000.00 debited from A/c XX4321 towards ICCL Mutual Fund SIP via UPI Ref 612400112233. Groww MF Order.',
        timestamp: daysAgo(15, hour: 9, minute: 30),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AD-ICICIB',
        body:
            'Rs 10,000.00 debited from Acct XX8841 to Zerodha Broking via UPI Ref 612400445566 for Equity fund transfer.',
        timestamp: daysAgo(12, hour: 10, minute: 15),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-SBIINB',
        body:
            'Your FD of INR 50,000.00 has been created from A/c XX4321. Fixed Deposit Ref FD987654321.',
        timestamp: daysAgo(10, hour: 14, minute: 0),
        source: TransactionSource.demo,
      ),
      // Credit Card bill payment (self-transfer — excluded to avoid double count!)
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.18,450.00 debited from A/c XX4321 towards CRED Club Credit Card Bill Payment Ref 612455667788.',
        timestamp: daysAgo(9, hour: 16, minute: 40),
        source: TransactionSource.demo,
      ),
      // OTP & Promo spam (must be skipped!)
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            '482910 is your OTP for transaction of Rs. 2,499 at Amazon. Do not share with anyone.',
        timestamp: daysAgo(8, hour: 18, minute: 10),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'JD-AXISBK',
        body:
            'Pre-approved Instant Loan of Rs.5,00,000 just for you! Apply now at low interest rate. T&C apply.',
        timestamp: daysAgo(8, hour: 12, minute: 0),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VK-SBICRD',
        body:
            'Reminder: Total amount due on SBI Card XX1122 is Rs.12,300.00 due date 29-12-2026. Please pay by due date.',
        timestamp: daysAgo(7, hour: 9, minute: 0),
        source: TransactionSource.demo,
      ),
      // Normal Expenses — Food, Groceries, Transport, Shopping, Bills, Health, Subscriptions
      RawSmsMessage(
        sender: 'AX-AXISBK',
        body:
            'INR 1,240.00 spent on Axis Bank Credit Card XX9012 at SWIGGY*BANGALORE on ${daysAgo(14).day}-${daysAgo(14).month}-${daysAgo(14).year}. Avl Limit INR 2,14,000.',
        timestamp: daysAgo(14, hour: 21, minute: 15),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Sent Rs.649.00 from HDFC Bank A/c XX4321 to VPA netflix.india@okaxis via UPI Ref 612500119900.',
        timestamp: daysAgo(13, hour: 8, minute: 0),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Sent Rs.1,890.00 from HDFC Bank A/c XX4321 to Blinkit via UPI Ref 612500229911.',
        timestamp: daysAgo(11, hour: 19, minute: 45),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AX-AXISBK',
        body:
            'INR 3,899.00 spent on Credit Card XX9012 at AMAZON.IN. Ref 612500338822.',
        timestamp: daysAgo(8, hour: 18, minute: 12),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.285.00 debited from A/c XX4321 to VPA uber.india@paytm via UPI Ref 612500447733.',
        timestamp: daysAgo(6, hour: 9, minute: 15),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.1,640.00 debited from A/c XX4321 towards BESCOM Electricity Bill via UPI Ref 612500556644.',
        timestamp: daysAgo(5, hour: 11, minute: 30),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AD-ICICIB',
        body:
            'Rs.240.00 debited from Acct XX8841 to Third Wave Coffee via UPI Ref 612500665555.',
        timestamp: daysAgo(4, hour: 17, minute: 10),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.1,420.00 debited from A/c XX4321 to Zomato via UPI Ref 612500774466.',
        timestamp: daysAgo(3, hour: 23, minute: 20), // late-night!
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AX-AXISBK',
        body:
            'INR 2,150.00 spent on Axis Bank Credit Card XX9012 at HPCL FUEL STATION. Avl Limit INR 2,08,000.',
        timestamp: daysAgo(2, hour: 16, minute: 5),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.780.00 debited from A/c XX4321 to Zepto via UPI Ref 612500883377.',
        timestamp: daysAgo(2, hour: 20, minute: 30),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.195.00 debited from A/c XX4321 to Rapido via UPI Ref 612500992288.',
        timestamp: daysAgo(1, hour: 9, minute: 50),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AD-ICICIB',
        body:
            'Rs.1,120.00 debited from Acct XX8841 to Apollo Pharmacy via UPI Ref 612501112299.',
        timestamp: daysAgo(1, hour: 18, minute: 40),
        source: TransactionSource.demo,
      ),
      // Refund
      RawSmsMessage(
        sender: 'AX-AXISBK',
        body:
            'INR 499.00 refunded to Axis Bank Credit Card XX9012 from AMAZON.IN. Ref 612501223300.',
        timestamp: daysAgo(1, hour: 20, minute: 10),
        source: TransactionSource.demo,
      ),
      // Today's expense
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Sent Rs.540.00 from HDFC Bank A/c XX4321 to Swiggy via UPI Ref 612501334411.',
        timestamp: DateTime(now.year, now.month, now.day, 12, 30),
        source: TransactionSource.demo,
      ),
      // Previous month comparison entries so deltas populate nicely
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.2,900.00 debited from A/c XX4321 to BigBasket via UPI Ref 611100112233.',
        timestamp: daysAgo(35, hour: 19, minute: 0),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'AX-AXISBK',
        body:
            'INR 6,450.00 spent on Axis Bank Credit Card XX9012 at MYNTRA. Ref 611100223344.',
        timestamp: daysAgo(38, hour: 15, minute: 20),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Sent Rs.649.00 from HDFC Bank A/c XX4321 to VPA netflix.india@okaxis via UPI Ref 611100334455.',
        timestamp: daysAgo(43, hour: 8, minute: 0),
        source: TransactionSource.demo,
      ),
      RawSmsMessage(
        sender: 'VM-HDFCBK',
        body:
            'Rs.4,200.00 debited from A/c XX4321 to Swiggy via UPI Ref 611100445566.',
        timestamp: daysAgo(33, hour: 21, minute: 0),
        source: TransactionSource.demo,
      ),
    ];
  }
}
