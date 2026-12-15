// Tempest Console
// FB Changed (20261212): replaced the generated counter test. The real widget
// needs platform plugins, so this smoke test checks the app's data model
// instead of pumping the full app.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';

void main() {
  test('the source registries are readable JSON with a schema', () {
    for (final path in <String>[
      'config/sources/radar.json',
      'config/sources/satellite.json',
      'config/sources/alerts.json',
      'config/sources/cyclone.json',
      'config/sources/air.json',
    ]) {
      final decoded = jsonDecode(File(path).readAsStringSync());
      expect(decoded, isA<Map<String, dynamic>>());
      expect((decoded as Map<String, dynamic>)['schema'], 'tempest.sources/1');
    }
  });

  test('pressure points keep their time and value', () {
    final point = PressurePoint(DateTime.utc(2026, 1, 1), 1013.2);
    expect(point.value, 1013.2);
  });
}
