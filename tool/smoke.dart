// Tempest Console
// FB Changed (20261212): created this tool. It calls the real storm and image
// endpoints through the app's own clients, so the network layer is checked
// outside the widget tree. It is not part of the app.

import 'dart:io';

// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/sources/cyclone.dart';
import 'package:tempest_dashboard/data/sources/cyclone.dart';
// import 'package:tempest_console/data/sources/image_source.dart';
import 'package:tempest_dashboard/data/sources/image_source.dart';
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

Future<void> main() async {
  final cyclone = CycloneClient();
  try {
    final gdacs = await cyclone.fetchGdacs();
    stdout.writeln('GDACS storms: ${gdacs.length}');
    for (final storm in gdacs.take(4)) {
      stdout.writeln('  ${storm.name} ${storm.windKph.toStringAsFixed(0)} km/h '
          '${storm.latitude},${storm.longitude} ${storm.alertLevel}');
    }
  } catch (error) {
    stdout.writeln('GDACS failed: $error');
  }
  try {
    final nhc = await cyclone.fetchNhc();
    stdout.writeln('NHC storms: ${nhc.length}');
    for (final storm in nhc.take(4)) {
      stdout.writeln('  ${storm.name} ${storm.windKph.toStringAsFixed(0)} km/h '
          'track=${storm.trackKmz != null}');
      if (storm.trackKmz != null) {
        final track = await cyclone.fetchKmz(storm.trackKmz!);
        stdout.writeln('  track lines: ${track?.lines.length ?? 0}');
      }
    }
  } catch (error) {
    stdout.writeln('NHC failed: $error');
  }

  final images = ImageSourceLoader();
  final now = DateTime.now().toUtc();
  final latest = DateTime.utc(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute - (now.minute % 10),
  ).subtract(const Duration(minutes: 50));

  final gibs = SourceSpec(
    id: 'gibs_goes_east',
    kind: 'satellite',
    name: 'GOES-East GIBS',
    adapter: 'wms',
    enabled: true,
    urlTemplate:
        'https://gibs.earthdata.nasa.gov/wms/epsg4326/best/wms.cgi?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap&LAYERS=GOES-East_ABI_GeoColor&STYLES=&FORMAT=image/png&TRANSPARENT=false&HEIGHT={height}&WIDTH={width}&CRS=EPSG:4326&BBOX={bbox4326}&TIME={time}',
    attribution: 'NASA GIBS',
  );
  try {
    final frame = await images.load(
      source: gibs,
      bounds: const LatLngBounds(south: 25, west: -100, north: 50, east: -65),
      width: 640,
      height: 420,
      time: latest,
    );
    stdout.writeln('GIBS frame: ${frame.bytes.length} bytes at ${frame.time}');
  } catch (error) {
    stdout.writeln('GIBS failed: $error');
  }

  final dwd = SourceSpec(
    id: 'dwd_de',
    kind: 'radar',
    name: 'DWD radar',
    adapter: 'wms',
    enabled: true,
    urlTemplate:
        'https://maps.dwd.de/geoserver/dwd/wms?service=WMS&version=1.1.1&request=GetMap&layers=dwd:Niederschlagsradar&bbox={bbox}&srs=EPSG:4326&width={width}&height={height}&format=image/png&transparent=true',
    attribution: 'DWD',
  );
  try {
    final frame = await images.load(
      source: dwd,
      bounds: const LatLngBounds(south: 47, west: 5, north: 55, east: 15),
      width: 640,
      height: 420,
    );
    stdout.writeln('DWD frame: ${frame.bytes.length} bytes');
  } catch (error) {
    stdout.writeln('DWD failed: $error');
  }

  final align = SourceSpec(
    id: 'eumetview',
    kind: 'satellite',
    name: 'EUMETView',
    adapter: 'wms',
    enabled: true,
    urlTemplate:
        'https://view.eumetsat.int/geoserver/wms?service=WMS&version=1.3.0&request=GetMap&layers=mtg_fd:rgb_geocolour,backgrounds:ne_10m_coastline&bbox={bbox4326}&width={width}&height={height}&crs=EPSG:4326&styles=&format=image/jpeg&time={time}',
    attribution: 'EUMETSAT',
  );
  try {
    final frame = await images.load(
      source: align,
      bounds: const LatLngBounds(south: 35, west: -10, north: 60, east: 30),
      width: 640,
      height: 420,
      time: DateTime.now().toUtc().subtract(const Duration(minutes: 20)),
    );
    stdout.writeln('EUMETView frame: ${frame.bytes.length} bytes');
  } catch (error) {
    stdout.writeln('EUMETView failed: $error');
  }

  images.close();
  cyclone.close();
  exit(0);
}
