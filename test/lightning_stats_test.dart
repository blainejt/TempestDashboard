// Tempest Console
// FB Changed (20261214): added this test. It pins the official stats row
// positions, the current period check and the station lightning fields.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/data/weatherflow/models.dart';

// The live stats row starts with the local date, then the documented stats_day
// values. The strike count is at index 24.
List<dynamic> _row(String date, int strikes) => <dynamic>[
  date,
  ...List<dynamic>.filled(23, 0),
  strikes,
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

  test('an empty stats response gives no totals', () {
    expect(LightningStats.fromJson(const <String, dynamic>{}), isNull);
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
