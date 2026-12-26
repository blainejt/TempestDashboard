// Tempest Dashboard
// FB Changed (20261226): tests for the weather station brand and model list
// and the saved account record.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/weather_station_source.dart';

void main() {
  test('the WeatherFlow brand lists Tempest Home and Tempest One', () {
    final home = weatherStationModelFor('weatherflow', 'tempest_home');
    final one = weatherStationModelFor('weatherflow', 'tempest_one');
    expect(home, isNotNull);
    expect(one, isNotNull);
    expect(home!.modelLabel, 'Tempest Home');
    expect(one!.modelLabel, 'Tempest One');
    expect(home.credentials.map((c) => c.id), <String>['token']);
    expect(one.credentials.map((c) => c.id), <String>['token']);
    expect(home.credentials.first.label, 'WeatherFlow token');
    expect(one.credentials.first.label, 'TempestOne API key');
    expect(home.credentials.first.secret, isTrue);
    expect(one.credentials.first.secret, isTrue);
  });

  test('an unknown brand or model returns null', () {
    expect(weatherStationModelFor('weatherflow', 'unknown'), isNull);
    expect(weatherStationModelFor('weatherflow', 'tempest'), isNull);
    expect(weatherStationModelFor('ambient', 'unknown'), isNull);
  });

  test('source ids reject paths and other bad file names', () {
    expect(isValidStationSourceId('wf-1'), isTrue);
    expect(isValidStationSourceId('wf_1'), isTrue);
    expect(isValidStationSourceId('../x'), isFalse);
    expect(isValidStationSourceId(''), isFalse);
    expect(isValidStationSourceId('WF-1'), isFalse);
    expect(isValidStationSourceId('a/b'), isFalse);
    expect(isValidCredentialFieldId('token'), isTrue);
    expect(isValidCredentialFieldId('api_key2'), isTrue);
    expect(isValidCredentialFieldId('../token'), isFalse);
    expect(isValidCredentialFieldId(''), isFalse);
  });

  test('a source survives a JSON round trip', () {
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    final copy = WeatherStationSource.fromJson(source.toJson());
    expect(copy, isNotNull);
    expect(copy!.id, 'wf-1');
    expect(copy.brand, 'weatherflow');
    expect(copy.model, 'tempest_home');
    expect(copy.label, 'Home');
    expect(source.copyWith(label: 'Cabin').label, 'Cabin');
    expect(source.copyWith().label, 'Home');
    expect(source.toJson().containsKey('token'), isFalse);
  });

  test('a bad source entry is refused', () {
    expect(WeatherStationSource.fromJson('nope'), isNull);
    expect(
      WeatherStationSource.fromJson(<String, dynamic>{
        'id': '../wf',
        'brand': 'weatherflow',
        'model': 'tempest_home',
        'label': 'Home',
      }),
      isNull,
    );
    expect(
      WeatherStationSource.fromJson(<String, dynamic>{
        'id': 'wf-1',
        'brand': 'weatherflow',
        'model': 'tempest',
        'label': 'Home',
      }),
      isNull,
    );
    expect(
      WeatherStationSource.fromJson(<String, dynamic>{
        'id': 'wf-1',
        'brand': 'weatherflow',
        'model': 'tempest_home',
        'label': '   ',
      }),
      isNull,
    );
  });

  test('the exception shows its plain message', () {
    const error = WeatherStationSourceException('Could not add the station.');
    expect(error.toString(), 'Could not add the station.');
  });
}
