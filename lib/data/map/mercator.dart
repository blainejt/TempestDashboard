// Tempest Console
// FB Changed (20261212): created this file. It converts latitude and longitude
// to Web Mercator fractions and back, and fits a map box to a drawing area.

import 'dart:math' as math;
import 'dart:ui';

import '../sources/registry.dart';

class Mercator {
  static double x(double longitude) => (longitude + 180.0) / 360.0;

  static double y(double latitude) {
    final clamped = latitude.clamp(-85.05112878, 85.05112878).toDouble();
    final sinLat = math.sin(clamped * math.pi / 180.0);
    return 0.5 -
        math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi);
  }

  static double longitude(double x) => x * 360.0 - 180.0;

  static double latitude(double y) {
    final n = math.pi - 2 * math.pi * y;
    return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }

  /// Fit [bounds] into [size], keeping the aspect ratio.
  static Rect fit(LatLngBounds bounds, Size size) {
    final left = x(bounds.west);
    final right = x(bounds.east);
    final top = y(bounds.north);
    final bottom = y(bounds.south);
    final width = (right - left).abs();
    final height = (bottom - top).abs();
    if (width <= 0 || height <= 0) {
      return Offset.zero & size;
    }
    final scale = math.min(size.width / width, size.height / height);
    final drawWidth = width * scale;
    final drawHeight = height * scale;
    return Rect.fromLTWH(
      (size.width - drawWidth) / 2,
      (size.height - drawHeight) / 2,
      drawWidth,
      drawHeight,
    );
  }

  static Offset project(LatLng point, Rect rect) {
    final left = rect.left;
    final top = rect.top;
    // The rect was produced by fit(); project into a normalised box.
    return Offset(
      left + x(point.longitude) * rect.width,
      top + y(point.latitude) * rect.height,
    );
  }

  /// Like [project], but uses an explicit fractional box so a tile can draw a
  /// box that is not the whole world.
  static Offset projectInBox(LatLng point, LatLngBounds box, Rect rect) {
    final left = x(box.west);
    final right = x(box.east);
    final top = y(box.north);
    final bottom = y(box.south);
    final fx = (x(point.longitude) - left) / (right - left);
    final fy = (y(point.latitude) - top) / (bottom - top);
    return Offset(rect.left + fx * rect.width, rect.top + fy * rect.height);
  }
}
