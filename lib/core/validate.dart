// Tempest Console
// FB Changed (20261212): created this file. It validates every user file
// before the app uses it. A bad file is rejected as a whole.

// FB Changed (20261213): added the separate sun, moon and UV tiles. The old
// astronomy tile stays, so saved layouts keep working.
// FB Changed (20261220): the combined Sun and moon tile is retired. Sun and
// moon are separate tiles. The type stays in this set only so an old layout
// still validates; LayoutSpec drops the retired tile. The picker has no entry.
const Set<String> tileTypes = <String>{
  // FB Changed (20261214): current is the retired Now tile. It duplicated the
  // temperature and wind tiles. It stays in this set only so an old layout
  // still validates; LayoutSpec drops the tile. The editor has no entry.
  'current',
  'temperature',
  'wind',
  'rain',
  'lightning',
  'pressure',
  // FB Changed (20261220): the combined Sun and moon tile is retired. The
  // validation entry stays for old layouts only, like current and uv.
  'astronomy',
  'sun',
  'moon',
  // FB Changed (20261214): uv is accepted only so an old layout file still
  // validates. The parser drops the retired tile; the sun tile carries the
  // UV data now. Do not add it back to the picker.
  'uv',
  'forecast',
  'alerts',
  'radar',
  // FB Changed (20261213): a separate local radar tile type.
  'localRadar',
  'satellite',
  'cyclone',
  'air',
  // FB Changed (20261228): the separate Open-Meteo forecast tile. It does not
  // replace the Tempest station forecast tile.
  'openMeteo',
  'clock',
  'status',
  // FB Changed (20261215): the spacer tile holds empty space in a layout, so
  // the owner can end a row or leave a gap. It shows no data and needs no
  // source. It is a normal tile type, so old layouts still validate.
  'spacer',
  // FB Changed (20261220): the ISS spotting tile. It shows visible passes
  // that are calculated on this device from the official orbit record.
  'iss',
  // FB Changed (20261225): the Santa tracker tile. It shows Santa on a world
  // map, with his position calculated on this device from the route feed.
  'santa',
};

/// Names shown in the layout editor's tile type menu.
const Map<String, String> tileTypeLabels = <String, String>{
  // FB Changed (20261214): the Now tile is gone from the picker. Its data is
  // shown by the separate temperature and wind tiles. The old label is kept
  // for history.
  // 'current': 'Now (temperature and wind)',
  'temperature': 'Temperature',
  'wind': 'Wind',
  // FB Changed (20261213): the labels now name the added data, so the owner
  // can find the moon and solar tiles in the picker.
  // 'rain': 'Rain',
  'rain': 'Rain (gauge and sky icon)',
  'lightning': 'Lightning',
  'pressure': 'Pressure',
  // FB Changed (20261220): the combined Sun and moon tile is gone from the
  // picker. The old label is kept, commented, for history.
  // 'astronomy': 'Sun and moon (combined)',
  // FB Changed (20261214): the sun tile now holds the UV data too.
  // 'sun': 'Sun (rise and set)',
  'sun': 'Sun (rise, set and UV)',
  // 'moon': 'Moon phase',
  'moon': 'Moon (rise, set and next phases)',
  // 'uv': 'UV index',
  // FB Changed (20261214): the UV tile is retired. The sun label says the
  // UV data is there now.
  // 'uv': 'Solar and UV (index, radiation, day length)',
  'forecast': 'Forecast',
  'alerts': 'Alerts',
  // FB Changed (20261213): the old Radar entry is the national or regional
  // view. The new local radar tile picks the nearest NWS station.
  // 'radar': 'Radar',
  'radar': 'Radar (national or regional view)',
  'localRadar': 'Local radar (nearest station)',
  'satellite': 'Satellite',
  'cyclone': 'Tropical storms',
  'air': 'Air quality',
  // FB Changed (20261228): the picker label for the Open-Meteo forecast tile.
  'openMeteo': 'Open-Meteo forecast',
  'clock': 'Clock',
  'status': 'Source status',
  // FB Changed (20261215): the spacer tile in the layout editor picker. The
  // words in brackets tell the owner what it does.
  'spacer': 'Spacer (empty space)',
  // FB Changed (20261220): the ISS spotting tile in the layout editor.
  'iss': 'ISS spotting (visible passes)',
  // FB Changed (20261225): the Santa tracker tile in the layout editor.
  'santa': 'Santa tracker',
};

// FB Changed (20261221): the tile data picker is grouped and sorted now. The
// first group holds the Tempest station data, the second the 3rd party
// weather data, the third the outer space tiles, and the last the dashboard
// tools. Each group lists its tile types alphabetically by the shown label, so
// the picker has a fixed order that is easy to scan.
class TileTypeGroup {
  const TileTypeGroup(this.title, this.types);

  /// The heading shown above the group in the tile picker.
  final String title;

  /// The tile type keys in this group, in sorted label order.
  final List<String> types;
}

// FB Changed (20261221): the grouped and sorted tile picker order. Every key
// in tileTypeLabels must appear in exactly one group; a test checks this.
const List<TileTypeGroup> tileTypeGroups = <TileTypeGroup>[
  TileTypeGroup('Tempest station data', <String>[
    'forecast',
    'lightning',
    'pressure',
    'rain',
    'temperature',
    'wind',
  ]),
  TileTypeGroup('3rd party weather', <String>[
    'air',
    'alerts',
    'localRadar',
    // FB Changed (20261228): the Open-Meteo forecast sits in label order
    // between Local radar and Radar. This entry is new.
    'openMeteo',
    'radar',
    'satellite',
    'cyclone',
  ]),
  TileTypeGroup('Outer space', <String>[
    'iss',
    'moon',
    // FB Changed (20261225): the Santa tracker tile joins the outer space
    // group, in alphabetical label order before Sun.
    'santa',
    'sun',
  ]),
  TileTypeGroup('Dashboard tools', <String>[
    'clock',
    'status',
    'spacer',
  ]),
];

const Set<String> sourceAdapters = <String>{
  'wms',
  'xyz',
  'image',
  'edr-geotiff',
  'gdacs',
  'nhc',
  'nws',
  'eccc',
  'meteoalarm',
  'openaq',
};

// FB Changed (20261212): added the ECCC and MeteoAlarm alert adapters. Both
// remain data-only names; an unknown adapter is still rejected.

// FB Changed (20261223): one owner for the tile size step and limits, so the
// validator, the loader, the editor and the help use the same numbers. The
// smallest tile stays one cell, as before; half steps go up from there.
const double tileSizeStep = 0.5;
const double tileMinSize = 1.0;
const double tileMaxEditorHeight = 8.0;
const double tileMaxFileHeight = 24.0;

// FB Changed (20261223): a tile grid value must be a finite number in whole or
// half steps, so a layout can use sizes such as 2.5. A whole value from an old
// layout passes too.
bool isGridStep(Object? value) {
  if (value is! num || !value.isFinite) {
    return false;
  }
  // FB Changed (20261223): use the shared size step. The old literal 2 lines
  // are kept, commented, for history.
  // final doubled = value * 2;
  // return doubled == doubled.roundToDouble();
  final units = value / tileSizeStep;
  return units == units.roundToDouble();
}

List<String> validateLayout(Map<String, dynamic> json) {
  final errors = <String>[];
  if (json['schema'] != 'tempest.layout/1') {
    errors.add('schema must be tempest.layout/1');
  }
  if (json['id'] is! String || (json['id'] as String).isEmpty) {
    errors.add('id is missing');
  }
  final grid = json['grid'];
  if (grid is! Map<String, dynamic>) {
    errors.add('grid is missing');
  } else {
    final columns = grid['columns'];
    final rowHeight = grid['rowHeight'];
    if (columns is! int || columns < 1 || columns > 48) {
      errors.add('grid.columns must be 1 to 48');
    }
    if (rowHeight is! num || rowHeight < 24) {
      errors.add('grid.rowHeight must be at least 24');
    }
  }
  final pages = json['pages'];
  if (pages is! List || pages.isEmpty) {
    errors.add('pages must be a non-empty list');
    return errors;
  }
  final seenTileIds = <String>{};
  for (var p = 0; p < pages.length; p++) {
    final page = pages[p];
    if (page is! Map<String, dynamic>) {
      errors.add('page $p is not an object');
      continue;
    }
    final tiles = page['tiles'];
    if (tiles is! List) {
      errors.add('page $p has no tiles list');
      continue;
    }
    for (var t = 0; t < tiles.length; t++) {
      final tile = tiles[t];
      if (tile is! Map<String, dynamic>) {
        errors.add('page $p tile $t is not an object');
        continue;
      }
      final id = tile['id'];
      final type = tile['type'];
      if (id is! String || id.isEmpty) {
        errors.add('page $p tile $t has no id');
      } else if (!seenTileIds.add(id)) {
        errors.add('tile id $id is used twice');
      }
      if (type is! String || !tileTypes.contains(type)) {
        errors.add('tile ${id ?? t} has unknown type $type');
      }
      for (final key in <String>['x', 'y', 'w', 'h']) {
        final value = tile[key];
        // FB Changed (20261223): tile positions and sizes can be half steps
        // now. The old whole-number check is kept, commented, for history.
        // if (value is! int || value < 0) {
        //   errors.add('tile ${id ?? t} field $key must be zero or more');
        // }
        if (!isGridStep(value) || (value is num && value < 0)) {
          errors.add(
            'tile ${id ?? t} field $key must be zero or more, '
            'in steps of 0.5',
          );
        }
      }
      final w = tile['w'];
      final h = tile['h'];
      // FB Changed (20261223): the smallest tile is one cell, as before, and
      // the half step goes up from there. The old whole-number checks and the
      // first 0.5 checks are kept, commented, for history.
      // if (w is int && w < 1) {
      //   errors.add('tile ${id ?? t} width must be at least 1');
      // }
      // if (h is int && h < 1) {
      //   errors.add('tile ${id ?? t} height must be at least 1');
      // }
      // if (w is num && w < 0.5) {
      //   errors.add('tile ${id ?? t} width must be at least 0.5');
      // }
      // if (h is num && h < 0.5) {
      //   errors.add('tile ${id ?? t} height must be at least 0.5');
      // }
      if (w is num && w < tileMinSize) {
        errors.add('tile ${id ?? t} width must be at least 1');
      }
      if (h is num && h < tileMinSize) {
        errors.add('tile ${id ?? t} height must be at least 1');
      }
    }
  }
  return errors;
}

List<String> validateTheme(Map<String, dynamic> json) {
  final errors = <String>[];
  if (json['schema'] != 'tempest.theme/1') {
    errors.add('schema must be tempest.theme/1');
  }
  if (json['id'] is! String || (json['id'] as String).isEmpty) {
    errors.add('id is missing');
  }
  final tokens = json['tokens'];
  if (tokens is! Map<String, dynamic>) {
    errors.add('tokens are missing');
    return errors;
  }
  if (tokens.length > 64) {
    errors.add('too many tokens');
  }
  const colourKeys = <String>{
    'background',
    'surface',
    'surfaceAlt',
    'text',
    'textDim',
    'accent',
    'accentAlt',
    'warning',
    'danger',
    'grid',
  };
  for (final entry in tokens.entries) {
    if (colourKeys.contains(entry.key) || entry.key.endsWith('Color')) {
      final value = entry.value;
      if (value is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
        errors.add('${entry.key} must be a #RRGGBB colour');
      }
    }
  }
  final overrides = json['tiles'];
  if (overrides is Map && overrides.length > 32) {
    errors.add('too many tile overrides');
  }
  return errors;
}

List<String> validateSources(Map<String, dynamic> json) {
  final errors = <String>[];
  if (json['schema'] != 'tempest.sources/1') {
    errors.add('schema must be tempest.sources/1');
  }
  if (json['kind'] is! String) {
    errors.add('kind is missing');
  }
  final sources = json['sources'];
  if (sources is! List) {
    errors.add('sources must be a list');
    return errors;
  }
  for (var i = 0; i < sources.length; i++) {
    final source = sources[i];
    if (source is! Map<String, dynamic>) {
      errors.add('source $i is not an object');
      continue;
    }
    final id = source['id'];
    final adapter = source['adapter'];
    if (id is! String || id.isEmpty) {
      errors.add('source $i has no id');
    }
    if (adapter is! String || !sourceAdapters.contains(adapter)) {
      errors.add('source ${id ?? i} has unknown adapter $adapter');
    }
    if (source['enabled'] == true &&
        source['disabledReason'] is String &&
        (source['disabledReason'] as String).isNotEmpty) {
      errors.add('source ${id ?? i} is enabled but has a disabled reason');
    }
  }
  return errors;
}
