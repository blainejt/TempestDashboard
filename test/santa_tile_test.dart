// Tempest Dashboard
// FB Changed (20261225): widget tests for the Santa tracker tile. No network
// call is made. The controller clock is set, so the before, during and after
// trip views are checked on any date, and the fallback route is used unless a
// live route is put on the controller.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/santa.dart';
import 'package:tempest_dashboard/core/time_format.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
// FB Changed (20261225): the Santa map is a globe now, so the tests check the
// globe widget and its centre.
import 'package:tempest_dashboard/ui/earth/globe_map.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tile_frame.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// FB Changed (20261225): a small live route in the 2019 frame. The span is the
// same 25 hours as the real route, so each stop keeps its offset in the year
// window.
String _liveRouteJson() => jsonEncode(<Map<String, dynamic>>[
  <String, dynamic>{
    'id': 'takeoff',
    'city': "Santa's Village",
    'region': 'North Pole',
    'location': <String, dynamic>{'lat': 84.6, 'lng': 168.0},
    'arrival': 1577181600000,
    'departure': 1577181600000,
    'presentsDelivered': 0,
  },
  <String, dynamic>{
    'id': 'provideniya',
    'city': 'Provideniya',
    'region': 'Russia',
    'location': <String, dynamic>{'lat': 64.436249, 'lng': -173.233337},
    'arrival': 1577183400000,
    'departure': 1577185800000,
    'presentsDelivered': 1000,
  },
  <String, dynamic>{
    'id': 'nome',
    'city': 'Nome',
    'region': 'Alaska',
    'location': <String, dynamic>{'lat': 64.501111, 'lng': -165.406389},
    'arrival': 1577188800000,
    'departure': 1577190600000,
    'presentsDelivered': 2000,
  },
  <String, dynamic>{
    'id': 'landing',
    'city': "Santa's Village",
    'region': 'North Pole',
    'location': <String, dynamic>{'lat': 84.6, 'lng': 168.0},
    'arrival': 1577271600000,
    'departure': 1608717600000,
    'presentsDelivered': 7700000000,
  },
]);

AppController _controller(Directory support, DateTime Function() now) {
  // FB Changed (20261226): a Santa tile with no point now asks for a location.
  // These tests check the trip views, so they give the controller a default
  // location. The old return line is kept, commented, for history.
  // return AppController(
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    now: now,
  );
  controller.profile.latitude = 35.67;
  controller.profile.longitude = -97.51;
  return controller;
}

void main() {
  testWidgets('the Santa tile shows the North Pole and a countdown to takeoff',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_before');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 8);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Santa is at the North Pole'), findsOneWidget);
    final countdown = tester.widget<Text>(
      find.byKey(const ValueKey('santa-countdown')),
    );
    expect(
      countdown.data,
      issCountdownLabel(santaStartUtc(2026).difference(now)),
    );
    expect(countdown.data, '2h 0m 0s');
    expect(find.text('until takeoff'), findsOneWidget);
    expect(find.textContaining('Takes off 24 Dec 2026'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-presents'))).data,
      '0',
    );
    expect(find.byKey(const ValueKey('santa-map')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-map-caption')))
        .data, 'North Pole');
    // FB Changed (20261225): at the North Pole the map is a globe centered on
    // the North Pole from above.
    final northPoleGlobe = tester.widget<GlobeMap>(find.byType(GlobeMap));
    expect(northPoleGlobe.centerLatitude, 90.0);
    expect(northPoleGlobe.centerLongitude, 0.0);
    // FB Changed (20261225): at the North Pole the globe zooms in on the Arctic.
    expect(northPoleGlobe.zoom, 2.0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('the Santa tile tracks Santa in a city and on the way',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_track');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2026, 12, 24, 11, 20);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261225): in the built-in route the first city is
    // Provideniya, from 11:00 UTC to 11:40 UTC.
    expect(find.text('Santa is in Provideniya'), findsOneWidget);
    expect(find.text('until he leaves'), findsOneWidget);
    // FB Changed (20261225): the next city now gives its arrival time too. The
    // old check is kept, commented, for history.
    // expect(find.textContaining('Next: Anchorage'), findsOneWidget);
    expect(find.textContaining('Next: Anchorage at '), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-detail'))).data,
      allOf(
        contains(
          'Leaves ${clock(DateTime.utc(2026, 12, 24, 11, 40), hour12: controller.profile.hour12)}',
        ),
        contains(
          'Next: Anchorage at ${clock(DateTime.utc(2026, 12, 24, 12, 15), hour12: controller.profile.hour12)}',
        ),
      ),
    );
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-countdown')))
        .data, '0h 20m 0s');
    expect(find.textContaining('billion'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-map-caption')))
        .data, 'In Provideniya');
    // FB Changed (20261225): during the trip the globe is centered on Santa.
    final trackGlobe = tester.widget<GlobeMap>(find.byType(GlobeMap));
    final trackFix = santaFixAt(
      stops: controller.santaStopsForYear(2026),
      nowUtc: now,
    );
    expect(trackFix, isNotNull);
    expect(trackGlobe.centerLatitude, closeTo(trackFix!.latitude, 1e-6));
    expect(trackGlobe.centerLongitude, closeTo(trackFix.longitude, 1e-6));
    expect(trackGlobe.centerLatitude, isNot(90.0));
    // FB Changed (20261225): during the trip the globe shows a full hemisphere.
    expect(trackGlobe.zoom, 1.0);
    // FB Changed (20261225): on the way to Anchorage, which arrives at
    // 12:15 UTC. Move the clock to 12:10 UTC and let the one second timer
    // rebuild the tile.
    now = DateTime.utc(2026, 12, 24, 12, 10);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text('Santa is on the way to Anchorage'), findsOneWidget);
    expect(find.text('until he arrives'), findsOneWidget);
    // FB Changed (20261225): the location line now gives the clock time he
    // arrives at the next city. The old line is kept, commented, for history.
    // expect(find.text('Alaska'), findsOneWidget);
    expect(find.textContaining('Alaska'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-detail'))).data,
      contains(
        'Arrives ${clock(DateTime.utc(2026, 12, 24, 12, 15), hour12: controller.profile.hour12)}',
      ),
    );
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-countdown')))
        .data, '0h 5m 0s');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-map-caption'))).data,
      'On the way to Anchorage',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('the Santa tile shows Santa back home after the trip',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_after');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 25, 12);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Santa is back at the North Pole'), findsOneWidget);
    // FB Changed (20261225): after the trip the globe faces the North Pole again.
    final afterTripGlobe = tester.widget<GlobeMap>(find.byType(GlobeMap));
    expect(afterTripGlobe.centerLatitude, 90.0);
    expect(afterTripGlobe.centerLongitude, 0.0);
    // FB Changed (20261225): after the trip the globe zooms to the Arctic again.
    expect(afterTripGlobe.zoom, 2.0);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-presents'))).data,
      '7.7 billion',
    );
    expect(find.text('presents delivered'), findsOneWidget);
    // FB Changed (20261225): the next trip line now gives the takeoff time.
    // The old line is kept, commented, for history.
    // expect(find.text('Next trip: 24 Dec 2027'), findsOneWidget);
    expect(
      find.text(
        'Next trip: ${dateLabel(santaStartUtc(2027), 'dayMonth')} at '
        '${clock(santaStartUtc(2027), hour12: controller.profile.hour12)}',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('santa-countdown')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-map-caption')))
        .data, 'North Pole');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('the Santa Text size changes the countdown and the presents',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_text');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 11, 20);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    Future<void> show(int textSize) async {
      final tile = TileSpec(
        id: 'santa',
        type: 'santa',
        title: 'Santa tracker',
        x: 0,
        y: 0,
        w: 4,
        h: 3,
        options: <String, dynamic>{'textSize': textSize},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 452,
                height: 220,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show(4);
    final countdown = find.byKey(const ValueKey('santa-countdown'));
    final presents = find.byKey(const ValueKey('santa-presents'));
    final normalCountdown = tester.getRect(countdown);
    final normalPresents = tester.getRect(presents);
    await show(9);
    final bigCountdown = tester.getRect(countdown);
    final bigPresents = tester.getRect(presents);
    expect(bigCountdown.height, greaterThan(normalCountdown.height));
    expect(bigPresents.height, greaterThan(normalPresents.height));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('the Santa tile uses the live route from the controller',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_live');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2026, 12, 24, 10, 50);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    controller.setSantaRouteForTest(
      parseSantaRouteJson(_liveRouteJson()),
    );
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261225): in the live route Provideniya runs from 10:30 UTC
    // to 11:10 UTC. The built-in route is on the way to Provideniya at 10:50,
    // so this proves the live route is used.
    expect(find.text('Santa is in Provideniya'), findsOneWidget);
    // FB Changed (20261225): the next city now gives its arrival time too. The
    // old check is kept, commented, for history.
    // expect(find.textContaining('Next: Nome'), findsOneWidget);
    expect(find.textContaining('Next: Nome at '), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-detail'))).data,
      allOf(
        contains(
          'Leaves ${clock(DateTime.utc(2026, 12, 24, 11, 10), hour12: controller.profile.hour12)}',
        ),
        contains(
          'Next: Nome at ${clock(DateTime.utc(2026, 12, 24, 12), hour12: controller.profile.hour12)}',
        ),
      ),
    );
    now = DateTime.utc(2026, 12, 24, 11, 50);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Santa is on the way to Nome'), findsOneWidget);
    // FB Changed (20261225): the location line now gives the clock time he
    // arrives at the next city. The old line is kept, commented, for history.
    // expect(find.text('Alaska'), findsOneWidget);
    expect(find.textContaining('Alaska'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-detail'))).data,
      contains(
        'Arrives ${clock(DateTime.utc(2026, 12, 24, 12), hour12: controller.profile.hour12)}',
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-map-caption'))).data,
      'On the way to Nome',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('the Santa tile fits a one column tile and scrolls',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_narrow');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 11, 20);
    final controller = _controller(support, () => now);
    // FB Changed (20261225): ProviderScope disposes the controller when the
    // test removes the tree, so the test must not dispose it a second time.
    // addTearDown(controller.dispose);
    Future<void> show(int textSize) async {
      final tile = TileSpec(
        id: 'santa',
        type: 'santa',
        title: 'Santa tracker',
        x: 0,
        y: 0,
        w: 1,
        h: 2,
        options: <String, dynamic>{'textSize': textSize},
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 97,
                  height: 172,
                  child: TileFrame(
                    title: tile.title,
                    updatedAt: now,
                    child: TileBuilder(tile: tile, controller: controller),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show(4);
    expect(find.byKey(const ValueKey('santa-scroll')), findsOneWidget);
    expect(find.byKey(const ValueKey('santa-label')), findsOneWidget);
    final countdown = find.byKey(const ValueKey('santa-countdown'));
    expect(countdown, findsOneWidget);
    final normalCountdown = tester.getRect(countdown);
    await show(9);
    final bigCountdown = tester.getRect(countdown);
    expect(bigCountdown.height, greaterThan(normalCountdown.height));
    final tileRect = tester.getRect(find.byType(TileFrame));
    expect(bigCountdown.left, greaterThanOrEqualTo(tileRect.left));
    expect(bigCountdown.right, lessThanOrEqualTo(tileRect.right));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): the tile shows a short note when the live feed is
  // not available, so the built-in route is not mistaken for live tracking.
  testWidgets('the Santa tile shows the route note when the feed is missing',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_note');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 11, 20);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    controller.santaUsingFallback = true;
    controller.santaMessage =
        'Live Santa tracking is not available. The tile uses the built-in route.';
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final note = tester.widget<Text>(find.byKey(const ValueKey('santa-note')));
    expect(note.data, controller.santaMessage);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): at the takeoff moment Santa is still at the North
  // Pole and the next city shows its arrival time.
  testWidgets('the Santa tile shows the next city time at takeoff',
      (WidgetTester tester) async {
    final support =
        Directory.systemTemp.createTempSync('tempest_santa_takeoff');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 10);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Santa is at the North Pole'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-detail'))).data,
      'Next: Provideniya at '
      '${clock(DateTime.utc(2026, 12, 24, 11), hour12: controller.profile.hour12)}',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): the map fills all the room the words do not need
  // in a wide, a tall and a tall one column tile, so the picture is no longer
  // a fixed share of the tile or a thin 2 to 1 strip.
  testWidgets('the Santa map fills the tile in wide, tall and narrow shapes',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_santa_fill');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 11, 20);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    // FB Changed (20261225): the helper can set the tile Text size now, so the
    // tall and narrow checks also run at the largest text. The old signature
    // is kept, commented, for history.
    // Future<void> show(double w, double h, double cols, double rows) async {
    //   final tile = TileSpec(
    //     id: 'santa',
    //     type: 'santa',
    //     title: 'Santa tracker',
    //     x: 0,
    //     y: 0,
    //     w: cols,
    //     h: rows,
    //   );
    Future<void> show(
      double w,
      double h,
      double cols,
      double rows, {
      int? textSize,
    }) async {
      final tile = TileSpec(
        id: 'santa',
        type: 'santa',
        title: 'Santa tracker',
        x: 0,
        y: 0,
        w: cols,
        h: rows,
        options: textSize == null
            ? const <String, dynamic>{}
            : <String, dynamic>{'textSize': textSize},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: w,
                height: h,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    // Wide tile: the map reaches the right edge, fills the height above its
    // caption and takes more than the old fixed 4 to 9 share.
    await show(520, 220, 4, 2);
    Rect tileRect = tester.getRect(find.byType(TileBuilder));
    Rect map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    Rect caption = tester.getRect(
      find.byKey(const ValueKey('santa-map-caption')),
    );
    expect(caption.top - map.bottom, closeTo(3, 1.0));
    expect(map.right, closeTo(tileRect.right, 0.5));
    expect(map.height, closeTo(220 - 3 - caption.height, 1.0));
    expect(map.width, greaterThan((520 - 8) * 4 / 9 + 20));
    // FB Changed (20261225): the words keep their natural width up to 42
    // percent of a wide tile, so the map takes more than half the tile width.
    expect(map.width, greaterThan(520 * 0.55));
    // Tall tile: the map fills the full width and most of the height.
    await show(320, 420, 4, 4);
    tileRect = tester.getRect(find.byType(TileBuilder));
    map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    caption = tester.getRect(find.byKey(const ValueKey('santa-map-caption')));
    final Rect label = tester.getRect(
      find.byKey(const ValueKey('santa-label')),
    );
    expect(map.left, closeTo(tileRect.left, 0.5));
    expect(map.right, closeTo(tileRect.right, 0.5));
    expect(caption.top - map.bottom, closeTo(3, 1.0));
    expect(label.top, greaterThan(caption.bottom));
    // FB Changed (20261226): these tests now give the tile a point, so the
    // arrival line takes one more line of the words area. The tall map is
    // 209 px high, still close to half the tile. The old threshold is kept,
    // commented, for history.
    // expect(map.height, greaterThan(420 * 0.5));
    expect(map.height, greaterThan(420 * 0.47));
    // Tall one column tile: the map fills the width and is taller than the
    // old 2 to 1 strip.
    await show(96, 260, 1, 3);
    tileRect = tester.getRect(find.byType(TileBuilder));
    map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    expect(map.left, closeTo(tileRect.left, 0.5));
    expect(map.right, closeTo(tileRect.right, 0.5));
    expect(map.height, greaterThan(90));
    // FB Changed (20261225): a short one column tile gives the map the room
    // above the words, so the map fills the tile width and sits above the
    // words. The old square map check is kept, commented, for history.
    // FB Changed (20261225): a short one column tile gives the map the full
    // tile width and a square picture, not a thin strip under the words.
    await show(96, 130, 1, 2);
    tileRect = tester.getRect(find.byType(TileBuilder));
    map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    expect(map.left, closeTo(tileRect.left, 0.5));
    expect(map.right, closeTo(tileRect.right, 0.5));
    // expect(map.height, closeTo(map.width, 1.0));
    final Rect shortLabel = tester.getRect(
      find.byKey(const ValueKey('santa-label')),
    );
    expect(map.height, greaterThan(40));
    expect(shortLabel.top, greaterThanOrEqualTo(map.bottom));
    // FB Changed (20261225): a two column tile stacks the map above the words,
    // so the map fills the tile width instead of about half of it.
    await show(200, 160, 2, 2);
    tileRect = tester.getRect(find.byType(TileBuilder));
    map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    final Rect twoColumnLabel = tester.getRect(
      find.byKey(const ValueKey('santa-label')),
    );
    expect(map.left, closeTo(tileRect.left, 0.5));
    expect(map.right, closeTo(tileRect.right, 0.5));
    expect(twoColumnLabel.top, greaterThanOrEqualTo(map.bottom));
    // FB Changed (20261225): at the largest Text size the words scroll inside
    // their cap and the map keeps the bigger share in tall and narrow tiles.
    await show(320, 420, 4, 4, textSize: 9);
    map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    expect(map.height, greaterThan(420 * 0.45));
    await show(96, 260, 1, 3, textSize: 9);
    map = tester.getRect(find.byKey(const ValueKey('santa-map')));
    expect(map.height, greaterThan(90));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): the tile says the time until Santa reaches the
  // latitude and longitude in use, and says when Santa is at that place now.
  testWidgets('the Santa tile shows the time until Santa reaches the location',
      (WidgetTester tester) async {
    final support =
        Directory.systemTemp.createTempSync('tempest_santa_location');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2026, 12, 24, 8);
    final controller = _controller(support, () => now);
    addTearDown(controller.dispose);
    controller.profile.latitude = 64.436249;
    controller.profile.longitude = -173.233337;
    const tile = TileSpec(
      id: 'santa',
      type: 'santa',
      title: 'Santa tracker',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-arrival'))).data,
      'Santa reaches 64.44, -173.23 in 3h 0m 0s',
    );
    // During the trip the location moves to Anchorage. Santa arrives there
    // at 12:15 UTC, so at 11:20 UTC the tile says 0h 55m 0s.
    controller.profile.latitude = 61.218056;
    controller.profile.longitude = -149.900277;
    now = DateTime.utc(2026, 12, 24, 11, 20);
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-arrival'))).data,
      'Santa reaches 61.22, -149.90 in 0h 55m 0s',
    );
    now = DateTime.utc(2026, 12, 24, 12, 20);
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-arrival'))).data,
      'Santa is at 61.22, -149.90 now',
    );
    // After the trip the line gives the next trip's arrival time.
    now = DateTime.utc(2026, 12, 25, 12);
    await tester.pump(const Duration(seconds: 1));
    final nextArrival = santaArrivalAt(
      stops: controller.santaStopsForYear(2027),
      nowUtc: now,
      latitude: controller.profile.latitude!,
      longitude: controller.profile.longitude!,
    );
    expect(nextArrival, isNotNull);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-arrival'))).data,
      'Next trip: reaches 61.22, -149.90 in '
      '${issCountdownLabel(nextArrival!.until)}',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
