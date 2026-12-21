// Tempest Dashboard
// FB Changed (20261220): tests for the ISS pass calculation. The SGP4 results
// are checked against the published Vallado test vectors for satellite 00005.
// No network call is made.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261220): the package name is tempest_dashboard.
import 'package:tempest_dashboard/core/iss_orbit.dart';
import 'package:tempest_dashboard/core/profile.dart';
import 'package:tempest_dashboard/data/sources/iss_tle.dart';

const String _issTle =
    'ISS (ZARYA)\n'
    '1 25544U 98067A   26354.54458139  .00003552  00000+0  70354-4 0  9996\n'
    '2 25544  51.6320  97.7367 0006902 149.1063 211.0333 15.49931960600645';

const String _vectorTle =
    'TEME example\n'
    '1 00005U 58002B   00179.78495062  .00000023  00000-0  28098-4 0  4753\n'
    '2 00005  34.2682 348.7242 1859667 331.7664  19.3264 10.82419157413667';

void main() {
  test('SGP4 matches the published test vectors for satellite 00005', () {
    final sat = IssSatellite(IssTle.parse(_vectorTle));
    final cases = <double, List<double>>{
      0.0: <double>[
        7022.46529266,
        -1400.08296755,
        0.03995155,
        1.893841015,
        6.405893759,
        4.534807250,
      ],
      360.0: <double>[
        -7154.03120202,
        -3783.17682504,
        -3536.19412294,
        4.741887409,
        -4.151817765,
        -2.093935425,
      ],
      720.0: <double>[
        -7134.59340119,
        6531.68641334,
        3260.27186483,
        -4.113793027,
        -2.911922039,
        -2.557327851,
      ],
    };
    for (final entry in cases.entries) {
      final state = sat.stateAtMinutes(entry.key);
      final expected = entry.value;
      expect(state.x, closeTo(expected[0], 1e-6));
      expect(state.y, closeTo(expected[1], 1e-6));
      expect(state.z, closeTo(expected[2], 1e-6));
      expect(state.vx, closeTo(expected[3], 1e-8));
      expect(state.vy, closeTo(expected[4], 1e-8));
      expect(state.vz, closeTo(expected[5], 1e-8));
    }
  });

  test('the ISS element set gives a low Earth orbit', () {
    final tle = IssTle.parse(_issTle);
    expect(tle.satelliteNumber, '25544');
    expect(tle.epochUtc.year, 2026);
    expect(tle.epochUtc.month, 12);
    expect(tle.epochUtc.day, 20);
    final sat = IssSatellite(tle);
    final state = sat.stateAtUtc(tle.epochUtc);
    expect(state.radiusKm - 6371.0, inInclusiveRange(380, 460));
    expect(state.speedKmPerSec, inInclusiveRange(7.4, 7.9));
  });

  test('a station directly under the ISS sees it overhead', () {
    final tle = IssTle.parse(_issTle);
    final sat = IssSatellite(tle);
    final at = tle.epochUtc;
    final state = sat.stateAtUtc(at);
    // Greenwich mean sidereal time, the same formula the orbit code uses.
    final jd = at.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
    final tut1 = (jd - 2451545.0) / 36525.0;
    var temp =
        -6.2e-6 * tut1 * tut1 * tut1 +
        0.093104 * tut1 * tut1 +
        (876600.0 * 3600.0 + 8640184.812866) * tut1 +
        67310.54841;
    temp = (temp * math.pi / 180.0 / 240.0) % (2.0 * math.pi);
    if (temp < 0.0) {
      temp += 2.0 * math.pi;
    }
    final cosg = math.cos(temp);
    final sing = math.sin(temp);
    // Rotate the inertial position into the Earth fixed frame.
    final ex = state.x * cosg + state.y * sing;
    final ey = -state.x * sing + state.y * cosg;
    final ez = state.z;
    final radius = math.sqrt(ex * ex + ey * ey + ez * ez);
    final latDeg = math.asin(ez / radius) * 180.0 / math.pi;
    final lonDeg = math.atan2(ey, ex) * 180.0 / math.pi;
    final observer = IssObserver(latitudeDeg: latDeg, longitudeDeg: lonDeg);
    final look = observer.lookAnglesAt(state, at);
    expect(look.elevationDeg, greaterThan(89.5));
    expect(look.rangeKm, lessThan(500.0));
  });

  test('the compass labels name sixteen directions', () {
    expect(compassLabel(0.0), 'N');
    expect(compassLabel(90.0), 'E');
    expect(compassLabel(180.0), 'S');
    expect(compassLabel(270.0), 'W');
    expect(compassLabel(315.0), 'NW');
    expect(compassLabel(45.0), 'NE');
    expect(compassLabel(135.0), 'SE');
    expect(compassLabel(225.0), 'SW');
    expect(compassLabel(348.75), 'N');
    expect(compassLabel(-10.0), 'N');
    expect(compassLabel(360.0), 'N');
    expect(compassLabel(double.nan), '—');
  });

  test('visible passes obey the height, sunlight and darkness rules', () {
    final tle = IssTle.parse(_issTle);
    final sat = IssSatellite(tle);
    final observer = IssObserver(
      latitudeDeg: 35.66586,
      longitudeDeg: -97.50613,
    );
    final start = DateTime.utc(2026, 12, 20);
    final passes = findIssPasses(
      satellite: sat,
      observer: observer,
      startUtc: start,
      window: const Duration(days: 8),
    );
    // The live ISS element set has at least one visible pass for this point
    // and week, so the rules below are checked on real results.
    expect(passes, isNotEmpty);
    for (var i = 0; i < passes.length; i++) {
      final pass = passes[i];
      expect(pass.maxElevationDeg, greaterThanOrEqualTo(10.0));
      expect(pass.riseUtc.isBefore(pass.peakUtc), isTrue);
      expect(pass.peakUtc.isBefore(pass.setUtc), isTrue);
      expect(pass.duration.inSeconds, greaterThanOrEqualTo(5));
      expect(pass.duration.inSeconds, lessThanOrEqualTo(12 * 60));
      final peakState = sat.stateAtUtc(pass.peakUtc);
      expect(observer.isSatelliteSunlit(peakState, pass.peakUtc), isTrue);
      expect(observer.sunElevationDegAt(pass.peakUtc), lessThanOrEqualTo(-6.0));
      final riseLook = observer.lookAnglesAt(
        sat.stateAtUtc(pass.riseUtc),
        pass.riseUtc,
      );
      final setLook = observer.lookAnglesAt(
        sat.stateAtUtc(pass.setUtc),
        pass.setUtc,
      );
      expect(riseLook.elevationDeg, greaterThanOrEqualTo(-0.5));
      expect(setLook.elevationDeg, greaterThanOrEqualTo(-0.5));
      expect(pass.appearsDirection, isNot('—'));
      expect(pass.disappearsDirection, isNot('—'));
      if (i > 0) {
        expect(
          passes[i - 1].setUtc.isAfter(pass.riseUtc),
          isFalse,
          reason: 'passes must be in time order and must not overlap',
        );
      }
    }
    // With the darkness rule off (any Sun height allowed), there are at least
    // as many sunlit passes.
    final allLit = findIssPasses(
      satellite: sat,
      observer: observer,
      startUtc: start,
      window: const Duration(days: 8),
      minSunElevationDeg: 90.0,
    );
    expect(allLit.length, greaterThanOrEqualTo(passes.length));
  });

  test('a pass already in progress at the start is skipped, not misread', () {
    final tle = IssTle.parse(_issTle);
    final sat = IssSatellite(tle);
    final observer = IssObserver(
      latitudeDeg: 35.66586,
      longitudeDeg: -97.50613,
    );
    final start = DateTime.utc(2026, 12, 20);
    final passes = findIssPasses(
      satellite: sat,
      observer: observer,
      startUtc: start,
      window: const Duration(days: 8),
    );
    expect(passes, isNotEmpty);
    final first = passes.first;
    // Start a new search while the station is still above the horizon, after
    // the highest point of the pass.
    final midPass = first.peakUtc.add(const Duration(minutes: 1));
    final later = findIssPasses(
      satellite: sat,
      observer: observer,
      startUtc: midPass,
      window: const Duration(days: 1),
    );
    for (final pass in later) {
      expect(pass.riseUtc.isBefore(midPass), isFalse);
      expect(pass.maxElevationDeg, greaterThanOrEqualTo(10.0));
      final peakLook = observer.lookAnglesAt(
        sat.stateAtUtc(pass.peakUtc),
        pass.peakUtc,
      );
      expect(
        pass.maxElevationDeg,
        closeTo(peakLook.elevationDeg, 0.5),
        reason: 'the reported maximum must be the height at the peak time',
      );
    }
  });

  test('the isolate helper returns the same pass list', () {
    final tle = IssTle.parse(_issTle);
    final sat = IssSatellite(tle);
    final observer = IssObserver(
      latitudeDeg: 35.66586,
      longitudeDeg: -97.50613,
    );
    final start = DateTime.utc(2026, 12, 20);
    final direct = findIssPasses(
      satellite: sat,
      observer: observer,
      startUtc: start,
      window: const Duration(days: 3),
    );
    final viaHelper = calculateIssPassesFor(
      tleText: '${tle.name}\n${tle.line1}\n${tle.line2}',
      latitudeDeg: 35.66586,
      longitudeDeg: -97.50613,
      startUtcMs: start.millisecondsSinceEpoch,
      days: 3,
    );
    expect(viaHelper.length, direct.length);
    for (var i = 0; i < direct.length; i++) {
      expect(viaHelper[i].riseUtc, direct[i].riseUtc);
      expect(viaHelper[i].setUtc, direct[i].setUtc);
      expect(
        viaHelper[i].maxElevationDeg,
        closeTo(direct[i].maxElevationDeg, 1e-9),
      );
    }
  });

  test('a bad element set is rejected', () {
    expect(() => IssTle.parse('not a tle'), throwsFormatException);
  });

  test('the ISS orbit cache text round trips', () {
    final tle = IssTle.parse(_issTle);
    final fetched = DateTime.utc(2026, 12, 20, 20);
    final decoded = decodeCachedIssTle(encodeCachedIssTle(fetched, tle));
    expect(decoded, isNotNull);
    expect(decoded!.fetchedAtUtc, fetched);
    expect(decoded.tle.line1, tle.line1);
    expect(decoded.tle.line2, tle.line2);
    expect(decodeCachedIssTle('broken'), isNull);
  });

  test('the profile saves and reads the ISS choices', () {
    final profile = Profile();
    expect(profile.issDays, 7);
    expect(profile.issLatitude, isNull);
    expect(profile.issLongitude, isNull);
    final json = profile.toJson();
    expect(json['issDays'], 7);
    final restored = Profile.fromJson(<String, dynamic>{
      ...json,
      'issDays': 30,
      'issLatitude': 40.5,
      'issLongitude': -97.25,
    });
    expect(restored.issDays, 14);
    expect(restored.issLatitude, 40.5);
    expect(restored.issLongitude, -97.25);
    final bad = Profile.fromJson(<String, dynamic>{
      ...json,
      'issDays': 3,
      'issLatitude': 91,
      'issLongitude': 'west',
    });
    expect(bad.issDays, 3);
    expect(bad.issLatitude, isNull);
    expect(bad.issLongitude, isNull);
  });
}
