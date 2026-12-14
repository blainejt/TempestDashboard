// Tempest Console
// FB Changed (20261213): tests for the pressure tendency shown on the pressure
// tile. The rate is always per three hours, even when the history is shorter.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/core/pressure_trend.dart';

void main() {
  final start = DateTime.utc(2026, 12, 13, 9);
  PressureSample sample(int minutes, double value) =>
      PressureSample(start.add(Duration(minutes: minutes)), value);

  test('a three-hour rise is named and rated', () {
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1010),
      sample(180, 1012),
    ]);
    expect(trend, isNotNull);
    expect(trend!.tendency, PressureTendency.rising);
    expect(trend.label, 'Rising');
    expect(trend.changePer3h, closeTo(2, 0.01));
    expect(trend.rateLabel, '+2.0 hPa / 3h');
  });

  test('a three-hour fall is named and rated', () {
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1013),
      sample(180, 1011.5),
    ]);
    expect(trend, isNotNull);
    expect(trend!.tendency, PressureTendency.falling);
    expect(trend.label, 'Falling');
    expect(trend.changePer3h, closeTo(-1.5, 0.01));
    expect(trend.rateLabel, '-1.5 hPa / 3h');
  });

  test('a small change is steady', () {
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1013),
      sample(180, 1013.2),
    ]);
    expect(trend, isNotNull);
    expect(trend!.tendency, PressureTendency.steady);
    expect(trend.label, 'Steady');
    expect(trend.rateLabel, '+0.2 hPa / 3h');
  });

  test('a short history is scaled to three hours', () {
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1010),
      sample(30, 1010.5),
    ]);
    expect(trend, isNotNull);
    expect(trend!.tendency, PressureTendency.rising);
    expect(trend.changePer3h, closeTo(3, 0.01));
  });

  test('less than fifteen minutes gives no trend yet', () {
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1010),
      sample(10, 1010.5),
    ]);
    expect(trend, isNull);
  });

  test('the anchor is three hours back, not the oldest sample', () {
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1000),
      sample(180, 1011),
      sample(360, 1014),
    ]);
    expect(trend, isNotNull);
    // 1011 to 1014 over three hours, not 1000 to 1014 over six hours.
    expect(trend!.changePer3h, closeTo(3, 0.01));
  });

  test('one sample gives no trend', () {
    expect(pressureTrendFor(<PressureSample>[sample(0, 1013)]), isNull);
  });
}
