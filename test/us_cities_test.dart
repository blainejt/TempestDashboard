// Tempest Dashboard
// FB Changed (20261221): the city labels were removed from the local radar
// map on request because the list was too small. This test is kept for
// history per the no-delete rule and no longer guards app behavior.
// FB Changed (20261221): tests for the bundled major city list and the label
// layout on the local radar map. They check the Census asset, bad row
// skipping, the largest-city order, edge placement and the skip of
// overlapping labels. No network call is made.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/data/map/us_cities.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

const LatLngBounds _box = LatLngBounds(
  south: 30,
  west: -105,
  north: 45,
  east: -90,
);

double _fixedWidth(String text, double fontSize) => text.length * 6.0;

CityReference _city(
  String name,
  double latitude,
  double longitude,
  int population,
) {
  return CityReference(
    name: name,
    state: 'OK',
    latitude: latitude,
    longitude: longitude,
    population: population,
  );
}

void main() {
  test('the bundled city asset has 300 valid Census cities in order', () {
    final text = File(usCitiesAssetPath).readAsStringSync();
    final decoded = jsonDecode(text) as Map<String, dynamic>;
    expect(decoded['schema'], 'tempest.cities/1');
    expect(decoded['vintage'], 2025);
    final cities = parseUsCities(text);
    expect(cities, hasLength(300));
    expect(cities.first.name, 'New York');
    expect(cities.first.state, 'NY');
    expect(cities.first.population, greaterThan(cities.last.population));
    for (var i = 0; i < cities.length; i++) {
      final city = cities[i];
      expect(city.name, isNotEmpty);
      expect(city.state, hasLength(2));
      expect(city.latitude, inInclusiveRange(-90, 90));
      expect(city.longitude, inInclusiveRange(-180, 180));
      if (i > 0) {
        expect(cities[i - 1].population, greaterThanOrEqualTo(city.population));
      }
    }
    // The Census area description is not part of the reference label.
    expect(cities.any((city) => city.name == 'Oklahoma City'), isTrue);
    expect(cities.any((city) => city.name.endsWith(' city')), isFalse);
    // Common map reference names replace long Census legal names.
    expect(cities.any((city) => city.name == 'Nashville'), isTrue);
    expect(cities.any((city) => city.name == 'Louisville'), isTrue);
    expect(cities.any((city) => city.name == 'Honolulu'), isTrue);
    expect(cities.any((city) => city.name == 'Boise'), isTrue);
  });

  test('the parse skips bad rows and orders by population', () {
    final cities = parseUsCities(
      jsonEncode(<String, dynamic>{
        'schema': 'tempest.cities/1',
        'cities': <dynamic>[
          <String, dynamic>{
            'name': 'Small Town',
            'state': 'OK',
            'lat': 35.0,
            'lon': -97.0,
            'population': 1000,
          },
          <String, dynamic>{
            'name': '',
            'state': 'OK',
            'lat': 35.0,
            'lon': -97.0,
            'population': 2000,
          },
          <String, dynamic>{
            'name': 'Bad Lat',
            'state': 'OK',
            'lat': 95.0,
            'lon': -97.0,
            'population': 3000,
          },
          <String, dynamic>{
            'name': 'Big City',
            'state': 'TX',
            'lat': 32.0,
            'lon': -98.0,
            'population': 500000,
          },
          'not a map',
        ],
      }),
    );
    expect(cities.map((city) => city.name).toList(), <String>[
      'Big City',
      'Small Town',
    ]);
  });

  test('a broken city file gives an empty list', () {
    expect(parseUsCities('not json'), isEmpty);
    expect(parseUsCities('[]'), isEmpty);
    expect(parseUsCities('{"cities": 5}'), isEmpty);
  });

  test('the layout keeps only the largest cities in view', () {
    final labels = layoutCityLabels(
      cities: <CityReference>[
        _city('Alpha', 37.5, -97.5, 500),
        _city('Outside', 50.0, -97.5, 900),
        _city('Beta', 36.0, -96.0, 400),
        _city('Gamma', 33.0, -103.0, 300),
      ],
      bounds: _box,
      width: 600,
      height: 600,
      maxLabels: 2,
      measureWidth: _fixedWidth,
    );
    expect(labels.map((label) => label.city.name).toList(), <String>[
      'Alpha',
      'Beta',
    ]);
    // The dot of Alpha sits at the centre of the box.
    expect(labels.first.x, closeTo(300, 0.01));
    expect(labels.first.y, closeTo(300, 0.01));
    expect(labels.first.labelLeft, greaterThan(labels.first.x));
  });

  test('a label that overlaps a placed city is skipped', () {
    final labels = layoutCityLabels(
      cities: <CityReference>[
        _city('Big City', 37.5, -97.5, 500000),
        _city('Small Town', 37.5, -97.5, 100000),
      ],
      bounds: _box,
      width: 600,
      height: 600,
      measureWidth: _fixedWidth,
    );
    expect(labels.map((label) => label.city.name).toList(), <String>[
      'Big City',
    ]);
  });

  test('a city near the right edge puts its name to the left', () {
    final labels = layoutCityLabels(
      cities: <CityReference>[_city('Edge City', 37.5, -90.2, 500000)],
      bounds: _box,
      width: 600,
      height: 600,
      measureWidth: _fixedWidth,
    );
    expect(labels, hasLength(1));
    final label = labels.first;
    expect(label.x, greaterThan(580));
    expect(label.labelLeft + label.labelWidth, lessThan(label.x));
    expect(label.labelLeft, greaterThanOrEqualTo(2));
    expect(label.labelLeft + label.labelWidth, lessThanOrEqualTo(598));
  });

  test('a city near the top edge keeps its label inside the box', () {
    final labels = layoutCityLabels(
      cities: <CityReference>[_city('Top City', 44.9, -97.5, 500000)],
      bounds: _box,
      width: 600,
      height: 600,
      measureWidth: _fixedWidth,
    );
    expect(labels, hasLength(1));
    expect(labels.first.y, lessThan(10));
    expect(labels.first.labelTop, greaterThanOrEqualTo(2));
    expect(
      labels.first.labelTop + labels.first.labelHeight,
      lessThanOrEqualTo(598),
    );
  });

  test('a label that cannot fit, or a box too small, gives no label', () {
    expect(
      layoutCityLabels(
        cities: <CityReference>[
          _city('A Very Long City Name That Cannot Fit', 37.5, -97.5, 500000),
        ],
        bounds: _box,
        width: 100,
        height: 100,
        measureWidth: _fixedWidth,
      ),
      isEmpty,
    );
    expect(
      layoutCityLabels(
        cities: <CityReference>[_city('Alpha', 37.5, -97.5, 500)],
        bounds: _box,
        width: 0,
        height: 600,
        measureWidth: _fixedWidth,
      ),
      isEmpty,
    );
    expect(
      layoutCityLabels(
        cities: <CityReference>[_city('Alpha', 37.5, -97.5, 500)],
        bounds: _box,
        width: 600,
        height: 600,
        maxLabels: 0,
        measureWidth: _fixedWidth,
      ),
      isEmpty,
    );
    expect(
      layoutCityLabels(
        cities: const <CityReference>[],
        bounds: _box,
        width: 600,
        height: 600,
        measureWidth: _fixedWidth,
      ),
      isEmpty,
    );
  });
}
