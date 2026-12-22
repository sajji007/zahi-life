import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/islam/prayer_log.dart';
import 'package:zahi_life/features/islam/prayer_times.dart';

void main() {
  final today = DateTime(2026, 12, 22);
  PrayerLog full(PrayerLog l, DateTime d, [PrayerMark m = PrayerMark.onTime]) {
    for (final p in fivePrayers) {
      l = l.withMark(d, p, m);
    }
    return l;
  }

  test('marking and clearing a prayer', () {
    var l = const PrayerLog().withMark(today, Prayer.fajr, PrayerMark.jamaat);
    expect(l.markOf(today, Prayer.fajr), PrayerMark.jamaat);
    expect(l.prayedOn(today), 1);
    l = l.withMark(today, Prayer.fajr, null);
    expect(l.days, isEmpty);
    expect(l.withMark(today, Prayer.sunrise, PrayerMark.onTime).days, isEmpty);
  });

  test('a missed prayer adds one qaza and changing it takes it off', () {
    var l = const PrayerLog().withMark(today, Prayer.asr, PrayerMark.missed);
    expect(l.qazaOf(Prayer.asr), 1);
    l = l.withMark(today, Prayer.asr, PrayerMark.missed);
    expect(l.qazaOf(Prayer.asr), 1);
    l = l.withMark(today, Prayer.asr, PrayerMark.late);
    expect(l.qazaOf(Prayer.asr), 0);
    expect(l.withQaza(Prayer.isha, -4).qazaOf(Prayer.isha), 0);
  });

  test('streak: an unfinished today does not break it, a missed prayer does, excused days keep it', () {
    var l = const PrayerLog();
    l = full(l, DateTime(2026, 12, 21));
    l = full(l, DateTime(2026, 12, 20), PrayerMark.excused);
    l = full(l, DateTime(2026, 12, 19));
    expect(l.streak(today), 3);
    expect(full(l, today).streak(today), 4);
    l = l.withMark(DateTime(2026, 12, 20), Prayer.fajr, PrayerMark.missed);
    expect(l.streak(today), 1);
  });

  test('round trip and bad data', () {
    final l = full(const PrayerLog(), today).withQaza(Prayer.fajr, 7).withFast(today, true).withQazaFasts(3);
    expect(PrayerLog.fromJson(l.toJson()).toJson(), l.toJson());
    final b = PrayerLog.fromJson({'days': {'2026-12-22': 'zz', 'x': 'ooooo'}, 'qaza': {'fajr': -2}, 'fasts': ['no', 4], 'qazaFasts': 'a'});
    expect(b.toJson(), const PrayerLog().toJson());
  });

  test('prayers counted between dates', () {
    final l = full(full(const PrayerLog(), today), DateTime(2026, 12, 14));
    expect(l.prayedBetween(DateTime(2026, 12, 21), DateTime(2026, 12, 28)), 5);
  });
}
