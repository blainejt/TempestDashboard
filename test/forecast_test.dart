// Tempest Console
// FB Changed (20261213): added this test. It pins the new optional daily sun
// fields and the current sky block that the solar and rain tiles read.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';

void main() {
  test('daily sun fields and the current sky are parsed', () {
    final forecast = Forecast.fromJson(<String, dynamic>{
      'current_conditions': <String, dynamic>{
        'icon': 'partly-cloudy-night',
        'conditions': 'Partly Cloudy',
        'uv': 0,
        'solar_radiation': 0,
        // FB Changed (20261213): yesterday's rain comes from the documented
        // current conditions field.
        'precip_accum_local_yesterday': 4.2,
        // FB Changed (20261214): the measured daily total and its flag.
        'precip_accum_local_day': 0.32,
        'is_precip_local_day_rain_check': false,
        'precip_minutes_local_day': 88,
        // FB Changed (20261214): the current lightning block.
        'lightning_strike_count_last_1hr': 2,
        'lightning_strike_count_last_3hr': 5,
        'lightning_strike_last_distance': 7,
        'lightning_strike_last_epoch': 1797000000,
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
    // FB Changed (20261213): yesterday's total is read, and a missing value
    // stays null instead of zero.
    expect(forecast.current!.yesterdayRain, 4.2);
    // FB Changed (20261214): the measured daily total is read with its flag
    // and rain minutes.
    expect(forecast.current!.precipToday, 0.32);
    expect(forecast.current!.precipTodayIsRainCheck, isFalse);
    expect(forecast.current!.precipMinutesToday, 88);
    // FB Changed (20261214): the lightning fallback values are read.
    expect(forecast.current!.lightningLast1h, 2);
    expect(forecast.current!.lightningLast3h, 5);
    expect(forecast.current!.lightningLastDistance, 7);
    expect(forecast.current!.lightningLastTime, isNotNull);
  });

  // FB Changed (20261213): an old payload without yesterday's rain must not
  // show a false zero.
  test('a missing yesterday rain stays null', () {
    final forecast = Forecast.fromJson(<String, dynamic>{
      'current_conditions': <String, dynamic>{'icon': 'clear-day'},
      'forecast': <String, dynamic>{
        'daily': <dynamic>[],
        'hourly': <dynamic>[],
      },
    });
    expect(forecast.current, isNotNull);
    expect(forecast.current!.yesterdayRain, isNull);
    // FB Changed (20261214): a missing daily total also stays null.
    expect(forecast.current!.precipToday, isNull);
    expect(forecast.current!.precipTodayIsRainCheck, isFalse);
  });

  // FB Changed (20261214): yesterday's Rain Check flag is separate from
  // today's, so a corrected yesterday cannot pass as measured.
  test('a rain check yesterday total is marked', () {
    final forecast = Forecast.fromJson(<String, dynamic>{
      'current_conditions': <String, dynamic>{
        'precip_accum_local_yesterday': 4.2,
        'is_precip_local_yesterday_rain_check': true,
      },
      'forecast': <String, dynamic>{
        'daily': <dynamic>[],
        'hourly': <dynamic>[],
      },
    });
    expect(forecast.current!.yesterdayRain, 4.2);
    expect(forecast.current!.precipYesterdayIsRainCheck, isTrue);
  });

  // FB Changed (20261214): a Rain Check value is marked, so the tile can keep
  // it out of the measured total.
  test('a rain check daily total is marked', () {
    final forecast = Forecast.fromJson(<String, dynamic>{
      'current_conditions': <String, dynamic>{
        'precip_accum_local_day': 8.1,
        'is_precip_local_day_rain_check': true,
      },
      'forecast': <String, dynamic>{
        'daily': <dynamic>[],
        'hourly': <dynamic>[],
      },
    });
    expect(forecast.current!.precipToday, 8.1);
    expect(forecast.current!.precipTodayIsRainCheck, isTrue);
  });

  // FB Changed (20261231): the daily precipitation type is read, and the
  // documented hourly wind and rain values fill the daily wind speed, wind
  // direction and rain total when the daily row has none. This test is new.
  test('daily precipitation type and hourly wind fill the forecast day', () {
    const start = 1797000000;
    final forecast = Forecast.fromJson(<String, dynamic>{
      'forecast': <String, dynamic>{
        'daily': <dynamic>[
          <String, dynamic>{
            'day_start_local': start,
            'air_temp_low': 2.0,
            'air_temp_high': 10.0,
            'icon': 'rainy',
            'precip_probability': 60,
            'precip_type': 'sleet',
            'conditions': 'Rain Likely',
          },
        ],
        'hourly': <dynamic>[
          <String, dynamic>{
            'time': start,
            'air_temperature': 5.0,
            'icon': 'rainy',
            'precip_probability': 60,
            'wind_avg': 2.0,
            'wind_direction': 180.0,
            'precip': 1.0,
          },
          <String, dynamic>{
            'time': start + 3600,
            'air_temperature': 6.0,
            'icon': 'rainy',
            'precip_probability': 70,
            'wind_avg': 4.0,
            'wind_direction': 180.0,
            'precip': 2.0,
          },
        ],
      },
    });
    final day = forecast.days.single;
    expect(day.precipType, 'sleet');
    expect(day.windAvg, closeTo(3.0, 0.0001));
    expect(day.windDirectionDeg, closeTo(180.0, 0.0001));
    expect(day.precipMm, closeTo(3.0, 0.0001));
    // FB Changed (20261231): hourly values make the wind and rain known. These
    // lines are new.
    expect(day.windKnown, isTrue);
    expect(day.precipKnown, isTrue);
  });

  // FB Changed (20261231): the last forecast day matches its hourly rows by the
  // documented local day, so a 25 hour fall back day keeps its last hour and a
  // 23 hour spring forward day leaves out the next day's first hour. This test
  // is new.
  test('the last forecast day keeps its own hours on a DST change day', () {
    const dayOne = 1797000000;
    const dayTwo = dayOne + 86400;
    Map<String, dynamic> forecastFor({
      required int lastDayHours,
      required int nextDayHours,
    }) {
      final hourly = <Map<String, dynamic>>[
        <String, dynamic>{
          'time': dayOne,
          'local_day': 1,
          'wind_avg': 4.0,
          'wind_direction': 180.0,
          'precip': 1.0,
        },
        for (var i = 0; i < lastDayHours; i++)
          <String, dynamic>{
            'time': dayTwo + i * 3600,
            'local_day': 2,
            'wind_avg': 2.0 + i,
            'wind_direction': 180.0,
            'precip': 1.0,
          },
        for (var i = 0; i < nextDayHours; i++)
          <String, dynamic>{
            'time': dayTwo + (lastDayHours + i) * 3600,
            'local_day': 3,
            'wind_avg': 100.0,
            'wind_direction': 180.0,
            'precip': 100.0,
          },
      ];
      return <String, dynamic>{
        'forecast': <String, dynamic>{
          'daily': <dynamic>[
            <String, dynamic>{
              'day_start_local': dayOne,
              'day_num': 1,
              'air_temp_low': 1.0,
              'air_temp_high': 5.0,
              'icon': 'rainy',
              'precip_probability': 50,
              'precip': 10.0,
              'wind_avg': 10.0,
              'conditions': 'Rain',
            },
            <String, dynamic>{
              'day_start_local': dayTwo,
              'day_num': 2,
              'air_temp_low': 1.0,
              'air_temp_high': 5.0,
              'icon': 'rainy',
              'precip_probability': 50,
              'conditions': 'Rain',
            },
          ],
          'hourly': hourly,
        },
      };
    }

    final fallBack = Forecast.fromJson(
      forecastFor(lastDayHours: 25, nextDayHours: 2),
    );
    final fallDay = fallBack.days[1];
    // FB Changed (20261231): the local day number is grouped away, so the tile
    // results do not carry it. The old assertion is kept, commented, for
    // history.
    // expect(fallDay.localDay, 2);
    expect(fallDay.windAvg, closeTo(14.0, 0.0001));
    expect(fallDay.precipMm, closeTo(25.0, 0.0001));
    expect(fallDay.windDirectionDeg, closeTo(180.0, 0.0001));

    final springForward = Forecast.fromJson(
      forecastFor(lastDayHours: 23, nextDayHours: 2),
    );
    final springDay = springForward.days[1];
    expect(springDay.windAvg, closeTo(13.0, 0.0001));
    expect(springDay.precipMm, closeTo(23.0, 0.0001));

    // FB Changed (20261231): when the hourly rows have no local day field, the
    // last day keeps the old 24 hour window even if the daily row has day_num.
    // These lines are new.
    final noHourDays = forecastFor(lastDayHours: 25, nextDayHours: 2);
    final noHourForecast = noHourDays['forecast'] as Map<String, dynamic>;
    final noHourRows = noHourForecast['hourly'] as List<dynamic>;
    for (final row in noHourRows) {
      (row as Map<String, dynamic>).remove('local_day');
    }
    final windowDay = Forecast.fromJson(noHourDays).days[1];
    // 24 hourly rows with speeds 2 to 25 give a mean of 13.5.
    expect(windowDay.windAvg, closeTo(13.5, 0.0001));
    expect(windowDay.precipMm, closeTo(24.0, 0.0001));
  });

  // FB Changed (20261231): a daily row without wind or rain data and no hourly
  // rows keeps both values unknown, so the forecast tile shows a dash instead
  // of a false calm or dry reading. This test is new.
  test('a forecast day with no wind or rain data marks them unknown', () {
    const start = 1797000000;
    final forecast = Forecast.fromJson(<String, dynamic>{
      'forecast': <String, dynamic>{
        'daily': <dynamic>[
          <String, dynamic>{
            'day_start_local': start,
            'air_temp_low': 2.0,
            'air_temp_high': 10.0,
            'icon': 'clear-day',
            'precip_probability': 0,
            'conditions': 'Clear',
          },
        ],
        'hourly': <dynamic>[],
      },
    });
    final day = forecast.days.single;
    expect(day.windKnown, isFalse);
    expect(day.precipKnown, isFalse);
  });
}
