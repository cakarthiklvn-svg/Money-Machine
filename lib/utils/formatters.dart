import 'package:intl/intl.dart';

class Formatters {
  static final _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final _compactCurrencyFormat = NumberFormat.compactCurrency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 1,
  );

  static final _numberFormat = NumberFormat('#,##,##0.00', 'en_IN');
  static final _percentFormat = NumberFormat('+#,##0.00;-#,##0.00', 'en_IN');
  static final _dateFormat = DateFormat('dd MMM yyyy');
  static final _timeFormat = DateFormat('hh:mm:ss a');
  static final _dateTimeFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final _shortDateFormat = DateFormat('dd/MM');
  static final _signalDateFormat = DateFormat('dd-MM-yy');

  static String currency(double value) => _currencyFormat.format(value);
  static String compactCurrency(double value) =>
      _compactCurrencyFormat.format(value);
  static String number(double value) => _numberFormat.format(value);
  static String percent(double value) => '${_percentFormat.format(value)}%';
  static String date(DateTime dt) => _dateFormat.format(dt);
  static String shortDate(DateTime dt) => _shortDateFormat.format(dt);
  static String signalDate(DateTime dt) => _signalDateFormat.format(dt);
  static String time(DateTime dt) => _timeFormat.format(dt);
  static String dateTime(DateTime dt) => _dateTimeFormat.format(dt);

  static String changeWithSign(double value) {
    final sign = value >= 0 ? '+' : '';
    return '$sign${_numberFormat.format(value)}';
  }
}
