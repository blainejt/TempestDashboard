// Tempest Dashboard
// FB Changed (20261215): tests for the Sun tile's Earth daylight picture. They
// check the NOAA sun position and the day and night mask at known dates.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/daylight.dart';
import 'package:tempest_dashboard/core/solar.dart';

void main() {
  test('the sun sits over the tropics in June and December', () {
    final june = Solar.subsolarPoint(DateTime.utc(2026, 6, 21, 12));
    expect(june.latitude, closeTo(23.44, 0.2));
    final december = Solar.subsolarPoint(DateTime.utc(2026, 12, 21, 12));
    expect(december.latitude, closeTo(-23.44, 0.2));
    final march = Solar.subsolarPoint(DateTime.utc(2026, 3, 20, 12));
    expect(march.latitude, closeTo(0, 0.6));
  });

  test('the subsolar longitude follows UTC noon', () {
    // FB Changed (20261215): on 15 April the equation of time is near zero, so
    // noon UTC is near longitude 0, 06:00 UTC is near 90 east and 18:00 UTC is
    // near 90 west.
    expect(
      Solar.subsolarPoint(DateTime.utc(2026, 4, 15, 12)).longitude,
      closeTo(0, 3),
    );
    expect(
      Solar.subsolarPoint(DateTime.utc(2026, 4, 15, 6)).longitude,
      closeTo(90, 3),
    );
    expect(
      Solar.subsolarPoint(DateTime.utc(2026, 4, 15, 18)).longitude,
      closeTo(-90, 3),
    );
    final midnight = Solar.subsolarPoint(
      DateTime.utc(2026, 4, 15, 0),
    ).longitude;
    expect(midnight.abs(), closeTo(180, 3));
  });

  test('the sun height is 90 degrees overhead and negative at the antipode', () {
    const sun = SubsolarPoint(10, 20);
    expect(solarElevationDegrees(10, 20, sun), closeTo(90, 0.01));
    expect(solarElevationDegrees(-10, -160, sun), closeTo(-90, 0.01));
    // FB Changed (20261215): a quarter turn away on the equator from an
    // equinox sun is on the horizon.
    const equinox = SubsolarPoint(0, 0);
    expect(solarElevationDegrees(0, 90, equinox), closeTo(0, 0.01));
    expect(solarElevationDegrees(0, 180, equinox), closeTo(-90, 0.01));
  });

  test('the night mask is clear at the sun and dark at the antipode', () {
    final time = DateTime.utc(2026, 4, 15, 12);
    final sun = Solar.subsolarPoint(time);
    final pixels = daylightMaskPixels(time, width: 360, height: 180);
    expect(pixels.length, 360 * 180 * 4);
    int alphaAt(double lat, double lon) {
      final x = ((lon + 180.0) / 360.0 * 360.0).floor().clamp(0, 359);
      final y = ((90.0 - lat) / 180.0 * 180.0).floor().clamp(0, 179);
      return pixels[(y * 360 + x) * 4 + 3];
    }

    expect(alphaAt(sun.latitude, sun.longitude), 0);
    final opposite = sun.longitude > 0
        ? sun.longitude - 180
        : sun.longitude + 180;
    expect(alphaAt(-sun.latitude, opposite), daylightNightAlpha);
  });

  test('the poles show polar day and polar night in June', () {
    final time = DateTime.utc(2026, 6, 21, 12);
    final pixels = daylightMaskPixels(time, width: 20, height: 10);
    // FB Changed (20261215): the top row is near the north pole and the bottom
    // row near the south pole.
    expect(pixels[((0 * 20) + 10) * 4 + 3], 0);
    expect(pixels[((9 * 20) + 10) * 4 + 3], daylightNightAlpha);
  });

  test('a tiny mask still has the smallest allowed size', () {
    final pixels = daylightMaskPixels(
      DateTime.utc(2026, 4, 15, 12),
      width: 1,
      height: 1,
    );
    expect(pixels.length, 2 * 2 * 4);
  });
}
