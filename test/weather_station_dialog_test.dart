// Tempest Dashboard
// FB Changed (20261226): widget tests for the weather station account list in
// Settings and the add/edit/remove weather station dialog.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/secrets.dart';
import 'package:tempest_dashboard/core/weather_station_source.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';

// FB Changed (20261226): writes and clears real secret files but skips the
// Windows process calls, which do not finish inside the widget test clock.
class _TestSecretStore extends SecretStore {
  @override
  Future<void> write(File file, String value) async {
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsString(value.trim(), flush: true);
  }
}

http.Response _json(Object body, [int status = 200]) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

void _makeDirs(Directory support) {
  for (final name in <String>[
    'layouts',
    'themes',
    'sources',
    'secrets',
    'logs',
  ]) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
}

Future<void> _openSettings(
  WidgetTester tester,
  AppController controller,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const SettingsScreen(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

// FB Changed (20261226): writes on Windows run icacls for the secret file, so
// this helper waits with real async time in steps and does not call
// pumpAndSettle while a progress bar may still animate.
Future<void> _waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _deleteTemp(Directory dir) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    try {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Settings lists the saved weather stations and has an add button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_station_list');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    controller.profile.stationSources.add(source);
    controller.stationCatalog.replaceStations(source, <Station>[
      Station(id: 111, name: 'One', latitude: 40, longitude: -89),
      Station(id: 222, name: 'Two', latitude: 41, longitude: -90),
    ]);
    await _openSettings(tester, controller);
    final addButton = find.byKey(const Key('add-weather-station'));
    await tester.ensureVisible(addButton);
    await tester.pumpAndSettle();
    expect(addButton, findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('WeatherFlow · Tempest Home'), findsOneWidget);
    expect(find.text('2 stations'), findsOneWidget);
    expect(find.text('Station number'), findsNothing);
    expect(find.text('WEATHER STATIONS'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('adding a WeatherFlow account lists its stations',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_station_add');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            <String, dynamic>{
              'station_id': 111,
              'name': 'One',
              'latitude': 40.0,
              'longitude': -89.0,
              'devices': <dynamic>[
                <String, dynamic>{'device_id': 1001, 'device_type': 'ST'},
              ],
            },
            <String, dynamic>{
              'station_id': 222,
              'name': 'Two',
              'latitude': 41.0,
              'longitude': -90.0,
              'devices': <dynamic>[
                <String, dynamic>{'device_id': 2001, 'device_type': 'ST'},
              ],
            },
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      secretStore: _TestSecretStore(),
      weatherStationClientFor: (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    await _openSettings(tester, controller);
    final addButton = find.byKey(const Key('add-weather-station'));
    await tester.ensureVisible(addButton);
    await tester.pumpAndSettle();
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(find.text('Add weather station'), findsWidgets);
    await tester.enterText(
      find.byKey(const Key('weather-station-name')),
      'Home',
    );
    await tester.enterText(
      find.byKey(const Key('weather-station-field-token')),
      'tok-a',
    );
    await tester.tap(find.byKey(const Key('weather-station-submit')));
    await tester.pump();
    // FB Changed (20261226): temporary debug loop, replaced by the shared wait
    // helper now that the test secret store skips the Windows process calls.
    /*
    for (var i = 0; i < 30 && controller.profile.stationSources.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    debugPrint('DEBUG sources=${controller.profile.stationSources.length}');
    */
    await _waitFor(
      tester,
      () => controller.profile.stationSources.isNotEmpty,
    );
    await _waitFor(
      tester,
      () => find.byKey(const Key('weather-station-submit')).evaluate().isEmpty,
    );
    // FB Changed (20261226): a failed save keeps the dialog open with a plain
    // error; show it in the failure message so the test names the reason.
    final errorFinder = find.byKey(const Key('weather-station-error'));
    if (errorFinder.evaluate().isNotEmpty) {
      expect(
        tester.widget<Text>(errorFinder).data,
        isNull,
        reason: 'the dialog showed an error',
      );
    }
    expect(controller.profile.stationSources.length, 1);
    expect(controller.profile.stationSources.first.label, 'Home');
    expect(controller.profile.stationSources.first.model, tempestHomeModel);
    expect(controller.tempestStations.length, 2);
    expect(
      find.byKey(const Key('weather-station-submit')),
      findsNothing,
    );
    final label = find.byKey(const Key('weather-station-label-wf-1'));
    await tester.ensureVisible(label);
    await tester.pumpAndSettle();
    expect(label, findsOneWidget);
    expect(find.text('2 stations'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a bad token shows the WeatherFlow error in the dialog',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_station_bad');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final mock = MockClient((request) async => _json(<String, dynamic>{}, 401));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      weatherStationClientFor: (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    await _openSettings(tester, controller);
    final addButton = find.byKey(const Key('add-weather-station'));
    await tester.ensureVisible(addButton);
    await tester.pumpAndSettle();
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('weather-station-name')),
      'Home',
    );
    await tester.enterText(
      find.byKey(const Key('weather-station-field-token')),
      'bad-token',
    );
    await tester.tap(find.byKey(const Key('weather-station-submit')));
    await tester.pump();
    await _waitFor(
      tester,
      () => find.byKey(const Key('weather-station-error')).evaluate().isNotEmpty,
    );
    expect(
      find.textContaining('WeatherFlow rejected the token'),
      findsOneWidget,
    );
    expect(controller.profile.stationSources, isEmpty);
    expect(find.byKey(const Key('weather-station-submit')), findsOneWidget);
    await tester.tap(find.byKey(const Key('weather-station-cancel')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('removing an account asks first', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_station_rm');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      secretStore: _TestSecretStore(),
    );
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    controller.profile.stationSources.add(source);
    controller.stationCatalog.replaceStations(source, <Station>[
      Station(id: 111, name: 'One', latitude: 40, longitude: -89),
    ]);
    final secret = File('${support.path}/secrets/station_wf-1_token.key')
      ..writeAsStringSync('tok-a');
    await _openSettings(tester, controller);
    final removeButton = find.byKey(const Key('remove-weather-station-wf-1'));
    await tester.ensureVisible(removeButton);
    await tester.pumpAndSettle();
    await tester.tap(removeButton);
    await tester.pumpAndSettle();
    expect(find.text('Remove weather station?'), findsOneWidget);
    expect(controller.profile.stationSources.length, 1);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pump();
    await _waitFor(
      tester,
      () => controller.profile.stationSources.isEmpty,
    );
    expect(controller.profile.stationSources, isEmpty);
    expect(secret.existsSync(), isFalse);
    expect(find.text('Remove weather station?'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
