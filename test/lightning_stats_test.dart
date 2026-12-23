// Tempest Console
// FB Changed (20261214): added this test. It pins the official stats row
// positions, the current period check and the station lightning fields.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';

// The live stats row starts with the local date, then the documented stats_day
// values. The strike count is at index 24.
List<dynamic> _row(String date, int strikes) => <dynamic>[
  date,
  ...List<dynamic>.filled(23, 0),
  strikes,
];

// FB Changed (20261214): the same row carries the local rain total at index
// 28 (measured) and 29 (final), after the leading local date.
List<dynamic> _rainRow(String date, double rain, double finalRain) =>
    <dynamic>[
      date,
      ...List<dynamic>.filled(27, 0),
      rain,
      finalRain,
    ];

// FB Changed (20261214): today's highest gust is at index 20 after the
// leading local date (19 in a row without one).
List<dynamic> _gustRow(String date, double gust) => <dynamic>[
  date,
  ...List<dynamic>.filled(19, 0),
  gust,
];

void main() {
  test('today, month and year strike counts are read', () {
    final stats = LightningStats.fromJson(<String, dynamic>{
      'stats_day': <dynamic>[_row('2026-12-14', 4)],
      'stats_month': <dynamic>[_row('2026-12-01', 42)],
      'stats_year': <dynamic>[_row('2026-01-01', 130)],
    }, now: DateTime(2026, 12, 14, 20));

    expect(stats, isNotNull);
    expect(stats!.todayCount, 4);
    expect(stats.monthCount, 42);
    expect(stats.yearCount, 130);
    expect(stats.lastDay, '2026-12-14');
  });

  test('a stale stats row does not pass for the current period', () {
    final stats = LightningStats.fromJson(<String, dynamic>{
      'stats_day': <dynamic>[_row('2026-12-13', 9)],
      'stats_month': <dynamic>[_row('2026-11-01', 99)],
      'stats_year': <dynamic>[_row('2025-01-01', 999)],
    }, now: DateTime(2026, 12, 14));

    expect(stats, isNotNull);
    expect(stats!.todayCount, isNull);
    expect(stats.monthCount, isNull);
    expect(stats.yearCount, isNull);
  });

  test('a row without a date uses the documented index', () {
    final row = <dynamic>[...List<dynamic>.filled(23, 0), 7];
    final stats = LightningStats.fromJson(<String, dynamic>{
      'stats_day': <dynamic>[row],
      'stats_month': <dynamic>[row],
      'stats_year': <dynamic>[row],
    }, now: DateTime(2026, 12, 14));

    expect(stats, isNotNull);
    expect(stats!.todayCount, 7);
    expect(stats.monthCount, 7);
    expect(stats.yearCount, 7);
  });

  // FB Changed (20261214): the month and year rain totals come from the same
  // official rows. Both the measured and the final value are kept.
  test('the month and year rain totals are read', () {
    final stats = LightningStats.fromJson(<String, dynamic>{
      'stats_day': <dynamic>[_rainRow('2026-12-14', 1.0, 2.0)],
      'stats_month': <dynamic>[_rainRow('2026-12-01', 30.48, 45.72)],
      'stats_year': <dynamic>[_rainRow('2026-01-01', 60.96, 91.44)],
    }, now: DateTime(2026, 12, 14));

    expect(stats, isNotNull);
    expect(stats!.rainMonth, 30.48);
    expect(stats.rainMonthFinal, 45.72);
    expect(stats.rainYear, 60.96);
    expect(stats.rainYearFinal, 91.44);
  });

  // FB Changed (20261214): the wind tile shows today's highest gust from the
  // same daily row.
  test('the highest gust today is read from the daily row', () {
    final stats = LightningStats.fromJson(<String, dynamic>{
      'stats_day': <dynamic>[_gustRow('2026-12-14', 4.78)],
    }, now: DateTime(2026, 12, 14));

    expect(stats, isNotNull);
    expect(stats!.windGustToday, 4.78);
  });

  test('a stale daily row gives no highest gust', () {
    final stats = LightningStats.fromJson(<String, dynamic>{
      'stats_day': <dynamic>[_gustRow('2026-12-13', 4.78)],
    }, now: DateTime(2026, 12, 14));

    expect(stats, isNotNull);
    expect(stats!.windGustToday, isNull);
  });

  test('an empty stats response gives no totals', () {
    expect(LightningStats.fromJson(const <String, dynamic>{}), isNull);
  });

  // FB Changed (20261223): the stats date is the station local date. At 00:10
  // UTC on Dec 24 a station at UTC-5 is still on Dec 23, so the Dec 23 row is
  // today's row, not a stale row.
  test('the stats day uses the station UTC offset', () {
    final stats = LightningStats.fromJson(
      <String, dynamic>{
        'stats_day': <dynamic>[_row('2026-12-23', 11)],
        'stats_month': <dynamic>[_row('2026-12-01', 42)],
        'stats_year': <dynamic>[_row('2026-01-01', 130)],
      },
      now: DateTime.utc(2026, 12, 24, 0, 10),
      timezoneOffsetMinutes: -300,
    );
    expect(stats, isNotNull);
    expect(stats!.todayCount, 11);
    expect(stats.monthCount, 42);
    expect(stats.yearCount, 130);
  });

  test('the live station lightning fields are parsed', () {
    final obs = Observation.fromStationObs(<String, dynamic>{
      'timestamp': 1700000000,
      'lightning_strike_count_last_1hr': 3,
      'lightning_strike_count_last_3hr': 8,
      'lightning_strike_last_distance': 12.4,
      'lightning_strike_last_epoch': 1699999990,
    });

    expect(obs, isNotNull);
    expect(obs!.strikesLast1h, 3);
    expect(obs.strikesLast3h, 8);
    expect(obs.strikeDistance, 12.4);
    expect(
      obs.lastStrikeTime,
      DateTime.fromMillisecondsSinceEpoch(1699999990 * 1000, isUtc: true),
    );
  });

  test('a missing station lightning field keeps its null', () {
    final obs = Observation.fromStationObs(<String, dynamic>{
      'timestamp': 1700000000,
    });

    expect(obs, isNotNull);
    expect(obs!.strikesLast1h, isNull);
    expect(obs.strikesLast3h, isNull);
    expect(obs.lastStrikeTime, isNull);
  });
}
