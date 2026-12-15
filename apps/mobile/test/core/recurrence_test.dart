import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/dates.dart';
import 'package:zahi_life/core/recurrence.dart';

void main() {
  final start = DateTime(2025, 1, 31, 9);

  test('one-time yields only the start', () {
    expect(RecurrenceRule.once.occurrences(start, from: DateTime(2025)), [start]);
    expect(RecurrenceRule.once.occurrences(start, from: DateTime(2025, 2)), isEmpty);
  });

  test('daily keeps wall-clock time', () {
    final o = RecurrenceRule.daily.occurrences(start, from: start, limit: 3);
    expect(o, [DateTime(2025, 1, 31, 9), DateTime(2025, 2, 1, 9), DateTime(2025, 2, 2, 9)]);
  });

  test('monthly clamps to the end of short months and returns to the anchor', () {
    final o = RecurrenceRule.monthly.occurrences(start, from: start, limit: 3);
    expect(o, [DateTime(2025, 1, 31, 9), DateTime(2025, 2, 28, 9), DateTime(2025, 3, 31, 9)]);
  });

  test('yearly on Feb 29', () {
    final o = RecurrenceRule.yearly.occurrences(DateTime(2024, 2, 29, 8), from: DateTime(2024), limit: 2);
    expect(o, [DateTime(2024, 2, 29, 8), DateTime(2025, 2, 28, 8)]);
  });

  test('weekly with weekdays', () {
    const r = RecurrenceRule(freq: RecurrenceFreq.weekly, weekdays: [1, 3]); // Mon, Wed
    final o = r.occurrences(DateTime(2025, 12, 15, 7), from: DateTime(2025, 12, 15), limit: 4);
    expect(o.map((d) => d.weekday).toList(), [1, 3, 1, 3]);
    expect(o.first, DateTime(2025, 12, 15, 7));
  });

  test('every N days, count and until limits', () {
    const r = RecurrenceRule(freq: RecurrenceFreq.everyNDays, interval: 3, count: 3);
    expect(r.occurrences(DateTime(2025, 1, 1), from: DateTime(2024), limit: 10).length, 3);
    final u = RecurrenceRule(freq: RecurrenceFreq.daily, until: DateTime(2025, 1, 3, 23));
    expect(u.occurrences(DateTime(2025, 1, 1, 9), from: DateTime(2024)).length, 3);
  });

  test('encode/decode round trip and corrupt input is safe', () {
    const r = RecurrenceRule(freq: RecurrenceFreq.weekly, interval: 2, weekdays: [5]);
    final d = RecurrenceRule.decode(r.encode());
    expect(d.freq, RecurrenceFreq.weekly);
    expect(d.interval, 2);
    expect(d.weekdays, [5]);
    expect(RecurrenceRule.decode('{bad json').freq, RecurrenceFreq.none);
    expect(RecurrenceRule.once.encode(), isNull);
  });

  test('nextAfter', () {
    expect(RecurrenceRule.daily.nextAfter(start, DateTime(2025, 2, 1, 9)), DateTime(2025, 2, 2, 9));
    expect(RecurrenceRule.once.nextAfter(start, start), isNull);
  });

  test('date helpers', () {
    expect(Dates.addMonths(DateTime(2025, 12, 31), 2), DateTime(2026, 2, 28));
    expect(Dates.addMonths(DateTime(2025, 1, 15), -1), DateTime(2024, 12, 15));
    expect(Dates.startOfWeek(DateTime(2025, 12, 17)), DateTime(2025, 12, 15));
  });
}
