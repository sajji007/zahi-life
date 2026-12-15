import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../app/providers.dart';
import '../core/dates.dart';
import '../core/money.dart';

/// Locale-aware formatting for dates, times and money.
class Fmt {
  Fmt(this.locale, this.currency);
  final String locale;
  final String currency;

  String money(int minor, [String? cur]) => Money.format(minor, cur ?? currency, locale: locale);
  String date(DateTime d) => DateFormat.yMMMd(locale).format(d);
  String shortDate(DateTime d) => DateFormat.MMMd(locale).format(d);
  String weekdayDate(DateTime d) => DateFormat.MMMEd(locale).format(d);
  String time(DateTime d) => DateFormat.jm(locale).format(d);
  String dateTime(DateTime d) => '${date(d)}, ${time(d)}';
  String month(DateTime d) => DateFormat.yMMMM(locale).format(d);
  String number(num n) => NumberFormat.decimalPattern(locale).format(n);
  String minutes(int m) => time(DateTime(2000, 1, 1, m ~/ 60, m % 60));

  /// "Today 5:00 PM", "Tomorrow 9:00 AM" or a full date.
  String relative(DateTime d, {required String today, required String tomorrow, required String yesterday, DateTime? now}) {
    final n = now ?? DateTime.now();
    final t = (d.hour == 0 && d.minute == 0) ? '' : ' ${time(d)}';
    if (Dates.sameDay(d, n)) return '$today$t';
    if (Dates.sameDay(d, n.add(const Duration(days: 1)))) return '$tomorrow$t';
    if (Dates.sameDay(d, n.subtract(const Duration(days: 1)))) return '$yesterday$t';
    return '${weekdayDate(d)}$t';
  }
}

final fmtProvider = Provider<Fmt>((ref) {
  final s = ref.watch(settingsProvider);
  return Fmt(s.language == 'ur' ? 'ur' : 'en', s.currency);
});
