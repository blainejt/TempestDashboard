// Tempest Dashboard
// FB Changed (20261226): focused tests for the one-time profile and layout
// migration to weather station accounts and per-tile sources.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/profile.dart';
import 'package:tempest_dashboard/core/secrets.dart';
import 'package:tempest_dashboard/core/weather_station_source.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/source_migration.dart';
import 'package:tempest_dashboard/state/tile_resolution.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';

// FB Changed (20261226): skips the Windows permission process calls in tests.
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

// FB Changed (20261226): keeps the update check answer in memory, so no file
// or network is needed in a bootstrap test.
class _MemoryUpdateCache extends UpdateCache {
  _MemoryUpdateCache() : super(File('tempest_migration_memory_cache.json'));

  UpdateSnapshot? saved;

  @override
  Future<UpdateSnapshot?> read() async => saved;

  @override
  Future<void> write(UpdateSnapshot snapshot) async {
    saved = snapshot;
  }
}

LayoutSpec _oldDefaultLayout() {
  final raw = File(
    'test/fixtures/old_default_layout.json',
  ).readAsStringSync();
  return LayoutSpec.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

LayoutSpec _withIssTile(LayoutSpec layout) {
  final page = layout.pages.first;
  return layout.copyWith(
    pages: <PageSpec>[
      page.copyWith(
        tiles: <TileSpec>[
          ...page.tiles,
          const TileSpec(
            id: 'iss',
            type: 'iss',
            title: 'ISS',
            x: 0,
            y: 12,
            w: 4,
            h: 3,
            options: <String, dynamic>{},
          ),
        ],
      ),
      ...layout.pages.skip(1),
    ],
  );
}

TileSpec _tileOf(LayoutSpec layout, String id) {
  for (final page in layout.pages) {
    for (final tile in page.tiles) {
      if (tile.id == id) {
        return tile;
      }
    }
  }
  throw StateError('Tile $id not found');
}

Profile _oldProfile({
  String stationId = '',
  double? latitude,
  double? longitude,
  double? issLatitude,
  double? issLongitude,
  int issDays = 10,
  bool issListView = false,
}) {
  return Profile.fromJson(<String, dynamic>{
    'schema': 'tempest.profile/1',
    'stationId': stationId,
    'latitude': latitude,
    'longitude': longitude,
    'issLatitude': issLatitude,
    'issLongitude': issLongitude,
    'issDays': issDays,
    'issListView': issListView,
  });
}

LayoutSpec _simpleLayout(String id, List<TileSpec> tiles) {
  return LayoutSpec(
    id: id,
    name: id,
    grid: const GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(id: 'page1', name: 'Page 1', tiles: tiles),
    ],
  );
}

TileSpec _tile(String id, String type, [Map<String, dynamic>? options]) {
  return TileSpec(
    id: id,
    type: type,
    title: type,
    x: 0,
    y: 0,
    w: 3,
    h: 2,
    options: options ?? <String, dynamic>{},
  );
}

http.Response _json(Object body) {
  return http.Response(
    jsonEncode(body),
    200,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

void _makeDirs(Directory support) {
  for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
}

AppController _controller(
  Directory support,
  MockClient stationMock, {
  WeatherFlowClient Function(String token)? legacyClientFor,
}) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    secretStore: _TestSecretStore(),
    weatherFlowClientFor: legacyClientFor,
    weatherStationClientFor: (token, model) =>
        WeatherFlowClient(token: token, stationModel: model, client: stationMock),
    updateClient: UpdateClient(
      httpClient: MockClient((request) async => http.Response('{}', 500)),
      currentVersion: '0.5.1',
      platformKey: 'windows-x64',
    ),
    updateCache: _MemoryUpdateCache(),
    now: () => DateTime.utc(2026, 12, 26, 12),
  );
}

Future<void> _deleteTemp(Directory dir) async {
  for (var attempt = 0; attempt < 10; attempt++) {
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

  test('an old layout binds Tempest tiles to the legacy station and '
      'copies the default location', () {
    final profile = _oldProfile(
      stationId: '134458',
      latitude: 40,
      longitude: -89,
    );
    final layout = _withIssTile(_oldDefaultLayout());
    final outcome = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[layout],
      hasLegacyToken: true,
    );
    expect(outcome.changed, isTrue);
    expect(outcome.changedLayoutIds.contains('default'), isTrue);
    expect(outcome.addedLegacySource, isTrue);
    expect(profile.stationSources.length, 1);
    final source = profile.stationSources.first;
    expect(source.id, 'wf-legacy');
    expect(source.brand, 'weatherflow');
    expect(source.model, tempestHomeModel);
    expect(source.label, 'WeatherFlow');
    // The pure function never changes the schema.
    expect(profile.schema, 'tempest.profile/1');
    final migrated = outcome.layouts.first;
    for (final type in tempestStationTileTypes) {
      for (final page in migrated.pages) {
        for (final tile in page.tiles.where((tile) => tile.type == type)) {
          expect(tile.options[tileStationSourceKey], 'wf-legacy');
          expect(tile.options[tileStationIdKey], '134458');
        }
      }
    }
    for (final type in locationTileTypes) {
      for (final page in migrated.pages) {
        for (final tile in page.tiles.where((tile) => tile.type == type)) {
          expect(tile.options[tileLatitudeKey], 40);
          expect(tile.options[tileLongitudeKey], -89);
        }
      }
    }
    final iss = _tileOf(migrated, 'iss');
    expect(iss.options[tileIssDaysKey], 10);
    expect(iss.options[tileIssListViewKey], isFalse);
    expect(iss.options[tileLatitudeKey], 40);
    expect(iss.options[tileLongitudeKey], -89);
  });

  test('an old ISS tile keeps its own ISS point before the default location',
      () {
    final profile = _oldProfile(
      latitude: 40,
      longitude: -89,
      issLatitude: 35.68,
      issLongitude: -97.5,
      issDays: 7,
      issListView: true,
    );
    final layout = _simpleLayout('main', <TileSpec>[
      _tile('iss', 'iss'),
      _tile('sun', 'sun'),
    ]);
    final outcome = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[layout],
      hasLegacyToken: false,
    );
    final migrated = outcome.layouts.first;
    final iss = _tileOf(migrated, 'iss');
    expect(iss.options[tileLatitudeKey], 35.68);
    expect(iss.options[tileLongitudeKey], -97.5);
    expect(iss.options[tileIssDaysKey], 7);
    expect(iss.options[tileIssListViewKey], isTrue);
    final sun = _tileOf(migrated, 'sun');
    expect(sun.options[tileLatitudeKey], 40);
    expect(sun.options[tileLongitudeKey], -89);
  });

  test('an old profile without a token leaves station tiles unbound but still '
      'copies the default location', () {
    final profile = _oldProfile(
      stationId: '134458',
      latitude: 40,
      longitude: -89,
    );
    final layout = _simpleLayout('main', <TileSpec>[
      _tile('temp', 'temperature'),
      _tile('sun', 'sun'),
    ]);
    final outcome = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[layout],
      hasLegacyToken: false,
    );
    expect(profile.stationSources, isEmpty);
    expect(outcome.addedLegacySource, isFalse);
    final migrated = outcome.layouts.first;
    final temp = _tileOf(migrated, 'temp');
    expect(temp.options.containsKey(tileStationSourceKey), isFalse);
    expect(temp.options.containsKey(tileStationIdKey), isFalse);
    final sun = _tileOf(migrated, 'sun');
    expect(sun.options[tileLatitudeKey], 40);
    expect(sun.options[tileLongitudeKey], -89);
  });

  test('an old profile without a default location leaves location tiles '
      'without a point', () {
    final profile = _oldProfile();
    final layout = _simpleLayout('main', <TileSpec>[_tile('sun', 'sun')]);
    final outcome = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[layout],
      hasLegacyToken: false,
    );
    expect(outcome.changed, isFalse);
    expect(outcome.changedLayoutIds, isEmpty);
    final sun = _tileOf(outcome.layouts.first, 'sun');
    expect(sun.options.containsKey(tileLatitudeKey), isFalse);
    expect(sun.options.containsKey(tileLongitudeKey), isFalse);
  });

  test('a second migration changes nothing', () {
    final profile = _oldProfile(
      stationId: '134458',
      latitude: 40,
      longitude: -89,
    );
    final layout = _simpleLayout('main', <TileSpec>[
      _tile('temp', 'temperature'),
      _tile('sun', 'sun'),
    ]);
    final first = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[layout],
      hasLegacyToken: true,
    );
    expect(first.changed, isTrue);
    profile.schema = migratedProfileSchema;
    final second = migrateProfileAndLayouts(
      profile: profile,
      layouts: first.layouts,
      hasLegacyToken: true,
    );
    expect(second.changed, isFalse);
    expect(second.changedLayoutIds, isEmpty);
    expect(second.addedLegacySource, isFalse);
    expect(second.layouts, same(first.layouts));
    expect(profile.stationSources.length, 1);
  });

  test('a cleared tile location stays cleared after reload', () {
    final profile = _oldProfile(
      stationId: '134458',
      latitude: 40,
      longitude: -89,
    );
    final layout = _simpleLayout('main', <TileSpec>[
      _tile('temp', 'temperature'),
      _tile('sun', 'sun'),
    ]);
    final first = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[layout],
      hasLegacyToken: false,
    );
    profile.schema = migratedProfileSchema;
    final migrated = first.layouts.first;
    final cleared = migrated.copyWith(
      pages: <PageSpec>[
        migrated.pages.first.copyWith(
          tiles: <TileSpec>[
            for (final tile in migrated.pages.first.tiles)
              tile.type == 'sun'
                  ? tile.copyWith(options: const <String, dynamic>{})
                  : tile,
          ],
        ),
      ],
    );
    final second = migrateProfileAndLayouts(
      profile: profile,
      layouts: <LayoutSpec>[cleared],
      hasLegacyToken: false,
    );
    final sun = _tileOf(second.layouts.first, 'sun');
    expect(sun.options.containsKey(tileLatitudeKey), isFalse);
    expect(sun.options.containsKey(tileLongitudeKey), isFalse);
  });

  test('bootstrap migrates old files in place and copies the token', () async {
    final support = Directory.systemTemp.createTempSync('tempest_migrate_ok');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final oldProfile = Profile.fromJson(<String, dynamic>{
      'schema': 'tempest.profile/1',
      'stationId': '134458',
      'latitude': 40.0,
      'longitude': -89.0,
    });
    await oldProfile.save(File('${support.path}/profile.json'));
    final layoutFile = File('${support.path}/layouts/my_console.json');
    // FB Changed (20261226): the layout id differs from the file name, so the
    // test shows the migrated layout stays in its own file.
    final fixture =
        jsonDecode(
              File('test/fixtures/old_default_layout.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    fixture['id'] = 'console';
    layoutFile.writeAsStringSync(jsonEncode(fixture));
    File('${support.path}/secrets/weatherflow.token')
        .writeAsStringSync('legacy-tok');
    final stationMock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            <String, dynamic>{
              'station_id': 134458,
              'name': 'Home',
              'latitude': 40.0,
              'longitude': -89.0,
              'devices': <dynamic>[
                <String, dynamic>{'device_id': 101, 'device_type': 'ST'},
              ],
            },
          ],
        });
      }
      return http.Response('{}', 404);
    });
    final controller = _controller(support, stationMock);
    addTearDown(controller.dispose);
    await controller.bootstrap();
    expect(controller.profile.schema, migratedProfileSchema);
    expect(controller.profile.stationSources.length, 1);
    expect(controller.profile.stationSources.first.id, 'wf-legacy');
    final profileText = File('${support.path}/profile.json').readAsStringSync();
    expect(profileText.contains('legacy-tok'), isFalse);
    expect(
      jsonDecode(profileText)['schema'],
      migratedProfileSchema,
    );
    final newSecret = File(
      '${support.path}/secrets/station_wf-legacy_token.key',
    );
    expect(newSecret.existsSync(), isTrue);
    expect(newSecret.readAsStringSync().trim(), 'legacy-tok');
    // The old token file stays.
    expect(File('${support.path}/secrets/weatherflow.token').existsSync(), isTrue);
    // The changed layout stays in its own file; no new file is created.
    final files = Directory('${support.path}/layouts')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.json'))
        .toList();
    expect(
      files.any((file) => file.uri.pathSegments.last == 'my_console.json'),
      isTrue,
    );
    expect(
      files.any((file) => file.uri.pathSegments.last == 'console.json'),
      isFalse,
    );
    final saved = jsonDecode(layoutFile.readAsStringSync()) as Map<String, dynamic>;
    final migrated = LayoutSpec.fromJson(saved);
    final temp = _tileOf(migrated, 'temperature');
    expect(temp.options[tileStationSourceKey], 'wf-legacy');
    expect(temp.options[tileStationIdKey], '134458');
    final sun = _tileOf(migrated, 'sun');
    expect(sun.options[tileLatitudeKey], 40);
    expect(sun.options[tileLongitudeKey], -89);
    // The station list loaded, so the bound runtime has its station.
    expect(
      controller.tempestStations.any((listing) => listing.key.id == 'wf-legacy:134458'),
      isTrue,
    );

    // A second start sees schema 2 and does not rewrite the layout file.
    final beforeText = layoutFile.readAsStringSync();
    final beforeStamp = layoutFile.lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final second = _controller(support, stationMock);
    addTearDown(second.dispose);
    await second.bootstrap();
    expect(second.profile.schema, migratedProfileSchema);
    expect(second.profile.stationSources.length, 1);
    expect(layoutFile.readAsStringSync(), beforeText);
    expect(layoutFile.lastModifiedSync(), beforeStamp);
  });

  test('a config load failure keeps schema 1 and does not migrate', () async {
    final support = Directory.systemTemp.createTempSync('tempest_migrate_bad');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final oldProfile = Profile.fromJson(<String, dynamic>{
      'schema': 'tempest.profile/1',
      'stationId': '134458',
      'latitude': 40.0,
      'longitude': -89.0,
    });
    final profileFile = File('${support.path}/profile.json');
    await oldProfile.save(profileFile);
    final badFile = File('${support.path}/layouts/bad.json');
    badFile.writeAsStringSync('{"schema": "tempest.layout/1", "id": "broken"}');
    final badText = badFile.readAsStringSync();
    final stationMock = MockClient(
      (request) async => http.Response('{}', 500),
    );
    final controller = _controller(support, stationMock);
    addTearDown(controller.dispose);
    await controller.bootstrap();
    expect(controller.profile.schema, 'tempest.profile/1');
    expect(controller.profile.stationSources, isEmpty);
    expect(badFile.readAsStringSync(), badText);
    final files = Directory('${support.path}/layouts')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.json'))
        .toList();
    expect(
      files.any((file) => file.uri.pathSegments.last == 'bad.json'),
      isTrue,
    );
    expect(
      files.any((file) => file.uri.pathSegments.last == 'broken.json'),
      isFalse,
    );
  });

  // FB Changed (20261226): a failed first config load now retries the one-time
  // migration after a later good config load in the same session, not only at
  // the next app start.
  test('a later good config load retries migration in the same session',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_migrate_retry');
    addTearDown(() => _deleteTemp(support));
    _makeDirs(support);
    final oldProfile = Profile.fromJson(<String, dynamic>{
      'schema': 'tempest.profile/1',
      'stationId': '134458',
      'latitude': 40.0,
      'longitude': -89.0,
    });
    await oldProfile.save(File('${support.path}/profile.json'));
    final badFile = File('${support.path}/layouts/bad.json');
    badFile.writeAsStringSync('{"schema": "tempest.layout/1", "id": "broken"}');
    File('${support.path}/secrets/weatherflow.token')
        .writeAsStringSync('legacy-tok');
    final stationMock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            <String, dynamic>{
              'station_id': 134458,
              'name': 'Home',
              'latitude': 40.0,
              'longitude': -89.0,
              'devices': <dynamic>[
                <String, dynamic>{'device_id': 101, 'device_type': 'ST'},
              ],
            },
          ],
        });
      }
      return http.Response('{}', 404);
    });
    final controller = _controller(
      support,
      stationMock,
      // FB Changed (20261226): a failed first load keeps the legacy start on,
      // so give it a mock client instead of the real network.
      legacyClientFor: (legacyToken) =>
          WeatherFlowClient(token: legacyToken, client: stationMock),
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    expect(controller.profile.schema, 'tempest.profile/1');
    expect(controller.profile.stationSources, isEmpty);
    // The owner removes the bad file and saves a layout, which makes a later
    // config load succeed in the same session.
    badFile.deleteSync();
    final freshLayout = _simpleLayout('main', <TileSpec>[
      _tile('temperature', 'temperature'),
      _tile('sun', 'sun'),
    ]);
    await controller.saveLayout(freshLayout);
    expect(controller.profile.schema, migratedProfileSchema);
    expect(
      controller.profile.stationSources.any((source) => source.id == 'wf-legacy'),
      isTrue,
    );
    final saved =
        jsonDecode(File('${support.path}/layouts/main.json').readAsStringSync())
            as Map<String, dynamic>;
    final migrated = LayoutSpec.fromJson(saved);
    final temp = _tileOf(migrated, 'temperature');
    expect(temp.options[tileStationSourceKey], 'wf-legacy');
    expect(temp.options[tileStationIdKey], '134458');
    final sun = _tileOf(migrated, 'sun');
    expect(sun.options[tileLatitudeKey], 40);
    expect(sun.options[tileLongitudeKey], -89);
    final newSecret = File(
      '${support.path}/secrets/station_wf-legacy_token.key',
    );
    expect(newSecret.existsSync(), isTrue);
    expect(newSecret.readAsStringSync().trim(), 'legacy-tok');
  });

  test('the default profile has no sources and keeps old fields', () {
    final profile = Profile();
    expect(profile.schema, migratedProfileSchema);
    expect(profile.stationSources, isEmpty);
    expect(profile.stationId, '');
    expect(profile.latitude, isNull);
    final outcome = migrateProfileAndLayouts(
      profile: profile,
      layouts: const <LayoutSpec>[],
      hasLegacyToken: false,
    );
    expect(outcome.changed, isFalse);
    expect(profile.stationSources, isEmpty);
    expect(profile.schema, migratedProfileSchema);
  });
}
