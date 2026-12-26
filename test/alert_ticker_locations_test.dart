// Tempest Dashboard
// FB Changed (20261226): tests for the alert ticker that follows the Alerts
// tiles in the layout, the location labels and the top bar app name.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/sources/alerts.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/alerts/alert_ticker.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

AppController _controller(Directory support, LayoutSpec layout) {
  for (final name in <String>[
    'layouts',
    'themes',
    'sources',
    'secrets',
    'logs',
  ]) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
  controller.layout = layout;
  controller.theme = ThemeSpec.fromJson(
    jsonDecode(File('config/themes/minimal.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  return controller;
}

TileSpec _alertsTile(String id, String title, double lat, double lon) {
  return TileSpec(
    id: id,
    type: 'alerts',
    title: title,
    x: 0,
    y: 0,
    w: 12,
    h: 4,
    options: <String, dynamic>{'latitude': lat, 'longitude': lon},
  );
}

LayoutSpec _layout(List<TileSpec> tiles) {
  return LayoutSpec(
    id: 'test',
    name: 'Test',
    grid: const GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(id: 'main', name: 'Main', tiles: tiles),
    ],
  );
}

WeatherAlert _warning() {
  return WeatherAlert(
    id: 'warning',
    title: 'Flood Warning',
    severity: 'Severe',
    source: 'NWS',
    event: 'Flood Warning',
    sent: DateTime.utc(2026, 12, 26, 12),
    area: 'Blair County',
  );
}

WeatherAlert _advisory() {
  return WeatherAlert(
    id: 'advisory',
    title: 'Wind Advisory',
    severity: 'Moderate',
    source: 'NWS',
    event: 'Wind Advisory',
    sent: DateTime.utc(2026, 12, 26, 10),
    area: 'Allegheny Front',
  );
}

void main() {
  test('the ticker shows alerts from every Alerts tile in the layout',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_ticker_two');
    addTearDown(() => support.deleteSync(recursive: true));
    final north = _alertsTile('n', 'North', 40.0, -89.0);
    final south = _alertsTile('s', 'South', 35.66586, -97.50613);
    final controller = _controller(support, _layout(<TileSpec>[north, south]));
    addTearDown(controller.dispose);
    controller.locationRuntimeForTile(north).alerts = <WeatherAlert>[
      _warning(),
    ];
    controller.locationRuntimeForTile(south).alerts = <WeatherAlert>[
      _advisory(),
    ];

    final located = controller.tickerAlerts;

    expect(located, hasLength(2));
    expect(located[0].locationLabel, 'North');
    expect(located[0].alert.title, 'Flood Warning');
    expect(located[1].locationLabel, 'South');
    expect(located[1].alert.title, 'Wind Advisory');
  });

  testWidgets('the ticker names both locations when two tiles have alerts', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_ticker_show');
    addTearDown(() => support.deleteSync(recursive: true));
    final north = _alertsTile('n', 'North', 40.0, -89.0);
    final south = _alertsTile('s', 'South', 35.66586, -97.50613);
    final controller = _controller(support, _layout(<TileSpec>[north, south]));
    addTearDown(controller.dispose);
    controller.locationRuntimeForTile(north).alerts = <WeatherAlert>[
      _warning(),
    ];
    controller.locationRuntimeForTile(south).alerts = <WeatherAlert>[
      _advisory(),
    ];
    final located = controller.tickerAlerts;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 600,
              height: 52,
              child: AlertTicker(
                alerts: located.map((entry) => entry.alert).toList(),
                locatedAlerts: located,
                hour12: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('North: WARNING · Flood Warning'),
      findsOneWidget,
    );
    expect(
      find.textContaining('South: ADVISORY · Wind Advisory'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('the ticker is empty when the layout has no Alerts tile', () async {
    final support = Directory.systemTemp.createTempSync('tempest_ticker_none');
    addTearDown(() => support.deleteSync(recursive: true));
    const layout = LayoutSpec(
      id: 'test',
      name: 'Test',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'main',
          name: 'Main',
          tiles: <TileSpec>[
            TileSpec(
              id: 'gap',
              type: 'spacer',
              title: 'Spacer',
              x: 0,
              y: 0,
              w: 12,
              h: 1,
            ),
          ],
        ),
      ],
    );
    final controller = _controller(support, layout);
    addTearDown(controller.dispose);
    controller.profile
      ..latitude = 40.0
      ..longitude = -89.0;
    controller.alerts = <WeatherAlert>[_warning()];

    expect(controller.tickerAlerts, isEmpty);
  });

  test('one alert that covers both locations shows once with both labels',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_ticker_dup');
    addTearDown(() => support.deleteSync(recursive: true));
    final north = _alertsTile('n', 'North', 40.0, -89.0);
    final south = _alertsTile('s', 'South', 35.66586, -97.50613);
    final controller = _controller(support, _layout(<TileSpec>[north, south]));
    addTearDown(controller.dispose);
    controller.locationRuntimeForTile(north).alerts = <WeatherAlert>[
      _warning(),
    ];
    controller.locationRuntimeForTile(south).alerts = <WeatherAlert>[
      _warning(),
    ];

    final located = controller.tickerAlerts;

    expect(located, hasLength(1));
    expect(located.single.locationLabel, 'North, South');
    expect(located.single.alert.title, 'Flood Warning');
  });

  testWidgets('one Alerts tile keeps the old ticker text without a label', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_ticker_one');
    addTearDown(() => support.deleteSync(recursive: true));
    final north = _alertsTile('n', 'North', 40.0, -89.0);
    final controller = _controller(support, _layout(<TileSpec>[north]));
    addTearDown(controller.dispose);
    final alert = _warning();
    controller.locationRuntimeForTile(north).alerts = <WeatherAlert>[alert];
    final located = controller.tickerAlerts;
    expect(located, hasLength(1));
    expect(located.single.locationLabel, 'North');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 600,
              height: 52,
              child: AlertTicker(
                alerts: <WeatherAlert>[alert],
                locatedAlerts: located,
                hour12: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('WARNING · Flood Warning'),
      findsOneWidget,
    );
    expect(find.textContaining('North:'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('the top bar caption shows the app name', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_topbar');
    addTearDown(() => support.deleteSync(recursive: true));
    const layout = LayoutSpec(
      id: 'test',
      name: 'Test',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'main',
          name: 'Main',
          tiles: <TileSpec>[
            TileSpec(
              id: 'gap',
              type: 'spacer',
              title: 'Spacer',
              x: 0,
              y: 0,
              w: 12,
              h: 1,
            ),
          ],
        ),
      ],
    );
    final controller = _controller(support, layout);
    // FB Changed (20261226): the ProviderScope owns the controller and disposes
    // it when the widget tree closes, so this test does not dispose it twice.
    controller.profile.stationName = 'Old Station';

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text(appName), findsOneWidget);
    expect(find.text('Old Station'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
