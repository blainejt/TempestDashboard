// Tempest Dashboard
// FB Changed (20261220): created this file. It calculates visible passes of
// the International Space Station on the device from the official orbit
// record (a NORAD two-line element set). It holds a two-line element set
// parser, a near-earth SGP4 propagator from Vallado et al., "Revisiting
// Spacetrack Report #3" (AIAA 2006-6753), the look angles from an observer on
// the ground, a simple sun and Earth shadow test, and a pass search. No
// package is needed for the orbit maths.

import 'dart:math' as math;

const double _deg2rad = math.pi / 180.0;
const double _rad2deg = 180.0 / math.pi;
const double _twopi = 2.0 * math.pi;

// WGS-72 constants, the values SGP4 and the published element sets use.
const double _mu = 398600.8;
const double _sgp4EarthRadiusKm = 6378.135;
const double _j2 = 0.001082616;
const double _j3 = -0.00000253881;
const double _j4 = -0.00000165597;
final double _j3oj2 = _j3 / _j2;
final double _xke =
    60.0 /
    math.sqrt(
      _sgp4EarthRadiusKm * _sgp4EarthRadiusKm * _sgp4EarthRadiusKm / _mu,
    );

// WGS-84 values for the observer position on the ground.
const double _wgs84RadiusKm = 6378.137;
const double _wgs84Flattening = 1.0 / 298.257223563;

/// Mean Earth radius in km, used for the cylindrical shadow test.
const double _shadowEarthRadiusKm = 6371.0;
const double _auKm = 149597870.7;

/// FB Changed (20261220): thrown when an orbit record or a pass calculation
/// cannot be used. The message is safe to show.
class IssOrbitException implements Exception {
  IssOrbitException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// FB Changed (20261220): one parsed NORAD two-line element set. Angles are
/// kept in radians and the mean motion in radians per minute, the units SGP4
/// uses. [epochUtc] is the moment the record describes.
class IssTle {
  IssTle._({
    required this.name,
    required this.line1,
    required this.line2,
    required this.satelliteNumber,
    required this.epochUtc,
    required this.bstar,
    required this.inclinationRad,
    required this.raanRad,
    required this.eccentricity,
    required this.argPerigeeRad,
    required this.meanAnomalyRad,
    required this.meanMotionRevPerDay,
  }) : meanMotionRadPerMin = meanMotionRevPerDay * _twopi / 1440.0;

  final String name;
  final String line1;
  final String line2;
  final String satelliteNumber;
  final DateTime epochUtc;
  final double bstar;
  final double inclinationRad;
  final double raanRad;
  final double eccentricity;
  final double argPerigeeRad;
  final double meanAnomalyRad;
  final double meanMotionRevPerDay;
  final double meanMotionRadPerMin;

  /// Reads a two-line or three-line element set. The name line is optional.
  /// Bad numbers, a missing line or two different object numbers are
  /// rejected, so a damaged answer never becomes a wrong orbit.
  static IssTle parse(String text) {
    final raw = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trimRight())
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
    var index = 0;
    var name = 'ISS (ZARYA)';
    if (raw.isNotEmpty &&
        !raw[0].startsWith('1 ') &&
        !raw[0].startsWith('2 ')) {
      name = raw[0].trim();
      index = 1;
    }
    if (raw.length < index + 2) {
      throw FormatException('The orbit record has no two-line element set');
    }
    var line1 = raw[index];
    var line2 = raw[index + 1];
    // Some servers cut trailing spaces. The fields used here end at column 68.
    line1 = line1.padRight(69);
    line2 = line2.padRight(69);
    if (!line1.startsWith('1 ') || !line2.startsWith('2 ')) {
      throw const FormatException('The orbit record lines have a bad start');
    }
    final sat1 = line1.substring(2, 7).trim();
    final sat2 = line2.substring(2, 7).trim();
    if (sat1.isEmpty || sat1 != sat2) {
      throw const FormatException('The two orbit lines name different objects');
    }
    final twoDigitYear = _parseInt(line1.substring(18, 20), 'epoch year');
    final epochDay = _parseDouble(line1.substring(20, 32), 'epoch day');
    final year = twoDigitYear < 57 ? 2000 + twoDigitYear : 1900 + twoDigitYear;
    if (!epochDay.isFinite || epochDay < 1.0 || epochDay > 367.0) {
      throw const FormatException('The orbit record has a bad epoch day');
    }
    final epoch = DateTime.utc(
      year,
      1,
      1,
    ).add(Duration(microseconds: ((epochDay - 1.0) * 86400000000.0).round()));
    final ndot = _parseDecimal(line1.substring(33, 43), 'mean motion rate');
    if (!ndot.isFinite) {
      throw const FormatException(
        'The orbit record has a bad mean motion rate',
      );
    }
    final nddot = _parseExponent(line1.substring(44, 52), 'mean motion change');
    if (!nddot.isFinite) {
      throw const FormatException('The orbit record has bad drag values');
    }
    final bstar = _parseExponent(line1.substring(53, 61), 'drag term');
    if (!bstar.isFinite) {
      throw const FormatException('The orbit record has a bad drag term');
    }
    final inclination = _parseDouble(line2.substring(8, 16), 'inclination');
    final raan = _parseDouble(line2.substring(17, 25), 'right ascension');
    final eccText = line2.substring(26, 33).replaceAll(' ', '0');
    final eccentricity = double.tryParse('0.$eccText');
    final argPerigee = _parseDouble(line2.substring(34, 42), 'perigee angle');
    final meanAnomaly = _parseDouble(line2.substring(43, 51), 'mean anomaly');
    final meanMotion = _parseDouble(line2.substring(52, 63), 'mean motion');
    if (eccentricity == null ||
        !eccentricity.isFinite ||
        eccentricity < 0.0 ||
        eccentricity >= 1.0) {
      throw const FormatException('The orbit record has a bad eccentricity');
    }
    if (!inclination.isFinite ||
        inclination < 0.0 ||
        inclination > 180.0 ||
        !raan.isFinite ||
        !argPerigee.isFinite ||
        !meanAnomaly.isFinite ||
        !meanMotion.isFinite ||
        meanMotion <= 0.0 ||
        meanMotion > 25.0) {
      throw const FormatException('The orbit record has a bad orbit value');
    }
    return IssTle._(
      name: name,
      line1: line1.trimRight(),
      line2: line2.trimRight(),
      satelliteNumber: sat1,
      epochUtc: epoch,
      bstar: bstar,
      inclinationRad: inclination * _deg2rad,
      raanRad: raan * _deg2rad,
      eccentricity: eccentricity,
      argPerigeeRad: argPerigee * _deg2rad,
      meanAnomalyRad: meanAnomaly * _deg2rad,
      meanMotionRevPerDay: meanMotion,
    );
  }

  static int _parseInt(String text, String what) {
    final value = int.tryParse(text.trim());
    if (value == null) {
      throw FormatException('The orbit record has a bad $what');
    }
    return value;
  }

  static double _parseDouble(String text, String what) {
    var trimmed = text.trim();
    if (trimmed.startsWith('.')) {
      trimmed = '0$trimmed';
    } else if (trimmed.startsWith('-.') || trimmed.startsWith('+.')) {
      trimmed = '${trimmed.substring(0, 1)}0${trimmed.substring(1)}';
    }
    final value = double.tryParse(trimmed);
    if (value == null) {
      throw FormatException('The orbit record has a bad $what');
    }
    return value;
  }

  static double _parseDecimal(String text, String what) =>
      _parseDouble(text, what);

  /// A TLE exponent field such as " 70354-4" means 0.70354e-4. A plain
  /// decimal number is accepted too.
  static double _parseExponent(String text, String what) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return 0.0;
    }
    final match = RegExp(r'^([+-]?)(\d+)([+-]\d+)$').firstMatch(trimmed);
    if (match != null) {
      final sign = match.group(1) == '-' ? -1.0 : 1.0;
      final mantissa = double.tryParse('0.${match.group(2)!}');
      final exponent = int.tryParse(match.group(3)!);
      if (mantissa == null || exponent == null) {
        throw FormatException('The orbit record has a bad $what');
      }
      return sign * mantissa * math.pow(10.0, exponent);
    }
    return _parseDouble(trimmed, what);
  }
}

/// FB Changed (20261220): the satellite state in the TEME frame at one time.
/// Position is in km and velocity in km/s.
class IssState {
  const IssState({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
  });

  final double x;
  final double y;
  final double z;
  final double vx;
  final double vy;
  final double vz;

  double get radiusKm => math.sqrt(x * x + y * y + z * z);
  double get speedKmPerSec => math.sqrt(vx * vx + vy * vy + vz * vz);
}

/// FB Changed (20261220): where the satellite appears from one place on the
/// ground. Elevation is degrees above the horizon (-90 to 90) and azimuth is
/// degrees clockwise from north (0 to 360).
class IssLookAngles {
  const IssLookAngles({
    required this.elevationDeg,
    required this.azimuthDeg,
    required this.rangeKm,
  });

  final double elevationDeg;
  final double azimuthDeg;
  final double rangeKm;
}

/// FB Changed (20261220): the near-earth SGP4 propagator (the method the
/// official element sets are made for). The ISS orbits about every 93
/// minutes, well inside the near-earth branch, so the deep-space part of
/// SGP4 is not needed. A record with a period of 225 minutes or more is
/// rejected with a clear message.
class IssSatellite {
  IssSatellite._(this.tle);

  factory IssSatellite(IssTle tle) {
    IssSatellite sat = IssSatellite._(tle);
    sat._init();
    return sat;
  }

  final IssTle tle;

  late final double _noUnkozai;
  late final double _con41;
  late final double _aycof;
  late final double _x1mth2;
  late final double _x7thm1;
  late final double _mdot;
  late final double _argpdot;
  late final double _nodedot;
  late final double _xlcof;
  late final double _xmcof;
  late final double _nodecf;
  late final double _eta;
  late final double _delmo;
  late final double _sinmao;
  late final double _omgcof;
  late final double _cc1;
  late final double _cc4;
  late final double _cc5;
  late final double _t2cof;
  late final double _t3cof;
  late final double _t4cof;
  late final double _t5cof;
  late final double _d2;
  late final double _d3;
  late final double _d4;
  late final bool _isimp;

  void _init() {
    const temp4 = 1.5e-12;
    const x2o3 = 2.0 / 3.0;
    final radiusearthkm = _sgp4EarthRadiusKm;
    final ss = 78.0 / radiusearthkm + 1.0;
    final qzms2ttemp = (120.0 - 78.0) / radiusearthkm;
    final qzms2t = qzms2ttemp * qzms2ttemp * qzms2ttemp * qzms2ttemp;

    final ecco = tle.eccentricity;
    final inclo = tle.inclinationRad;
    // FB Changed (20261220): old line kept for history. The un-Kozai step
    // does not use the right ascension of the ascending node.
    // final nodeo = tle.raanRad;
    final argpo = tle.argPerigeeRad;
    final mo = tle.meanAnomalyRad;
    final noKozai = tle.meanMotionRadPerMin;
    final bstar = tle.bstar;

    // initl: recover the un-Kozai mean motion.
    final eccsq = ecco * ecco;
    final omeosq = 1.0 - eccsq;
    final rteosq = math.sqrt(omeosq);
    final cosio = math.cos(inclo);
    final cosio2 = cosio * cosio;
    final ak = math.pow(_xke / noKozai, x2o3).toDouble();
    final d1 = 0.75 * _j2 * (3.0 * cosio2 - 1.0) / (rteosq * omeosq);
    var del = d1 / (ak * ak);
    final adel =
        ak * (1.0 - del * del - del * (1.0 / 3.0 + 134.0 * del * del / 81.0));
    del = d1 / (adel * adel);
    _noUnkozai = noKozai / (1.0 + del);
    final ao = math.pow(_xke / _noUnkozai, x2o3).toDouble();
    final sinio = math.sin(inclo);
    final po = ao * omeosq;
    final con42 = 1.0 - 5.0 * cosio2;
    _con41 = -con42 - cosio2 - cosio2;
    final posq = po * po;
    final rp = ao * (1.0 - ecco);

    _isimp = rp < 220.0 / radiusearthkm + 1.0;
    var sfour = ss;
    var qzms24 = qzms2t;
    final perige = (rp - 1.0) * radiusearthkm;
    if (perige < 156.0) {
      sfour = perige - 78.0;
      if (perige < 98.0) {
        sfour = 20.0;
      }
      final qzms24temp = (120.0 - sfour) / radiusearthkm;
      qzms24 = qzms24temp * qzms24temp * qzms24temp * qzms24temp;
      sfour = sfour / radiusearthkm + 1.0;
    }
    final pinvsq = 1.0 / posq;
    final tsi = 1.0 / (ao - sfour);
    _eta = ao * ecco * tsi;
    final etasq = _eta * _eta;
    final eeta = ecco * _eta;
    final psisq = (1.0 - etasq).abs();
    final coef = qzms24 * math.pow(tsi, 4.0).toDouble();
    final coef1 = coef / math.pow(psisq, 3.5).toDouble();
    final cc2 =
        coef1 *
        _noUnkozai *
        (ao * (1.0 + 1.5 * etasq + eeta * (4.0 + etasq)) +
            0.375 *
                _j2 *
                tsi /
                psisq *
                _con41 *
                (8.0 + 3.0 * etasq * (8.0 + etasq)));
    _cc1 = bstar * cc2;
    var cc3 = 0.0;
    if (ecco > 1.0e-4) {
      cc3 = -2.0 * coef * tsi * _j3oj2 * _noUnkozai * sinio / ecco;
    }
    _x1mth2 = 1.0 - cosio2;
    _cc4 =
        2.0 *
        _noUnkozai *
        coef1 *
        ao *
        omeosq *
        (_eta * (2.0 + 0.5 * etasq) +
            ecco * (0.5 + 2.0 * etasq) -
            _j2 *
                tsi /
                (ao * psisq) *
                (-3.0 *
                        _con41 *
                        (1.0 - 2.0 * eeta + etasq * (1.5 - 0.5 * eeta)) +
                    0.75 *
                        _x1mth2 *
                        (2.0 * etasq - eeta * (1.0 + etasq)) *
                        math.cos(2.0 * argpo)));
    _cc5 =
        2.0 *
        coef1 *
        ao *
        omeosq *
        (1.0 + 2.75 * (etasq + eeta) + eeta * etasq);
    final cosio4 = cosio2 * cosio2;
    final temp1 = 1.5 * _j2 * pinvsq * _noUnkozai;
    final temp2 = 0.5 * temp1 * _j2 * pinvsq;
    final temp3 = -0.46875 * _j4 * pinvsq * pinvsq * _noUnkozai;
    _mdot =
        _noUnkozai +
        0.5 * temp1 * rteosq * _con41 +
        0.0625 * temp2 * rteosq * (13.0 - 78.0 * cosio2 + 137.0 * cosio4);
    _argpdot =
        -0.5 * temp1 * con42 +
        0.0625 * temp2 * (7.0 - 114.0 * cosio2 + 395.0 * cosio4) +
        temp3 * (3.0 - 36.0 * cosio2 + 49.0 * cosio4);
    final xhdot1 = -temp1 * cosio;
    _nodedot =
        xhdot1 +
        (0.5 * temp2 * (4.0 - 19.0 * cosio2) +
                2.0 * temp3 * (3.0 - 7.0 * cosio2)) *
            cosio;
    _omgcof = bstar * cc3 * math.cos(argpo);
    var xmcof = 0.0;
    if (ecco > 1.0e-4) {
      xmcof = -x2o3 * coef * bstar / eeta;
    }
    _xmcof = xmcof;
    _nodecf = 3.5 * omeosq * xhdot1 * _cc1;
    _t2cof = 1.5 * _cc1;
    if ((cosio + 1.0).abs() > temp4) {
      _xlcof = -0.25 * _j3oj2 * sinio * (3.0 + 5.0 * cosio) / (1.0 + cosio);
    } else {
      _xlcof = -0.25 * _j3oj2 * sinio * (3.0 + 5.0 * cosio) / temp4;
    }
    _aycof = -0.5 * _j3oj2 * sinio;
    final delmotemp = 1.0 + _eta * math.cos(mo);
    _delmo = delmotemp * delmotemp * delmotemp;
    _sinmao = math.sin(mo);
    _x7thm1 = 7.0 * cosio2 - 1.0;

    if (_twopi / _noUnkozai >= 225.0) {
      throw IssOrbitException('This orbit record is not a near-earth orbit');
    }
    var d2 = 0.0;
    var d3 = 0.0;
    var d4 = 0.0;
    var t3cof = 0.0;
    var t4cof = 0.0;
    var t5cof = 0.0;
    if (!_isimp) {
      final cc1sq = _cc1 * _cc1;
      d2 = 4.0 * ao * tsi * cc1sq;
      final temp = d2 * tsi * _cc1 / 3.0;
      d3 = (17.0 * ao + sfour) * temp;
      d4 = 0.5 * temp * ao * tsi * (221.0 * ao + 31.0 * sfour) * _cc1;
      t3cof = d2 + 2.0 * cc1sq;
      t4cof = 0.25 * (3.0 * d3 + _cc1 * (12.0 * d2 + 10.0 * cc1sq));
      t5cof =
          0.2 *
          (3.0 * d4 +
              12.0 * _cc1 * d3 +
              6.0 * d2 * d2 +
              15.0 * cc1sq * (2.0 * d2 + cc1sq));
    }
    _d2 = d2;
    _d3 = d3;
    _d4 = d4;
    _t3cof = t3cof;
    _t4cof = t4cof;
    _t5cof = t5cof;
  }

  /// Propagates the orbit to [timeUtc]. Throws [IssOrbitException] when the
  /// satellite has decayed or the orbit record gives a bad orbit.
  IssState stateAtUtc(DateTime timeUtc) {
    final minutes =
        timeUtc.toUtc().difference(tle.epochUtc).inMicroseconds / 60000000.0;
    return stateAtMinutes(minutes);
  }

  /// Propagates the orbit to [tsince] minutes from the record epoch. This is
  /// the SGP4 near-earth step.
  IssState stateAtMinutes(double tsince) {
    const twopi = _twopi;
    const x2o3 = 2.0 / 3.0;
    final t = tsince;
    final ecco = tle.eccentricity;
    final inclo = tle.inclinationRad;
    final nodeo = tle.raanRad;
    final argpo = tle.argPerigeeRad;
    final mo = tle.meanAnomalyRad;
    final bstar = tle.bstar;
    final j2 = _j2;
    final xke = _xke;
    final radiusearthkm = _sgp4EarthRadiusKm;

    final xmdf = mo + _mdot * t;
    final argpdf = argpo + _argpdot * t;
    final nodedf = nodeo + _nodedot * t;
    var argpm = argpdf;
    var mm = xmdf;
    final t2 = t * t;
    var nodem = nodedf + _nodecf * t2;
    var tempa = 1.0 - _cc1 * t;
    var tempe = bstar * _cc4 * t;
    var templ = _t2cof * t2;
    if (!_isimp) {
      final delomg = _omgcof * t;
      final delmtemp = 1.0 + _eta * math.cos(xmdf);
      final delm = _xmcof * (delmtemp * delmtemp * delmtemp - _delmo);
      final temp = delomg + delm;
      mm = xmdf + temp;
      argpm = argpdf - temp;
      final t3 = t2 * t;
      final t4 = t3 * t;
      tempa = tempa - _d2 * t2 - _d3 * t3 - _d4 * t4;
      tempe = tempe + bstar * _cc5 * (math.sin(mm) - _sinmao);
      templ = templ + _t3cof * t3 + t4 * (_t4cof + t * _t5cof);
    }
    var nm = _noUnkozai;
    var em = ecco;
    final inclm = inclo;
    if (nm <= 0.0) {
      throw IssOrbitException('The orbit record gives a mean motion of zero');
    }
    var am = math.pow(xke / nm, x2o3).toDouble() * tempa * tempa;
    if (!am.isFinite || am <= 0.0) {
      throw IssOrbitException('The satellite orbit has decayed');
    }
    nm = xke / math.pow(am, 1.5).toDouble();
    em = em - tempe;
    if (em >= 1.0 || em < -0.001) {
      throw IssOrbitException('The orbit record gives a bad eccentricity');
    }
    if (em < 1.0e-6) {
      em = 1.0e-6;
    }
    mm = mm + _noUnkozai * templ;
    var xlm = mm + argpm + nodem;
    nodem = _positiveMod(nodem, twopi);
    argpm = _positiveMod(argpm, twopi);
    xlm = _positiveMod(xlm, twopi);
    mm = _positiveMod(xlm - argpm - nodem, twopi);
    final sinim = math.sin(inclm);
    final cosim = math.cos(inclm);
    final ep = em;
    final xincp = inclm;
    final argpp = argpm;
    final nodep = nodem;
    final mp = mm;
    final sinip = sinim;
    final cosip = cosim;

    final axnl = ep * math.cos(argpp);
    final temp = 1.0 / (am * (1.0 - ep * ep));
    final aynl = ep * math.sin(argpp) + temp * _aycof;
    final xl = mp + argpp + nodep + temp * _xlcof * axnl;
    final u = _positiveMod(xl - nodep, twopi);
    var eo1 = u;
    var tem5 = 9999.9;
    var ktr = 1;
    var sineo1 = 0.0;
    var coseo1 = 0.0;
    while (tem5.abs() >= 1.0e-12 && ktr <= 10) {
      sineo1 = math.sin(eo1);
      coseo1 = math.cos(eo1);
      tem5 = 1.0 - coseo1 * axnl - sineo1 * aynl;
      if (tem5.abs() < 1.0e-12) {
        break;
      }
      tem5 = (u - aynl * coseo1 + axnl * sineo1 - eo1) / tem5;
      if (tem5.abs() >= 0.95) {
        tem5 = tem5 > 0.0 ? 0.95 : -0.95;
      }
      eo1 = eo1 + tem5;
      ktr = ktr + 1;
    }
    final ecose = axnl * coseo1 + aynl * sineo1;
    final esine = axnl * sineo1 - aynl * coseo1;
    final el2 = axnl * axnl + aynl * aynl;
    final pl = am * (1.0 - el2);
    if (pl < 0.0) {
      throw IssOrbitException('The satellite orbit has decayed');
    }
    final rl = am * (1.0 - ecose);
    final rdotl = math.sqrt(am) * esine / rl;
    final rvdotl = math.sqrt(pl) / rl;
    final betal = math.sqrt(1.0 - el2);
    final temp2 = esine / (1.0 + betal);
    final sinu = am / rl * (sineo1 - aynl - axnl * temp2);
    final cosu = am / rl * (coseo1 - axnl + aynl * temp2);
    var su = math.atan2(sinu, cosu);
    final sin2u = (cosu + cosu) * sinu;
    final cos2u = 1.0 - 2.0 * sinu * sinu;
    final temp3 = 1.0 / pl;
    final temp1 = 0.5 * j2 * temp3;
    final temp4 = temp1 * temp3;
    var mrt =
        rl * (1.0 - 1.5 * temp4 * betal * _con41) +
        0.5 * temp1 * _x1mth2 * cos2u;
    su = su - 0.25 * temp4 * _x7thm1 * sin2u;
    final xnode = nodep + 1.5 * temp4 * cosip * sin2u;
    final xinc = xincp + 1.5 * temp4 * cosip * sinip * cos2u;
    final mvt = rdotl - nm * temp1 * _x1mth2 * sin2u / xke;
    final rvdot = rvdotl + nm * temp1 * (_x1mth2 * cos2u + 1.5 * _con41) / xke;
    if (mrt < 1.0) {
      throw IssOrbitException('The satellite orbit has decayed');
    }
    final sinsu = math.sin(su);
    final cossu = math.cos(su);
    final snod = math.sin(xnode);
    final cnod = math.cos(xnode);
    final sini = math.sin(xinc);
    final cosi = math.cos(xinc);
    final xmx = -snod * cosi;
    final xmy = cnod * cosi;
    final ux = xmx * sinsu + cnod * cossu;
    final uy = xmy * sinsu + snod * cossu;
    final uz = sini * sinsu;
    final vx = xmx * cossu - cnod * sinsu;
    final vy = xmy * cossu - snod * sinsu;
    final vz = sini * cossu;
    final mr = mrt * radiusearthkm;
    final vkmpersec = radiusearthkm * xke / 60.0;
    return IssState(
      x: mr * ux,
      y: mr * uy,
      z: mr * uz,
      vx: (mvt * ux + rvdot * vx) * vkmpersec,
      vy: (mvt * uy + rvdot * vy) * vkmpersec,
      vz: (mvt * uz + rvdot * vz) * vkmpersec,
    );
  }

  static double _positiveMod(double value, double modulus) {
    final result = value % modulus;
    return result < 0.0 ? result + modulus : result;
  }
}

/// FB Changed (20261220): one place on the ground to look from. The Earth
/// position is worked out once, because the pass search asks for look angles
/// many times.
class IssObserver {
  IssObserver({
    required this.latitudeDeg,
    required this.longitudeDeg,
    this.altitudeKm = 0.0,
  }) {
    if (!latitudeDeg.isFinite ||
        latitudeDeg < -90.0 ||
        latitudeDeg > 90.0 ||
        !longitudeDeg.isFinite ||
        longitudeDeg < -180.0 ||
        longitudeDeg > 180.0) {
      throw IssOrbitException(
        'The observer latitude or longitude is not valid',
      );
    }
    final lat = latitudeDeg * _deg2rad;
    final lon = longitudeDeg * _deg2rad;
    _sinLat = math.sin(lat);
    _cosLat = math.cos(lat);
    _sinLon = math.sin(lon);
    _cosLon = math.cos(lon);
    final e2 = _wgs84Flattening * (2.0 - _wgs84Flattening);
    final n = _wgs84RadiusKm / math.sqrt(1.0 - e2 * _sinLat * _sinLat);
    final alt = altitudeKm.isFinite ? altitudeKm : 0.0;
    _x = (n + alt) * _cosLat * _cosLon;
    _y = (n + alt) * _cosLat * _sinLon;
    _z = (n * (1.0 - e2) + alt) * _sinLat;
  }

  final double latitudeDeg;
  final double longitudeDeg;
  final double altitudeKm;

  late final double _sinLat;
  late final double _cosLat;
  late final double _sinLon;
  late final double _cosLon;
  late final double _x;
  late final double _y;
  late final double _z;

  /// The look angles to one satellite state at [timeUtc].
  IssLookAngles lookAnglesAt(IssState state, DateTime timeUtc) {
    final gmst = _gmstRad(_julianDate(timeUtc));
    final cosg = math.cos(gmst);
    final sing = math.sin(gmst);
    // TEME to Earth fixed frame: rotate about z by the sidereal time.
    final sx = state.x * cosg + state.y * sing;
    final sy = -state.x * sing + state.y * cosg;
    final sz = state.z;
    final dx = sx - _x;
    final dy = sy - _y;
    final dz = sz - _z;
    final east = -_sinLon * dx + _cosLon * dy;
    final north =
        -_sinLat * _cosLon * dx - _sinLat * _sinLon * dy + _cosLat * dz;
    final up = _cosLat * _cosLon * dx + _cosLat * _sinLon * dy + _sinLat * dz;
    final range = math.sqrt(dx * dx + dy * dy + dz * dz);
    if (!range.isFinite || range <= 0.0) {
      return const IssLookAngles(
        elevationDeg: 0.0,
        azimuthDeg: 0.0,
        rangeKm: 0.0,
      );
    }
    final ratio = (up / range).clamp(-1.0, 1.0);
    var azimuth = math.atan2(east, north) * _rad2deg;
    if (azimuth < 0.0) {
      azimuth += 360.0;
    }
    return IssLookAngles(
      elevationDeg: math.asin(ratio) * _rad2deg,
      azimuthDeg: azimuth,
      rangeKm: range,
    );
  }

  /// How far the Sun is above the horizon at the observer, in degrees. It is
  /// negative when the sky is dark enough to see the station.
  double sunElevationDegAt(DateTime timeUtc) {
    final sun = _sunEciKm(_julianDate(timeUtc));
    final gmst = _gmstRad(_julianDate(timeUtc));
    final cosg = math.cos(gmst);
    final sing = math.sin(gmst);
    final sx = sun.x * cosg + sun.y * sing;
    final sy = -sun.x * sing + sun.y * cosg;
    final sz = sun.z;
    final range = math.sqrt(sx * sx + sy * sy + sz * sz);
    if (!range.isFinite || range <= 0.0) {
      return 0.0;
    }
    // The observer's up vector in the Earth fixed frame.
    final ux = _cosLat * _cosLon;
    final uy = _cosLat * _sinLon;
    final uz = _sinLat;
    final up = (ux * sx + uy * sy + uz * sz) / range;
    return math.asin(up.clamp(-1.0, 1.0)) * _rad2deg;
  }

  /// True when the satellite is in sunlight. A simple cylinder shadow is
  /// used: the station is dark when it is on the night side of the Earth and
  /// inside the Earth's radius from the Earth-Sun line.
  bool isSatelliteSunlit(IssState state, DateTime timeUtc) {
    final sun = _sunEciKm(_julianDate(timeUtc));
    final sunLen = math.sqrt(sun.x * sun.x + sun.y * sun.y + sun.z * sun.z);
    if (!sunLen.isFinite || sunLen <= 0.0) {
      return true;
    }
    final ux = sun.x / sunLen;
    final uy = sun.y / sunLen;
    final uz = sun.z / sunLen;
    final along = state.x * ux + state.y * uy + state.z * uz;
    if (along >= 0.0) {
      return true;
    }
    final r2 = state.x * state.x + state.y * state.y + state.z * state.z;
    final perp2 = r2 - along * along;
    return perp2 > _shadowEarthRadiusKm * _shadowEarthRadiusKm;
  }

  // FB Changed (20261224): the calculated visual magnitude (V magnitude) of
  // the station at one state and time, seen from this observer. It uses the
  // diffuse Lambert sphere model with the Heavens-Above standard magnitude
  // for the ISS: -1.8 at a range of 1000 km and a 90 degree phase angle, with
  // the Sun at 1 AU. The phase angle is the Sun-station-observer angle.
  // Returns null when the geometry cannot be used.
  double? visualMagnitudeAt(IssState state, DateTime timeUtc) {
    if (!state.x.isFinite || !state.y.isFinite || !state.z.isFinite) {
      return null;
    }
    final jd = _julianDate(timeUtc);
    final sun = _sunEciKm(jd);
    if (!sun.x.isFinite || !sun.y.isFinite || !sun.z.isFinite) {
      return null;
    }
    final gmst = _gmstRad(jd);
    final cosg = math.cos(gmst);
    final sing = math.sin(gmst);
    // Rotate the observer from the Earth fixed frame back to the inertial
    // frame, the reverse of the rotation in lookAnglesAt.
    final observerX = _x * cosg - _y * sing;
    final observerY = _x * sing + _y * cosg;
    final observerZ = _z;
    final toSunX = sun.x - state.x;
    final toSunY = sun.y - state.y;
    final toSunZ = sun.z - state.z;
    final toObserverX = observerX - state.x;
    final toObserverY = observerY - state.y;
    final toObserverZ = observerZ - state.z;
    final sunDistanceKm = math.sqrt(
      toSunX * toSunX + toSunY * toSunY + toSunZ * toSunZ,
    );
    final rangeKm = math.sqrt(
      toObserverX * toObserverX +
          toObserverY * toObserverY +
          toObserverZ * toObserverZ,
    );
    if (!sunDistanceKm.isFinite ||
        sunDistanceKm <= 0.0 ||
        !rangeKm.isFinite ||
        rangeKm <= 0.0) {
      return null;
    }
    final dot =
        toSunX * toObserverX +
        toSunY * toObserverY +
        toSunZ * toObserverZ;
    final cosPhase = (dot / (sunDistanceKm * rangeKm)).clamp(-1.0, 1.0);
    final phaseAngleRad = math.acos(cosPhase);
    return issVisualMagnitude(
      rangeKm: rangeKm,
      sunDistanceAu: sunDistanceKm / _auKm,
      phaseAngleRad: phaseAngleRad,
    );
  }
}

// FB Changed (20261224): standard magnitude of the ISS in the Heavens-Above
// convention: visual magnitude -1.8 at a range of 1000 km and a 90 degree
// Sun-station-observer phase angle, with the Sun at 1 AU.
const double issStandardMagnitude = -1.8;
const double issStandardRangeKm = 1000.0;

// FB Changed (20261224): the lowest height above the horizon that counts as
// visible, the same 5 degree limit the NASA Spot the Station app uses.
const double issVisibleElevationDeg = 5.0;

// FB Changed (20261224): the shortest visible part that NASA Spot the Station
// lists: the visible time rounds to at least one minute, so 30 seconds.
const double issMinVisibleDurationMs = 30000.0;

// FB Changed (20261224): visual magnitude of a diffuse Lambert sphere, from
// its range, its distance from the Sun in AU, and the Sun-object-observer
// phase angle in radians. The brightness follows the standard magnitude at
// 1000 km and 90 degrees. A non-finite value is returned when an input is bad.
double issVisualMagnitude({
  required double rangeKm,
  required double sunDistanceAu,
  required double phaseAngleRad,
}) {
  if (!rangeKm.isFinite ||
      rangeKm <= 0.0 ||
      !sunDistanceAu.isFinite ||
      sunDistanceAu <= 0.0 ||
      !phaseAngleRad.isFinite) {
    return double.nan;
  }
  final alpha = phaseAngleRad.clamp(0.0, math.pi);
  // The Lambert sphere phase function times pi:
  // sin(alpha) + (pi - alpha) * cos(alpha). It is pi at full phase, 1 at a
  // 90 degree phase angle, and 0 at new phase. The small floor keeps the log
  // finite at new phase.
  final shape = math.max(
    math.sin(alpha) + (math.pi - alpha) * math.cos(alpha),
    1e-12,
  );
  final magnitude =
      issStandardMagnitude +
      5.0 * (math.log(rangeKm / issStandardRangeKm) / math.ln10) -
      2.5 * (math.log(shape) / math.ln10) +
      5.0 * (math.log(sunDistanceAu) / math.ln10);
  return magnitude.isFinite ? magnitude : double.nan;
}

/// FB Changed (20261220): one visible pass of the station over an observer.
/// All times are UTC. [maxElevationDeg] is the height above the horizon at
/// the highest point, and the azimuths say where the station appears and
/// disappears.
/// FB Changed (20261224): [maxElevationDeg], [peakUtc] and
/// [visualMagnitude] now describe the sunlit visible part of the pass above
/// 5 degrees, the part NASA Spot the Station lists. [visualMagnitude] is the
/// calculated V magnitude at [peakUtc].
/// FB Changed (20261224): [riseElevationDeg] and [setElevationDeg] give the
/// height above the horizon at [riseUtc] and [setUtc], so the dialog can show
/// where the station appears and disappears, as NASA Spot the Station does.
class IssPass {
  const IssPass({
    required this.riseUtc,
    required this.peakUtc,
    required this.setUtc,
    required this.maxElevationDeg,
    required this.riseAzimuthDeg,
    required this.setAzimuthDeg,
    // FB Changed (20261224): added the calculated visual magnitude.
    required this.visualMagnitude,
    // FB Changed (20261224): added the height above the horizon where the
    // visible part starts and ends.
    required this.riseElevationDeg,
    required this.setElevationDeg,
  });

  final DateTime riseUtc;
  final DateTime peakUtc;
  final DateTime setUtc;
  final double maxElevationDeg;
  final double riseAzimuthDeg;
  final double setAzimuthDeg;
  // FB Changed (20261224): calculated V magnitude at [peakUtc].
  final double visualMagnitude;
  // FB Changed (20261224): height above the horizon at [riseUtc] and [setUtc].
  final double riseElevationDeg;
  final double setElevationDeg;

  Duration get duration => setUtc.difference(riseUtc);

  String get appearsDirection => compassLabel(riseAzimuthDeg);

  String get disappearsDirection => compassLabel(setAzimuthDeg);
}

/// FB Changed (20261224): a brightness label, for example "V mag -3.4".
String issMagnitudeLabel(double magnitude) {
  if (!magnitude.isFinite) {
    return 'V mag —';
  }
  final text = magnitude.toStringAsFixed(1);
  return 'V mag ${text == '-0.0' ? '0.0' : text}';
}

/// FB Changed (20261220): a 16 point compass name for an azimuth.
String compassLabel(double azimuthDeg) {
  const names = <String>[
    'N',
    'NNE',
    'NE',
    'ENE',
    'E',
    'ESE',
    'SE',
    'SSE',
    'S',
    'SSW',
    'SW',
    'WSW',
    'W',
    'WNW',
    'NW',
    'NNW',
  ];
  if (!azimuthDeg.isFinite) {
    return '—';
  }
  final normalized = ((azimuthDeg % 360.0) + 360.0) % 360.0;
  return names[((normalized / 22.5).round()) % 16];
}

/// FB Changed (20261221): the point on the Earth straight below the station
/// at one time. Latitude is geocentric degrees and longitude is degrees east
/// from -180 to 180. The orbit frame is turned to the Earth fixed frame with
/// the same sidereal time the look angles use.
class IssGroundPoint {
  const IssGroundPoint(this.timeUtc, this.latitudeDeg, this.longitudeDeg);

  final DateTime timeUtc;
  final double latitudeDeg;
  final double longitudeDeg;
}

/// FB Changed (20261221): works out the point on the Earth below the station
/// from one orbit state and its time. A bad state gives the equator at zero
/// longitude, never a crash.
IssGroundPoint issSubSatellitePoint(IssState state, DateTime timeUtc) {
  final time = timeUtc.toUtc();
  if (!state.x.isFinite ||
      !state.y.isFinite ||
      !state.z.isFinite) {
    return IssGroundPoint(time, 0.0, 0.0);
  }
  final gmst = _gmstRad(_julianDate(time));
  final cosg = math.cos(gmst);
  final sing = math.sin(gmst);
  // TEME to Earth fixed frame: rotate about z by the sidereal time.
  final ex = state.x * cosg + state.y * sing;
  final ey = -state.x * sing + state.y * cosg;
  final ez = state.z;
  final radius = math.sqrt(ex * ex + ey * ey + ez * ez);
  if (!radius.isFinite || radius <= 0.0) {
    return IssGroundPoint(time, 0.0, 0.0);
  }
  final latitude = math.asin((ez / radius).clamp(-1.0, 1.0)) * _rad2deg;
  var longitude = math.atan2(ey, ex) * _rad2deg;
  if (!longitude.isFinite) {
    longitude = 0.0;
  }
  longitude = ((longitude + 180.0) % 360.0 + 360.0) % 360.0 - 180.0;
  if (!latitude.isFinite || !longitude.isFinite) {
    return IssGroundPoint(time, 0.0, 0.0);
  }
  return IssGroundPoint(time, latitude, longitude);
}

/// FB Changed (20261221): the ground points of the station between two times.
/// The step must be positive and at least one second. The end time is added
/// when it does not fall on a step. A window that needs more than 5000 points
/// gets a larger step, so a bad call cannot freeze the screen. The call can
/// throw [IssOrbitException] when the orbit record cannot be used.
List<IssGroundPoint> issGroundTrack({
  required IssSatellite satellite,
  required DateTime startUtc,
  required DateTime endUtc,
  Duration step = const Duration(seconds: 30),
}) {
  final start = startUtc.toUtc();
  final end = endUtc.toUtc();
  if (!start.isBefore(end) || step <= Duration.zero) {
    return const <IssGroundPoint>[];
  }
  final totalMs = end.difference(start).inMilliseconds;
  var stepMs = step.inMilliseconds;
  if (stepMs < 1000) {
    stepMs = 1000;
  }
  if (totalMs ~/ stepMs > 5000) {
    stepMs = (totalMs / 5000.0).ceil();
    if (stepMs < 1000) {
      stepMs = 1000;
    }
  }
  final points = <IssGroundPoint>[];
  for (var offset = 0; offset <= totalMs; offset += stepMs) {
    final time = DateTime.fromMillisecondsSinceEpoch(
      start.millisecondsSinceEpoch + offset,
      isUtc: true,
    );
    points.add(issSubSatellitePoint(satellite.stateAtUtc(time), time));
  }
  final last = points.isEmpty ? null : points.last.timeUtc;
  if (last == null || last.isBefore(end)) {
    points.add(issSubSatellitePoint(satellite.stateAtUtc(end), end));
  }
  return points;
}

/// FB Changed (20261221): splits a ground track where it jumps across the
/// date line, so the map never draws a line all the way across the world.
/// A segment needs at least two points to make a line.
List<List<IssGroundPoint>> issTrackSegments(List<IssGroundPoint> points) {
  if (points.isEmpty) {
    return const <List<IssGroundPoint>>[];
  }
  final segments = <List<IssGroundPoint>>[];
  var current = <IssGroundPoint>[];
  double? previousLongitude;
  for (final point in points) {
    if (!point.latitudeDeg.isFinite || !point.longitudeDeg.isFinite) {
      continue;
    }
    if (previousLongitude != null &&
        (point.longitudeDeg - previousLongitude).abs() > 180.0) {
      if (current.length >= 2) {
        segments.add(current);
      }
      current = <IssGroundPoint>[point];
    } else {
      current.add(point);
    }
    previousLongitude = point.longitudeDeg;
  }
  if (current.length >= 2) {
    segments.add(current);
  }
  return segments;
}

/// FB Changed (20261221): what the ISS spotting tile shows at one moment.
/// [inProgress] is the pass that can be seen now, [next] is the first pass
/// that starts later, and [highlight] is the pass whose path the map shows in
/// yellow.
class IssSpottingState {
  const IssSpottingState({
    required this.inProgress,
    required this.next,
    required this.highlight,
  });

  final IssPass? inProgress;
  final IssPass? next;
  final IssPass? highlight;
}

/// FB Changed (20261221): picks the pass in view, the next pass, and the pass
/// whose path is highlighted. The highlight starts [lead] before the rise and
/// lasts until the set. The rule takes [nowUtc], so the tile, the timer and
/// the tests use the same logic. Passes may come in any order.
IssSpottingState issSpottingState({
  required Iterable<IssPass> passes,
  required DateTime nowUtc,
  Duration lead = const Duration(minutes: 10),
}) {
  final now = nowUtc.toUtc();
  IssPass? inProgress;
  IssPass? next;
  for (final pass in passes) {
    if (!now.isBefore(pass.riseUtc) && now.isBefore(pass.setUtc)) {
      if (inProgress == null || pass.riseUtc.isBefore(inProgress.riseUtc)) {
        inProgress = pass;
      }
    } else if (pass.riseUtc.isAfter(now)) {
      if (next == null || pass.riseUtc.isBefore(next.riseUtc)) {
        next = pass;
      }
    }
  }
  IssPass? highlight;
  if (inProgress != null) {
    highlight = inProgress;
  } else if (next != null && next.riseUtc.difference(now) <= lead) {
    highlight = next;
  }
  return IssSpottingState(
    inProgress: inProgress,
    next: next,
    highlight: highlight,
  );
}

// FB Changed (20261224): old doc kept for history. The rule below now follows
// the NASA Spot the Station app instead of requiring a 10 degree peak.
// /// FB Changed (20261220): finds the visible passes in a time window.
// ///
// /// A pass counts when the station rises above the horizon, reaches at least
// /// [minMaxElevationDeg] above the horizon, is in sunlight, and the Sun at the
// /// observer is at or below [minSunElevationDeg] (civil twilight or darker).
// /// NASA's Spot the Station lists only visible passes in the same way.
/// FB Changed (20261224): finds the visible passes in a time window. The rule
/// follows the NASA Spot the Station app: the visible part is the part of the
/// pass above [minVisibleElevationDeg] while the station is in sunlight. The
/// Sun at the observer must be at or below [minSunElevationDeg] (civil
/// twilight or darker) at the highest point of that visible part. The highest
/// point, peak time and magnitude all describe that visible part.
List<IssPass> findIssPasses({
  required IssSatellite satellite,
  required IssObserver observer,
  required DateTime startUtc,
  required Duration window,
  Duration step = const Duration(seconds: 10),
  // FB Changed (20261224): old parameter kept for history. NASA lists passes
  // whose visible part is above 5 degrees, not only passes that reach 10.
  // double minMaxElevationDeg = 10.0,
  // FB Changed (20261224): the default uses the shared 5 degree visible
  // limit. The old default line is kept, commented, for history.
  // double minVisibleElevationDeg = 5.0,
  double minVisibleElevationDeg = issVisibleElevationDeg,
  double minSunElevationDeg = -6.0,
}) {
  if (window <= Duration.zero || step <= Duration.zero) {
    return const <IssPass>[];
  }
  final start = startUtc.toUtc();
  final end = start.add(window);
  final stepMs = step.inMilliseconds;
  final startMs = start.millisecondsSinceEpoch;
  final endMs = end.millisecondsSinceEpoch;
  final passes = <IssPass>[];

  IssLookAngles lookAt(double ms) {
    final time = DateTime.fromMillisecondsSinceEpoch(ms.round(), isUtc: true);
    final state = satellite.stateAtUtc(time);
    return observer.lookAnglesAt(state, time);
  }

  double elevationAt(double ms) => lookAt(ms).elevationDeg;

  // The root between a and b where the elevation crosses zero.
  double crossing(double a, double b) {
    var lo = a;
    var hi = b;
    var loElev = elevationAt(lo);
    for (var i = 0; i < 18; i++) {
      final mid = (lo + hi) / 2.0;
      final midElev = elevationAt(mid);
      if ((midElev <= 0.0) == (loElev <= 0.0)) {
        lo = mid;
        loElev = midElev;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2.0;
  }

  var previousElevation = elevationAt(startMs.toDouble());
  // FB Changed (20261220): old line kept for history. A pass already above
  // the horizon at the start has no rise or peak inside the window, so it is
  // skipped; the search starts only at a crossing from below the horizon.
  // var above = previousElevation > 0.0;
  var above = false;
  var riseMs = 0.0;
  // FB Changed (20261224): old line kept for history. The peak time of the
  // whole pass is no longer used; the visible part below has its own peak.
  // var peakMs = startMs.toDouble();
  var peakElevation = previousElevation;
  var previousMs = startMs.toDouble();

  for (var ms = startMs + stepMs; ms <= endMs; ms += stepMs) {
    final when = ms.toDouble();
    final elevation = elevationAt(when);
    if (!above && previousElevation <= 0.0 && elevation > 0.0) {
      riseMs = crossing(previousMs, when);
      above = true;
      // FB Changed (20261224): old line kept for history, see above.
      // peakMs = when;
      peakElevation = elevation;
    } else if (above) {
      if (elevation > peakElevation) {
        peakElevation = elevation;
        // FB Changed (20261224): old line kept for history, see above.
        // peakMs = when;
      }
      if (elevation <= 0.0) {
        final setMs = crossing(previousMs, when);
        above = false;
        // FB Changed (20261224): old rule kept for history. It required the
        // geometric peak to be at least 10 degrees high, sunlit and in the
        // dark, then cut the visible part around that peak. NASA Spot the
        // Station instead lists each sunlit part of the pass above 5 degrees,
        // even when the geometric peak is in the Earth's shadow or in
        // twilight, and takes the height, peak time and magnitude from that
        // visible part.
        /*
        if (peakElevation >= minMaxElevationDeg) {
          final peakTime = DateTime.fromMillisecondsSinceEpoch(
            peakMs.round(),
            isUtc: true,
          );
          final peakState = satellite.stateAtUtc(peakTime);
          final sunElevation = observer.sunElevationDegAt(peakTime);
          final sunlit = observer.isSatelliteSunlit(peakState, peakTime);
          if (sunlit && sunElevation <= minSunElevationDeg) {
            // The pass can be seen only while the station is above the
            // horizon, in sunlight, and the sky is dark. Find that part.
            bool visibleAt(double t) {
              final time = DateTime.fromMillisecondsSinceEpoch(
                t.round(),
                isUtc: true,
              );
              final state = satellite.stateAtUtc(time);
              if (!observer.isSatelliteSunlit(state, time)) {
                return false;
              }
              if (observer.sunElevationDegAt(time) > minSunElevationDeg) {
                return false;
              }
              return observer.lookAnglesAt(state, time).elevationDeg > 0.0;
            }

            // Returns the time between a visible sample and an invisible
            // sample where the visible part starts or ends.
            double refine(double visible, double invisible) {
              var seen = visible;
              var hidden = invisible;
              for (var i = 0; i < 14; i++) {
                final mid = (seen + hidden) / 2.0;
                if (visibleAt(mid)) {
                  seen = mid;
                } else {
                  hidden = mid;
                }
              }
              return (seen + hidden) / 2.0;
            }

            var visibleStartMs = riseMs;
            var cursor = peakMs;
            var probe = peakMs - stepMs;
            while (probe > riseMs) {
              if (!visibleAt(probe)) {
                visibleStartMs = refine(cursor, probe);
                break;
              }
              cursor = probe;
              probe -= stepMs;
            }

            var visibleEndMs = setMs;
            cursor = peakMs;
            probe = peakMs + stepMs;
            while (probe < setMs) {
              if (!visibleAt(probe)) {
                visibleEndMs = refine(cursor, probe);
                break;
              }
              cursor = probe;
              probe += stepMs;
            }

            if (visibleEndMs - visibleStartMs >= 5000.0) {
              final riseTime = DateTime.fromMillisecondsSinceEpoch(
                visibleStartMs.round(),
                isUtc: true,
              );
              final setTime = DateTime.fromMillisecondsSinceEpoch(
                visibleEndMs.round(),
                isUtc: true,
              );
              final riseLook = lookAt(visibleStartMs);
              final setLook = lookAt(visibleEndMs);
              passes.add(
                IssPass(
                  riseUtc: riseTime,
                  peakUtc: peakTime,
                  setUtc: setTime,
                  maxElevationDeg: peakElevation,
                  riseAzimuthDeg: riseLook.azimuthDeg,
                  setAzimuthDeg: setLook.azimuthDeg,
                ),
              );
            }
          }
        }
        */
        // FB Changed (20261224): find each sunlit part of the pass above the
        // visible height limit. The height, peak time and magnitude belong to
        // that visible part, as on NASA Spot the Station.
        if (peakElevation > minVisibleElevationDeg) {
          bool partVisibleAt(double t) {
            final time = DateTime.fromMillisecondsSinceEpoch(
              t.round(),
              isUtc: true,
            );
            final state = satellite.stateAtUtc(time);
            if (!observer.isSatelliteSunlit(state, time)) {
              return false;
            }
            return observer.lookAnglesAt(state, time).elevationDeg >
                minVisibleElevationDeg;
          }

          // Returns the time between a hidden sample and a visible sample
          // where the visible part starts or ends.
          double refinePart(double hidden, double visible) {
            var out = hidden;
            var seen = visible;
            for (var i = 0; i < 14; i++) {
              final mid = (out + seen) / 2.0;
              if (partVisibleAt(mid)) {
                seen = mid;
              } else {
                out = mid;
              }
            }
            return (out + seen) / 2.0;
          }

          void addPart(
            double startPartMs,
            double endPartMs,
            double partPeakMs,
            double partPeakElevation,
          ) {
            if (endPartMs - startPartMs < issMinVisibleDurationMs) {
              return;
            }
            final partPeakTime = DateTime.fromMillisecondsSinceEpoch(
              partPeakMs.round(),
              isUtc: true,
            );
            final sunElevation = observer.sunElevationDegAt(partPeakTime);
            if (sunElevation > minSunElevationDeg) {
              return;
            }
            final riseTime = DateTime.fromMillisecondsSinceEpoch(
              startPartMs.round(),
              isUtc: true,
            );
            final setTime = DateTime.fromMillisecondsSinceEpoch(
              endPartMs.round(),
              isUtc: true,
            );
            final riseLook = lookAt(startPartMs);
            final setLook = lookAt(endPartMs);
            final partPeakState = satellite.stateAtUtc(partPeakTime);
            final magnitude = observer.visualMagnitudeAt(
              partPeakState,
              partPeakTime,
            );
            passes.add(
              IssPass(
                riseUtc: riseTime,
                peakUtc: partPeakTime,
                setUtc: setTime,
                maxElevationDeg: partPeakElevation,
                riseAzimuthDeg: riseLook.azimuthDeg,
                setAzimuthDeg: setLook.azimuthDeg,
                // FB Changed (20261224): the height above the horizon at the
                // start and end of the visible part.
                riseElevationDeg: riseLook.elevationDeg,
                setElevationDeg: setLook.elevationDeg,
                visualMagnitude: magnitude ?? double.nan,
              ),
            );
          }

          final scanStepMs = stepMs < 5000 ? stepMs : 5000;
          var inPart = false;
          var partStartMs = riseMs;
          var partLastVisibleMs = riseMs;
          var partPeakMs = riseMs;
          var partPeakElevation = -90.0;
          for (
            var scanMs = riseMs;
            scanMs <= setMs;
            scanMs += scanStepMs
          ) {
            final scanTime = DateTime.fromMillisecondsSinceEpoch(
              scanMs.round(),
              isUtc: true,
            );
            final scanState = satellite.stateAtUtc(scanTime);
            final scanElevation =
                observer.lookAnglesAt(scanState, scanTime).elevationDeg;
            final visible =
                observer.isSatelliteSunlit(scanState, scanTime) &&
                scanElevation > minVisibleElevationDeg;
            if (visible) {
              if (!inPart) {
                inPart = true;
                final hiddenMs = scanMs - scanStepMs < riseMs
                    ? riseMs
                    : scanMs - scanStepMs;
                partStartMs = refinePart(hiddenMs, scanMs);
                partPeakMs = scanMs;
                partPeakElevation = scanElevation;
              } else if (scanElevation > partPeakElevation) {
                partPeakMs = scanMs;
                partPeakElevation = scanElevation;
              }
              partLastVisibleMs = scanMs;
            } else if (inPart) {
              inPart = false;
              final partEndMs = refinePart(scanMs, partLastVisibleMs);
              addPart(
                partStartMs,
                partEndMs,
                partPeakMs,
                partPeakElevation,
              );
            }
          }
          if (inPart) {
            addPart(partStartMs, setMs, partPeakMs, partPeakElevation);
          }
        }
      }
    }
    previousElevation = elevation;
    previousMs = when;
  }
  return passes;
}

/// FB Changed (20261220): the background isolate entry point for the pass
/// list. It takes only simple values, so the controller can call it with
/// Isolate.run and keep the screen smooth on a Pi.
List<IssPass> calculateIssPassesFor({
  required String tleText,
  required double latitudeDeg,
  required double longitudeDeg,
  required int startUtcMs,
  required int days,
}) {
  final tle = IssTle.parse(tleText);
  final satellite = IssSatellite(tle);
  final observer = IssObserver(
    latitudeDeg: latitudeDeg,
    longitudeDeg: longitudeDeg,
  );
  final start = DateTime.fromMillisecondsSinceEpoch(startUtcMs, isUtc: true);
  return findIssPasses(
    satellite: satellite,
    observer: observer,
    startUtc: start,
    window: Duration(days: days.clamp(1, 14)),
  );
}

double _julianDate(DateTime timeUtc) =>
    timeUtc.toUtc().millisecondsSinceEpoch / 86400000.0 + 2440587.5;

/// Greenwich mean sidereal time in radians (Vallado, eq. 3-45).
double _gmstRad(double jdUt1) {
  final tut1 = (jdUt1 - 2451545.0) / 36525.0;
  var temp =
      -6.2e-6 * tut1 * tut1 * tut1 +
      0.093104 * tut1 * tut1 +
      (876600.0 * 3600.0 + 8640184.812866) * tut1 +
      67310.54841;
  temp = (temp * _deg2rad / 240.0) % _twopi;
  if (temp < 0.0) {
    temp += _twopi;
  }
  return temp;
}

/// Low precision Sun position in the inertial frame, in km. It is good to
/// about 0.01 degrees, which is more than enough for the day and night test.
({double x, double y, double z}) _sunEciKm(double jd) {
  final n = jd - 2451545.0;
  final meanLon = (280.460 + 0.9856474 * n) % 360.0;
  final meanAnomaly = ((357.528 + 0.9856003 * n) % 360.0) * _deg2rad;
  final lambda =
      (meanLon +
          1.915 * math.sin(meanAnomaly) +
          0.020 * math.sin(2.0 * meanAnomaly)) *
      _deg2rad;
  final eps = (23.439 - 0.0000004 * n) * _deg2rad;
  final rAu =
      1.00014 -
      0.01671 * math.cos(meanAnomaly) -
      0.00014 * math.cos(2.0 * meanAnomaly);
  final r = rAu * _auKm;
  return (
    x: r * math.cos(lambda),
    y: r * math.cos(eps) * math.sin(lambda),
    z: r * math.sin(eps) * math.sin(lambda),
  );
}
