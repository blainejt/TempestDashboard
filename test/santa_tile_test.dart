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
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    now: now,
  );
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
    expect(find.text('Next: Anchorage'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-countdown')))
        .data, '0h 20m 0s');
    expect(find.textContaining('billion'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('santa-map-caption')))
        .data, 'In Provideniya');
    // FB Changed (20261225): on the way to Anchorage, which arrives at
    // 12:15 UTC. Move the clock to 12:10 UTC and let the one second timer
    // rebuild the tile.
    now = DateTime.utc(2026, 12, 24, 12, 10);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text('Santa is on the way to Anchorage'), findsOneWidget);
    expect(find.text('until he arrives'), findsOneWidget);
    expect(find.text('Alaska'), findsOneWidget);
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
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('santa-presents'))).data,
      '7.7 billion',
    );
    expect(find.text('presents delivered'), findsOneWidget);
    expect(find.text('Next trip: 24 Dec 2027'), findsOneWidget);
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
    expect(find.text('Next: Nome'), findsOneWidget);
    now = DateTime.utc(2026, 12, 24, 11, 50);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Santa is on the way to Nome'), findsOneWidget);
    expect(find.text('Alaska'), findsOneWidget);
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
}
