// Tempest Console
// FB Changed (20261213): created this file. It computes moonrise, moonset and
// the next full and new moon times on the device. WeatherFlow sends sun times
// but no moon times, so the app uses the standard low-precision lunar position
// and the Meeus phase formulas. These values are for display only and are not
// used for any safety decision. The moon rise and set results are normally
// within a few minutes of the USNO tables.

import 'dart:math' as math;

class MoonTimes {
  const MoonTimes({this.rise, this.set});

  final DateTime? rise;
  final DateTime? set;
}

class Lunar {
  /// Local times when the moon rises and sets on [date]. A null value means
  /// the event does not happen on that local day.
  static MoonTimes riseSet(DateTime date, double latitude, double longitude) {
    // FB Changed (20261213): start at local midnight and walk the whole day in
    // five-minute steps. A sign change in altitude is refined by linear
    // interpolation, which keeps the result inside a minute.
    final start = DateTime(date.year, date.month, date.day);
    const step = Duration(minutes: 5);
    const horizon = 0.125 * math.pi / 180;
    var previousTime = start.toUtc();
    var previousAltitude = _altitude(previousTime, latitude, longitude);
    DateTime? rise;
    DateTime? set;
    for (var i = 1; i <= 288; i++) {
      final currentTime = start.add(step * i).toUtc();
      final currentAltitude = _altitude(currentTime, latitude, longitude);
      final crossing = _crossing(
        previousTime,
        previousAltitude,
        currentTime,
        currentAltitude,
        horizon,
      );
      if (crossing != null) {
        if (previousAltitude < horizon && currentAltitude >= horizon) {
          rise ??= crossing;
        } else if (previousAltitude >= horizon && currentAltitude < horizon) {
          set ??= crossing;
        }
      }
      previousTime = currentTime;
      previousAltitude = currentAltitude;
    }
    return MoonTimes(rise: rise, set: set);
  }

  /// The next full moon after [now], as a UTC time.
  static DateTime nextFullMoon(DateTime now) => _nextPhase(now, full: true);

  /// The next new moon after [now], as a UTC time.
  static DateTime nextNewMoon(DateTime now) => _nextPhase(now, full: false);

  static DateTime _nextPhase(DateTime now, {required bool full}) {
    // A lunation is about 29.53 days, so the estimate is within one month.
    // Scan a few months on each side to survive a date near the year edge.
    final approximateYear = now.year + (now.month - 0.5) / 12.0;
    final estimate = ((approximateYear - 2000) * 12.3685).floor();
    DateTime? best;
    for (var i = estimate - 2; i <= estimate + 3; i++) {
      final candidate = _phaseTime(i, full: full);
      if (candidate.isAfter(now.toUtc()) &&
          (best == null || candidate.isBefore(best))) {
        best = candidate;
      }
    }
    // The scan always finds a time; the fallback keeps the return type safe.
    return best ?? now.toUtc();
  }

  /// Meeus phase formula, Astronomical Algorithms chapter 49. The result is a
  /// Julian Ephemeris Day converted to UTC. The TT to UT difference is about
  /// one minute now, so it is not applied for a display value.
  static DateTime _phaseTime(int k, {required bool full}) {
    final kk = full ? k + 0.5 : k.toDouble();
    final t = kk / 1236.85;
    var jde =
        2451550.09766 +
        29.530588861 * kk +
        0.00015437 * t * t -
        0.000000150 * t * t * t +
        0.00000000073 * t * t * t * t;
    final e = 1 - 0.002516 * t - 0.0000074 * t * t;
    final m = _norm(
      2.5534 + 29.10535670 * kk - 0.0000014 * t * t - 0.00000011 * t * t * t,
    );
    final mp = _norm(
      201.5643 +
          385.81693528 * kk +
          0.0107582 * t * t +
          0.00001238 * t * t * t -
          0.000000058 * t * t * t * t,
    );
    final f = _norm(
      160.7108 +
          390.67050284 * kk -
          0.0016118 * t * t -
          0.00000227 * t * t * t +
          0.000000011 * t * t * t * t,
    );
    final omega = _norm(
      124.7746 - 1.56375588 * kk + 0.0020672 * t * t + 0.00000215 * t * t * t,
    );
    final correction = full
        ? -0.40614 * _sin(mp) +
              0.17302 * e * _sin(m) +
              0.01614 * _sin(2 * mp) +
              0.01043 * _sin(2 * f) +
              0.00734 * e * _sin(mp - m) -
              0.00515 * e * _sin(mp + m) +
              0.00209 * e * e * _sin(2 * m) -
              0.00111 * _sin(mp - 2 * f) -
              0.00057 * _sin(mp + 2 * f) +
              0.00056 * e * _sin(2 * mp + m) -
              0.00042 * _sin(3 * mp) +
              0.00042 * e * _sin(m + 2 * f) +
              0.00038 * e * _sin(m - 2 * f) -
              0.00024 * e * _sin(2 * mp - m) -
              0.00017 * _sin(omega) -
              0.00007 * _sin(mp + 2 * m) +
              0.00004 * _sin(2 * mp - 2 * f) +
              0.00004 * _sin(3 * m) +
              0.00003 * _sin(mp + m - 2 * f) +
              0.00003 * _sin(2 * mp + 2 * f) -
              0.00003 * _sin(mp + m + 2 * f) +
              0.00003 * _sin(mp - m + 2 * f) -
              0.00002 * _sin(mp - m - 2 * f) -
              0.00002 * _sin(3 * mp + m) +
              0.00002 * _sin(4 * mp)
        : -0.40720 * _sin(mp) +
              0.17241 * e * _sin(m) +
              0.01608 * _sin(2 * mp) +
              0.01039 * _sin(2 * f) +
              0.00739 * e * _sin(mp - m) -
              0.00514 * e * _sin(mp + m) +
              0.00208 * e * e * _sin(2 * m) -
              0.00111 * _sin(mp - 2 * f) -
              0.00057 * _sin(mp + 2 * f) +
              0.00056 * e * _sin(2 * mp + m) -
              0.00042 * _sin(3 * mp) +
              0.00042 * e * _sin(m + 2 * f) +
              0.00038 * e * _sin(m - 2 * f) -
              0.00024 * e * _sin(2 * mp - m) -
              0.00017 * _sin(omega) -
              0.00007 * _sin(mp + 2 * m) +
              0.00004 * _sin(2 * mp - 2 * f) +
              0.00004 * _sin(3 * m) +
              0.00003 * _sin(mp + m - 2 * f) +
              0.00003 * _sin(2 * mp + 2 * f) -
              0.00003 * _sin(mp + m + 2 * f) +
              0.00003 * _sin(mp - m + 2 * f) -
              0.00002 * _sin(mp - m - 2 * f) -
              0.00002 * _sin(3 * mp + m) +
              0.00002 * _sin(4 * mp);
    jde += correction;
    return DateTime.fromMillisecondsSinceEpoch(
      ((jde - 2440587.5) * 86400000).round(),
      isUtc: true,
    );
  }

  static DateTime? _crossing(
    DateTime before,
    double beforeAltitude,
    DateTime after,
    double afterAltitude,
    double horizon,
  ) {
    final beforeAbove = beforeAltitude >= horizon;
    final afterAbove = afterAltitude >= horizon;
    if (beforeAbove == afterAbove) {
      return null;
    }
    final span = afterAltitude - beforeAltitude;
    if (span.abs() < 0.0000001) {
      return null;
    }
    final fraction = (horizon - beforeAltitude) / span;
    final milliseconds = (after.difference(before).inMilliseconds * fraction)
        .round();
    return before.add(Duration(milliseconds: milliseconds));
  }

  /// Apparent altitude of the moon centre in radians. This is the compact
  /// SunCalc position, which is accurate enough for a displayed rise time.
  static double _altitude(DateTime utc, double latitude, double longitude) {
    final days =
        utc.millisecondsSinceEpoch / 86400000.0 + 2440587.5 - 2451545.0;
    final l = _rad(218.316 + 13.176396 * days);
    final m = _rad(134.963 + 13.064993 * days);
    final f = _rad(93.272 + 13.229350 * days);
    final lambda = l + _rad(6.289) * math.sin(m);
    final beta = _rad(5.128) * math.sin(f);
    final epsilon = _rad(23.4397 - 0.00000036 * days);
    final rightAscension = math.atan2(
      math.sin(lambda) * math.cos(epsilon) - math.tan(beta) * math.sin(epsilon),
      math.cos(lambda),
    );
    final declination = math.asin(
      math.sin(beta) * math.cos(epsilon) +
          math.cos(beta) * math.sin(epsilon) * math.sin(lambda),
    );
    final phi = _rad(latitude);
    // FB Changed (20261213): a west longitude is negative, so it is added to
    // the sidereal angle. The first version subtracted it and put the rise and
    // set on the wrong side of the sky.
    // final hourAngle = _rad(280.16 + 360.9856235 * days) -
    //     _rad(longitude) -
    //     rightAscension;
    final hourAngle =
        _rad(280.16 + 360.9856235 * days) + _rad(longitude) - rightAscension;
    return math.asin(
      math.sin(phi) * math.sin(declination) +
          math.cos(phi) * math.cos(declination) * math.cos(hourAngle),
    );
  }

  static double _rad(double degrees) => degrees * math.pi / 180;
  static double _sin(double degrees) => math.sin(degrees * math.pi / 180);

  static double _norm(double degrees) {
    var value = degrees % 360;
    if (value < 0) {
      value += 360;
    }
    return value;
  }
}
