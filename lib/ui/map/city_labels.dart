// Tempest Dashboard
// FB Changed (20261221): the city labels were removed from the local radar
// map on request because the list was too small. This file is kept for
// history per the no-delete rule and is not wired into the app.
// FB Changed (20261221): created this file. It draws the major city dots and
// names on the local radar map. The city list is bundled from the official
// U.S. Census Bureau files, and the positions use the same linear map box as
// the radar image, so each label sits at the city location.

// FB Changed (20261221): the SDK marks the material import path. The widgets
// still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/map/us_cities.dart';
import '../../data/sources/registry.dart';

class CityLabelsPainter extends CustomPainter {
  CityLabelsPainter({required this.cities, required this.bounds});

  final List<CityReference> cities;
  final LatLngBounds bounds;

  @override
  void paint(Canvas canvas, Size size) {
    if (cities.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }
    final fontSize = (size.width * 0.022).clamp(9.0, 14.0).toDouble();
    final maxLabels = (size.width / 60).round().clamp(3, 16).toInt();
    final textCache = <String, TextPainter>{};
    final outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = fontSize * 0.28
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xCC000000);
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFF2F7FC);

    TextPainter build(String text, Paint paint) {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            foreground: paint,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    }

    double measure(String text, double _) {
      final cached = textCache[text];
      if (cached != null) {
        return cached.width;
      }
      final painter = build(text, fillPaint);
      textCache[text] = painter;
      return painter.width;
    }

    final labels = layoutCityLabels(
      cities: cities,
      bounds: bounds,
      width: size.width,
      height: size.height,
      fontSize: fontSize,
      maxLabels: maxLabels,
      measureWidth: measure,
    );
    if (labels.isEmpty) {
      return;
    }
    final halo = Paint()..color = const Color(0xCC000000);
    final dot = Paint()..color = const Color(0xFFEAF2FB);
    for (final label in labels) {
      canvas.drawCircle(Offset(label.x, label.y), label.dotRadius + 1.1, halo);
      canvas.drawCircle(Offset(label.x, label.y), label.dotRadius, dot);
      final fill = textCache.putIfAbsent(
        label.city.name,
        () => build(label.city.name, fillPaint),
      );
      final outline = build(label.city.name, outlinePaint);
      final top = label.labelTop + (label.labelHeight - fill.height) / 2;
      outline.paint(canvas, Offset(label.labelLeft, top));
      fill.paint(canvas, Offset(label.labelLeft, top));
    }
  }

  @override
  bool shouldRepaint(covariant CityLabelsPainter oldDelegate) {
    return !identical(oldDelegate.cities, cities) ||
        oldDelegate.bounds.south != bounds.south ||
        oldDelegate.bounds.west != bounds.west ||
        oldDelegate.bounds.north != bounds.north ||
        oldDelegate.bounds.east != bounds.east;
  }
}
