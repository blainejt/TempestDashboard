// Tempest Dashboard
// FB Changed (20261215): created this file. It builds the day and night mask
// for the Earth picture in the Sun tile. The sun position comes from the NOAA
// solar equations in solar.dart. The base Earth map is the NASA GIBS Blue
// Marble layer, which is public domain.

import 'dart:math' as math;
import 'dart:typed_data';

import 'solar.dart';

// FB Changed (20261215): the mask is 0.75 degrees per pixel. The tile draws it
// at or below that size, so the edge stays smooth and the work on the UI
// thread stays small. The old 720 by 360 size is kept, commented, for history.
// const int daylightMaskWidth = 720;
// const int daylightMaskHeight = 360;
const int daylightMaskWidth = 480;
const int daylightMaskHeight = 240;

// FB Changed (20261215): the night side is a dark navy shade. The alpha is the
// darkest value; the twilight band fades to clear at the day side.
// FB Changed (20261224): the night shade is much lighter now, so the land
// masses stay visible under it on the Earth maps. The old values are kept,
// commented, for history.
// const int daylightNightRed = 3;
// const int daylightNightGreen = 7;
// const int daylightNightBlue = 18;
// const int daylightNightAlpha = 196;
// FB Changed (20261224): the lighter shade was too light to tell day from
// night. The night side is darker again, with the land and water still
// visible a little. The old lines are kept, commented, for history.
// const int daylightNightRed = 16;
// const int daylightNightGreen = 32;
// const int daylightNightBlue = 64;
// const int daylightNightAlpha = 104;
const int daylightNightRed = 6;
const int daylightNightGreen = 12;
const int daylightNightBlue = 28;
const int daylightNightAlpha = 170;

// FB Changed (20261215): the sun heights from 0 down to -12 degrees fade from
// full day to full night, so the edge of the daylight is soft.
const double daylightTwilightDegrees = 12.0;

/// FB Changed (20261215): the sun height above the horizon in degrees for one
/// place. Zero is the horizon, 90 is straight overhead and negative values are
/// below the horizon. A bad place value returns 0, never a crash.
double solarElevationDegrees(
  double latitude,
  double longitude,
  SubsolarPoint sun,
) {
  try {
    final lat = latitude * math.pi / 180.0;
    final dec = sun.latitude * math.pi / 180.0;
    final hourAngle = (longitude - sun.longitude) * math.pi / 180.0;
    final sinElevation =
        math.sin(lat) * math.sin(dec) +
        math.cos(lat) * math.cos(dec) * math.cos(hourAngle);
    // FB Changed (20261215): the shared helper below is used by the mask too,
    // so the tested equation is the one the tile draws. The old line is kept,
    // commented, for history.
    // return math.asin(sinElevation.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    return _elevationFromSin(sinElevation);
  } catch (_) {
    return 0;
  }
}

/// FB Changed (20261215): one shared form of the sun height equation. The input
/// is the sine of the sun height. A bad value returns 0, never a crash.
double _elevationFromSin(double sinElevation) {
  if (!sinElevation.isFinite) {
    return 0;
  }
  return math.asin(sinElevation.clamp(-1.0, 1.0)) * 180.0 / math.pi;
}

/// FB Changed (20261215): an RGBA image that darkens the night side of an
/// equirectangular Earth map. Longitude -180 is the left edge, longitude +180
/// is the right edge, latitude 90 is the top edge and latitude -90 is the
/// bottom edge. This matches the NASA Blue Marble map that sits under it.
Uint8List daylightMaskPixels(
  DateTime time, {
  int width = daylightMaskWidth,
  int height = daylightMaskHeight,
}) {
  final w = width < 2 ? 2 : width;
  final h = height < 2 ? 2 : height;
  // FB Changed (20261215): a bad time must not stop the tile. The fallback
  // point puts the sun over the equator at noon UTC.
  SubsolarPoint sun;
  try {
    sun = Solar.subsolarPoint(time);
  } catch (_) {
    sun = const SubsolarPoint(0, 0);
  }
  final pixels = Uint8List(w * h * 4);
  final dec = sun.latitude * math.pi / 180.0;
  final sinDec = math.sin(dec);
  final cosDec = math.cos(dec);
  for (var y = 0; y < h; y++) {
    // FB Changed (20261215): the centre of each pixel gives its latitude, so
    // the top row is near the north pole and the bottom row near the south.
    // final lat = 90 - y / h * 180;
    final lat = 90.0 - (y + 0.5) / h * 180.0;
    final latRad = lat * math.pi / 180.0;
    final sinLat = math.sin(latRad);
    final cosLat = math.cos(latRad);
    for (var x = 0; x < w; x++) {
      // FB Changed (20261215): the old line put longitude -180 in the middle of
      // a pixel. The centre form keeps the two edges symmetric.
      // final lon = -180 + x / w * 360;
      final lon = -180.0 + (x + 0.5) / w * 360.0;
      final hourAngle = (lon - sun.longitude) * math.pi / 180.0;
      final sinElevation =
          sinLat * sinDec + cosLat * cosDec * math.cos(hourAngle);
      // FB Changed (20261215): the same shared helper as the public sun height
      // check. A bad value comes back as 0, so a bad number cannot paint the
      // whole map black. The old inline lines are kept, commented, for
      // history.
      // final elevation = sinElevation.isFinite
      //     ? math.asin(sinElevation.clamp(-1.0, 1.0)) * 180.0 / math.pi
      //     : 0.0;
      final elevation = _elevationFromSin(sinElevation);
      var alpha = 0;
      if (elevation < 0) {
        final t = (-elevation / daylightTwilightDegrees).clamp(0.0, 1.0);
        // FB Changed (20261215): smoothstep gives a soft edge to the twilight
        // band instead of a hard step.
        final shade = t * t * (3.0 - 2.0 * t);
        alpha = (daylightNightAlpha * shade).round().clamp(0, 255);
      }
      final index = (y * w + x) * 4;
      // FB Changed (20261224): Flutter reads rgba8888 pixels as premultiplied
      // alpha, so the shade colour is scaled by alpha here. This makes the
      // twilight edge smooth and renders the night shade as the chosen colour.
      // The old straight colour lines are kept, commented, for history.
      // pixels[index] = daylightNightRed;
      // pixels[index + 1] = daylightNightGreen;
      // pixels[index + 2] = daylightNightBlue;
      final shadeScale = alpha / 255.0;
      pixels[index] = (daylightNightRed * shadeScale).round().clamp(0, 255);
      pixels[index + 1] =
          (daylightNightGreen * shadeScale).round().clamp(0, 255);
      pixels[index + 2] =
          (daylightNightBlue * shadeScale).round().clamp(0, 255);
      pixels[index + 3] = alpha;
    }
  }
  return pixels;
}
