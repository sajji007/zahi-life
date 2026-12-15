import 'dart:convert';

import 'dates.dart';

enum RecurrenceFreq { none, daily, weekly, monthly, yearly, everyNDays }

/// Recurrence rule stored as JSON on reminders, tasks, bills and lists.
/// Occurrences are computed in local wall-clock time so "9 AM daily" stays
/// 9 AM across daylight-saving changes.
class RecurrenceRule {
  const RecurrenceRule({
    this.freq = RecurrenceFreq.none,
    this.interval = 1,
    this.weekdays = const [],
    this.until,
    this.count,
  }) : assert(interval > 0);

  final RecurrenceFreq freq;
  final int interval;

  /// ISO weekdays (1 = Monday ... 7 = Sunday), used by weekly rules.
  final List<int> weekdays;
  final DateTime? until;
  final int? count;

  static const once = RecurrenceRule();
  static const daily = RecurrenceRule(freq: RecurrenceFreq.daily);
  static const weekly = RecurrenceRule(freq: RecurrenceFreq.weekly);
  static const monthly = RecurrenceRule(freq: RecurrenceFreq.monthly);
  static const yearly = RecurrenceRule(freq: RecurrenceFreq.yearly);

  bool get repeats => freq != RecurrenceFreq.none;

  String? encode() => repeats
      ? jsonEncode({
          'f': freq.name,
          'i': interval,
          if (weekdays.isNotEmpty) 'w': weekdays,
          if (until != null) 'u': until!.toIso8601String(),
          if (count != null) 'c': count,
        })
      : null;

  static RecurrenceRule decode(String? s) {
    if (s == null || s.isEmpty) return once;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return RecurrenceRule(
        freq: RecurrenceFreq.values.firstWhere((f) => f.name == m['f'], orElse: () => RecurrenceFreq.none),
        interval: ((m['i'] as num?)?.toInt() ?? 1).clamp(1, 1000),
        weekdays: ((m['w'] as List?) ?? const []).map((e) => (e as num).toInt()).where((d) => d >= 1 && d <= 7).toList(),
        until: m['u'] == null ? null : DateTime.tryParse(m['u'] as String),
        count: (m['c'] as num?)?.toInt(),
      );
    } catch (_) {
      return once;
    }
  }

  /// Returns occurrences at or after [from] (inclusive), starting from the
  /// series anchor [start], at most [limit] items.
  List<DateTime> occurrences(DateTime start, {required DateTime from, int limit = 10, DateTime? to}) {
    final out = <DateTime>[];
    var index = 0;
    for (final occ in _iterate(start)) {
      index++;
      if (count != null && index > count!) break;
      if (until != null && occ.isAfter(until!)) break;
      if (to != null && occ.isAfter(to)) break;
      if (!occ.isBefore(from)) {
        out.add(occ);
        if (out.length >= limit) break;
      }
      if (index > 100000) break; // safety net
    }
    return out;
  }

  DateTime? nextAfter(DateTime start, DateTime after) {
    final list = occurrences(start, from: after.add(const Duration(seconds: 1)), limit: 1);
    return list.isEmpty ? null : list.first;
  }

  Iterable<DateTime> _iterate(DateTime start) sync* {
    switch (freq) {
      case RecurrenceFreq.none:
        yield start;
      case RecurrenceFreq.daily:
      case RecurrenceFreq.everyNDays:
        for (var i = 0;; i++) {
          yield DateTime(start.year, start.month, start.day + i * interval, start.hour, start.minute);
        }
      case RecurrenceFreq.weekly:
        final days = weekdays.isEmpty ? [start.weekday] : (weekdays.toSet().toList()..sort());
        final weekStart = Dates.startOfWeek(start);
        for (var w = 0;; w += interval) {
          for (final d in days) {
            final occ = DateTime(weekStart.year, weekStart.month, weekStart.day + w * 7 + (d - 1), start.hour, start.minute);
            if (!occ.isBefore(start)) yield occ;
          }
        }
      case RecurrenceFreq.monthly:
        for (var i = 0;; i++) {
          yield Dates.addMonths(start, i * interval, anchorDay: start.day);
        }
      case RecurrenceFreq.yearly:
        for (var i = 0;; i++) {
          yield Dates.addMonths(start, i * 12 * interval, anchorDay: start.day);
        }
    }
  }

  String describe() => switch (freq) {
        RecurrenceFreq.none => 'Once',
        RecurrenceFreq.daily => interval == 1 ? 'Daily' : 'Every $interval days',
        RecurrenceFreq.everyNDays => 'Every $interval days',
        RecurrenceFreq.weekly => interval == 1 ? 'Weekly' : 'Every $interval weeks',
        RecurrenceFreq.monthly => interval == 1 ? 'Monthly' : 'Every $interval months',
        RecurrenceFreq.yearly => 'Yearly',
      };
}
