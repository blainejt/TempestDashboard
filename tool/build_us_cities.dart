// Tempest Dashboard
// FB Changed (20261221): the city labels were removed from the local radar
// map on request because the list was too small. This tool is kept for
// history per the no-delete rule and is not wired into the app.
// FB Changed (20261221): created this tool. It builds the bundled major city
// reference list (assets/map/us_cities.json) from two official U.S. Census
// Bureau files:
//   - sub-est2025.csv: Vintage 2025 city and town population totals, using
//     the POPESTIMATE2025 column.
//   - 2025_Gaz_place_national.txt: the 2025 national places Gazetteer, which
//     holds the official latitude and longitude for each place.
// The local radar map draws the largest cities in view, so the list keeps the
// 300 most populous incorporated places. Both files are public domain. This
// tool is not part of the app. Run it from the project folder:
//   dart run tool/build_us_cities.dart <sub-est2025.csv> <gazetteer.txt> [out]

import 'dart:convert';
import 'dart:io';

const int cityLimit = 300;

// FB Changed (20261221): a few Census legal names read poorly as map
// references. These common names are used instead; the coordinates and
// population stay the official values.
const Map<String, String> _displayNames = <String, String>{
  'Boise City': 'Boise',
  'Urban Honolulu': 'Honolulu',
  'Nashville-Davidson': 'Nashville',
  'Louisville/Jefferson County': 'Louisville',
  'Macon-Bibb County': 'Macon',
  'Athens-Clarke County': 'Athens',
  'San Buenaventura (Ventura)': 'Ventura',
};

class _Place {
  _Place({
    required this.name,
    required this.state,
    required this.latitude,
    required this.longitude,
    required this.population,
  });

  final String name;
  final String state;
  final double latitude;
  final double longitude;
  final int population;
}

class _CensusPlace {
  _CensusPlace({
    required this.geoid,
    required this.name,
    required this.population,
  });

  final String geoid;
  final String name;
  final int population;
}

class _GazetteerPlace {
  _GazetteerPlace({
    required this.name,
    required this.usps,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String usps;
  final double latitude;
  final double longitude;
}

Future<void> main(List<String> args) async {
  if (args.length < 2 || args.length > 3) {
    stderr.writeln(
      'Usage: dart run tool/build_us_cities.dart '
      '<sub-est2025.csv> <2025_Gaz_place_national.txt> [out.json]',
    );
    exitCode = 64;
    return;
  }
  final outPath = args.length == 3 ? args[2] : 'assets/map/us_cities.json';
  try {
    final populations = await _readPopulations(File(args[0]));
    final places = await _readGazetteer(File(args[1]));
    final rows = <_Place>[];
    var missing = 0;
    for (final item in populations) {
      final place = places[item.geoid];
      if (place == null) {
        missing++;
        continue;
      }
      rows.add(
        _Place(
          name: _label(item.name),
          state: place.usps,
          latitude: place.latitude,
          longitude: place.longitude,
          population: item.population,
        ),
      );
    }
    if (rows.isEmpty) {
      throw const FormatException('No city records were joined');
    }
    rows.sort((a, b) => b.population.compareTo(a.population));
    final top = rows.take(cityLimit).toList(growable: false);
    final payload = <String, Object>{
      'schema': 'tempest.cities/1',
      'vintage': 2025,
      'source':
          'U.S. Census Bureau, Vintage 2025 city and town population totals '
          'and 2025 Gazetteer places',
      'cities': <Map<String, Object>>[
        for (final place in top)
          <String, Object>{
            'name': place.name,
            'state': place.state,
            'lat': double.parse(place.latitude.toStringAsFixed(5)),
            'lon': double.parse(place.longitude.toStringAsFixed(5)),
            'population': place.population,
          },
      ],
    };
    final out = File(outPath);
    await out.parent.create(recursive: true);
    await out.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
      flush: true,
    );
    stdout.writeln(
      'Wrote ${top.length} cities to $outPath '
      '(${rows.length} places joined, $missing without coordinates).',
    );
  } on FileSystemException catch (error) {
    stderr.writeln('File error: ${error.message} (${error.path ?? ''})');
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln('Data error: ${error.message}');
    exitCode = 1;
  } catch (error) {
    stderr.writeln('Build failed: $error');
    exitCode = 1;
  }
}

Future<List<_CensusPlace>> _readPopulations(File file) async {
  // FB Changed (20261221): the Census population file is Latin-1, not UTF-8:
  // a place name such as La Cañada Flintridge holds byte 0xF1. Decode the
  // bytes as Latin-1 so every name stays readable. Drop the UTF-8 BOM first.
  final bytes = await file.readAsBytes();
  final start =
      bytes.length >= 3 &&
          bytes[0] == 0xEF &&
          bytes[1] == 0xBB &&
          bytes[2] == 0xBF
      ? 3
      : 0;
  final lines = const LineSplitter().convert(
    latin1.decode(bytes.sublist(start)),
  );
  if (lines.isEmpty) {
    throw const FormatException('The population file is empty');
  }
  final header = _splitCsv(lines.first)
      .map((name) => name.replaceAll('\uFEFF', '').trim())
      .toList(growable: false);
  final sumlevAt = header.indexOf('SUMLEV');
  final stateAt = header.indexOf('STATE');
  final placeAt = header.indexOf('PLACE');
  final nameAt = header.indexOf('NAME');
  final popAt = header.indexOf('POPESTIMATE2025');
  if (sumlevAt < 0 || stateAt < 0 || placeAt < 0 || nameAt < 0 || popAt < 0) {
    throw const FormatException(
      'The population file does not have the expected columns',
    );
  }
  final needed = <int>[
    sumlevAt,
    stateAt,
    placeAt,
    nameAt,
    popAt,
  ].reduce((a, b) => a > b ? a : b);
  final places = <_CensusPlace>[];
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty) {
      continue;
    }
    final fields = _splitCsv(line);
    if (fields.length <= needed) {
      continue;
    }
    if (fields[sumlevAt].trim() != '162') {
      continue;
    }
    final name = fields[nameAt].trim();
    final state = fields[stateAt].trim().padLeft(2, '0');
    final place = fields[placeAt].trim().padLeft(5, '0');
    final population = int.tryParse(fields[popAt].trim()) ?? 0;
    if (name.isEmpty || population <= 0) {
      continue;
    }
    places.add(
      _CensusPlace(geoid: '$state$place', name: name, population: population),
    );
  }
  return places;
}

Future<Map<String, _GazetteerPlace>> _readGazetteer(File file) async {
  // FB Changed (20261221): the Gazetteer file is UTF-8. A damaged byte is
  // replaced instead of stopping the whole build.
  final lines = const LineSplitter().convert(
    utf8.decode(await file.readAsBytes(), allowMalformed: true),
  );
  if (lines.isEmpty) {
    throw const FormatException('The Gazetteer file is empty');
  }
  final header = lines.first
      .replaceAll('\uFEFF', '')
      .split('|')
      .map((name) => name.trim())
      .toList(growable: false);
  final geoidAt = header.indexOf('GEOID');
  final uspsAt = header.indexOf('USPS');
  final nameAt = header.indexOf('NAME');
  final latAt = header.indexOf('INTPTLAT');
  final lonAt = header.indexOf('INTPTLONG');
  if (geoidAt < 0 || uspsAt < 0 || nameAt < 0 || latAt < 0 || lonAt < 0) {
    throw const FormatException(
      'The Gazetteer file does not have the expected columns',
    );
  }
  final places = <String, _GazetteerPlace>{};
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty) {
      continue;
    }
    final fields = line.split('|');
    if (fields.length <= latAt || fields.length <= lonAt) {
      continue;
    }
    final geoid = fields[geoidAt].trim();
    final usps = fields[uspsAt].trim();
    final name = fields[nameAt].trim();
    final latitude = double.tryParse(fields[latAt].trim());
    final longitude = double.tryParse(fields[lonAt].trim());
    if (geoid.isEmpty ||
        usps.isEmpty ||
        name.isEmpty ||
        latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      continue;
    }
    places[geoid] = _GazetteerPlace(
      name: name,
      usps: usps,
      latitude: latitude,
      longitude: longitude,
    );
  }
  if (places.isEmpty) {
    throw const FormatException('The Gazetteer file has no places');
  }
  return places;
}

// FB Changed (20261221): turns the Census place name into a map label. The
// Census name ends with the legal or statistical area description; the label
// drops that ending, so "Oklahoma City city" becomes "Oklahoma City". The
// balance suffix of a consolidated city is dropped first, so "Indianapolis
// city (balance)" becomes "Indianapolis". The official base name stays.
String _label(String rawName) {
  var name = rawName.trim();
  if (name.isEmpty) {
    return name;
  }
  final lowerInput = name.toLowerCase();
  if (lowerInput.endsWith(' (balance)')) {
    name = name.substring(0, name.length - ' (balance)'.length).trim();
  }
  const suffixes = <String>[
    ' consolidated government',
    ' metropolitan government',
    ' unified government',
    ' metro government',
    ' city and borough',
    ' consolidated city',
    ' urban county',
    ' municipality',
    ' cdp',
    ' city',
    ' town',
    ' village',
    ' borough',
  ];
  final lower = name.toLowerCase();
  for (final suffix in suffixes) {
    if (lower.endsWith(suffix)) {
      name = name.substring(0, name.length - suffix.length).trim();
      break;
    }
  }
  // FB Changed (20261221): use the common map reference name when one is
  // listed above.
  return _displayNames[name] ?? name;
}

// FB Changed (20261221): reads one CSV line, including fields in double quotes
// that hold commas, as the Census population file has for a few names.
List<String> _splitCsv(String line) {
  final fields = <String>[];
  final buffer = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        buffer.write(char);
      }
    } else if (char == '"') {
      inQuotes = true;
    } else if (char == ',') {
      fields.add(buffer.toString());
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  fields.add(buffer.toString());
  return fields;
}
