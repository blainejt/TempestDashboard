// Tempest Console
// FB Changed (20261212): added tests for the map projection and sun times.

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/solar.dart';
import 'package:tempest_dashboard/core/solar.dart';
// import 'package:tempest_console/data/map/mercator.dart';
import 'package:tempest_dashboard/data/map/mercator.dart';
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

void main() {
  test('longitude maps to 0..1', () {
    expect(Mercator.x(-180), 0);
    expect(Mercator.x(0), 0.5);
    expect(Mercator.x(180), 1);
  });

  test('the equator is the middle of the world', () {
    expect(Mercator.y(0), closeTo(0.5, 0.0001));
  });

  test('projection round trip', () {
    expect(Mercator.longitude(Mercator.x(12.5)), closeTo(12.5, 0.0001));
    expect(Mercator.latitude(Mercator.y(48.2)), closeTo(48.2, 0.01));
  });

  test('a point in the box projects inside the rect', () {
    const bounds = LatLngBounds(south: 40, west: -10, north: 55, east: 5);
    final offset = Mercator.projectInBox(
      const LatLng(48, 0),
      bounds,
      const Rect.fromLTWH(0, 0, 100, 100),
    );
    expect(offset.dx, inInclusiveRange(0, 100));
    expect(offset.dy, inInclusiveRange(0, 100));
  });

  test('sunrise at the equator near the equinox is close to six UTC', () {
    final times = Solar.times(DateTime.utc(2026, 3, 20), 0, 0);
    final sunrise = times.sunrise;
    expect(sunrise, isNotNull);
    expect(sunrise!.hour, inInclusiveRange(5, 7));
  });

  test('moon phase stays in range', () {
    for (var i = 0; i < 40; i++) {
      final phase = Solar.moonPhase(DateTime.utc(2026, 1, 1).add(Duration(days: i * 3)));
      expect(phase, inInclusiveRange(0, 1));
    }
  });
}
