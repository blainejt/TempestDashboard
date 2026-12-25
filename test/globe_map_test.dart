// Tempest Dashboard
// FB Changed (20261225): tests for the shared orthographic globe view. They
// check the projection maths, the North Pole bird's-eye view, the hidden far
// side and the overlay hook, with no network call.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// FB Changed (20261225): the land clip test reads the bundled land file from
// disk, so the test does not depend on the asset bundle cache. The old import
// lines are kept, commented, for history.
// import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261225): the night shape tests use the shared solar position.
import 'package:tempest_dashboard/core/solar.dart';
// import 'package:tempest_dashboard/data/map/land.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/ui/earth/globe_map.dart';

const GlobeProjection _northPole = GlobeProjection(
  center: Offset(100, 100),
  radius: 100,
  centerLatitude: 90,
  centerLongitude: 0,
);

const GlobeProjection _equator = GlobeProjection(
  center: Offset(150, 80),
  radius: 80,
  centerLatitude: 0,
  centerLongitude: 0,
);

void _expectOffset(Offset? actual, Offset expected, {double epsilon = 0.001}) {
  expect(actual, isNotNull);
  expect(actual!.dx, closeTo(expected.dx, epsilon));
  expect(actual.dy, closeTo(expected.dy, epsilon));
}

// FB Changed (20261225): reads one GeoJSON land ring from the map file for the
// land clip test.
List<LatLng> _ringFromGeoJson(List<dynamic> ring) {
  final points = <LatLng>[];
  for (final point in ring) {
    if (point is List &&
        point.length >= 2 &&
        point[0] is num &&
        point[1] is num) {
      points.add(
        LatLng((point[1] as num).toDouble(), (point[0] as num).toDouble()),
      );
    }
  }
  return points;
}

// FB Changed (20261225): reads the bundled land file as polygon groups, with
// the outer ring first and its holes after, for the land tests.
List<List<List<LatLng>>> _landGroupsFromFile() {
  final decoded = jsonDecode(
    File('assets/map/ne_110m_land.geojson').readAsStringSync(),
  );
  final groups = <List<List<LatLng>>>[];
  if (decoded is! Map<String, dynamic> || decoded['features'] is! List) {
    return groups;
  }
  for (final feature in decoded['features'] as List) {
    if (feature is! Map<String, dynamic>) {
      continue;
    }
    final geometry = feature['geometry'];
    if (geometry is! Map<String, dynamic>) {
      continue;
    }
    final coordinates = geometry['coordinates'];
    if (coordinates is! List) {
      continue;
    }
    List<List<LatLng>> ringsOf(List<dynamic> polygon) {
      final group = <List<LatLng>>[];
      for (final ring in polygon) {
        if (ring is List) {
          group.add(_ringFromGeoJson(ring));
        }
      }
      return group;
    }

    if (geometry['type'] == 'Polygon') {
      final group = ringsOf(coordinates);
      if (group.isNotEmpty) {
        groups.add(group);
      }
    } else if (geometry['type'] == 'MultiPolygon') {
      for (final polygon in coordinates) {
        if (polygon is List) {
          final group = ringsOf(polygon);
          if (group.isNotEmpty) {
            groups.add(group);
          }
        }
      }
    }
  }
  return groups;
}

// FB Changed (20261225): simple point in polygon check for the night shape and
// land fill tests.
bool _pointInPolygon(List<Offset> polygon, Offset point) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i];
    final b = polygon[j];
    if (((a.dy > point.dy) != (b.dy > point.dy)) &&
        (point.dx <
            (b.dx - a.dx) * (point.dy - a.dy) / (b.dy - a.dy) + a.dx)) {
      inside = !inside;
    }
  }
  return inside;
}

void main() {
  test('the North Pole globe view puts the pole at the centre', () {
    _expectOffset(
      _northPole.project(90, 0),
      const Offset(100, 100),
      epsilon: 1e-6,
    );
    // Santa's home is close to the pole, so it sits near the centre.
    final home = _northPole.project(84.6, 168);
    expect(home, isNotNull);
    final expectedDistance =
        100 * math.cos(84.6 * math.pi / 180.0);
    expect(
      (home! - const Offset(100, 100)).distance,
      closeTo(expectedDistance, 0.5),
    );
    // The south half of the Earth is behind the horizon at the pole.
    expect(_northPole.project(-10, 0), isNull);
  });

  test('the equator view keeps east right, north up and hides the far side', () {
    _expectOffset(_equator.project(0, 0), const Offset(150, 80), epsilon: 1e-6);
    _expectOffset(_equator.project(0, 30), const Offset(190, 80));
    _expectOffset(_equator.project(30, 0), const Offset(150, 40));
    expect(_equator.project(0, 90), isNotNull);
    expect(_equator.project(0, 120), isNull);
    expect(_equator.project(0, 180), isNull);
    expect(_equator.project(0, -150), isNull);
  });

  test('a land ring on the far side is skipped at the North Pole', () {
    // FB Changed (20261225): regression check for the hidden-ring bug. A
    // southern ring must not fill the North Pole globe with limb points.
    const antarctica = <LatLng>[
      LatLng(-65, -180),
      LatLng(-80, -60),
      LatLng(-70, 60),
      LatLng(-66, 170),
    ];
    expect(projectGlobeLandRing(_northPole, antarctica), isNull);
    const arctic = <LatLng>[
      LatLng(75, -60),
      LatLng(78, 0),
      LatLng(72, 60),
      LatLng(70, 120),
      LatLng(70, -120),
    ];
    final points = projectGlobeLandRing(_northPole, arctic);
    expect(points, isNotNull);
    expect(points!.length, arctic.length);
  });

  test('a far side continent is skipped on the equator globe', () {
    const far = <LatLng>[
      LatLng(-20, 115),
      LatLng(-30, 135),
      LatLng(-15, 145),
      LatLng(-12, 130),
    ];
    expect(projectGlobeLandRing(_equator, far), isNull);
    const near = <LatLng>[
      LatLng(-10, -20),
      LatLng(-20, 10),
      LatLng(5, 20),
      LatLng(10, -10),
    ];
    expect(projectGlobeLandRing(_equator, near), isNotNull);
  });

  test('the far side of a land outline is clamped to the limb', () {
    final far = _equator.projectToLimb(0, 120);
    expect(far, isNotNull);
    expect((far! - const Offset(150, 80)).distance, closeTo(80, 0.001));
    final near = _equator.projectToLimb(0, 30);
    _expectOffset(near, const Offset(190, 80));
    expect(_equator.projectToLimb(0, 180), isNull);
  });

  testWidgets('the globe hands its projection to the overlay and keeps labels', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    GlobeProjection? seen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 120,
              child: GlobeMap(
                centerLatitude: 90,
                centerLongitude: 0,
                timeUtc: DateTime.utc(2026, 12, 24, 12),
                semanticsLabel: 'Test globe map',
                tooltip: 'Test globe tip',
                overlayBuilder: (projection) {
                  seen = projection;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Test globe tip'), findsOneWidget);
    expect(find.bySemanticsLabel('Test globe map'), findsOneWidget);
    expect(seen, isNotNull);
    expect(seen!.center, const Offset(100, 60));
    expect(seen!.radius, 60);
    expect(seen!.centerLatitude, 90);
    expect(seen!.centerLongitude, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    semantics.dispose();
  });

  testWidgets('the globe zoom enlarges the view inside the round frame', (
    WidgetTester tester,
  ) async {
    // FB Changed (20261225): a zoom of 2.0 doubles the projection radius but
    // keeps the round frame, so 60 N sits on the frame edge at the North Pole.
    GlobeProjection? seen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 120,
              child: GlobeMap(
                centerLatitude: 90,
                centerLongitude: 0,
                timeUtc: DateTime.utc(2026, 12, 24, 12),
                zoom: 2.0,
                overlayBuilder: (projection) {
                  seen = projection;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(seen, isNotNull);
    expect(seen!.center, const Offset(100, 60));
    expect(seen!.radius, 120);
    final edge = seen!.project(60, 0);
    expect(edge, isNotNull);
    expect((edge! - const Offset(100, 60)).distance, closeTo(60, 0.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('the night shape leaves the daytime station in daylight', () {
    // FB Changed (20261225): at 19:31 UTC on 25 December a station at 35.4 N,
    // 97.4 W is in full daylight. The night shape must not cover the centre,
    // and it must cover the Arctic point above it. The old convex hull put the
    // centre on the edge of night.
    const view = GlobeProjection(
      center: Offset(150, 150),
      radius: 150,
      centerLatitude: 35.4,
      centerLongitude: -97.4,
    );
    final sun = Solar.subsolarPoint(DateTime.utc(2026, 12, 25, 19, 31));
    final night = globeNightPolygon(view, sun);
    expect(night, isNotNull);
    expect(night!.length, greaterThan(10));
    expect(_pointInPolygon(night, const Offset(150, 150)), isFalse);
    final arctic = view.project(80, -97.4);
    expect(arctic, isNotNull);
    expect(_pointInPolygon(night, arctic!), isTrue);
  });

  test('the night shape handles overhead sun and full night', () {
    const view = GlobeProjection(
      center: Offset(100, 100),
      radius: 100,
      centerLatitude: 0,
      centerLongitude: 0,
    );
    expect(globeNightPolygon(view, const SubsolarPoint(0, 0)), isNull);
    final full = globeNightPolygon(view, const SubsolarPoint(0, 180));
    expect(full, isNotNull);
    expect(full!.length, greaterThan(10));
    expect(_pointInPolygon(full, const Offset(100, 100)), isTrue);
  });

  test('a large land ring does not fill the ocean view', () {
    // FB Changed (20261225): with the globe centred on the ocean at 50 S,
    // 64.9 W, the big Eurasia and Africa ring used to cover the whole disk.
    // No land polygon may cover that ocean centre now. The bundled land file
    // is read from disk, so the test does not depend on the asset bundle.
    // FB Changed (20261225): the shared group helper now reads the land file.
    // The old parsing block is kept, commented, for history.
    /*
    final decoded = jsonDecode(
      File('assets/map/ne_110m_land.geojson').readAsStringSync(),
    );
    final rings = <List<LatLng>>[];
    if (decoded is Map<String, dynamic> && decoded['features'] is List) {
      for (final feature in decoded['features'] as List) {
        if (feature is! Map<String, dynamic>) {
          continue;
        }
        final geometry = feature['geometry'];
        if (geometry is! Map<String, dynamic>) {
          continue;
        }
        final coordinates = geometry['coordinates'];
        if (coordinates is! List) {
          continue;
        }
        if (geometry['type'] == 'Polygon') {
          for (final ring in coordinates) {
            if (ring is List) {
              rings.add(_ringFromGeoJson(ring));
            }
          }
        } else if (geometry['type'] == 'MultiPolygon') {
          for (final polygon in coordinates) {
            if (polygon is List) {
              for (final ring in polygon) {
                if (ring is List) {
                  rings.add(_ringFromGeoJson(ring));
                }
              }
            }
          }
        }
      }
    }
    */
    final groups = _landGroupsFromFile();
    final rings = <List<LatLng>>[
      for (final group in groups)
        for (final ring in group) ring,
    ];
    expect(rings.length, greaterThan(100));
    const view = GlobeProjection(
      center: Offset(150, 150),
      radius: 150,
      centerLatitude: -49.97,
      centerLongitude: -64.86,
    );
    var coversCenter = false;
    for (final ring in rings) {
      for (final polygon in projectGlobeLandPolygons(view, ring)) {
        if (polygon.length >= 3 &&
            _pointInPolygon(polygon, const Offset(150, 150))) {
          coversCenter = true;
        }
      }
    }
    expect(coversCenter, isFalse);
  });

  test('the Caspian Sea hole stays water on the globe', () {
    // FB Changed (20261225): the land group for Eurasia has the Caspian Sea
    // as a hole. With the even-odd fill rule the globe must leave the hole as
    // water, so the centre of the hole is covered an even number of times.
    final groups = _landGroupsFromFile();
    var holeCount = 0;
    for (final group in groups) {
      if (group.length > 1) {
        holeCount++;
      }
    }
    expect(holeCount, greaterThanOrEqualTo(1));
    const view = GlobeProjection(
      center: Offset(150, 150),
      radius: 150,
      centerLatitude: 42.0,
      centerLongitude: 50.5,
    );
    var parity = 0;
    for (final group in groups) {
      for (final ring in group) {
        for (final polygon in projectGlobeLandPolygons(view, ring)) {
          if (polygon.length >= 3 &&
              _pointInPolygon(polygon, const Offset(150, 150))) {
            parity++;
          }
        }
      }
    }
    expect(parity, greaterThanOrEqualTo(2));
    expect(parity.isEven, isTrue);
  });

  test('a border line reaches the horizon on the limb', () {
    // FB Changed (20261225): a line that starts in view and ends on the far
    // side must stop at the horizon crossing on the limb circle.
    const view = GlobeProjection(
      center: Offset(150, 150),
      radius: 100,
      centerLatitude: 0,
      centerLongitude: 0,
    );
    final runs = projectGlobePolyline(
      view,
      const <LatLng>[LatLng(0, -20), LatLng(0, 100)],
    );
    expect(runs.length, 1);
    expect(runs.first.length, 2);
    final end = runs.first.last;
    final dx = end.dx - view.center.dx;
    final dy = end.dy - view.center.dy;
    expect(math.sqrt(dx * dx + dy * dy), closeTo(view.radius, 0.01));
    final reversed = projectGlobePolyline(
      view,
      const <LatLng>[LatLng(0, 100), LatLng(0, -20)],
    );
    expect(reversed.length, 1);
    expect(reversed.first.length, 2);
    final start = reversed.first.first;
    final rdx = start.dx - view.center.dx;
    final rdy = start.dy - view.center.dy;
    expect(math.sqrt(rdx * rdx + rdy * rdy), closeTo(view.radius, 0.01));
  });
}
