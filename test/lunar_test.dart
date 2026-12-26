// Tempest Console
// FB Changed (20261213): added tests for the local moon calculations. The
// phase times are checked against the USNO tables in UTC; the rise and set
// check only needs both events to exist and stay in order.
// FB Changed (20261226): the rise and set test now checks the official USNO
// times that fall in the device local day. It no longer assumes that the
// device time zone is US Central.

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

  // FB Changed (20261226): the old test assumed a US Central device. The
  // function scans the device local day, so another time zone can see set
  // before rise, only one event, or events from the station day before. The
  // old test is kept, commented, for history.
  // test('moonrise and moonset exist for the station day', () {
  //   final times =
  //       Lunar.riseSet(DateTime(2026, 12, 12), 35.66586, -97.50613);
  //   expect(times.rise, isNotNull);
  //   expect(times.set, isNotNull);
  //   expect(times.rise!.isBefore(times.set!), isTrue);
  //   // FB Changed (20261213): on the station time zone, compare with the USNO
  //   // table for 12 Dec 2026: rise 10:23, set 20:32. The test skips the exact
  //   // check on a machine in another time zone.
  //   if (DateTime(2026, 12, 12).timeZoneOffset == const Duration(hours: -6)) {
  //     final rise = times.rise!.toLocal();
  //     final set = times.set!.toLocal();
  //     expect(
  //       rise.difference(DateTime(2026, 12, 12, 10, 23)).inMinutes.abs(),
  //       lessThanOrEqualTo(10),
  //     );
  //     expect(
  //       set.difference(DateTime(2026, 12, 12, 20, 32)).inMinutes.abs(),
  //       lessThanOrEqualTo(10),
  //     );
  //   }
  // });
  test('moon times match the USNO table in the device local day', () {
    // FB Changed (20261226): official USNO one-day times for 35.66586,
    // -97.50613 in UTC-6 (no daylight saving time on these dates), converted
    // to UTC:
    //   11 Dec: rise 09:47 -> 15:47Z 11 Dec; set 19:33 -> 01:33Z 12 Dec
    //   12 Dec: rise 10:23 -> 16:23Z 12 Dec; set 20:32 -> 02:32Z 13 Dec
    final usnoRise = <DateTime>[
      DateTime.utc(2026, 12, 11, 15, 47),
      DateTime.utc(2026, 12, 12, 16, 23),
    ];
    final usnoSet = <DateTime>[
      DateTime.utc(2026, 12, 12, 1, 33),
      DateTime.utc(2026, 12, 13, 2, 32),
    ];
    // FB Changed (20261226): the scanned day is the device local day for
    // 12 Dec 2026. Find the official event in that day, if any.
    final start = DateTime(2026, 12, 12).toUtc();
    final end = DateTime(2026, 12, 13).toUtc();
    DateTime? expectedRise;
    for (final rise in usnoRise) {
      if (!rise.isBefore(start) && rise.isBefore(end)) {
        expectedRise = rise;
      }
    }
    DateTime? expectedSet;
    for (final set in usnoSet) {
      if (!set.isBefore(start) && set.isBefore(end)) {
        expectedSet = set;
      }
    }
    final times = Lunar.riseSet(DateTime(2026, 12, 12), 35.66586, -97.50613);
    // FB Changed (20261226): an event outside the device local day must be
    // null. An event inside the day must be within 10 minutes of USNO.
    if (expectedRise == null) {
      expect(times.rise, isNull);
    } else {
      expect(times.rise, isNotNull);
      expect(
        times.rise!.toUtc().difference(expectedRise).inMinutes.abs(),
        lessThanOrEqualTo(10),
      );
    }
    if (expectedSet == null) {
      expect(times.set, isNull);
    } else {
      expect(times.set, isNotNull);
      expect(
        times.set!.toUtc().difference(expectedSet).inMinutes.abs(),
        lessThanOrEqualTo(10),
      );
    }
  });
}
