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

  // FB Changed (20261224): the night shade is much lighter now, so the land
  // masses stay visible under it. This checks that more than half of a bright
  // land colour still shows through the shade at full night.
  // FB Changed (20261224): the lighter shade was too light to tell day from
  // night. The night shade is darker again now. This checks that full night is
  // clearly darker than day and that the land still shows a little.
  test('the night shade lets the land show through', () {
    // FB Changed (20261224): the old lighter-shade checks are kept, commented,
    // for history.
    // expect(daylightNightAlpha, lessThanOrEqualTo(128));
    // double blend(int land, int shade) =>
    //     (land * (255 - daylightNightAlpha) +
    //         shade * daylightNightAlpha) /
    //     255.0;
    // expect(blend(180, daylightNightRed), greaterThan(90.0));
    // expect(blend(160, daylightNightGreen), greaterThan(80.0));
    // expect(blend(120, daylightNightBlue), greaterThan(60.0));
    expect(daylightNightAlpha, greaterThanOrEqualTo(150));
    expect(daylightNightAlpha, lessThan(200));
    double blend(int land, int shade) =>
        (land * (255 - daylightNightAlpha) +
            shade * daylightNightAlpha) /
        255.0;
    // A bright land colour is less than half as bright at night, and still
    // above black, so the day and night sides are clear and the land shows.
    expect(blend(180, daylightNightRed), lessThan(90.0));
    expect(blend(180, daylightNightRed), greaterThan(40.0));
    expect(blend(160, daylightNightGreen), lessThan(80.0));
    expect(blend(160, daylightNightGreen), greaterThan(40.0));
    expect(blend(120, daylightNightBlue), lessThan(60.0));
    expect(blend(120, daylightNightBlue), greaterThan(40.0));
    // FB Changed (20261224): check the mask pixels at full night and make sure
    // dark green land and the dark ocean still show under the shade.
    final time = DateTime.utc(2026, 4, 15, 12);
    final sun = Solar.subsolarPoint(time);
    final opposite = sun.longitude > 0
        ? sun.longitude - 180
        : sun.longitude + 180;
    final pixels = daylightMaskPixels(time, width: 360, height: 180);
    final x = ((opposite + 180.0) / 360.0 * 360.0).floor().clamp(0, 359);
    final y = ((90.0 - (-sun.latitude)) / 180.0 * 180.0).floor().clamp(0, 179);
    final i = (y * 360 + x) * 4;
    // FB Changed (20261224): Flutter reads the mask as premultiplied alpha,
    // so the pixel colour bytes are the shade colour scaled by the alpha. The
    // old straight-colour checks are kept, commented, for history.
    // expect(pixels[i], daylightNightRed);
    // expect(pixels[i + 1], daylightNightGreen);
    // expect(pixels[i + 2], daylightNightBlue);
    final nightAlpha = pixels[i + 3];
    expect(nightAlpha, daylightNightAlpha);
    // FB Changed (20261224): the old lighter-shade check is kept, commented,
    // for history.
    // expect(nightAlpha, lessThanOrEqualTo(128));
    expect(nightAlpha, greaterThanOrEqualTo(150));
    expect(pixels[i], (daylightNightRed * nightAlpha / 255).round());
    expect(pixels[i + 1], (daylightNightGreen * nightAlpha / 255).round());
    expect(pixels[i + 2], (daylightNightBlue * nightAlpha / 255).round());
    // FB Changed (20261224): the pixel colour is already premultiplied, so the
    // blend adds the pixel byte directly. The old line is kept, commented, for
    // history.
    // double maskBlend(int land, int shade) =>
    //     (land * (255 - nightAlpha) + shade * nightAlpha) / 255.0;
    double maskBlend(int land, int shade) =>
        land * (255 - nightAlpha) / 255.0 + shade;
    // FB Changed (20261224): the old lighter-shade checks are kept, commented,
    // for history.
    // expect(maskBlend(55, pixels[i]), greaterThan(55 / 2));
    // expect(maskBlend(75, pixels[i + 1]), greaterThan(75 / 2));
    // expect(maskBlend(40, pixels[i + 2]), greaterThan(40 / 2));
    // The dark land is clearly dimmer than it is in daylight, but it still
    // shows above black.
    expect(maskBlend(55, pixels[i]), lessThan(32.0));
    expect(maskBlend(55, pixels[i]), greaterThan(14.0));
    expect(maskBlend(75, pixels[i + 1]), lessThan(42.0));
    expect(maskBlend(75, pixels[i + 1]), greaterThan(22.0));
    expect(maskBlend(40, pixels[i + 2]), lessThan(42.0));
    expect(maskBlend(40, pixels[i + 2]), greaterThan(20.0));
    // Land stays brighter than the ocean under the same night shade.
    // FB Changed (20261224): the old threshold was for the lighter shade. The
    // old lines are kept, commented, for history.
    // expect(
    //   maskBlend(75, pixels[i + 1]),
    //   greaterThan(maskBlend(20, pixels[i + 1]) + 20.0),
    // );
    expect(
      maskBlend(75, pixels[i + 1]),
      greaterThan(maskBlend(20, pixels[i + 1]) + 10.0),
    );
    // FB Changed (20261224): a twilight pixel with a low alpha must also scale
    // the colour by that alpha, so the day and night edge has no hard step.
    var foundPartial = false;
    for (var p = 0; p < pixels.length; p += 4) {
      final a = pixels[p + 3];
      if (a > 0 && a < daylightNightAlpha) {
        expect(pixels[p], (daylightNightRed * a / 255).round());
        expect(pixels[p + 1], (daylightNightGreen * a / 255).round());
        expect(pixels[p + 2], (daylightNightBlue * a / 255).round());
        foundPartial = true;
        break;
      }
    }
    expect(foundPartial, isTrue);
  });
}
