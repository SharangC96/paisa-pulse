import 'package:intl/intl.dart';

class FormatUtils {
  FormatUtils._();

  static final NumberFormat _inrWhole = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _inrDecimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final DateFormat _shortDate = DateFormat('d MMM');
  static final DateFormat _monthYear = DateFormat('MMMM yyyy');
  static final DateFormat _shortMonth = DateFormat('MMM');
  static final DateFormat _timeFormat = DateFormat('h:mm a');
  static final DateFormat _dateTimeFormat = DateFormat('d MMM, h:mm a');
  static final DateFormat _fullDate = DateFormat('EEE, d MMM yyyy');

  static String currency(double amount, {bool showDecimals = false}) {
    final abs = amount.abs();
    final hasFraction = (abs - abs.roundToDouble()).abs() > 0.005;
    final formatted = (showDecimals && hasFraction)
        ? _inrDecimal.format(abs)
        : _inrWhole.format(abs);
    return amount < 0 ? '-$formatted' : formatted;
  }

  static String compactCurrency(double amount) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 10000000) {
      return '$sign₹${(abs / 10000000).toStringAsFixed(1)}Cr';
    }
    if (abs >= 100000) {
      return '$sign₹${(abs / 100000).toStringAsFixed(1)}L';
    }
    if (abs >= 1000) {
      final k = abs / 1000;
      return '$sign₹${k >= 10 ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}K';
    }
    return '$sign₹${abs.toStringAsFixed(0)}';
  }

  static String shortDate(DateTime date) => _shortDate.format(date);

  static String monthYear(DateTime date) => _monthYear.format(date);

  static String shortMonth(DateTime date) => _shortMonth.format(date);

  static String time(DateTime date) => _timeFormat.format(date);

  static String dateTime(DateTime date) => _dateTimeFormat.format(date);

  static String fullDate(DateTime date) => _fullDate.format(date);

  static String relativeDayLabel(DateTime date, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final d = DateTime(date.year, date.month, date.day);
    final today = DateTime(ref.year, ref.month, ref.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff > 1 && diff < 7) return DateFormat('EEEE').format(date);
    return _fullDate.format(date);
  }
}
