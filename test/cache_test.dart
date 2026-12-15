// Tempest Console
// FB Changed (20261212): added this test. It checks that a frame is fetched
// once, that radar keeps 12 frames and satellite keeps 6, and that the stored
// byte count follows the frames.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/rate_limit.dart';
import 'package:tempest_dashboard/core/rate_limit.dart';
// import 'package:tempest_console/data/sources/image_source.dart';
import 'package:tempest_dashboard/data/sources/image_source.dart';
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

Uint8List pngBytes() {
  final bytes = Uint8List(128);
  bytes[0] = 0x89;
  bytes[1] = 0x50;
  bytes[2] = 0x4E;
  bytes[3] = 0x47;
  return bytes;
}

void main() {
  const bounds = LatLngBounds(south: 47, west: 5, north: 55, east: 15);

  SourceSpec source(String kind) => SourceSpec(
        id: 'test_$kind',
        kind: kind,
        name: 'Test $kind',
        adapter: 'wms',
        enabled: true,
        urlTemplate: 'https://example.test/frame.png?t={time}',
      );

  test('the same frame is fetched only once', () async {
    var calls = 0;
    final loader = ImageSourceLoader(
      client: MockClient((request) async {
        calls++;
        return http.Response.bytes(pngBytes(), 200);
      }),
    );
    final time = DateTime.utc(2026, 12, 12, 12);
    final first = await loader.load(
      source: source('radar'),
      bounds: bounds,
      width: 100,
      height: 100,
      time: time,
    );
    final second = await loader.load(
      source: source('radar'),
      bounds: bounds,
      width: 100,
      height: 100,
      time: time,
    );
    expect(calls, 1);
    expect(identical(first.bytes, second.bytes), isTrue);
    expect(loader.cachedFrames, 1);
    expect(loader.cacheBytes, 128);
    loader.close();
  });

  test('a cached frame expires after the source refresh time', () async {
    var calls = 0;
    var now = DateTime.utc(2026, 12, 13, 12);
    final loader = ImageSourceLoader(
      client: MockClient((request) async {
        calls++;
        return http.Response.bytes(pngBytes(), 200);
      }),
      now: () => now,
    );
    // A RIDGE loop has one fixed URL, so only the expiry can refresh it.
    final spec = SourceSpec(
      id: 'test_local_radar',
      kind: 'radar',
      name: 'Test local radar',
      adapter: 'image',
      enabled: true,
      urlTemplate: 'https://example.test/KTLX_loop.gif',
      refreshSeconds: 300,
    );
    await loader.load(
      source: spec,
      bounds: bounds,
      width: 100,
      height: 100,
    );
    now = now.add(const Duration(seconds: 299));
    await loader.load(
      source: spec,
      bounds: bounds,
      width: 100,
      height: 100,
    );
    expect(calls, 1);
    now = now.add(const Duration(seconds: 2));
    await loader.load(
      source: spec,
      bounds: bounds,
      width: 100,
      height: 100,
    );
    expect(calls, 2);
    expect(loader.cachedFrames, 1);
    expect(loader.cacheBytes, 128);
    loader.close();
  });

  test('radar keeps at most 12 frames', () async {
    final loader = ImageSourceLoader(
      client: MockClient((request) async => http.Response.bytes(pngBytes(), 200)),
    );
    for (var minute = 0; minute < 13; minute++) {
      await loader.load(
        source: source('radar'),
        bounds: bounds,
        width: 100,
        height: 100,
        time: DateTime.utc(2026, 12, 12, 12, minute),
      );
    }
    expect(loader.cachedFrames, 12);
    expect(loader.cacheBytes, 12 * 128);
    loader.close();
  });

  test('a 429 from a frame raises a pause with Retry-After', () async {
    final loader = ImageSourceLoader(
      client: MockClient((request) async {
        return http.Response(
          '',
          429,
          headers: const <String, String>{'retry-after': '60'},
        );
      }),
    );
    final started = DateTime.now().toUtc();
    await expectLater(
      loader.load(
        source: source('radar'),
        bounds: bounds,
        width: 100,
        height: 100,
        time: DateTime.utc(2026, 12, 12, 12),
      ),
      throwsA(
        isA<RateLimited>().having(
          (error) => error.retryAt.isAfter(
            started.add(const Duration(seconds: 55)),
          ),
          'retry time honours Retry-After',
          isTrue,
        ),
      ),
    );
    loader.close();
  });

  test('satellite keeps at most 6 frames', () async {
    final loader = ImageSourceLoader(
      client: MockClient((request) async => http.Response.bytes(pngBytes(), 200)),
    );
    for (var minute = 0; minute < 7; minute++) {
      await loader.load(
        source: source('satellite'),
        bounds: bounds,
        width: 100,
        height: 100,
        time: DateTime.utc(2026, 12, 12, 12, minute),
      );
    }
    expect(loader.cachedFrames, 6);
    expect(loader.cacheBytes, 6 * 128);
    loader.close();
  });
}
