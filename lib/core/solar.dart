// Tempest Console
// FB Changed (20261212): created this file. It computes sunrise and sunset
// from the NOAA solar equations and the moon phase from a mean lunation. It is
// used only for display, not for any safety decision.

import 'dart:math' as math;

class SunTimes {
  SunTimes({this.sunrise, this.sunset, this.polarDay = false, this.polarNight = false});

  final DateTime? sunrise;
  final DateTime? sunset;
  final bool polarDay;
  final bool polarNight;
}

// FB Changed (20261215): the point on Earth where the sun is straight overhead.
// The latitude is the solar declination and the longitude is positive east.
class SubsolarPoint {
  const SubsolarPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

class Solar {
  /// NOAA solar calculation. Returns UTC times for the given civil date.
  static SunTimes times(DateTime date, double latitude, double longitude) {
    final utc = DateTime.utc(date.year, date.month, date.day);
    final dayOfYear = utc.difference(DateTime.utc(utc.year)).inDays + 1;
    final g = 2 * math.pi / 365.0 * (dayOfYear - 1 + 0.5);
    final eqTime = 229.18 *
        (0.000075 +
            0.001868 * math.cos(g) -
            0.032077 * math.sin(g) -
            0.014615 * math.cos(2 * g) -
            0.040849 * math.sin(2 * g));
    final decl = 0.006918 -
        0.399912 * math.cos(g) +
        0.070257 * math.sin(g) -
        0.006758 * math.cos(2 * g) +
        0.000907 * math.sin(2 * g) -
        0.002697 * math.cos(3 * g) +
        0.00148 * math.sin(3 * g);
    final latRad = latitude * math.pi / 180;
    final cosHa = math.cos(90.833 * math.pi / 180) /
            (math.cos(latRad) * math.cos(decl)) -
        math.tan(latRad) * math.tan(decl);
    if (cosHa > 1) {
      return SunTimes(polarNight: true);
    }
    if (cosHa < -1) {
      return SunTimes(polarDay: true);
    }
    final ha = math.acos(cosHa) * 180 / math.pi;
    final sunriseMinutes = 720 - 4 * (longitude + ha) - eqTime;
    final sunsetMinutes = 720 - 4 * (longitude - ha) - eqTime;
    return SunTimes(
      sunrise: utc.add(Duration(minutes: sunriseMinutes.round())),
      sunset: utc.add(Duration(minutes: sunsetMinutes.round())),
    );
  }

  /// FB Changed (20261215): where the sun is straight overhead at [time]. The
  /// NOAA solar equations give the declination (latitude) and the equation of
  /// time, which fixes the longitude. Longitude is positive east from -180 to
  /// 180 degrees. A bad time returns the equator at noon UTC, never a crash.
  static SubsolarPoint subsolarPoint(DateTime time) {
    try {
      final utc = time.toUtc();
      final jd = utc.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
      final t = (jd - 2451545.0) / 36525.0;
      final meanLongDeg =
          (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360.0;
      final meanLong = meanLongDeg * math.pi / 180.0;
      final meanAnomalyDeg =
          357.52911 + t * (35999.05029 - 0.0001537 * t);
      final meanAnomaly = meanAnomalyDeg * math.pi / 180.0;
      final ecc =
          0.016708634 - t * (0.000042037 + 0.0000001267 * t);
      final centre =
          math.sin(meanAnomaly) *
              (1.914602 - t * (0.004817 + 0.000014 * t)) +
          math.sin(2 * meanAnomaly) * (0.019993 - 0.000101 * t) +
          math.sin(3 * meanAnomaly) * 0.000289;
      final trueLong = meanLongDeg + centre;
      final omega = (125.04 - 1934.136 * t) * math.pi / 180.0;
      final apparentLong =
          (trueLong - 0.00569 - 0.00478 * math.sin(omega)) *
              math.pi /
              180.0;
      final meanObliquity =
          23.0 +
          (26.0 +
                  (21.448 -
                          t * (46.815 + t * (0.00059 - t * 0.001813))) /
                      60.0) /
              60.0;
      final obliquity =
          (meanObliquity + 0.00256 * math.cos(omega)) * math.pi / 180.0;
      final declination =
          math.asin(
                (math.sin(obliquity) * math.sin(apparentLong)).clamp(
                  -1.0,
                  1.0,
                ),
              ) *
              180.0 /
              math.pi;
      final y = math.pow(math.tan(obliquity / 2.0), 2).toDouble();
      final eqTimeMinutes =
          4.0 *
          (180.0 / math.pi) *
          (y * math.sin(2 * meanLong) -
              2.0 * ecc * math.sin(meanAnomaly) +
              4.0 *
                  ecc *
                  y *
                  math.sin(meanAnomaly) *
                  math.cos(2 * meanLong) -
              0.5 * y * y * math.sin(4 * meanLong) -
              1.25 * ecc * ecc * math.sin(2 * meanAnomaly));
      final utcMinutes =
          utc.hour * 60.0 +
          utc.minute +
          utc.second / 60.0 +
          utc.millisecond / 60000.0;
      var longitude = (720.0 - utcMinutes - eqTimeMinutes) / 4.0;
      longitude = ((longitude + 180.0) % 360.0 + 360.0) % 360.0 - 180.0;
      if (declination.isFinite && longitude.isFinite) {
        return SubsolarPoint(declination, longitude);
      }
    } catch (_) {
      // FB Changed (20261215): a bad time falls through to the safe point
      // below, so the Sun tile keeps working.
    }
    return const SubsolarPoint(0, 0);
  }

  /// 0 = new moon, 0.5 = full moon.
  static double moonPhase(DateTime time) {
    final knownNewMoon = DateTime.utc(2000, 1, 6, 18, 14);
    final days = time.toUtc().difference(knownNewMoon).inMinutes / 1440.0;
    const lunation = 29.530588853;
    final phase = (days % lunation) / lunation;
    return phase < 0 ? phase + 1 : phase;
  }

  static String moonName(double phase) {
    if (phase < 0.0625 || phase >= 0.9375) {
      return 'New moon';
    }
    if (phase < 0.1875) {
      return 'Waxing crescent';
    }
    if (phase < 0.3125) {
      return 'First quarter';
    }
    if (phase < 0.4375) {
      return 'Waxing gibbous';
    }
    if (phase < 0.5625) {
      return 'Full moon';
    }
    if (phase < 0.6875) {
      return 'Waning gibbous';
    }
    if (phase < 0.8125) {
      return 'Last quarter';
    }
    return 'Waning crescent';
  }
}
