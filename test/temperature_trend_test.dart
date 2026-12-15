// Tempest Console
// FB Changed (20261214): added this test for the measured one hour and ten
// minute temperature trend.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261214): the day extreme choice needs the history row type.
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';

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

  // FB Changed (20261214): the low first appeared at 08:26 in one minute rows.
  // The five minute bucket row at 08:30 carries the same value, and the first
  // minute must win, so the tile no longer says 08:30.
  test('a flat low keeps the first minute it happened', () {
    final samples = <TemperatureSample>[
      TemperatureSample(DateTime.utc(2026, 12, 14, 14, 26), -0.4),
      TemperatureSample(DateTime.utc(2026, 12, 14, 14, 30), -0.4),
      TemperatureSample(DateTime.utc(2026, 12, 14, 14, 45), -0.4),
      TemperatureSample(DateTime.utc(2026, 12, 14, 19, 55), 8.8),
    ];
    final low = dayExtremeFrom(samples, high: false);
    final high = dayExtremeFrom(samples, high: true);
    expect(low, isNotNull);
    expect(low!.value, -0.4);
    expect(low.time, DateTime.utc(2026, 12, 14, 14, 26));
    expect(high, isNotNull);
    expect(high!.value, 8.8);
    expect(high.time, DateTime.utc(2026, 12, 14, 19, 55));
    expect(dayExtremeFrom(const <TemperatureSample>[], high: true), isNull);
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
