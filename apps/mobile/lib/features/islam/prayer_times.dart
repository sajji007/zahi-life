import 'dart:math' as math;

/// Offline prayer-time calculation. Standard astronomical method (sun
/// declination and equation of time, as used by the well known PrayTimes
/// algorithm). No network and no location history: it needs only the
/// latitude/longitude the person saved.
enum CalcMethod { karachi, mwl, isna, egypt, ummAlQura }

enum AsrSchool { hanafi, shafi }

enum Prayer { fajr, sunrise, dhuhr, asr, maghrib, isha }

class MethodParams {
  const MethodParams(this.fajrAngle, {this.ishaAngle, this.ishaMinutes});
  final double fajrAngle;
  final double? ishaAngle;
  final int? ishaMinutes; // fixed minutes after maghrib (Umm al-Qura)
}

const methodParams = <CalcMethod, MethodParams>{
  CalcMethod.karachi: MethodParams(18, ishaAngle: 18),
  CalcMethod.mwl: MethodParams(18, ishaAngle: 17),
  CalcMethod.isna: MethodParams(15, ishaAngle: 15),
  CalcMethod.egypt: MethodParams(19.5, ishaAngle: 17.5),
  CalcMethod.ummAlQura: MethodParams(18.5, ishaMinutes: 90),
};

class PrayerDay {
  PrayerDay(this.date, this.times);
  final DateTime date;
  final Map<Prayer, DateTime> times;

  DateTime operator [](Prayer p) => times[p]!;

  /// The next prayer (not sunrise) at or after [now], or null after isha.
  (Prayer, DateTime)? nextAfter(DateTime now) {
    for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
      if (!times[p]!.isBefore(now)) return (p, times[p]!);
    }
    return null;
  }
}

class PrayerCalculator {
  PrayerCalculator({
    required this.latitude,
    required this.longitude,
    this.method = CalcMethod.karachi,
    this.school = AsrSchool.hanafi,
    this.adjustMinutes = const {},
  });

  final double latitude;
  final double longitude;
  final CalcMethod method;
  final AsrSchool school;
  final Map<Prayer, int> adjustMinutes;

  static double _dtr(double d) => d * math.pi / 180;
  static double _rtd(double r) => r * 180 / math.pi;
  static double _sin(double d) => math.sin(_dtr(d));
  static double _cos(double d) => math.cos(_dtr(d));
  static double _tan(double d) => math.tan(_dtr(d));
  static double _arcsin(double x) => _rtd(math.asin(x));
  static double _arccos(double x) => _rtd(math.acos(x));
  static double _arctan2(double y, double x) => _rtd(math.atan2(y, x));
  static double _arccot(double x) => _rtd(math.atan(1 / x));
  static double _fix(double a, double b) {
    final r = a - b * (a / b).floorToDouble();
    return r < 0 ? r + b : r;
  }

  static double _julian(int y, int m, int d) {
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floorToDouble() + (30.6001 * (m + 1)).floorToDouble() + d + b - 1524.5;
  }

  /// (declination, equation of time) for a julian date.
  static (double, double) _sun(double jd) {
    final d = jd - 2451545.0;
    final g = _fix(357.529 + 0.98560028 * d, 360);
    final q = _fix(280.459 + 0.98564736 * d, 360);
    final l = _fix(q + 1.915 * _sin(g) + 0.020 * _sin(2 * g), 360);
    final e = 23.439 - 0.00000036 * d;
    final ra = _arctan2(_cos(e) * _sin(l), _cos(l)) / 15;
    final eqt = q / 15 - _fix(ra, 24);
    final decl = _arcsin(_sin(e) * _sin(l));
    return (decl, eqt);
  }

  /// Computes the day's times. [utcOffset] defaults to the device offset for
  /// that date (handles any daylight saving).
  PrayerDay forDate(DateTime date, {Duration? utcOffset}) {
    final offset = utcOffset ?? DateTime(date.year, date.month, date.day, 12).timeZoneOffset;
    final jd = _julian(date.year, date.month, date.day) - longitude / (15 * 24);
    double midDay(double t) => _fix(12 - _sun(jd + t).$2, 24);
    double angleTime(double angle, double t, {bool ccw = false}) {
      final decl = _sun(jd + t).$1;
      final noon = midDay(t);
      final cosT = (-_sin(angle) - _sin(decl) * _sin(latitude)) / (_cos(decl) * _cos(latitude));
      if (cosT.isNaN || cosT < -1 || cosT > 1) return double.nan;
      final tt = _arccos(cosT) / 15;
      return noon + (ccw ? -tt : tt);
    }

    double asr(double t) {
      final decl = _sun(jd + t).$1;
      final factor = school == AsrSchool.hanafi ? 2 : 1;
      final angle = -_arccot(factor + _tan((latitude - decl).abs()));
      return angleTime(angle, t);
    }

    final p = methodParams[method]!;
    // first guesses as day portions
    var fajr = angleTime(p.fajrAngle, 5 / 24, ccw: true);
    final sunrise = angleTime(0.833, 6 / 24, ccw: true);
    final dhuhr = midDay(12 / 24);
    final asrT = asr(13 / 24);
    final sunset = angleTime(0.833, 18 / 24);
    final maghrib = sunset;
    var isha = p.ishaMinutes != null ? maghrib + p.ishaMinutes! / 60 : angleTime(p.ishaAngle!, 18 / 24);

    // High latitudes: when the sun never goes deep enough, use the
    // "angle-based" share of the night (a common, accepted fallback).
    final night = 24 - (sunset - sunrise);
    if (fajr.isNaN || sunrise - fajr > night * p.fajrAngle / 60) fajr = sunrise - night * p.fajrAngle / 60;
    if (p.ishaMinutes == null) {
      final ia = p.ishaAngle!;
      if (isha.isNaN || isha - sunset > night * ia / 60) isha = sunset + night * ia / 60;
    }

    final tz = offset.inMinutes / 60;
    DateTime toTime(double hours, Prayer pr) {
      var h = hours + tz - longitude / 15;
      final mins = (h * 60).round() + (adjustMinutes[pr] ?? 0);
      return DateTime(date.year, date.month, date.day).add(Duration(minutes: mins));
    }

    return PrayerDay(DateTime(date.year, date.month, date.day), {
      Prayer.fajr: toTime(fajr, Prayer.fajr),
      Prayer.sunrise: toTime(sunrise, Prayer.sunrise),
      Prayer.dhuhr: toTime(dhuhr, Prayer.dhuhr),
      Prayer.asr: toTime(asrT, Prayer.asr),
      Prayer.maghrib: toTime(maghrib, Prayer.maghrib),
      Prayer.isha: toTime(isha, Prayer.isha),
    });
  }
}

/// Qibla direction (degrees clockwise from true north) from a point to the Kaaba.
double qiblaBearing(double lat, double lng) {
  const kLat = 21.4225, kLng = 39.8262;
  final p1 = lat * math.pi / 180, p2 = kLat * math.pi / 180;
  final dl = (kLng - lng) * math.pi / 180;
  final y = math.sin(dl) * math.cos(p2);
  final x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl);
  final b = math.atan2(y, x) * 180 / math.pi;
  return (b + 360) % 360;
}
