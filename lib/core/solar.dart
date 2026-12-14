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
