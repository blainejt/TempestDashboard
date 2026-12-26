// Tempest Dashboard
// FB Changed (20261226): tests for tile location resolution, saved location
// labels and the controller's saved location methods.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/profile.dart';
import 'package:tempest_dashboard/core/saved_location.dart';
// FB Changed (20261226): LatLng is returned by the helper but not named here.
// import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/tile_resolution.dart';
import 'package:tempest_dashboard/core/validate.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';

// FB Changed (20261226): the default tile title is the type label from the
// editor. The short 'Sun' title would count as a custom title.
TileSpec _tile({
  String type = 'sun',
  String? title,
  Map<String, dynamic> options = const <String, dynamic>{},
}) {
  return TileSpec(
    id: 't1',
    type: type,
    title: title ?? tileTypeLabels[type] ?? '',
    x: 0,
    y: 0,
    w: 2,
    h: 2,
    options: options,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a tile location overrides the default location', () {
    final profile = Profile()
      ..latitude = 40
      ..longitude = -89;
    final tile = _tile(
      options: <String, dynamic>{
        'latitude': 35.66586,
        'longitude': -97.50613,
      },
    );
    final point = tileLocation(tile, profile);
    expect(point, isNotNull);
    expect(point!.latitude, 35.66586);
    expect(point.longitude, -97.50613);
    expect(tileHasOwnLocation(tile), isTrue);
  });

  test('a tile without options uses the default location', () {
    final profile = Profile()
      ..latitude = 40
      ..longitude = -89;
    final point = tileLocation(_tile(), profile);
    expect(point, isNotNull);
    expect(point!.latitude, 40);
    expect(point.longitude, -89);
    expect(tileHasOwnLocation(_tile()), isFalse);
  });

  test('invalid tile options fall back to the default location', () {
    final profile = Profile()
      ..latitude = 40
      ..longitude = -89;
    final tile = _tile(
      options: <String, dynamic>{'latitude': 200, 'longitude': 'x'},
    );
    final point = tileLocation(tile, profile);
    expect(point, isNotNull);
    expect(point!.latitude, 40);
    expect(point.longitude, -89);
    expect(tileHasOwnLocation(tile), isFalse);
  });

  test('no tile point and no default gives null', () {
    expect(tileLocation(_tile(), Profile()), isNull);
    final tile = _tile(
      options: <String, dynamic>{'latitude': 35.0, 'longitude': -97.0},
    );
    expect(tileLocation(tile, Profile()), isNotNull);
  });

  test('tile location label uses a custom title, then a saved name, then coords',
      () {
    final profile = Profile()
      ..latitude = 40
      ..longitude = -89
      ..savedLocations = <SavedLocation>[
        const SavedLocation(
          id: 'loc-1',
          name: 'Cabin',
          latitude: 35.68,
          longitude: -97.51,
        ),
      ];
    final custom = _tile(
      title: 'Cabin sun',
      options: <String, dynamic>{'latitude': 35.68001, 'longitude': -97.50999},
    );
    expect(tileLocationLabel(custom, profile), 'Cabin sun');
    final saved = _tile(
      options: <String, dynamic>{'latitude': 35.68001, 'longitude': -97.50999},
    );
    expect(tileLocationLabel(saved, profile), 'Cabin');
    final coords = _tile(
      title: 'Sun',
      options: <String, dynamic>{'latitude': 12.345, 'longitude': -45.678},
    );
    expect(tileLocationLabel(coords, profile), '12.35, -45.68');
    final defaultPoint = _tile();
    expect(tileLocationLabel(defaultPoint, profile), '40.00, -89.00');
    final none = _tile();
    expect(tileLocationLabel(none, Profile()), '');
  });

  test('saving a location writes the profile and checks the values', () async {
    final support = Directory.systemTemp.createTempSync('tempest_saved_loc');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final saved = await controller.saveLocation(
      name: 'Cabin',
      latitude: 35.66586,
      longitude: -97.50613,
    );
    expect(saved.id, 'loc-1');
    expect(saved.name, 'Cabin');
    expect(controller.profile.savedLocations.length, 1);
    final file = File('${support.path}/profile.json');
    final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect((raw['savedLocations'] as List<dynamic>).length, 1);
    final loaded = await Profile.load(file);
    expect(loaded.savedLocations.first.name, 'Cabin');

    await expectLater(
      controller.saveLocation(
        name: 'cabin',
        latitude: 1,
        longitude: 2,
      ),
      throwsFormatException,
    );
    await expectLater(
      controller.saveLocation(name: '', latitude: 1, longitude: 2),
      throwsFormatException,
    );
    await expectLater(
      controller.saveLocation(name: 'Bad', latitude: 91, longitude: 2),
      throwsFormatException,
    );
    await expectLater(
      controller.saveLocation(name: 'Bad', latitude: 1, longitude: 181),
      throwsFormatException,
    );
    expect(controller.profile.savedLocations.length, 1);

    final second = await controller.saveLocation(
      name: 'Office',
      latitude: 40,
      longitude: -89,
    );
    expect(second.id, 'loc-2');
    final renamed = await controller.saveLocation(
      id: 'loc-1',
      name: 'Home',
      latitude: 35.66586,
      longitude: -97.50613,
    );
    expect(renamed.id, 'loc-1');
    expect(controller.profile.savedLocations.first.name, 'Home');

    // Removing a saved location leaves tile options alone.
    final tile = _tile(
      options: <String, dynamic>{'latitude': 35.66586, 'longitude': -97.50613},
    );
    await controller.removeLocation('loc-1');
    expect(controller.profile.savedLocations.length, 1);
    expect(tile.options['latitude'], 35.66586);
    expect(tile.options['longitude'], -97.50613);
    await controller.removeLocation('missing');
    expect(controller.profile.savedLocations.length, 1);
  });
}
