// Tempest Dashboard
// FB Changed (20261226): widget tests for the layout editor station picker,
// the location editor, saved locations and the ISS tile dialog. No network
// call is made; the WeatherFlow client uses a fake HTTP client.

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
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/iss/iss_dialog.dart';
import 'package:tempest_dashboard/ui/layout/layout_editor.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/location_editor.dart';
import 'package:tempest_dashboard/ui/layout/station_picker.dart';
// FB Changed (20261226): the default location station shortcut test opens
// Settings.
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';

// FB Changed (20261226): retry temp folder removal. On Windows a profile file
// that was just saved can stay locked for a moment.
Future<void> _removeTempDir(Directory dir) async {
  for (var i = 0; i < 10; i++) {
    try {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  // FB Changed (20261226): a locked temp folder on Windows is left for the
  // system temp cleaner instead of failing the test.
  try {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  } on FileSystemException {
    // The folder is in the system temp directory.
  }
}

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

class _Acct {
  const _Acct(this.label, this.token, this.stations);

  final String label;
  final String token;
  final List<Map<String, dynamic>> stations;
}

http.Response _json(
  Object body, [
  int status = 200,
  Map<String, String> headers = const <String, String>{},
]) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{
      'content-type': 'application/json',
      ...headers,
    },
  );
}

Map<String, dynamic> _station(int id, String name, int deviceId) {
  return <String, dynamic>{
    'station_id': id,
    'name': name,
    'latitude': 40.0 + id / 1000.0,
    'longitude': -89.0 - id / 1000.0,
    'timezone': 'America/Chicago',
    'timezone_offset_minutes': -360,
    'station_meta': <String, dynamic>{'elevation': 200.0},
    'devices': <dynamic>[
      <String, dynamic>{
        'device_id': deviceId,
        'device_type': 'ST',
        'device_meta': <String, dynamic>{'agl': 2.0},
      },
    ],
  };
}

String _two(int value) => value.toString().padLeft(2, '0');

List<dynamic> _statsRow(String date) => <dynamic>[
  date,
  ...List<dynamic>.filled(28, 0),
];

Future<AppController> _makeController(
  WidgetTester tester,
  Directory support, {
  List<_Acct> accounts = const <_Acct>[],
  double? latitude,
  double? longitude,
}) async {
  for (final name in <String>[
    'layouts',
    'themes',
    'sources',
    'secrets',
    'logs',
  ]) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final mock = MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/stations')) {
      final token = request.url.queryParameters['token'] ?? '';
      for (final account in accounts) {
        if (account.token == token) {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              for (final station in account.stations) station,
            ],
          });
        }
      }
      return _json(<String, dynamic>{}, 401);
    }
    if (path.contains('/observations/station/')) {
      return _json(<String, dynamic>{
        'obs': <String, dynamic>{
          'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
          'report_interval': 1,
          'air_temperature': 20.0,
          'relative_humidity': 50.0,
          'station_pressure': 1013.0,
          'sea_level_pressure': 1015.0,
          'wind_lull': 1.0,
          'wind_avg': 2.0,
          'wind_gust': 3.0,
          'wind_direction': 180.0,
          'precip': 0.0,
          'precip_accum_local_day': 0.0,
          'brightness': 0.0,
          'uv': 0.0,
          'solar_radiation': 0.0,
          'lightning_strike_count': 0,
          'lightning_strike_last_distance': 0,
          'battery': 2.6,
        },
      });
    }
    if (path.endsWith('/better_forecast')) {
      return _json(<String, dynamic>{});
    }
    if (path.contains('/observations/stn/')) {
      final from = int.tryParse(
        request.url.queryParameters['time_start'] ?? '',
      );
      final start =
          from ?? DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      return _json(<String, dynamic>{
        'ob_fields': <dynamic>['timestamp', 'air_temp', 'sea_level_pressure'],
        'obs': <dynamic>[
          <dynamic>[start, 20.0, 1015.0],
          <dynamic>[start + 60, 20.5, 1015.1],
        ],
      });
    }
    if (path.contains('/stats/station/')) {
      final now = DateTime.now();
      final day = '${now.year}-${_two(now.month)}-${_two(now.day)}';
      return _json(<String, dynamic>{
        'stats_day': <dynamic>[_statsRow(day)],
        'stats_month': <dynamic>[
          _statsRow('${now.year}-${_two(now.month)}-01'),
        ],
        'stats_year': <dynamic>[_statsRow('${now.year}-01-01')],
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
  // FB Changed (20261226): the ProviderScope in _openEditor owns the
  // controller and disposes it with the widget tree, so no extra dispose here.
  // addTearDown(controller.dispose);
  if (latitude != null && longitude != null) {
    controller.profile.latitude = latitude;
    controller.profile.longitude = longitude;
  }
  for (final account in accounts) {
    await tester.runAsync(
      () => controller.addWeatherStation(
        brand: 'weatherflow',
        model: 'tempest_home',
        label: account.label,
        credentials: <String, String>{'token': account.token},
      ),
    );
  }
  return controller;
}

TileSpec _clockTile() => const TileSpec(
  id: 'clock',
  type: 'clock',
  title: 'Clock',
  x: 0,
  y: 0,
  w: 3,
  h: 2,
);

LayoutSpec _layout(List<TileSpec> tiles) {
  return LayoutSpec(
    id: 'test',
    name: 'Test layout',
    grid: const GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(id: 'main', name: 'Main', tiles: tiles),
    ],
  );
}

Future<void> _openEditor(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: const MaterialApp(home: LayoutEditorScreen()),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('Layout editor'), findsOneWidget);
}

Finder _byKeyPrefix(String prefix) {
  return find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> &&
        (widget.key as ValueKey<String>).value.startsWith(prefix),
  );
}

Future<void> _addTile(WidgetTester tester, String type) async {
  final addButton = find.byKey(const Key('add-tile-button'));
  await tester.ensureVisible(addButton);
  await tester.pumpAndSettle();
  await tester.tap(addButton);
  await tester.pumpAndSettle();
  final item = find.byKey(ValueKey<String>('tile-picker-$type'));
  final scrollable = find
      .descendant(
        of: find.byType(Dialog).last,
        matching: find.byType(Scrollable),
      )
      .last;
  await tester.scrollUntilVisible(item, 120, scrollable: scrollable);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

Future<void> _selectOption(
  WidgetTester tester,
  String keyPrefix,
  String optionText,
) async {
  final field = _byKeyPrefix(keyPrefix).first;
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.tap(find.text(optionText).last);
  await tester.pumpAndSettle();
}

Future<void> _saveLayout(WidgetTester tester, AppController controller) async {
  final before = controller.layout;
  final button = find.widgetWithText(FilledButton, 'Save layout');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
  for (var i = 0; i < 100; i++) {
    if (!identical(controller.layout, before)) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(
    identical(controller.layout, before),
    isFalse,
    reason: 'the layout did not save',
  );
}

TileSpec _tileOfType(AppController controller, String type) {
  return controller.layout!.pages.first.tiles.firstWhere(
    (tile) => tile.type == type,
  );
}

void main() {
  testWidgets('a new Tempest tile takes the only station automatically', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_one');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(
      tester,
      support,
      accounts: <_Acct>[
        _Acct('Home', 'tok-a', <Map<String, dynamic>>[
          _station(111, 'Alpha', 101),
        ]),
      ],
    );
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'temperature');
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'temperature');
    expect(tile.options['stationSource'], 'wf-1');
    expect(tile.options['stationId'], '111');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('with two stations a new Tempest tile asks for a station', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_two');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(
      tester,
      support,
      accounts: <_Acct>[
        _Acct('Home', 'tok-a', <Map<String, dynamic>>[
          _station(111, 'Alpha', 101),
          _station(222, 'Bravo', 102),
        ]),
      ],
    );
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'wind');
    expect(find.byType(StationPicker), findsOneWidget);
    await _selectOption(tester, 'station-picker-', 'Bravo — Home');
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'wind');
    expect(tile.options['stationSource'], 'wf-1');
    expect(tile.options['stationId'], '222');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a location tile shows the default location and saves an override', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_loc');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(
      tester,
      support,
      latitude: 40.0,
      longitude: -89.0,
    );
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'sun');
    expect(find.byType(LocationEditor), findsOneWidget);
    expect(find.textContaining('Using default location: 40.0, -89.0'), findsOneWidget);
    final latField = _byKeyPrefix('tile-latitude-').first;
    final lonField = _byKeyPrefix('tile-longitude-').first;
    await tester.ensureVisible(latField);
    await tester.enterText(latField, '35.66586');
    await tester.pump();
    await tester.enterText(lonField, '-97.50613');
    await tester.pump();
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'sun');
    expect(tile.options['latitude'], closeTo(35.66586, 0.000001));
    expect(tile.options['longitude'], closeTo(-97.50613, 0.000001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261226): the station point shortcut and the saved location
  // drop-down run in two tests, because one ProviderScope owns the controller
  // per test tree.
  // FB Changed (20261226): Settings default location can copy a station point
  // from a saved account into the fields, and Save and close keeps it.
  testWidgets('Settings default location can copy a station point', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_settings');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(
      tester,
      support,
      accounts: <_Acct>[
        _Acct('Home', 'tok-a', <Map<String, dynamic>>[
          _station(111, 'Alpha', 101),
        ]),
      ],
      latitude: 10.0,
      longitude: 20.0,
    );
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
                  child: const Text('open settings'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open settings'));
    await tester.pumpAndSettle();
    // FB Changed (20261226): the picker key now follows the station list, so
    // removing an account resets the selected item. The old fixed key finder
    // is kept, commented, for history.
    // final picker = find.byKey(const Key('settings-station-location'));
    final picker = _byKeyPrefix('settings-station-location-').first;
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha — Home').last);
    await tester.pumpAndSettle();
    final latField = tester.widget<TextField>(
      find.byKey(const Key('settings-latitude')),
    );
    final lonField = tester.widget<TextField>(
      find.byKey(const Key('settings-longitude')),
    );
    expect(latField.controller!.text, '40.111');
    expect(lonField.controller!.text, '-89.111');
    await tester.tap(find.text('Save and close'));
    await tester.pump();
    for (
      var i = 0;
      i < 80 && find.text('Save and close').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(controller.profile.latitude, closeTo(40.111, 0.000001));
    expect(controller.profile.longitude, closeTo(-89.111, 0.000001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a location tile can copy a station point', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_copy');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(
      tester,
      support,
      accounts: <_Acct>[
        _Acct('Home', 'tok-a', <Map<String, dynamic>>[
          _station(111, 'Alpha', 101),
          _station(222, 'Bravo', 102),
        ]),
      ],
    );
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'moon');
    await _selectOption(tester, 'tile-station-location-', 'Bravo — Home');
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'moon');
    expect(tile.options['latitude'], closeTo(40.222, 0.000001));
    expect(tile.options['longitude'], closeTo(-89.222, 0.000001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a location tile can pick a saved location', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_saved');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(tester, support);
    await tester.runAsync(
      () => controller.saveLocation(
        name: 'Cabin',
        latitude: 41.5,
        longitude: -90.5,
      ),
    );
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'moon');
    await _selectOption(tester, 'tile-saved-location-', 'Cabin');
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'moon');
    expect(tile.options['latitude'], closeTo(41.5, 0.000001));
    expect(tile.options['longitude'], closeTo(-90.5, 0.000001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a saved location can be named in tile setup', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_named');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(tester, support);
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'sun');
    await tester.enterText(_byKeyPrefix('tile-latitude-').first, '35.66586');
    await tester.pump();
    await tester.enterText(_byKeyPrefix('tile-longitude-').first, '-97.50613');
    await tester.pump();
    await tester.enterText(_byKeyPrefix('tile-location-name-').first, 'Cabin');
    await tester.pump();
    final saveButton = _byKeyPrefix('tile-location-save-').first;
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pump();
    for (var i = 0; i < 80; i++) {
      if (controller.profile.savedLocations.isNotEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(controller.profile.savedLocations.length, 1);
    expect(controller.profile.savedLocations.first.name, 'Cabin');
    expect(find.text('Cabin'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a bad tile coordinate shows a plain message and is not saved', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_bad');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(tester, support);
    controller.layout = _layout(<TileSpec>[_clockTile()]);
    await _openEditor(tester, controller);
    await _addTile(tester, 'sun');
    final latField = _byKeyPrefix('tile-latitude-').first;
    final lonField = _byKeyPrefix('tile-longitude-').first;
    await tester.ensureVisible(latField);
    await tester.enterText(latField, '91');
    await tester.pump();
    await tester.enterText(lonField, '0');
    await tester.pump();
    expect(find.text('Latitude must be a number from -90 to 90.'), findsOneWidget);
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'sun');
    expect(tile.options.containsKey('latitude'), isFalse);
    expect(tile.options.containsKey('longitude'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the ISS tile dialog stores days and list view on the tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_iss');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(tester, support);
    const issTile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
    );
    controller.layout = _layout(<TileSpec>[issTile]);
    await _openEditor(tester, controller);
    final button = find.byKey(const Key('iss-open-settings'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('iss-days-more')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('iss-default-list')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('iss-apply')));
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsNothing);
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'iss');
    expect(tile.options['days'], 11);
    expect(tile.options['listView'], isTrue);
    expect(controller.profile.issDays, 10);
    expect(controller.profile.issListView, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a tile whose weather station account was removed asks for a new station', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_t11_removed');
    addTearDown(() => _removeTempDir(support));
    final controller = await _makeController(
      tester,
      support,
      accounts: <_Acct>[
        _Acct('A', 'tok-a', <Map<String, dynamic>>[
          _station(111, 'Alpha', 101),
        ]),
        _Acct('B', 'tok-b', <Map<String, dynamic>>[
          _station(222, 'Bravo', 102),
        ]),
      ],
    );
    await tester.runAsync(() => controller.removeWeatherStation('wf-1'));
    const boundTile = TileSpec(
      id: 'temp',
      type: 'temperature',
      title: 'Temperature',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '111'},
    );
    controller.layout = _layout(<TileSpec>[boundTile]);
    await _openEditor(tester, controller);
    expect(find.text('Saved station (not loaded)'), findsOneWidget);
    await _selectOption(tester, 'station-picker-', 'Bravo — B');
    await _saveLayout(tester, controller);
    final tile = _tileOfType(controller, 'temperature');
    expect(tile.options['stationSource'], 'wf-2');
    expect(tile.options['stationId'], '222');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
