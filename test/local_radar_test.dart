// Tempest Console
// FB Changed (20261213): tests for the local radar tile. They check the
// official NWS station list, the nearest-station choice, the super-resolution
// WMS layer, the RIDGE fallback and the regional fallback. No network call is
// made.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/sources/nws_radar.dart';
import 'package:tempest_dashboard/data/sources/nws_radar.dart';
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

void main() {
  test('the NWS GeoJSON parser reads stations and skips bad rows', () {
    final sites = radarSitesFromGeoJson(<String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <dynamic>[-97.2778, 35.3331],
          },
          'properties': <String, dynamic>{
            'id': 'KTLX',
            'name': 'Oklahoma City',
            'stationType': 'WSR-88D',
          },
        },
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <dynamic>[-98.9772, 34.3622],
          },
          'properties': <String, dynamic>{
            'id': 'KFDR',
            'name': 'Frederick',
            'stationType': 'WSR-88D',
          },
        },
        // A TDWR terminal has no RIDGE loop and must not win.
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <dynamic>[-97.0, 35.0],
          },
          'properties': <String, dynamic>{
            'id': 'KTEST',
            'name': 'Test TDWR',
            'stationType': 'TDWR',
          },
        },
        // A broken position is skipped, not fatal.
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <dynamic>[-97.0],
          },
          'properties': <String, dynamic>{'id': 'KBAD'},
        },
      ],
    });
    expect(sites.map((site) => site.id), <String>['KTLX', 'KFDR']);
  });

  test('the nearest station wins for the owner station', () {
    const point = LatLng(35.66586, -97.50613);
    const sites = <RadarSite>[
      RadarSite(
        id: 'KFDR',
        name: 'Frederick',
        latitude: 34.3622,
        longitude: -98.9772,
      ),
      RadarSite(
        id: 'KTLX',
        name: 'Oklahoma City',
        latitude: 35.3331,
        longitude: -97.2778,
      ),
    ];
    expect(nearestRadarSite(sites, point)?.id, 'KTLX');
  });

  test('the super-resolution source uses the official NWS WMS layer', () {
    const point = LatLng(35.66586, -97.50613);
    final source = superResolutionRadarSourceFor(
      const RadarSite(
        id: 'KTLX',
        name: 'Oklahoma City',
        latitude: 35.3331,
        longitude: -97.2778,
      ),
      point,
    );
    expect(source.adapter, 'wms');
    expect(
      source.urlTemplate,
      contains('https://opengeo.ncep.noaa.gov/geoserver/ktlx/ows'),
    );
    expect(source.urlTemplate, contains('layers=ktlx_sr_bref'));
    expect(source.urlTemplate, contains('time={time}'));
    expect(source.urlTemplate, contains('transparent=true'));
    expect(source.frames, greaterThan(1));
    expect(source.frameStepMinutes, 4);
    expect(source.options['latencyMinutes'], 2);
    expect(source.attribution, contains('SR_BREF'));
    expect(source.bounds, isNotNull);
    expect(source.bounds!.contains(point), isTrue);
  });

  test('the state line overlay is the official NWS boundary layer', () {
    final source = nwsStateBoundarySource();
    expect(source.adapter, 'wms');
    expect(source.urlTemplate, contains('layers=nws:state_boundary'));
    expect(source.urlTemplate, contains('styles=boundary_src'));
    expect(source.urlTemplate, contains('transparent=true'));
  });

  test('a RIDGE loop source is official and remains the fallback', () {
    final source = ridgeSourceFor(
      const RadarSite(
        id: 'KTLX',
        name: 'Oklahoma City',
        latitude: 35.3331,
        longitude: -97.2778,
      ),
    );
    expect(
      source.urlTemplate,
      'https://radar.weather.gov/ridge/standard/KTLX_loop.gif',
    );
    expect(source.adapter, 'image');
    expect(source.attribution, 'NOAA/NWS KTLX');
    expect(source.bounds, isNotNull);
    expect(
      source.bounds!.contains(const LatLng(35.66586, -97.50613)),
      isTrue,
    );
  });

  test('the smallest regional source is the fallback', () {
    SourceSpec source(String id, LatLngBounds bounds) => SourceSpec(
      id: id,
      kind: 'radar',
      name: id,
      adapter: 'image',
      enabled: true,
      bounds: bounds,
      urlTemplate: 'https://example.test/$id.gif',
    );
    final conus = source(
      'noaa_conus_loop',
      const LatLngBounds(south: 20, west: -130, north: 55, east: -60),
    );
    final local = source(
      'noaa_ktlx_loop',
      const LatLngBounds(south: 32.5, west: -101.5, north: 38.5, east: -93.5),
    );
    final found = smallestLocalRadarSource(
      <SourceSpec>[conus, local],
      const LatLng(35.66586, -97.50613),
    );
    expect(found?.id, 'noaa_ktlx_loop');
  });

  test('no covering source gives no local radar', () {
    final found = smallestLocalRadarSource(
      const <SourceSpec>[],
      const LatLng(35.66586, -97.50613),
    );
    expect(found, isNull);
  });
}
