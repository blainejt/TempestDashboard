// Tempest Dashboard
// FB Changed (20261226): tests for the StationRuntime state and the legacy
// controller facade that forwards to it.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/health.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_socket.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/station_catalog.dart';
import 'package:tempest_dashboard/state/station_state.dart';

Observation _obs({
  required DateTime time,
  double pressure = 1000,
  double? seaLevel,
  double temperature = 20,
  double rainAccumulated = 0,
}) {
  return Observation(
    time: time,
    windLull: 0,
    windAvg: 1,
    windGust: 2,
    windDirection: 180,
    pressure: pressure,
    temperature: temperature,
    humidity: 50,
    illuminance: 0,
    uv: 0,
    solarRadiation: 0,
    rainAccumulated: rainAccumulated,
    precipType: 0,
    strikeDistance: 0,
    strikeCount: 0,
    battery: 2.6,
    reportIntervalMinutes: 1,
    dayRain: 0,
    rainFinal: null,
    dayRainFinal: null,
    seaLevelPressure: seaLevel,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a station runtime merges sea-level pressure and keeps the station pressure fallback',
      () {
    final health = HealthRegistry();
    final runtime = StationRuntime(
      key: const StationKey(sourceId: '', stationId: 0),
      health: health,
      now: DateTime.now,
    );
    final at = DateTime.now().toUtc();
    runtime.applyObservation(
      _obs(time: at, pressure: 1000, seaLevel: 1015.2),
    );
    // A report with its own sea level value keeps its pressure field; the
    // next report without one uses the kept sea level value.
    expect(runtime.observation?.seaLevelPressure, 1015.2);
    runtime.applyObservation(
      _obs(time: at.add(const Duration(minutes: 1)), pressure: 1001),
    );
    expect(runtime.observation?.pressure, 1015.2);
    expect(runtime.observation?.seaLevelPressure, 1015.2);

    final fresh = StationRuntime(
      key: const StationKey(sourceId: 'wf-1', stationId: 222),
      health: health,
      now: DateTime.now,
    );
    fresh.applyObservation(_obs(time: at, pressure: 1000));
    expect(fresh.observation?.pressure, 1000);
    fresh.station = Station(
      id: 222,
      name: 'Cabin',
      latitude: 35.67,
      longitude: -97.51,
      elevation: 300,
      deviceAgl: 2,
    );
    fresh.applyObservation(
      _obs(time: at.add(const Duration(minutes: 1)), pressure: 1000),
    );
    expect(fresh.observation!.pressure, greaterThan(1000));
  });

  test('a station runtime tracks rain rate and today high and low', () {
    final health = HealthRegistry();
    final runtime = StationRuntime(
      key: const StationKey(sourceId: '', stationId: 0),
      health: health,
      now: DateTime.now,
    );
    final at = DateTime.now().toUtc();
    // Measured day values come from the history load; the live reading only
    // replaces them when it sets a new high or low.
    runtime.todayHighMeasured = DayExtreme(19, at);
    runtime.todayLowMeasured = DayExtreme(18, at);
    runtime.applyObservation(
      _obs(time: at, temperature: 20, rainAccumulated: 0),
    );
    runtime.applyObservation(
      _obs(
        time: at.add(const Duration(minutes: 1)),
        temperature: 22,
        rainAccumulated: 0.4,
      ),
    );
    expect(runtime.rainRate, isNotNull);
    expect(runtime.rainRate!, greaterThan(0));
    expect(runtime.sawRainToday, isTrue);
    expect(runtime.todayHigh?.value, 22);
    expect(runtime.todayLow?.value, 18);
    expect(runtime.rainToday, isNull);
  });

  test('the legacy facade forwards direct field writes', () async {
    final support = Directory.systemTemp.createTempSync('tempest_station_state');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.stationId = '111';
    final at = DateTime.now().toUtc();
    final observation = _obs(time: at, temperature: 21);
    controller.observation = observation;
    expect(controller.legacyStationRuntime.observation?.time, at);
    expect(controller.observation?.temperature, 21);

    final station = Station(
      id: 111,
      name: 'Home',
      latitude: 40,
      longitude: -89,
    );
    controller.station = station;
    expect(controller.legacyStationRuntime.station?.id, 111);

    final forecast = Forecast(days: const [], hours: const []);
    controller.applyForecastForTest(forecast, at: at);
    expect(controller.legacyStationRuntime.forecast, same(forecast));

    final stats = const LightningStats(todayCount: 3);
    controller.lightningStats = stats;
    expect(controller.legacyStationRuntime.lightningStats?.todayCount, 3);
    controller.lightningStatsTime = at;
    expect(controller.legacyStationRuntime.lightningStatsTime, at);

    final wind = RapidWind(time: at, speed: 3, direction: 90);
    controller.rapidWind = wind;
    expect(controller.legacyStationRuntime.rapidWind, same(wind));

    controller.setupMessage = 'Setup needed';
    expect(controller.legacyStationRuntime.setupMessage, 'Setup needed');
    controller.socketState = SocketState.live;
    controller.socketMessage = 'Live';
    expect(controller.legacyStationRuntime.socketState, SocketState.live);
    expect(controller.legacyStationRuntime.socketMessage, 'Live');

    controller.applyObservationForTest(_obs(time: at, temperature: 23));
    expect(controller.legacyStationRuntime.observation?.temperature, 23);
    expect(controller.todayHigh?.value, 23);
  });

  test('the legacy runtime uses the old health ids and a bound runtime uses its station key',
      () {
    final health = HealthRegistry();
    final legacy = StationRuntime(
      key: const StationKey(sourceId: '', stationId: 0),
      health: health,
      now: DateTime.now,
    );
    expect(legacy.isLegacy, isTrue);
    expect(legacy.dataHealthId, 'weatherflow');
    expect(legacy.statsHealthId, 'lightning');

    final bound = StationRuntime(
      key: const StationKey(sourceId: 'wf-1', stationId: 222),
      health: health,
      now: DateTime.now,
    );
    expect(bound.isLegacy, isFalse);
    expect(bound.dataHealthId, 'weatherflow:wf-1:222');
    expect(bound.statsHealthId, 'lightning:wf-1:222');
    bound.applyObservation(_obs(time: DateTime.now().toUtc()));
    expect(
      health.items.any(
        (item) => item.id == 'weatherflow:wf-1:222' && item.state == HealthState.ok,
      ),
      isTrue,
    );
  });
}
