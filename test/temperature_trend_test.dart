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
// FB Changed (20261215): the trend test checks the Fahrenheit label too.
import 'package:tempest_dashboard/core/units.dart';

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

  // FB Changed (20261215): the trend history now uses the station's one minute
  // rows. The 1h and 10m targets pick the minute row, not the later five
  // minute row, and the raw change is kept without rounding.
  test('one minute rows give the full change at the target minute', () {
    final now = DateTime.utc(2026, 12, 15, 16, 13, 14);
    final history = <PressurePoint>[
      PressurePoint(DateTime.utc(2026, 12, 15, 15, 12), 0.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 15, 13), 0.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 15, 15), 0.3),
      PressurePoint(DateTime.utc(2026, 12, 15, 16, 2), 3.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 16, 3), 3.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 16, 5), 3.3),
    ];
    final change1h = temperatureChangeFromHistory(
      history,
      now,
      3.8,
      const Duration(hours: 1),
      const Duration(minutes: 10),
    );
    final change10m = temperatureChangeFromHistory(
      history,
      now,
      3.8,
      const Duration(minutes: 10),
      const Duration(minutes: 6),
    );
    expect(change1h, closeTo(3.7, 0.000001));
    expect(change10m, closeTo(0.7, 0.000001));
    const fahrenheit = Units(temp: TempUnit.fahrenheit);
    expect(fahrenheit.temperatureDeltaLabel(change1h!.abs()), '6.7°F');
    expect(fahrenheit.temperatureDeltaLabel(change10m!.abs()), '1.3°F');
  });

  // FB Changed (20261215): the trend history keeps one row per minute and the
  // one minute row wins over a five minute row at the same minute.
  test('trend history keeps one row per minute and one minute rows win', () {
    final minute = DateTime.utc(2026, 12, 15, 16, 0);
    final rows = trendHistoryFrom(<TemperatureSample>[
      TemperatureSample(minute.add(const Duration(minutes: 1)), 3.8),
      TemperatureSample(minute, 3.71),
      TemperatureSample(minute, 3.66),
      TemperatureSample(minute.subtract(const Duration(minutes: 5)), 3.5),
    ]);
    expect(rows.length, 3);
    expect(rows[0].time, minute.subtract(const Duration(minutes: 5)));
    expect(rows[1].time, minute);
    expect(rows[1].value, 3.71);
    expect(rows[2].time, minute.add(const Duration(minutes: 1)));
    expect(trendHistoryFrom(const <TemperatureSample>[]), isEmpty);
  });

  // FB Changed (20261215): rows from before midnight join the rows from today,
  // so the trend works across the date change. A single row is not a trend.
  test('trend history joins rows from before and after midnight', () {
    final midnight = DateTime.utc(2026, 12, 16);
    final rows = trendHistoryFrom(<TemperatureSample>[
      TemperatureSample(midnight.add(const Duration(minutes: 2)), 1.0),
      TemperatureSample(midnight.subtract(const Duration(minutes: 2)), 0.8),
      TemperatureSample(midnight.subtract(const Duration(minutes: 5)), 0.7),
    ]);
    expect(rows.map((row) => row.value).toList(), <double>[0.7, 0.8, 1.0]);
    expect(rows.first.time.isBefore(midnight), isTrue);
    expect(rows.last.time.isAfter(midnight), isTrue);
    expect(
      trendHistoryFrom(<TemperatureSample>[
        TemperatureSample(midnight, 0.9),
      ]).length,
      1,
    );
  });

  // FB Changed (20261215): the pressure seed uses the same minute rule. The
  // one minute row wins over a five minute fallback row at the same minute,
  // and the pressure travels with the row.
  test('minute rows keep one row per minute and keep pressure', () {
    final minute = DateTime.utc(2026, 12, 15, 16, 0);
    final rows = minuteSamples(<TemperatureSample>[
      TemperatureSample(minute, 3.71, pressure: 1017.9),
      TemperatureSample(minute, 3.66, pressure: 975.7),
      TemperatureSample(
        minute.subtract(const Duration(minutes: 5)),
        3.5,
        pressure: 1017.8,
      ),
    ]);
    expect(rows.length, 2);
    expect(rows.first.pressure, 1017.8);
    expect(rows.last.value, 3.71);
    expect(rows.last.pressure, 1017.9);
  });

  // FB Changed (20261215): the pressure history keeps every minute row over
  // the three and a half hour window, not a 120 point cap. A later reading
  // in the same minute replaces the first, and old points fall away.
  test('pressure history keeps every minute and replaces one minute', () {
    final start = DateTime.utc(2026, 12, 15, 12);
    final history = <PressurePoint>[];
    for (var i = 0; i < 181; i++) {
      addPressurePoint(
        history,
        start.add(Duration(minutes: i)),
        1017.0 + i * 0.01,
      );
    }
    expect(history.length, 181);
    final lastMinute = start.add(const Duration(minutes: 180));
    addPressurePoint(
      history,
      lastMinute.add(const Duration(seconds: 30)),
      1019.5,
    );
    expect(history.length, 181);
    expect(history.last.value, 1019.5);
    expect(history.last.time, lastMinute.add(const Duration(seconds: 30)));
    addPressurePoint(
      history,
      lastMinute.add(const Duration(minutes: 120)),
      1020.0,
    );
    // The point at 17:00 keeps rows from 13:30 on, so the row at 13:30 stays
    // and the row at 13:29 is dropped.
    expect(
      history.first.time.toUtc(),
      start.add(const Duration(hours: 1, minutes: 30)),
    );
    expect(
      history.any(
        (point) =>
            point.time.toUtc() ==
            start.add(const Duration(hours: 1, minutes: 29)),
      ),
      isFalse,
    );
    expect(history.any((point) => point.value == 1019.5), isTrue);
    addPressurePoint(
      history,
      lastMinute.add(const Duration(minutes: 121)),
      0,
    );
    expect(history.last.value, 1020.0);
  });

  // FB Changed (20261215): a socket report has only station pressure. The
  // station elevation and the device height reduce it to sea level, the way
  // PiConsole does. The live station values are 975.7 mbar at 353.54 m and
  // 2.286 m, with a sea level value of 1017.9 mbar.
  test('sea level pressure comes from station pressure and height', () {
    final reduced = seaLevelPressureFrom(975.7, 353.541, 2.286);
    expect(reduced, isNotNull);
    expect(reduced!, closeTo(1017.88, 0.05));
    // Without the device height the value is a little lower, as PiConsole's
    // formula gives.
    final ground = seaLevelPressureFrom(975.7, 353.541, null);
    expect(ground, isNotNull);
    expect(ground!, closeTo(1017.6, 0.1));
    // Missing or bad inputs give null, so the caller keeps its fallback.
    expect(seaLevelPressureFrom(975.7, null, 2.286), isNull);
    expect(seaLevelPressureFrom(0, 353.541, 2.286), isNull);
    expect(seaLevelPressureFrom(975.7, double.nan, 2.286), isNull);
    expect(seaLevelPressureFrom(975.7, 0, 0), 975.7);
  });
}
