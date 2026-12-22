// Tempest Dashboard
// FB Changed (20261221): tests for the US Census county line overlay. They
// check the official host, the current map service, the layer, the
// placeholder order and the box order. No network call is made.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/data/sources/counties.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/wms.dart';

void main() {
  test('the county source uses the official Census current map service', () {
    const bounds = LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    final source = censusCountiesSourceFor(bounds);
    expect(source.adapter, 'wms');
    expect(source.kind, 'map');
    expect(source.id, 'census_county_lines');
    expect(source.urlTemplate, startsWith('https://tigerweb.geo.census.gov/'));
    expect(source.urlTemplate, contains('tigerWMS_Current/MapServer/export'));
    expect(source.urlTemplate, contains('layers=show:82'));
    expect(source.urlTemplate, contains('transparent=true'));
    expect(source.urlTemplate, contains('format=png32'));
    expect(source.attribution, contains('Census'));
    expect(source.licence, 'Public domain');
    expect(source.refreshSeconds, 86400);
  });

  test('the county box is west, south, east, north for the Census call', () {
    const bounds = LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    final url = WmsUrl.build(
      template: censusCountiesSourceFor(bounds).urlTemplate,
      bounds: bounds,
      width: 900,
      height: 700,
    );
    expect(url, contains('bbox=-100.5000,32.5000,-94.1000,38.0000'));
    expect(url, contains('size=900,700'));
    expect(url, contains('bboxSR=4326'));
    expect(url, contains('imageSR=4326'));
    expect(url, isNot(contains('{bbox}')));
    expect(url, isNot(contains('{width}')));
  });
}
