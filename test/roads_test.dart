// Tempest Console
// FB Changed (20261213): tests for the US Census major road overlay. They
// check the official host, the placeholder order and the road layer choice.
// No network call is made.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
// import 'package:tempest_console/data/sources/roads.dart';
import 'package:tempest_dashboard/data/sources/roads.dart';
// import 'package:tempest_console/data/sources/wms.dart';
import 'package:tempest_dashboard/data/sources/wms.dart';

void main() {
  test('the road source uses the official Census export service', () {
    final source = censusRoadsSourceFor(
      const LatLngBounds(south: 32.5, west: -100.5, north: 38.0, east: -94.1),
    );
    expect(source.adapter, 'wms');
    expect(source.urlTemplate, startsWith('https://tigerweb.geo.census.gov/'));
    expect(source.urlTemplate, contains('Transportation/MapServer/export'));
    expect(source.urlTemplate, contains('layers=show:0,2'));
    expect(source.urlTemplate, contains('transparent=true'));
    expect(source.urlTemplate, contains('format=png32'));
    expect(source.attribution, contains('Census'));
    expect(source.licence, 'Public domain');
    expect(source.refreshSeconds, 86400);
  });

  test('the road box is west, south, east, north for the Census call', () {
    const bounds = LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    final url = WmsUrl.build(
      template: censusRoadsSourceFor(bounds).urlTemplate,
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
