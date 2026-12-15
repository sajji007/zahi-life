/// Small, dependency-free date helpers used across modules.
class Dates {
  const Dates._();

  static DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime endOfDay(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59);
  static DateTime startOfWeek(DateTime d, {int firstWeekday = DateTime.monday}) {
    final s = startOfDay(d);
    final diff = (s.weekday - firstWeekday) % 7;
    return s.subtract(Duration(days: diff));
  }

  static DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);
  static DateTime startOfNextMonth(DateTime d) => DateTime(d.year, d.month + 1);
  static DateTime startOfYear(DateTime d) => DateTime(d.year);

  static String ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String ym(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  static bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Adds months keeping the day clamped to the last day of the target month
  /// (Jan 31 + 1 month = Feb 28/29).
  static DateTime addMonths(DateTime d, int months, {int? anchorDay}) {
    final total = d.month - 1 + months;
    final year = d.year + (total >= 0 ? total ~/ 12 : ((total + 1) ~/ 12) - 1);
    final month = total % 12 + 1;
    final last = DateTime(year, month + 1, 0).day;
    final day = (anchorDay ?? d.day).clamp(1, last);
    return DateTime(year, month, day, d.hour, d.minute, d.second);
  }
}
