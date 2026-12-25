// Tempest Console
// FB Changed (20261225): created this file. It holds one shared cache for the
// bundled map data: the land outline, the country border lines and the state
// border lines. The app controller fills the cache once at startup and the
// globe widgets read the same data, so the map files are not loaded and parsed
// again for each globe.

import 'package:flutter/services.dart';

import '../../core/log.dart';
import '../sources/registry.dart';
import 'borders.dart';
import 'land.dart';

// FB Changed (20261225): one immutable bundle of the bundled map data.
class MapData {
  MapData({
    required this.land,
    required this.borders,
    required this.stateBorders,
  });

  final LandOutline land;
  final List<List<LatLng>> borders;
  final List<List<LatLng>> stateBorders;
}

// FB Changed (20261225): loads the bundled map data one time and shares it.
// One instance lives in [instance] for the app; a test can make its own
// instance or pass one to the controller and the globe widgets.
// The app uses one asset bundle (rootBundle), so the cache does not key data
// by bundle: the first load fills it and later calls reuse that data.
class MapDataCache {
  // FB Changed (20261225): a fresh cache for tests or for one owner.
  MapDataCache();

  // FB Changed (20261225): the one cache that the app controller fills and
  // every globe reads.
  static final MapDataCache instance = MapDataCache();

  MapData? _data;
  Future<MapData>? _pending;

  // FB Changed (20261225): the loaded data, or null before the first load
  // finishes. A globe reads this first, so it paints at once when the
  // controller has already loaded the map data.
  MapData? get data => _data;

  // FB Changed (20261225): true after the bundled map data has loaded.
  bool get isLoaded => _data != null;

  // FB Changed (20261225): empty map data for a failed load, so the dashboard
  // still draws its ocean, grids and day and night sides.
  static MapData emptyData() => MapData(
    land: LandOutline(const []),
    borders: const <List<LatLng>>[],
    stateBorders: const <List<LatLng>>[],
  );

  // FB Changed (20261225): returns the cached map data. The first call loads
  // and parses the three bundled files. Later calls, or calls that arrive
  // while the first load is still running, reuse the same data or the same
  // pending future, so no file is loaded twice.
  Future<MapData> load(AssetBundle bundle) {
    final MapData? loaded = _data;
    if (loaded != null) {
      return Future<MapData>.value(loaded);
    }
    final Future<MapData>? pending = _pending;
    if (pending != null) {
      return pending;
    }
    final Future<MapData> future = _load(bundle);
    _pending = future;
    return future;
  }

  // FB Changed (20261225): loads the land outline, country borders and state
  // borders in order. Each file loader catches a missing or bad file, logs it
  // and returns an empty list. That empty result is saved as the loaded map
  // data, so the map files are not read again during this app run and the
  // globe still draws its ocean, grid and day and night sides. The outer catch
  // guards an unexpected error: it logs the error and gives empty data without
  // saving it, so a later call can try again.
  Future<MapData> _load(AssetBundle bundle) async {
    try {
      final LandOutline land = await LandOutline.load(bundle);
      final CountryBorders country = await CountryBorders.load(bundle);
      final StateBorders states = await StateBorders.load(bundle);
      final MapData loaded = MapData(
        land: land,
        borders: country.lines,
        stateBorders: states.lines,
      );
      _data = loaded;
      return loaded;
    } catch (error) {
      AppLog.instance.warn('Map data did not load ($error)');
      return emptyData();
    } finally {
      _pending = null;
    }
  }
}
