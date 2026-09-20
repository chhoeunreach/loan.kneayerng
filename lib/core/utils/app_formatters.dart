import 'package:intl/intl.dart';

class AppFormatters {
  static double parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  static String formatMoney(dynamic amount, String currency) {
    final val = parseDouble(amount);
    if (currency.toUpperCase() == 'KHR') {
      final formatter = NumberFormat.currency(
        symbol: '៛ ',
        locale: 'km_KH',
        decimalDigits: 0,
      );
      return formatter.format(val);
    } else {
      final formatter = NumberFormat.currency(
        symbol: '\$ ',
        locale: 'en_US',
        decimalDigits: 2,
      );
      return formatter.format(val);
    }
  }

  static String formatDate(dynamic date) {
    if (date == null || date.toString().isEmpty) return '';
    try {
      DateTime dt;
      if (date is DateTime) {
        dt = date;
      } else {
        dt = DateTime.parse(date.toString());
      }
      return DateFormat('yyyy-MM-dd').format(dt);
    } catch (e) {
      return date.toString();
    }
  }

  static String formatDateTime(dynamic date) {
    if (date == null || date.toString().isEmpty) return '';
    try {
      DateTime dt;
      if (date is DateTime) {
        dt = date;
      } else {
        dt = DateTime.parse(date.toString());
      }
      return DateFormat('yyyy-MM-dd HH:mm:ss').format(dt);
    } catch (e) {
      return date.toString();
    }
  }
}
