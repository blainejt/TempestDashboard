// Tempest Dashboard
// FB Changed (20261221): the city labels were removed from the local radar
// map on request because the list was too small. This file is kept for
// history per the no-delete rule and is not wired into the app.
// FB Changed (20261221): created this file. It reads the bundled major city
// list (assets/map/us_cities.json) for the local radar map and places the
// labels. The list comes from the official U.S. Census Bureau Vintage 2025
// city and town population totals and the 2025 places Gazetteer;
// tool/build_us_cities.dart builds the file. The layout keeps only the
// largest cities inside the map box and skips a label that would overlap one
// already placed.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../sources/registry.dart';

const String usCitiesAssetPath = 'assets/map/us_cities.json';

/// One city from the bundled U.S. Census reference list.
class CityReference {
  const CityReference({
    required this.name,
    required this.state,
    required this.latitude,
    required this.longitude,
    required this.population,
  });

  final String name;
  final String state;
  final double latitude;
  final double longitude;
  final int population;
}

class UsCities {
  UsCities(this.cities);

  final List<CityReference> cities;

  /// Reads the bundled city list. A missing or broken asset returns an empty
  /// list, so the local radar map still draws without city labels.
  static Future<UsCities> load(AssetBundle bundle) async {
    try {
      final text = await bundle.loadString(usCitiesAssetPath);
      return UsCities(parseUsCities(text));
    } catch (_) {
      return UsCities(const <CityReference>[]);
    }
  }
}

/// Reads the city list JSON. Bad rows are skipped, so one wrong record cannot
/// hide the whole list. The result is sorted by population, largest first.
List<CityReference> parseUsCities(String text) {
  try {
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      return const <CityReference>[];
    }
    final list = decoded['cities'];
    if (list is! List) {
      return const <CityReference>[];
    }
    final cities = <CityReference>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final name = item['name'];
      final state = item['state'];
      final latitude = item['lat'];
      final longitude = item['lon'];
      final population = item['population'];
      if (name is! String || name.trim().isEmpty) {
        continue;
      }
      if (latitude is! num || longitude is! num) {
        continue;
      }
      final lat = latitude.toDouble();
      final lon = longitude.toDouble();
      if (!lat.isFinite ||
          !lon.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lon < -180 ||
          lon > 180) {
        continue;
      }
      cities.add(
        CityReference(
          name: name.trim(),
          state: state is String ? state.trim() : '',
          latitude: lat,
          longitude: lon,
          population: population is num && population > 0
              ? population.toInt()
              : 0,
        ),
      );
    }
    cities.sort((a, b) => b.population.compareTo(a.population));
    return List<CityReference>.unmodifiable(cities);
  } catch (_) {
    return const <CityReference>[];
  }
}

/// One city label in map pixels. [x] and [y] are the city dot; the label text
/// starts at [labelLeft] and [labelTop] and is [labelWidth] wide and
/// [labelHeight] tall.
class CityLabel {
  const CityLabel({
    required this.city,
    required this.x,
    required this.y,
    required this.dotRadius,
    required this.labelLeft,
    required this.labelTop,
    required this.labelWidth,
    required this.labelHeight,
  });

  final CityReference city;
  final double x;
  final double y;
  final double dotRadius;
  final double labelLeft;
  final double labelTop;
  final double labelWidth;
  final double labelHeight;
}

/// Places the largest cities inside the map box. [measureWidth] measures a
/// name at the given font size (the painter passes TextPainter; tests pass a
/// fixed width). A label goes to the right of its dot, or to the left when
/// the right edge is too near. A city is skipped when its label and dot would
/// overlap a placed label or dot, when the name cannot fit on either side of
/// its dot, or when [maxLabels] already shows.
List<CityLabel> layoutCityLabels({
  required List<CityReference> cities,
  required LatLngBounds bounds,
  required double width,
  required double height,
  double fontSize = 11,
  int maxLabels = 12,
  double Function(String text, double fontSize)? measureWidth,
}) {
  final labels = <CityLabel>[];
  if (cities.isEmpty || maxLabels <= 0 || fontSize <= 0) {
    return labels;
  }
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    return labels;
  }
  final spanX = (bounds.east - bounds.west).abs();
  final spanY = (bounds.north - bounds.south).abs();
  if (spanX < 0.0001 || spanY < 0.0001) {
    return labels;
  }
  final dotRadius = (fontSize * 0.22).clamp(1.5, 3.0).toDouble();
  final gap = (fontSize * 0.35).clamp(2.0, 4.0).toDouble();
  const margin = 2.0;
  final textHeight = fontSize * 1.25;
  if (height < textHeight + margin * 2) {
    return labels;
  }
  final measure = measureWidth ?? _estimateTextWidth;
  final sorted = List<CityReference>.from(cities)
    ..sort((a, b) => b.population.compareTo(a.population));
  final placed = <_LabelBox>[];
  for (final city in sorted) {
    if (labels.length >= maxLabels) {
      break;
    }
    if (city.latitude < bounds.south ||
        city.latitude > bounds.north ||
        city.longitude < bounds.west ||
        city.longitude > bounds.east) {
      continue;
    }
    final x = ((city.longitude - bounds.west) / spanX * width)
        .clamp(0.0, width)
        .toDouble();
    final y = ((bounds.north - city.latitude) / spanY * height)
        .clamp(0.0, height)
        .toDouble();
    final textWidth = measure(city.name, fontSize);
    if (!textWidth.isFinite ||
        textWidth <= 0 ||
        textWidth > width - margin * 2) {
      continue;
    }
    // The label goes to the right of the dot. When the right edge is too
    // near, it goes to the left. A name that fits on neither side is skipped
    // instead of covering the dot.
    var left = x + dotRadius + gap;
    if (left + textWidth > width - margin) {
      left = x - dotRadius - gap - textWidth;
    }
    if (left < margin) {
      continue;
    }
    var top = y - textHeight / 2;
    if (top < margin) {
      top = margin;
    }
    if (top + textHeight > height - margin) {
      top = height - margin - textHeight;
    }
    final box = _LabelBox(
      left: (x - dotRadius < left ? x - dotRadius : left) - 1.0,
      top: (y - dotRadius < top ? y - dotRadius : top) - 1.0,
      right:
          (x + dotRadius > left + textWidth
              ? x + dotRadius
              : left + textWidth) +
          1.0,
      bottom:
          (y + dotRadius > top + textHeight
              ? y + dotRadius
              : top + textHeight) +
          1.0,
    );
    if (placed.any((other) => box.overlaps(other, 1.0))) {
      continue;
    }
    placed.add(box);
    labels.add(
      CityLabel(
        city: city,
        x: x,
        y: y,
        dotRadius: dotRadius,
        labelLeft: left,
        labelTop: top,
        labelWidth: textWidth,
        labelHeight: textHeight,
      ),
    );
  }
  return labels;
}

double _estimateTextWidth(String text, double fontSize) =>
    text.length * fontSize * 0.6;

class _LabelBox {
  const _LabelBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  bool overlaps(_LabelBox other, double padding) =>
      left < other.right + padding &&
      right > other.left - padding &&
      top < other.bottom + padding &&
      bottom > other.top - padding;
}
