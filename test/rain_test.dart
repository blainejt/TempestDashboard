// Tempest Console
// FB Changed (20261212): added tests for the rain rate tracker.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/rain.dart';
import 'package:tempest_dashboard/data/weatherflow/rain.dart';

void main() {
  test('first report has no rate', () {
    final tracker = RainTracker();
    final start = DateTime.utc(2026, 1, 1, 12);
    expect(tracker.add(start, 10), isNull);
  });

  test('one millimetre in an hour gives one mm per hour', () {
    final tracker = RainTracker(smoothing: 1);
    final start = DateTime.utc(2026, 1, 1, 12);
    tracker.add(start, 0);
    final rate = tracker.add(start.add(const Duration(hours: 1)), 1);
    expect(rate, closeTo(1, 0.001));
  });

  test('Tempest rain step of 0.254 mm in one minute', () {
    final tracker = RainTracker(smoothing: 1);
    final start = DateTime.utc(2026, 1, 1, 12);
    tracker.add(start, 0);
    final rate = tracker.add(start.add(const Duration(minutes: 1)), 0.254);
    expect(rate, closeTo(15.24, 0.01));
  });

  test('a counter reset is not negative rain', () {
    final tracker = RainTracker(smoothing: 1);
    final start = DateTime.utc(2026, 1, 1, 23);
    tracker.add(start, 5);
    final rate = tracker.add(start.add(const Duration(minutes: 30)), 0);
    expect(rate, 0);
  });

  test('smoothing averages the last three reports', () {
    final tracker = RainTracker();
    final start = DateTime.utc(2026, 1, 1, 12);
    tracker.add(start, 0);
    tracker.add(start.add(const Duration(minutes: 1)), 0.254);
    tracker.add(start.add(const Duration(minutes: 2)), 0.508);
    final rate = tracker.add(start.add(const Duration(minutes: 3)), 0.762);
    expect(rate, closeTo(15.24, 0.05));
  });
}
