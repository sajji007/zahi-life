import 'package:intl/intl.dart';

import 'digits.dart';

/// Money is stored as integer minor units (e.g. paisa) to avoid rounding bugs.
class Money {
  const Money._();

  static const _noMinor = {'JPY', 'KRW', 'IDR', 'VND', 'CLP', 'ISK', 'UGX'};

  static int factor(String currency) => _noMinor.contains(currency) ? 1 : 100;

  static int toMinor(num major, String currency) => (major * factor(currency)).round();
  static double toMajor(int minor, String currency) => minor / factor(currency);

  /// Parses user input like "1,500" or "1500.50". Returns null when invalid or
  /// not positive.
  static int? parse(String input, String currency) {
    final cleaned = latinDigits(input).replaceAll(RegExp(r'[,\s]'), '');
    final v = double.tryParse(cleaned);
    if (v == null || v <= 0 || v.isNaN || v.isInfinite) return null;
    return toMinor(v, currency);
  }

  static String format(int minor, String currency, {String? locale}) {
    final f = NumberFormat.simpleCurrency(name: currency, locale: locale);
    final major = toMajor(minor, currency);
    final pattern = NumberFormat.currency(
      name: currency,
      symbol: f.currencySymbol,
      locale: locale,
      decimalDigits: major == major.roundToDouble() ? 0 : 2,
    );
    return pattern.format(major);
  }
}
