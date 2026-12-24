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
      // FB Changed (20261224): the rule now uses NASA's 5 degree visible part,
      // not a 10 degree peak. The old expectation is kept, commented, for
      // history.
      // expect(pass.maxElevationDeg, greaterThanOrEqualTo(10.0));
      expect(pass.maxElevationDeg, greaterThan(5.0));
      // FB Changed (20261224): every pass carries a finite magnitude.
      expect(pass.visualMagnitude.isFinite, isTrue);
      expect(pass.visualMagnitude, inInclusiveRange(-7.0, 4.0));
      expect(pass.riseUtc.isBefore(pass.peakUtc), isTrue);
      expect(pass.peakUtc.isBefore(pass.setUtc), isTrue);
      expect(pass.duration.inSeconds, greaterThanOrEqualTo(5));
      // FB Changed (20261224): NASA lists only visible parts that round to at
      // least one minute, so the shortest part is 30 seconds.
      expect(pass.duration.inSeconds, greaterThanOrEqualTo(30));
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
      // FB Changed (20261224): the stored appear and disappear heights match
      // the look angles at the visible boundaries.
      expect(pass.riseElevationDeg, closeTo(riseLook.elevationDeg, 1e-9));
      expect(pass.setElevationDeg, closeTo(setLook.elevationDeg, 1e-9));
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
      // FB Changed (20261224): the rule now uses NASA's 5 degree visible part.
      // The old expectation is kept, commented, for history.
      // expect(pass.maxElevationDeg, greaterThanOrEqualTo(10.0));
      expect(pass.maxElevationDeg, greaterThan(5.0));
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
    // FB Changed (20261224): the default is now 10 days. The old expectation
    // is kept, commented, for history.
    // expect(profile.issDays, 7);
    expect(profile.issDays, 10);
    expect(profile.issLatitude, isNull);
    expect(profile.issLongitude, isNull);
    // FB Changed (20261224): the default tile view is the next pass details.
    expect(profile.issListView, isFalse);
    final json = profile.toJson();
    // FB Changed (20261224): the default is now 10 days. The old expectation
    // is kept, commented, for history.
    // expect(json['issDays'], 7);
    expect(json['issDays'], 10);
    expect(json['issListView'], isFalse);
    final restored = Profile.fromJson(<String, dynamic>{
      ...json,
      'issDays': 30,
      'issLatitude': 40.5,
      'issLongitude': -97.25,
      'issListView': true,
    });
    expect(restored.issDays, 14);
    expect(restored.issLatitude, 40.5);
    expect(restored.issLongitude, -97.25);
    // FB Changed (20261224): the saved list view choice comes back.
    expect(restored.issListView, isTrue);
    final bad = Profile.fromJson(<String, dynamic>{
      ...json,
      'issDays': 3,
      'issLatitude': 91,
      'issLongitude': 'west',
      'issListView': 'list',
    });
    expect(bad.issDays, 3);
    expect(bad.issLatitude, isNull);
    expect(bad.issLongitude, isNull);
    // FB Changed (20261224): a bad or missing view choice uses the next pass.
    expect(bad.issListView, isFalse);
    // FB Changed (20261224): an old profile with no days choice uses the new
    // 10 day default.
    final oldJson = <String, dynamic>{...json}
      ..remove('issDays')
      ..remove('issListView');
    final old = Profile.fromJson(oldJson);
    expect(old.issDays, 10);
    expect(old.issListView, isFalse);
  });

  // FB Changed (20261221): the ground point below the station matches the
  // Earth fixed rotation the look angle test uses, and a bad state gives the
  // safe equator point.
  test('the ground point sits under the station and moves along the orbit', () {
    final tle = IssTle.parse(_issTle);
    final sat = IssSatellite(tle);
    final at = tle.epochUtc;
    final state = sat.stateAtUtc(at);
    final point = issSubSatellitePoint(state, at);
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
    final ex = state.x * cosg + state.y * sing;
    final ey = -state.x * sing + state.y * cosg;
    final ez = state.z;
    final radius = math.sqrt(ex * ex + ey * ey + ez * ez);
    final expectedLat = math.asin(ez / radius) * 180.0 / math.pi;
    final expectedLon = math.atan2(ey, ex) * 180.0 / math.pi;
    final expectedLonWrapped =
        ((expectedLon + 180.0) % 360.0 + 360.0) % 360.0 - 180.0;
    expect(point.latitudeDeg, closeTo(expectedLat, 1e-6));
    expect(
      (point.longitudeDeg - expectedLonWrapped).abs(),
      lessThan(1e-6),
    );
    expect(point.latitudeDeg.abs(), lessThanOrEqualTo(52.0));
    expect(point.longitudeDeg, inInclusiveRange(-180.0, 180.0));
    expect(point.timeUtc, at);
    final laterAt = at.add(const Duration(minutes: 2));
    final later = issSubSatellitePoint(sat.stateAtUtc(laterAt), laterAt);
    expect(later.longitudeDeg, isNot(closeTo(point.longitudeDeg, 0.5)));
    final bad = issSubSatellitePoint(
      const IssState(x: double.nan, y: 0, z: 0, vx: 0, vy: 0, vz: 0),
      at,
    );
    expect(bad.latitudeDeg, 0.0);
    expect(bad.longitudeDeg, 0.0);
  });

  // FB Changed (20261221): the ground track covers about one orbit, stays in
  // the ISS latitude band, breaks at the date line, and rejects empty or
  // zero-step windows.
  test('the ground track follows the orbit and splits at the date line', () {
    final tle = IssTle.parse(_issTle);
    final sat = IssSatellite(tle);
    final start = DateTime.utc(2026, 12, 20, 20);
    final track = issGroundTrack(
      satellite: sat,
      startUtc: start,
      endUtc: start.add(const Duration(minutes: 90)),
      step: const Duration(seconds: 30),
    );
    expect(track.length, 181);
    for (final point in track) {
      expect(point.latitudeDeg.abs(), lessThanOrEqualTo(53.0));
      expect(point.longitudeDeg, inInclusiveRange(-180.0, 180.0));
    }
    for (var i = 1; i < track.length; i++) {
      expect(track[i].timeUtc.isAfter(track[i - 1].timeUtc), isTrue);
    }
    final segments = issTrackSegments(track);
    expect(segments.length, greaterThanOrEqualTo(1));
    for (final segment in segments) {
      for (var i = 1; i < segment.length; i++) {
        expect(
          (segment[i].longitudeDeg - segment[i - 1].longitudeDeg).abs(),
          lessThanOrEqualTo(180.0),
        );
      }
    }
    final minLon = track.map((point) => point.longitudeDeg).reduce(math.min);
    final maxLon = track.map((point) => point.longitudeDeg).reduce(math.max);
    expect(maxLon - minLon, greaterThan(180.0));
    expect(
      issGroundTrack(satellite: sat, startUtc: start, endUtc: start),
      isEmpty,
    );
    expect(
      issGroundTrack(
        satellite: sat,
        startUtc: start,
        endUtc: start.add(const Duration(minutes: 1)),
        step: Duration.zero,
      ),
      isEmpty,
    );
    // FB Changed (20261221): DateTime.utc is not a const value, so the list is
    // not const. The old list is kept, commented, for history.
    // final split = issTrackSegments(const <IssGroundPoint>[
    //   IssGroundPoint(DateTime.utc(2026), 10.0, 179.0),
    //   IssGroundPoint(DateTime.utc(2026), 10.5, 179.9),
    //   IssGroundPoint(DateTime.utc(2026), 10.6, -179.8),
    //   IssGroundPoint(DateTime.utc(2026), 11.0, -179.0),
    // ]);
    final at = DateTime.utc(2026);
    final split = issTrackSegments(<IssGroundPoint>[
      IssGroundPoint(at, 10.0, 179.0),
      IssGroundPoint(at, 10.5, 179.9),
      IssGroundPoint(at, 10.6, -179.8),
      IssGroundPoint(at, 11.0, -179.0),
    ]);
    expect(split.length, 2);
    expect(split.first.length, 2);
    expect(split.last.length, 2);
  });

  // FB Changed (20261221): the tile phase rules pick the pass in view, the
  // next pass, and the yellow path from 10 minutes before the rise until the
  // set. The clock is supplied, so the boundary cases are exact.
  test('the ISS tile phase picks the pass and the 10 minute highlight', () {
    final start = DateTime.utc(2026, 12, 20, 20);
    IssPass pass(Duration rise, Duration set) {
      final length = set - rise;
      return IssPass(
        riseUtc: start.add(rise),
        peakUtc: start.add(
          rise + Duration(seconds: length.inSeconds ~/ 2),
        ),
        setUtc: start.add(set),
        maxElevationDeg: 40.0,
        // FB Changed (20261224): sample visual magnitude.
        visualMagnitude: -3.0,
        riseAzimuthDeg: 0.0,
        setAzimuthDeg: 180.0,
        // FB Changed (20261224): height above the horizon at appear/disappear.
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      );
    }

    final first = pass(
      const Duration(hours: 1),
      const Duration(hours: 1, minutes: 5),
    );
    final second = pass(
      const Duration(hours: 5),
      const Duration(hours: 5, minutes: 6),
    );
    final passes = <IssPass>[first, second];
    final idle = issSpottingState(passes: passes, nowUtc: start);
    expect(idle.inProgress, isNull);
    expect(idle.next, same(first));
    expect(idle.highlight, isNull);
    // 20 minutes before the pass: no highlight yet.
    final twenty = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(minutes: 40)),
    );
    expect(twenty.next, same(first));
    expect(twenty.highlight, isNull);
    // One second outside the 10 minute window: still no highlight.
    final outside = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(minutes: 49, seconds: 59)),
    );
    expect(outside.highlight, isNull);
    // Exactly 10 minutes before the pass: the path turns yellow.
    final ten = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(minutes: 50)),
    );
    expect(ten.highlight, same(first));
    // 5 minutes before the pass.
    final five = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(minutes: 55)),
    );
    expect(five.inProgress, isNull);
    expect(five.next, same(first));
    expect(five.highlight, same(first));
    // During the pass: in view and highlighted, and the next pass waits.
    final live = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(hours: 1, minutes: 2)),
    );
    expect(live.inProgress, same(first));
    expect(live.next, same(second));
    expect(live.highlight, same(first));
    // Just past the set: the count-up ends and the tile moves to the next
    // pass, with no yellow path until its own 10 minute window.
    final after = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(hours: 1, minutes: 5, seconds: 1)),
    );
    expect(after.inProgress, isNull);
    expect(after.next, same(second));
    expect(after.highlight, isNull);
    // After the last set there is nothing left to show.
    final done = issSpottingState(
      passes: passes,
      nowUtc: start.add(const Duration(hours: 5, minutes: 6)),
    );
    expect(done.inProgress, isNull);
    expect(done.next, isNull);
    expect(done.highlight, isNull);
    // Unsorted input still picks the earliest future pass.
    final mixed = issSpottingState(
      passes: <IssPass>[second, first],
      nowUtc: start,
    );
    expect(mixed.next, same(first));
  });

  // FB Changed (20261224): the visual magnitude follows the diffuse Lambert
  // sphere model in the Heavens-Above standard magnitude convention, and the
  // label shows one decimal with a readable zero.
  test('the visual magnitude follows the standard sphere model', () {
    const quarter = math.pi / 2.0;
    expect(
      issVisualMagnitude(
        rangeKm: 1000.0,
        sunDistanceAu: 1.0,
        phaseAngleRad: quarter,
      ),
      closeTo(-1.8, 1e-9),
    );
    expect(
      issVisualMagnitude(
        rangeKm: 500.0,
        sunDistanceAu: 1.0,
        phaseAngleRad: quarter,
      ),
      closeTo(-1.8 + 5.0 * math.log(0.5) / math.ln10, 1e-9),
    );
    final full = issVisualMagnitude(
      rangeKm: 1000.0,
      sunDistanceAu: 1.0,
      phaseAngleRad: 0.0,
    );
    final half = issVisualMagnitude(
      rangeKm: 1000.0,
      sunDistanceAu: 1.0,
      phaseAngleRad: quarter,
    );
    final newPhase = issVisualMagnitude(
      rangeKm: 1000.0,
      sunDistanceAu: 1.0,
      phaseAngleRad: math.pi,
    );
    expect(full, closeTo(-1.8 - 2.5 * math.log(math.pi) / math.ln10, 1e-9));
    expect(full, lessThan(half));
    expect(newPhase, greaterThan(half));
    expect(newPhase.isFinite, isTrue);
    expect(
      issVisualMagnitude(
        rangeKm: 1000.0,
        sunDistanceAu: 2.0,
        phaseAngleRad: quarter,
      ),
      closeTo(-1.8 + 5.0 * math.log(2.0) / math.ln10, 1e-9),
    );
    expect(
      issVisualMagnitude(
        rangeKm: 0.0,
        sunDistanceAu: 1.0,
        phaseAngleRad: quarter,
      ).isNaN,
      isTrue,
    );
    expect(issMagnitudeLabel(-3.4), 'V mag -3.4');
    expect(issMagnitudeLabel(-0.02), 'V mag 0.0');
    expect(issMagnitudeLabel(double.nan), 'V mag —');
  });

  // FB Changed (20261224): the search follows NASA Spot the Station: each
  // sunlit visible part above 5 degrees is its own pass, with its own height
  // and peak time, and the Sun is checked at that peak.
  test('the pass search follows the NASA visible part rule', () {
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
    for (final pass in passes) {
      final peakTime = pass.peakUtc;
      final peakState = sat.stateAtUtc(peakTime);
      final peakLook = observer.lookAnglesAt(peakState, peakTime);
      expect(pass.peakUtc.isAfter(pass.riseUtc), isTrue);
      expect(pass.peakUtc.isBefore(pass.setUtc), isTrue);
      expect(observer.isSatelliteSunlit(peakState, peakTime), isTrue);
      expect(observer.sunElevationDegAt(peakTime), lessThanOrEqualTo(-6.0));
      expect(pass.maxElevationDeg, closeTo(peakLook.elevationDeg, 0.5));
      expect(pass.maxElevationDeg, greaterThan(5.0));
    }
    // The old 10 degree peak rule dropped passes from 5 to 10 degrees; the
    // NASA rule keeps them.
    final minElevation = passes
        .map((pass) => pass.maxElevationDeg)
        .reduce(math.min);
    expect(minElevation, lessThan(10.0));
  });

  // FB Changed (20261224): NASA lists the sunlit part of a pass even when the
  // geometric peak happens in the Earth's shadow. This live record has such a
  // pass on 1 January 2027: the station is already about 71 degrees high and
  // in shadow when the visible part starts, then stays sunlit down to 5
  // degrees.
  test('a pass that leaves the Earth shadow near its peak is listed', () {
    const liveTle =
        'ISS (ZARYA)\n'
        '1 25544U 98067A   26357.63940718  .00004349  00000+0  84233-4 0  9994\n'
        '2 25544  51.6328  82.4039 0006743 159.3593 200.7669 15.49966089601125';
    final sat = IssSatellite(IssTle.parse(liveTle));
    final observer = IssObserver(
      latitudeDeg: 35.66586,
      longitudeDeg: -97.50613,
    );
    final passes = findIssPasses(
      satellite: sat,
      observer: observer,
      startUtc: DateTime.utc(2026, 12, 24, 0, 42),
      window: const Duration(days: 10),
    );
    final clipped = passes.where(
      (pass) =>
          pass.peakUtc.year == 2027 &&
          pass.peakUtc.month == 1 &&
          pass.peakUtc.day == 1,
    );
    expect(clipped.length, 1);
    final pass = clipped.single;
    expect(pass.maxElevationDeg, greaterThan(70.0));
    expect(pass.duration.inSeconds, lessThan(5 * 60));
    // Just before the visible part starts, the station is above 60 degrees
    // but in the Earth's shadow. Just after it starts, the station is sunlit.
    final beforeTime = pass.riseUtc.subtract(const Duration(seconds: 1));
    final afterTime = pass.riseUtc.add(const Duration(seconds: 1));
    final before = sat.stateAtUtc(beforeTime);
    final after = sat.stateAtUtc(afterTime);
    expect(
      observer.lookAnglesAt(before, beforeTime).elevationDeg,
      greaterThan(60.0),
    );
    expect(observer.isSatelliteSunlit(before, beforeTime), isFalse);
    expect(observer.isSatelliteSunlit(after, afterTime), isTrue);
    expect(pass.visualMagnitude.isFinite, isTrue);
    // FB Changed (20261224): the visible part starts high out of the shadow
    // and ends at the 5 degree visible limit.
    expect(pass.riseElevationDeg, greaterThan(60.0));
    expect(pass.setElevationDeg, closeTo(5.0, 0.5));
    // FB Changed (20261224): the Dec 27 pass lasts about 6 minutes above 5
    // degrees, matching NASA's 6 minutes. The old rule counted down to the
    // horizon at 0 degrees and showed about 8 minutes.
    final dec27 = passes.where(
      (item) =>
          item.peakUtc.year == 2026 &&
          item.peakUtc.month == 12 &&
          item.peakUtc.day == 27 &&
          item.maxElevationDeg > 15.0,
    );
    expect(dec27.length, 1);
    expect(dec27.single.duration.inSeconds, inInclusiveRange(360, 390));
    // FB Changed (20261224): on Dec 27 the station leaves Earth's shadow at
    // about 8 degrees high, so Appears is above 5 degrees. The old line is
    // kept, commented, for history.
    // expect(dec27.single.riseElevationDeg, closeTo(5.0, 0.5));
    final dec27RiseState = sat.stateAtUtc(dec27.single.riseUtc);
    expect(
      dec27.single.riseElevationDeg,
      closeTo(
        observer
            .lookAnglesAt(dec27RiseState, dec27.single.riseUtc)
            .elevationDeg,
        0.5,
      ),
    );
    expect(dec27.single.riseElevationDeg, inInclusiveRange(5.0, 12.0));
    expect(dec27.single.setElevationDeg, closeTo(5.0, 0.5));
  });
}
