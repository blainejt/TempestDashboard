// Tempest Console
// FB Changed (20261212): added this test. It pins the documented obs_st index
// order, the nullable Rain Check fields and the report interval default.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';

void main() {
  List<dynamic> sample() => <dynamic>[
    1700000000, // 0 time
    1.0, // 1 wind lull
    2.0, // 2 wind average
    3.0, // 3 wind gust
    180.0, // 4 wind direction
    0.0, // 5 wind sample interval
    1013.2, // 6 pressure
    21.5, // 7 temperature
    55.0, // 8 humidity
    40000.0, // 9 illuminance
    2.5, // 10 UV
    300.0, // 11 solar radiation
    1.27, // 12 rain accumulated
    1, // 13 precipitation type
    12.4, // 14 strike distance
    3, // 15 strike count
    2.6, // 16 battery
    0, // 17 report interval
    3.81, // 18 rain today
    3.81, // 19 rain final
    null, // 20 rain today final (may be null)
    null, // 21 local day rain final
  ];

  test('obs_st fields land in the documented order', () {
    final observation = Observation.fromObsSt(sample());
    expect(observation, isNotNull);
    final obs = observation!;
    expect(obs.time.toUtc(), DateTime.utc(2023, 11, 14, 22, 13, 20));
    expect(obs.windAvg, 2.0);
    expect(obs.windGust, 3.0);
    expect(obs.windDirection, 180.0);
    expect(obs.pressure, 1013.2);
    expect(obs.temperature, 21.5);
    expect(obs.humidity, 55.0);
    expect(obs.rainAccumulated, 1.27);
    expect(obs.precipType, 1);
    expect(obs.strikeCount, 3);
    expect(obs.dayRain, 3.81);
    expect(obs.rainFinal, 3.81);
    expect(obs.dayRainFinal, isNull);
    expect(obs.reportIntervalMinutes, 1);
    expect(obs.dewPoint, closeTo(12.0, 1.0));
  });

  test('a short or empty payload is refused', () {
    expect(Observation.fromObsSt(const <dynamic>[]), isNull);
    expect(Observation.fromObsSt(const <dynamic>[1, 2, 3]), isNull);
    final zeroTime = sample()..[0] = 0;
    expect(Observation.fromObsSt(zeroTime), isNull);
  });

  test('a report interval in minutes is kept', () {
    final payload = sample()..[17] = 3;
    expect(Observation.fromObsSt(payload)!.reportIntervalMinutes, 3);
  });

  // FB Changed (20261213): pin the station endpoint object format, which sent
  // the live app's first observation poll into a failed cast.
  test('the station endpoint object format is parsed', () {
    final obs = Observation.fromStationObs(<String, dynamic>{
      'timestamp': 1700000000,
      'wind_lull': 1.0,
      'wind_avg': 2.0,
      'wind_gust': 3.0,
      'wind_direction': 180.0,
      'station_pressure': 1013.2,
      'air_temperature': 21.5,
      'relative_humidity': 55.0,
      'brightness': 40000.0,
      'uv': 2.5,
      'solar_radiation': 300.0,
      'precip': 1.27,
      'lightning_strike_last_distance': 12.4,
      'lightning_strike_count': 3,
      'precip_accum_local_day': 3.81,
      'precip_accum_local_day_final': 4.0,
      // FB Changed (20261214): yesterday's rain and the analysis type.
      'precip_accum_local_yesterday': 1.2,
      'precip_accum_local_yesterday_final': 2.4,
      'precip_analysis_type': 1,
      // FB Changed (20261214): the live lightning counts and last strike time.
      'lightning_strike_count_last_1hr': 2,
      'lightning_strike_count_last_3hr': 5,
      'lightning_strike_last_epoch': 1699999990,
    });
    expect(obs, isNotNull);
    expect(obs!.windAvg, 2.0);
    expect(obs.windGust, 3.0);
    expect(obs.pressure, 1013.2);
    // FB Changed (20261215): no sea level field means the station pressure
    // fallback and no sea level value.
    expect(obs.seaLevelPressure, isNull);
    expect(obs.temperature, 21.5);
    expect(obs.humidity, 55.0);
    expect(obs.rainAccumulated, 1.27);
    expect(obs.strikeCount, 3);
    expect(obs.dayRain, 3.81);
    expect(obs.dayRainFinal, 4.0);
    expect(obs.reportIntervalMinutes, 1);
    // FB Changed (20261214): the extra station fields are read, not guessed.
    expect(obs.yesterdayRain, 1.2);
    expect(obs.yesterdayRainFinal, 2.4);
    expect(obs.precipAnalysisType, 1);
    // FB Changed (20261214): the lightning fields are read, not guessed.
    expect(obs.strikesLast1h, 2);
    expect(obs.strikesLast3h, 5);
    expect(
      obs.lastStrikeTime,
      DateTime.fromMillisecondsSinceEpoch(1699999990 * 1000, isUtc: true),
    );
  });

  // FB Changed (20261215): the station list gives the elevation and the
  // device height, so a socket report can derive sea level pressure.
  test('the station list keeps elevation and device height', () {
    final station = Station.fromJson(<String, dynamic>{
      'station_id': 134458,
      'name': 'Blaineland',
      'latitude': 40.0,
      'longitude': -89.0,
      'station_meta': <String, dynamic>{'elevation': 353.54},
      'devices': <dynamic>[
        <String, dynamic>{
          'device_id': 75015,
          'device_meta': <String, dynamic>{'agl': 2.286},
        },
      ],
    });
    expect(station, isNotNull);
    expect(station!.deviceId, 75015);
    expect(station.elevation, 353.54);
    expect(station.deviceAgl, 2.286);
    final plain = Station.fromJson(<String, dynamic>{
      'station_id': 134458,
      'latitude': 40.0,
      'longitude': -89.0,
    });
    expect(plain, isNotNull);
    expect(plain!.elevation, isNull);
    expect(plain.deviceAgl, isNull);
  });

  // FB Changed (20261215): the station object sends sea level pressure too.
  // The tile shows sea level pressure, like the Tempest app and PiConsole.
  test('the station endpoint shows sea level pressure when it is sent', () {
    Map<String, dynamic> payload({Object? seaLevel}) => <String, dynamic>{
      'timestamp': 1700000000,
      'station_pressure': 975.7,
      'sea_level_pressure': seaLevel,
      'air_temperature': 7.5,
    };
    final withSea = Observation.fromStationObs(payload(seaLevel: 1017.9));
    expect(withSea, isNotNull);
    expect(withSea!.pressure, 1017.9);
    expect(withSea.seaLevelPressure, 1017.9);
    final noSea = Observation.fromStationObs(payload());
    expect(noSea, isNotNull);
    expect(noSea!.pressure, 975.7);
    expect(noSea.seaLevelPressure, isNull);
    final zeroSea = Observation.fromStationObs(payload(seaLevel: 0));
    expect(zeroSea, isNotNull);
    expect(zeroSea!.pressure, 975.7);
    expect(zeroSea.seaLevelPressure, isNull);
    // FB Changed (20261215): a copy with a new shown pressure keeps the other
    // fields and records the sea level value.
    final shown = zeroSea.withPressure(1017.9, seaLevelPressure: 1017.9);
    expect(shown.pressure, 1017.9);
    expect(shown.seaLevelPressure, 1017.9);
    expect(shown.temperature, 7.5);
    expect(shown.time, zeroSea.time);
  });

  // FB Changed (20261214): the analysis type is index 21 when the socket sends
  // the longer obs_st array.
  test('the analysis type is read from index 21', () {
    final payload = sample()..[21] = 2;
    final obs = Observation.fromObsSt(payload);
    expect(obs, isNotNull);
    expect(obs!.precipAnalysisType, 2);
    expect(obs.yesterdayRain, isNull);
    expect(obs.yesterdayRainFinal, isNull);
  });
}
