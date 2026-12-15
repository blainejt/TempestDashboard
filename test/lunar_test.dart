// Tempest Console
// FB Changed (20261213): added tests for the local moon calculations. The
// phase times are checked against the USNO tables in UTC; the rise and set
// check only needs both events to exist and stay in order.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/lunar.dart';
import 'package:tempest_dashboard/core/lunar.dart';

void main() {
  test('next full moon matches the USNO time', () {
    final full = Lunar.nextFullMoon(DateTime.utc(2026, 12, 13, 19));
    final expected = DateTime.utc(2026, 12, 24, 1, 28);
    expect(full.toUtc().difference(expected).inMinutes.abs(), lessThan(30));
  });

  test('next new moon matches the USNO time', () {
    final next = Lunar.nextNewMoon(DateTime.utc(2026, 12, 13, 19));
    final expected = DateTime.utc(2027, 1, 7, 20, 24);
    expect(next.toUtc().difference(expected).inMinutes.abs(), lessThan(30));
  });

  test('moonrise and moonset exist for the station day', () {
    final times = Lunar.riseSet(DateTime(2026, 12, 12), 35.66586, -97.50613);
    expect(times.rise, isNotNull);
    expect(times.set, isNotNull);
    expect(times.rise!.isBefore(times.set!), isTrue);
    // FB Changed (20261213): on the station time zone, compare with the USNO
    // table for 12 Dec 2026: rise 10:23, set 20:32. The test skips the exact
    // check on a machine in another time zone.
    if (DateTime(2026, 12, 12).timeZoneOffset == const Duration(hours: -6)) {
      final rise = times.rise!.toLocal();
      final set = times.set!.toLocal();
      expect(
        rise.difference(DateTime(2026, 12, 12, 10, 23)).inMinutes.abs(),
        lessThanOrEqualTo(10),
      );
      expect(
        set.difference(DateTime(2026, 12, 12, 20, 32)).inMinutes.abs(),
        lessThanOrEqualTo(10),
      );
    }
  });
}
