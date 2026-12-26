// Tempest Dashboard
// FB Changed (20261226): tests for saved named locations and coordinate checks.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/saved_location.dart';

void main() {
  test('a saved location keeps its name and point', () {
    const home = SavedLocation(
      id: 'loc-1',
      name: 'Home',
      latitude: 40,
      longitude: -89,
    );
    final copy = SavedLocation.fromJson(home.toJson());
    expect(copy, isNotNull);
    expect(copy!.id, 'loc-1');
    expect(copy.name, 'Home');
    expect(copy.latitude, 40);
    expect(copy.longitude, -89);
  });

  test('names are 1 to 40 chars and unique ignoring case', () {
    const home = SavedLocation(
      id: 'loc-1',
      name: 'Home',
      latitude: 40,
      longitude: -89,
    );
    expect(savedLocationNameError('', const <SavedLocation>[]), isNotNull);
    expect(savedLocationNameError('   ', const <SavedLocation>[]), isNotNull);
    expect(savedLocationNameError('Home', <SavedLocation>[home]), isNotNull);
    expect(
      savedLocationNameError('HOME', <SavedLocation>[home]),
      isNotNull,
    );
    expect(
      savedLocationNameError('Home', <SavedLocation>[home], ignoreId: 'loc-1'),
      isNull,
    );
    expect(savedLocationNameError('Cabin', <SavedLocation>[home]), isNull);
    expect(
      savedLocationNameError('x' * 41, const <SavedLocation>[]),
      isNotNull,
    );
  });

  test('out of range coordinates are rejected', () {
    expect(isValidLatitude(90), isTrue);
    expect(isValidLatitude(-90), isTrue);
    expect(isValidLatitude(90.1), isFalse);
    expect(isValidLatitude(double.nan), isFalse);
    expect(isValidLongitude(180), isTrue);
    expect(isValidLongitude(-180), isTrue);
    expect(isValidLongitude(-180.1), isFalse);
    expect(isValidLongitude(double.infinity), isFalse);
  });

  test('a bad saved location entry is refused', () {
    expect(SavedLocation.fromJson('nope'), isNull);
    expect(
      SavedLocation.fromJson(<String, dynamic>{
        'id': '../loc',
        'name': 'Home',
        'latitude': 40,
        'longitude': -89,
      }),
      isNull,
    );
    expect(
      SavedLocation.fromJson(<String, dynamic>{
        'id': 'loc-1',
        'name': '',
        'latitude': 40,
        'longitude': -89,
      }),
      isNull,
    );
    expect(
      SavedLocation.fromJson(<String, dynamic>{
        'id': 'loc-1',
        'name': 'Home',
        'latitude': 200,
        'longitude': -89,
      }),
      isNull,
    );
    expect(
      SavedLocation.fromJson(<String, dynamic>{
        'id': 'loc-1',
        'name': 'Home',
        'latitude': '40',
        'longitude': -89,
      }),
      isNull,
    );
  });
}
