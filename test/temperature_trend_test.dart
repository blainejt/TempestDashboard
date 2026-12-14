// Tempest Console
// FB Changed (20261214): added this test for the measured one hour and ten
// minute temperature trend.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/state/app_controller.dart';

void main() {
  test('the nearest measured samples give the 1h and 10m changes', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    final history = <PressurePoint>[
      PressurePoint(now.subtract(const Duration(minutes: 65)), 9.0),
      PressurePoint(now.subtract(const Duration(hours: 1)), 10.0),
      PressurePoint(now.subtract(const Duration(minutes: 11)), 11.0),
      PressurePoint(now.subtract(const Duration(minutes: 10)), 11.2),
    ];

    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(hours: 1),
        const Duration(minutes: 20),
      ),
      closeTo(2.0, 0.0001),
    );
    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(minutes: 10),
        const Duration(minutes: 6),
      ),
      closeTo(0.8, 0.0001),
    );
  });

  test('a history gap gives no trend', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    final history = <PressurePoint>[
      PressurePoint(now.subtract(const Duration(hours: 5)), 10.0),
    ];

    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(hours: 1),
        const Duration(minutes: 20),
      ),
      isNull,
    );
  });

  test('a sample after the current time is not used', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    final history = <PressurePoint>[
      PressurePoint(now.add(const Duration(minutes: 10)), 10.0),
    ];

    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(minutes: 10),
        const Duration(minutes: 30),
      ),
      isNull,
    );
  });
}
