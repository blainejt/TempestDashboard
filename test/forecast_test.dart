// Tempest Console
// FB Changed (20261213): added this test. It pins the new optional daily sun
// fields and the current sky block that the solar and rain tiles read.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/data/weatherflow/models.dart';

void main() {
  test('daily sun fields and the current sky are parsed', () {
    final forecast = Forecast.fromJson(<String, dynamic>{
      'current_conditions': <String, dynamic>{
        'icon': 'partly-cloudy-night',
        'conditions': 'Partly Cloudy',
        'uv': 0,
        'solar_radiation': 0,
      },
      'forecast': <String, dynamic>{
        'daily': <dynamic>[
          <String, dynamic>{
            'day_start_local': 1797000000,
            'air_temp_low': 2.0,
            'air_temp_high': 10.0,
            'icon': 'rainy',
            'precip_probability': 60,
            'precip': 5.0,
            'wind_avg': 3.0,
            'sunrise': 1797082238,
            'sunset': 1797117418,
            'uv': 2.1,
            'solar_radiation': 150.0,
            'cloud_cover': 80.0,
            'conditions': 'Rain',
          },
        ],
        'hourly': <dynamic>[],
      },
    });

    final day = forecast.days.single;
    expect(day.sunrise, isNotNull);
    expect(day.sunset, isNotNull);
    expect(day.sunrise!.isBefore(day.sunset!), isTrue);
    expect(day.uv, 2.1);
    expect(day.solarRadiation, 150.0);
    expect(day.cloudCover, 80.0);
    expect(day.conditions, 'Rain');
    expect(forecast.current, isNotNull);
    expect(forecast.current!.icon, 'partly-cloudy-night');
    expect(forecast.current!.conditions, 'Partly Cloudy');
  });
}
