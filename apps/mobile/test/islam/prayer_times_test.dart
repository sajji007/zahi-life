import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/islam/prayer_times.dart';

/// Reference times come from the independent "astral" sun library
/// (sunrise/noon/sunset, 18° dawn/dusk, and the asr shadow rule), 2026-12-15.
void main() {
  const pk = Duration(hours: 5);
  String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  void near(DateTime got, String want, {int tol = 2}) {
    final p = want.split(':');
    final w = DateTime(got.year, got.month, got.day, int.parse(p[0]), int.parse(p[1]));
    expect(got.difference(w).inMinutes.abs() <= tol, isTrue, reason: 'got ${hm(got)}, want $want');
  }

  test('Karachi, 15 Dec 2026, Karachi method, Hanafi', () {
    final d = PrayerCalculator(latitude: 24.8607, longitude: 67.0011).forDate(DateTime(2026, 12, 15), utcOffset: pk);
    near(d[Prayer.fajr], '05:47');
    near(d[Prayer.sunrise], '07:09');
    near(d[Prayer.dhuhr], '12:27');
    near(d[Prayer.asr], '16:09');
    near(d[Prayer.maghrib], '17:45');
    near(d[Prayer.isha], '19:06');
  });

  test('Shafi asr is earlier', () {
    final d = PrayerCalculator(latitude: 24.8607, longitude: 67.0011, school: AsrSchool.shafi)
        .forDate(DateTime(2026, 12, 15), utcOffset: pk);
    near(d[Prayer.asr], '15:26');
  });

  test('Summer day near Bahawalpur, 21 Jun 2027', () {
    final d = PrayerCalculator(latitude: 29.0, longitude: 72.0).forDate(DateTime(2027, 6, 21), utcOffset: pk);
    near(d[Prayer.fajr], '03:39');
    near(d[Prayer.sunrise], '05:14');
    near(d[Prayer.dhuhr], '12:14');
    near(d[Prayer.asr], '17:05');
    near(d[Prayer.maghrib], '19:13');
    near(d[Prayer.isha], '20:49');
  });

  test('Umm al-Qura isha is 90 minutes after maghrib', () {
    final d = PrayerCalculator(latitude: 21.42, longitude: 39.83, method: CalcMethod.ummAlQura)
        .forDate(DateTime(2026, 12, 15), utcOffset: const Duration(hours: 3));
    expect(d[Prayer.isha].difference(d[Prayer.maghrib]).inMinutes, 90);
  });

  test('manual minute adjustment', () {
    final c = PrayerCalculator(latitude: 24.86, longitude: 67.0, adjustMinutes: const {Prayer.fajr: 3});
    final a = PrayerCalculator(latitude: 24.86, longitude: 67.0).forDate(DateTime(2026, 12, 15), utcOffset: pk);
    expect(c.forDate(DateTime(2026, 12, 15), utcOffset: pk)[Prayer.fajr].difference(a[Prayer.fajr]).inMinutes, 3);
  });

  test('next prayer', () {
    final d = PrayerCalculator(latitude: 24.8607, longitude: 67.0011).forDate(DateTime(2026, 12, 15), utcOffset: pk);
    expect(d.nextAfter(DateTime(2026, 12, 15, 13))!.$1, Prayer.asr);
    expect(d.nextAfter(DateTime(2026, 12, 15, 23)), isNull);
  });

  test('qibla from Karachi and Lahore', () {
    expect(qiblaBearing(24.8607, 67.0011), closeTo(267.6, 1.0));
    expect(qiblaBearing(31.5204, 74.3587), closeTo(260.4, 0.5));
  });
}
