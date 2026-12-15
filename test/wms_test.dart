// Tempest Console
// FB Changed (20261212): added tests for the WMS URL builder and frame times.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
// import 'package:tempest_console/data/sources/wms.dart';
import 'package:tempest_dashboard/data/sources/wms.dart';

void main() {
  test('bound placeholders are filled', () {
    final url = WmsUrl.build(
      template: 'https://example.test/a?b={bbox}&c={bbox4326}&w={width}&h={height}&t={time}&l={layer}',
      bounds: const LatLngBounds(south: 40, west: -10, north: 55, east: 5),
      width: 800,
      height: 600,
      layer: 'radar:one',
      time: '2026-12-12T18:40:00Z',
    );
    expect(url, contains('b=-10.0000,40.0000,5.0000,55.0000'));
    expect(url, contains('c=40.0000,-10.0000,55.0000,5.0000'));
    expect(url, contains('w=800'));
    expect(url, contains('t=2026-12-12T18%3A40%3A00Z'));
    expect(url, contains('radar%3Aone'));
  });

  // FB Changed (20261213): the old test is kept for history. It expected the
  // newest frame first, which made every loop play backwards.
  // test('frame times step back from the latest frame', () {
  //   final frames = WmsUrl.frames(
  //     count: 3,
  //     stepMinutes: 10,
  //     latency: const Duration(minutes: 45),
  //     now: DateTime.utc(2026, 12, 12, 18, 47),
  //   );
  //   expect(frames.length, 3);
  //   expect(frames.first, DateTime.utc(2026, 12, 12, 18, 0));
  //   expect(frames[1], DateTime.utc(2026, 12, 12, 17, 50));
  //   expect(frames[2], DateTime.utc(2026, 12, 12, 17, 40));
  // });
  // FB Changed (20261213): the frames now run from the oldest to the newest,
  // so a loop plays in time order.
  test('frame times run from the oldest frame to the latest', () {
    final frames = WmsUrl.frames(
      count: 3,
      stepMinutes: 10,
      latency: const Duration(minutes: 45),
      now: DateTime.utc(2026, 12, 12, 18, 47),
    );
    expect(frames.length, 3);
    expect(frames.first, DateTime.utc(2026, 12, 12, 17, 40));
    expect(frames[1], DateTime.utc(2026, 12, 12, 17, 50));
    expect(frames[2], DateTime.utc(2026, 12, 12, 18, 0));
    for (var i = 1; i < frames.length; i++) {
      expect(frames[i].isAfter(frames[i - 1]), isTrue);
    }
  });

  test('a bounds check uses west south east north', () {
    const bounds = LatLngBounds(south: 40, west: -10, north: 55, east: 5);
    expect(bounds.contains(const LatLng(48, 0)), isTrue);
    expect(bounds.contains(const LatLng(60, 0)), isFalse);
  });
}
