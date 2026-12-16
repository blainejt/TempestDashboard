// Tempest Console
// FB Changed (20261213): tests for the pressure tendency shown on the pressure
// tile. The rate is always per three hours, even when the history is shorter.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/pressure_trend.dart';
import 'package:tempest_dashboard/core/pressure_trend.dart';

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
    expect(trend.changePer, closeTo(2, 0.01));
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
    expect(trend.changePer, closeTo(-1.5, 0.01));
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
    expect(trend.changePer, closeTo(3, 0.01));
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
    expect(trend!.changePer, closeTo(3, 0.01));
  });

  test('one sample gives no trend', () {
    expect(pressureTrendFor(<PressureSample>[sample(0, 1013)]), isNull);
  });

  test('a one hour span reports a one hour change', () {
    final trend = pressureTrendFor(
      <PressureSample>[sample(0, 1010), sample(60, 1010.3)],
      window: const Duration(hours: 1),
      steadyBand: 0.2,
      per: const Duration(hours: 1),
    );
    expect(trend, isNotNull);
    // A 0.3 hPa rise in the hour is 0.3, not the 0.9 a three hour scale gives.
    expect(trend!.changePer, closeTo(0.3, 0.01));
    expect(trend.tendency, PressureTendency.rising);
  });

  // FB Changed (20261215): a sample with a bad pressure value is skipped
  // instead of poisoning the trend. One finite sample gives no trend.
  test('a bad pressure sample is skipped', () {
    expect(
      pressureTrendFor(<PressureSample>[
        sample(0, 1010),
        sample(180, double.nan),
      ]),
      isNull,
    );
    final trend = pressureTrendFor(<PressureSample>[
      sample(0, 1010),
      sample(90, double.nan),
      sample(180, 1012),
    ]);
    expect(trend, isNotNull);
    expect(trend!.changePer, closeTo(2, 0.01));
  });
}
