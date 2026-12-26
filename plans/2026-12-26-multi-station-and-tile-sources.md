<!-- FB Changed (20261226): created this implementation plan for multiple weather stations, per-tile station and location sources, multi-token accounts, and the model migration. It is a developer plan, not part of the user guide. -->
# Multi-Station and Per-Tile Sources Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let each Tempest station tile show its own WeatherFlow station, let each location tile use its own latitude and longitude, let the user add several weather station accounts (tokens) per brand and pick stations from the API list, and migrate existing layouts to this model in one release.

**Architecture:** Keep the existing single-station code as a compatibility facade. Add brand-specific WeatherFlow accounts ("weather station sources") with secure per-field secret files, a station catalog filled from the station list of each account's selected Tempest model (Tempest Home: `GET /stations`; Tempest One: `GET /metadata/network/stations`), and per-tile resolution. Move station-only state into a `StationRuntime` per station key, and location-driven state into a `LocationRuntime` per tile location. Tiles read the runtime for their own source; old controller fields and tests keep working through getters and setters over the legacy runtimes. A one-time profile and layout migration (schema version 2) binds old Tempest tiles to the old station and copies the old default location into old location tiles.

**Tech Stack:** Flutter/Dart (no new packages), Riverpod providers already in use, `http` test clients already in use, JSON files in `userdata`, `SecretStore` plain files with owner-only permissions.

**Spec:** The user's answers of 2026-12-26 in this chat, recorded under "Requirements and Decisions" below. No separate spec file exists.

**Plan location:** Saved under `plans/` and not `docs/superpowers/plans/`, because `docs/` is published as the public user guide by the Sync GitHub Pages workflow and this plan is internal.

## Global Constraints

- Never delete code. Comment out the old line and add the new line below it. Annotate every added or changed block with `FB Changed (20261226):` in the file's comment syntax. Markdown uses `<!-- FB Changed (20261226): ... -->`.
- Do not run `dart format`. Flutter is `/e/tools/flutter/bin/flutter.bat`; always pass `--no-pub`. Python is `py -3`.
- No new package dependencies. Use existing `WeatherFlowClient`, `SecretStore`, `HealthRegistry`, `ImageSourceLoader`, `AlertsClient`, `AirClient`, `IssTleClient`, `SantaRouteClient`, `NwsRadarClient`, `NexradLevel2Client`.
- Use exception handling around every file, network and parse operation. Show a plain message and log no secret. Never write a token or key to `profile.json`, the app log, an error report or a widget test failure message.
- Secret files stay inside `secrets/` with `SecretStore` protection. IDs used in file names must pass a strict pattern to block path traversal.
- Keep the existing tile type keys and built-in layout schema (`tempest.layout/1`). Add source fields to tile `options`; do not rename tile types. Other brands add their own tile type keys later.
- Keep the existing profile fields (`stationId`, `stationName`, `latitude`, `longitude`, ISS fields) and public controller fields used by tests. Replace public fields with getters and setters where needed, with the old declaration commented, so all existing tests keep compiling and passing.
- Do not commit or push unless the user asks.
<!-- FB Changed (20261226): added the current official apidocs reference for the two Tempest models after the user review. -->
- Official WeatherFlow documentation only: current Tempest API v1.0 reference `https://apidocs.tempestwx.com/` (Tempest Home API and TempestOne API), WebSocket `https://weatherflow.github.io/Tempest/api/ws.html`, REST and auth `https://weatherflow.github.io/Tempest/api/`, policy `https://weatherflow.github.io/Tempest/api/remote-developer-policy.html`. Do not code Ambient Weather from memory; its official documentation is offline.
- Every task ends with `flutter analyze --no-pub` and the named focused tests passing. Do not weaken or skip a test to pass; if a test is incorrect, report it and update it with the `FB Changed` comment and the reason.

## Requirements and Decisions (from the user's answers)

1. Several Tempest stations can be on screen at the same time. Each Tempest station tile is bound to one station.
<!-- FB Changed (20261226): the Tempest model list has two entries (Tempest Home and Tempest One) and each model lists stations only from its own official REST endpoint. -->
2. "Add weather station": the user picks the brand and the station model, then enters the API information that the model needs. WeatherFlow has two models: Tempest Home (`tempest_home`) and Tempest One (`tempest_one`). Several accounts/tokens per brand are allowed.
3. Tile setup lists the stations the selected brand/model API returns for the saved accounts. The user picks from the list; no station number is typed. A Tempest Home account lists only stations from the Tempest Home API: `GET /stations?token=...`. A Tempest One account lists only stations from the TempestOne API: `GET /metadata/network/stations` (paged by `next_cursor`). If the brand/model has exactly one station, new tiles default to it. With more than one, tile setup asks the user to pick one.
4. No global common reading format. Tempest tiles are the WeatherFlow tile set. Other brands get their own data models and their own tile types. Ambient Weather waits for its official documentation.
5. Location-driven tiles set their own latitude and longitude in tile setup, with a shortcut to copy a weather station's point. The default latitude and longitude stay in Settings for tiles without their own point. Saved locations can be named and picked.
6. All location-driven tiles get this now: `sun`, `moon`, `iss`, `santa`, `alerts`, `radar`, `localRadar`, `satellite`, `cyclone`, `air`.
7. A new release switches the model. Old Tempest tiles are bound to the old station as one-time migration. Old location tiles without their own point get the default latitude and longitude; old ISS tiles keep the old ISS point (`issLatitude`/`issLongitude`) when it is valid, else the default point, and copy `issDays`/`issListView` into their tile options. The profile schema becomes `tempest.profile/2`.
8. The top bar caption shows the app name. Station names are shown by the tiles and tile titles.
9. The footer alert ticker follows all Alerts tiles in the current layout (all pages). It shows when any of them has alerts. When alerts come from more than one location, each ticker entry says which location it is for.
<!-- FB Changed (20261226): recorded that the WebSocket has one endpoint and listens to a device, while a station can have several devices; REST shapes differ by model. -->
10. Official WebSocket rule: there is one WebSocket endpoint (`wss://ws.weatherflow.com/swd/data?token=...`) and no per-model WebSocket. A station can have several devices and a WebSocket listens to a device, so station and socket have no one-to-one mapping. A client opens one WebSocket connection per account token and sends `listen_start` and `listen_rapid_start` for each active device of the stations bound to tiles on that account. Frames are routed by `device_id` to the station runtime that owns the device.
11. Official REST rule: the station schemas differ by model. Tempest Home `GET /stations` returns `stations[]`, each with a `devices[]` list (`device_id`, `device_type`, `device_meta`). TempestOne `GET /metadata/network/stations` returns paged `stations[]` with `station_id`, `station_name`, `lat`, `lon`, `tz`, `elevation`, `state`, `capabilities[]` (with `device_id`) and `next_cursor`. Both use base URL `https://swd.weatherflow.com/swd/rest`. Keep the current poll intervals, respect HTTP 429 `Retry-After` per source, and do not add faster polling.
<!-- FB Changed (20261226): added the model station match rule the user asked for before coding. -->
12. **Model station match (added 2026-12-26 after user review):** a Tempest model lists only the stations that match that model. **Official docs do not confirm device type values that tell Tempest Home from Tempest One.** The only documented `device_type` values are `HB`, `AR`, `SK` and `ST` (hub, air, sky and Tempest sensor hardware). Both the Tempest Home and TempestOne station schemas use the same four values. No documented station field says Tempest Home or Tempest One. Therefore the plan uses the model-specific official REST endpoints as the model filter: `tempest_home` lists only stations from `GET /stations`; `tempest_one` lists only stations from `GET /metadata/network/stations`. Do not guess or filter on device type values. A station never appears under the other model.

## Review Focus

1. **Cross-station data leak:** two station tiles bound to different stations on the same token must never show each other's observations, forecast, rapid wind, lightning or statistics. Frames and REST replies must be applied to the runtime for the station they belong to. Covered by Task 7 tests with two devices on one socket and two stations on one token.
2. **Cross-location data leak or stale reply:** two Alerts, Air, Radar, Local radar, Satellite, ISS, Sun, Moon, Cyclone or Santa tiles with different points must fetch and show data for their own point. A reply for a former location must not overwrite the current one. Covered by Task 8 and Task 9 tests.
3. **Migration runs once and keeps user edits:** a migrated tile must not get the default location back after the user clears or changes it. A second load must not rewrite layouts. Covered by Task 12 tests with saved and reloaded files.
4. **Error isolation per source:** a rejected token or a 429 on one account must not stop polls or sockets for another account or station. Tiles for the bad account show its error. Covered by Task 2, Task 3 and Task 7 tests.
5. **Secrets stay secret:** a token must never appear in `profile.json`, logs, reports or layout files. Removing a station account clears its secret files. Covered by Task 1, Task 2 and Task 12 tests.
6. **Old behavior stays:** the 80+ existing test files must keep passing after each task through the compatibility facade. Where a message or test changes on purpose, update the test with an `FB Changed` note and the reason.

## File Structure

**Create:**
- `lib/core/weather_station_source.dart` – brand/model registry, required credential fields, `WeatherStationSource`, `WeatherStationSourceException`.
- `lib/core/saved_location.dart` – `SavedLocation` model and coordinate/name validation helpers.
- `lib/state/station_catalog.dart` – `StationKey`, `StationListing`, in-memory station catalog per source.
- `lib/state/station_state.dart` – `StationRuntime`: all single-station data, computed getters and health ids moved off `AppController`.
- `lib/state/location_state.dart` – `LocationKey`, `LocationRuntime`, `ImageFeedState`: per-location alerts, air, image feeds, local radar overlays and ISS passes.
- `lib/state/tile_resolution.dart` – tile option key constants, station/location tile sets, `tileLocation`, label helpers.
- `lib/ui/settings/weather_station_dialog.dart` – add/edit weather station dialog.
- `lib/ui/layout/station_picker.dart` – station drop-down for tile setup.
- `lib/ui/layout/location_editor.dart` – latitude/longitude fields, saved locations and station shortcut for tile setup.
- Tests: `test/weather_station_source_test.dart`, `test/station_catalog_test.dart`, `test/saved_location_test.dart`, `test/tile_resolution_test.dart`, `test/station_state_test.dart`, `test/multi_station_tiles_test.dart`, `test/weather_station_dialog_test.dart`, `test/location_runtime_test.dart`, `test/location_tiles_test.dart`, `test/image_location_tiles_test.dart`, `test/alert_ticker_locations_test.dart`, `test/layout_tile_sources_test.dart`, `test/migration_test.dart`.

**Modify:**
- `lib/core/profile.dart`, `lib/core/paths.dart`, `lib/state/app_controller.dart`.
- `lib/data/weatherflow/weatherflow_socket.dart` (multi-device socket).
- `lib/ui/settings/settings_screen.dart` (weather station list, default location text).
- `lib/ui/shell/dashboard.dart` (top bar app name, ticker alerts, `updatedForSource`).
- `lib/ui/tiles/tiles.dart` (station runtime for six station tiles; per-location state and points for all location tiles).
- `lib/ui/layout/layout_editor.dart` (station picker, location editor, default station on add, ISS tile options).
- `lib/ui/iss/iss_dialog.dart` (edit tile options for a tile; keep legacy profile path).
- `lib/ui/alerts/alert_ticker.dart` (optional location label in ticker and alert list), `lib/data/sources/alerts.dart` (`LocatedAlert` model).
- `lib/ui/help/help_topics.dart`, `docs/*.md`, `lib/core/changelog.dart`, `lib/core/app_info.dart`, `pubspec.yaml`, `windows/runner/Runner.rc`, `docs/_data/release.yml`, `README.md` (Task 13).
- Existing tests touched by intentional message/UI changes, each with an `FB Changed (20261226):` note.

## Compatibility Rules

- **Legacy station key:** `StationKey(sourceId: '', stationId: int.tryParse(profile.stationId) ?? 0)`. `AppController.legacyStationRuntime` exists for that key even when no numeric station id is set, so old tests that write `controller.observation` or `controller.station` without station setup still work. Old controller getters and setters (`station`, `observation`, `forecast`, `forecastTime`, `rapidWind`, `lastStrike`, `lightningStats`, `lightningStatsTime`, `lightningStatsMessage`, `setupMessage`, `socketState`, `socketMessage`, `rainRate`, `temperature24hAgo`, `todayHighMeasured`, `todayLowMeasured` and their getters) read and write this runtime.
- **Station for a tile (single source of truth; Task 6 implements it):** apply in this order:
  1. The tile has a `stationSource` or `stationId` option: resolve only when `stationSource` is a valid id that exists in `profile.stationSources` and `stationId` is an integer. If the options are present but the source is missing from the profile (removed account) or invalid, return null. A source that exists but has no loaded station list still resolves to its runtime, and the tile shows the waiting state.
  2. No station option and the tile type is in `tempestStationTileTypes`: when `tempestStations` has exactly one listing, use its key; when it has more than one, return null (tile setup asks for a pick); when it has none, continue to rule 3.
  3. No station sources exist (`profile.stationSources` and `stationCatalog` are empty) and the legacy station is configured or has legacy data (`token != null`, numeric `profile.stationId`, or `legacyStationRuntime` has a non-null `station`, `observation`, `forecast`, `forecastTime`, `rapidWind` or `lightningStats`): use the legacy station key. Once any station source exists, never use the legacy station for a tile.
  4. Otherwise null, so the tile shows `Needs a Tempest station`.
- **Legacy location key:** `LocationKey.fromPoint(profile default lat/lon)` when both are valid, else `LocationKey.none`. Old controller location fields (`alerts`, `air`, `radarFrames`, `satelliteFrames`, `localRadarFrames`, `issPasses` and related messages/freshness/bounds) read and write the default location runtime. A tile with no own point uses the default point, so old tests and old layouts resolve the same runtime. On the legacy `updateProfile(stationId:)` station-change path, reset the default location runtime (clear alerts, air, ISS and image feed data and bump run counters) so old tests that expect alerts cleared after a station change still pass.
- **Legacy token path:** when no `stationSources` exist but `token` and `profile.stationId` are set, keep the existing `_startWeather`, `_startSocket`, `pollWeather`, `pollForecast`, `_loadTemperatureHistory`, `_loadLightningStats`, `setToken`, `forgetToken`, `updateProfile(stationId:)` behavior for tests and pre-migration state. When a station source is added or migration creates one, only the runtime path is used and the legacy start is skipped. End state: once sources exist, the old token fields and the old token file are read only by `setToken`/`forgetToken` compatibility and tests; no tile or poll resolver uses them.
- **Legacy health ids:** the legacy station keeps `weatherflow` and `lightning`; bound stations use `weatherflow:<sourceId>:<stationId>` and `lightning:<sourceId>:<stationId>`. Location feeds keep the existing ids (`alerts`, `radar`, `localRadar`, `satellite`, `air`, `iss`); one feed id covers the poll state for all locations of that feed, with the per-location messages shown on the tiles.
- **Coordinator scope:** `StationRuntime`, `LocationRuntime`, `StationCatalog` and `ImageFeedState` own their data and rules. `AppController` owns file and network I/O, wiring, timers and the compatibility facade; do not add new per-station or per-location state as bare controller fields.
<!-- FB Changed (20261226): replaced the single-model rule with the two-model rule and recorded that official device type values do not identify the model. -->
- **Station model scope:** WeatherFlow has two models: `tempest_home` (Tempest Home) and `tempest_one` (Tempest One). Official docs confirm two API groups under the same base URL `https://swd.weatherflow.com/swd/rest`:
  - Tempest Home API: `GET /stations?token=...` returns the account's `stations[]`, each with `devices[]` (fields `device_id`, `device_type`, `device_meta`, `hardware_revision`, `firmware_revision`). This endpoint is the only station source for `tempest_home`.
  - TempestOne API: `GET /metadata/network/stations` returns the stations the key can access, paged with `next_cursor` (fields `station_id`, `station_name`, `lat`, `lon`, `tz`, `elevation`, `state`, `capabilities[]` with `device_id`). This endpoint is the only station source for `tempest_one`.
  - **Device type values:** official docs define `device_type` only as `HB`, `AR`, `SK`, `ST`, the same four values in both model schemas, and they name hardware, not the Tempest model. **Official docs do not confirm any device type or station value that identifies Tempest Home versus Tempest One.** The app must not filter or guess by device type. The selected model decides which endpoint is called and which response parser runs; the stations it returns are the stations listed for that model. A Tempest Home account and a Tempest One account never share or merge station lists under one model; the tile station picker shows the stations of each account under that account.
  - **Devices per station:** a station can hold several devices. `Station` gains `List<int> deviceIds` with all distinct device ids from `devices[]` (Tempest Home) or `capabilities[].device_id` (Tempest One); the old `deviceId` stays as the first id for compatibility. A station with no device id still supports REST station polls; its socket waits until a device id exists. The socket listens to every device id of the active stations on that account and routes frames by `device_id`. A station with several devices must not drop its other devices.
  - **REST data calls by model:** Tempest Home keeps the current endpoints (`/observations/station/{id}`, `/observations/stn/{id}`, `/stats/station/{id}`, `/better_forecast`, `/stations`). Tempest One uses the documented TempestOne endpoints (`/observations/stn/{id}` latest station observation, `/observations/stn/{id}` history, `/stats/station/{id}`, `/better_forecast`, `/metadata/network/stations`). Both send the credential as the `token` query parameter, as in the official Quick Start examples and the existing client. A Tempest One station tile that receives a response in a shape the parser does not know shows the normal waiting/error state, never another station's data.

---

### Task 1: Weather station source models, saved locations, and profile version 2

**Files:**
- Create: `lib/core/weather_station_source.dart`, `lib/core/saved_location.dart`, `test/weather_station_source_test.dart`, `test/saved_location_test.dart`
- Modify: `lib/core/profile.dart`, `lib/core/paths.dart`, `test/settings_test.dart` (only where old profile schema is asserted)

**Interfaces:**
- `class WeatherStationCredentialField { final String id; final String label; final String hint; final bool secret; const ... }`
- `class WeatherStationModelSpec { final String brand; final String brandLabel; final String model; final String modelLabel; final List<WeatherStationCredentialField> credentials; const ... }`
<!-- FB Changed (20261226): the WeatherFlow brand now has two models, Tempest Home and Tempest One, each with one secret credential field. -->
- `const List<WeatherStationModelSpec> weatherStationModels` with two entries:
  - `brand: 'weatherflow'`, `brandLabel: 'WeatherFlow'`, `model: 'tempest_home'`, `modelLabel: 'Tempest Home'`, credential `id: 'token'`, label `'WeatherFlow token'`, `secret: true`.
  - `brand: 'weatherflow'`, `brandLabel: 'WeatherFlow'`, `model: 'tempest_one'`, `modelLabel: 'Tempest One'`, credential `id: 'token'`, label `'TempestOne API key'`, `secret: true`.
  Both models send the entered credential as the `token` query parameter, as in the official Quick Start examples and the existing client. The credential field id stays `token` for both models, so secret files use `station_<sourceId>_token.key`.
- `WeatherStationModelSpec? weatherStationModelFor(String brand, String model)`
- `bool isValidStationSourceId(String value)` – `^[a-z0-9][a-z0-9_-]{0,31}$`.
- `bool isValidCredentialFieldId(String value)` – `^[a-z][a-z0-9_]{0,23}$`.
- `class WeatherStationSource { final String id; final String brand; final String model; final String label; const ...; WeatherStationSource copyWith({String? label}); Map<String,dynamic> toJson(); static WeatherStationSource? fromJson(Object? raw); }`
- `class WeatherStationSourceException implements Exception { final String message; const ... }`
- `class SavedLocation { final String id; final String name; final double latitude; final double longitude; const ...; Map<String,dynamic> toJson(); static SavedLocation? fromJson(Object? raw); }`
- `bool isValidLatitude(double value)`, `bool isValidLongitude(double value)`, `String? savedLocationNameError(String name, Iterable<SavedLocation> existing, {String? ignoreId})`.
- `Profile` adds `String schema` (default `'tempest.profile/2'`), `List<WeatherStationSource> stationSources`, `List<SavedLocation> savedLocations`. `fromJson` accepts missing schema as `'tempest.profile/1'`, reads both lists, drops invalid or duplicate entries, and keeps all legacy fields. `toJson` writes `'schema': schema` (old code always wrote `tempest.profile/1`; keep the old line commented).
- `AppPaths.stationSecretFile(String sourceId, String fieldId)` throws `FormatException` when either id fails its pattern; returns `File('${secretsDir.path}/station_${sourceId}_$fieldId.key')`. Old `tokenFile` stays.

- [ ] **Step 1: Write the failing tests**

`test/weather_station_source_test.dart`:
```dart
test('the WeatherFlow Tempest model asks for a token', () {
  final home = weatherStationModelFor('weatherflow', 'tempest_home');
  final one = weatherStationModelFor('weatherflow', 'tempest_one');
  expect(home, isNotNull);
  expect(one, isNotNull);
  expect(home!.modelLabel, 'Tempest Home');
  expect(one!.modelLabel, 'Tempest One');
  expect(home.credentials.map((c) => c.id), <String>['token']);
  expect(one.credentials.map((c) => c.id), <String>['token']);
  expect(home.credentials.first.secret, isTrue);
  expect(one.credentials.first.secret, isTrue);
});
test('an unknown brand or model returns null', () {
  expect(weatherStationModelFor('weatherflow', 'unknown'), isNull);
  expect(weatherStationModelFor('ambient', 'unknown'), isNull);
});
test('source ids reject paths and other bad file names', () {
  expect(isValidStationSourceId('wf-1'), isTrue);
  expect(isValidStationSourceId('../x'), isFalse);
  expect(isValidStationSourceId(''), isFalse);
});
test('a source survives a JSON round trip', () { ... });
```
`test/saved_location_test.dart`:
```dart
test('a saved location keeps its name and point', () { ... });
test('names are 1 to 40 chars and unique ignoring case', () {
  expect(savedLocationNameError('', const []), isNotNull);
  expect(savedLocationNameError('Home', [home]), isNotNull);
});
test('out of range coordinates are rejected', () {
  expect(isValidLatitude(90.1), isFalse);
  expect(isValidLongitude(-180.1), isFalse);
});
```
`test/settings_test.dart` (new tests near the profile tests):
```dart
test('an old profile keeps its fields and reports schema 1', () {
  final old = Profile.fromJson(<String, dynamic>{
    'schema': 'tempest.profile/1',
    'stationId': '134458',
    'latitude': 40.0,
    'longitude': -89.0,
  });
  expect(old.schema, 'tempest.profile/1');
  expect(old.stationId, '134458');
  expect(old.stationSources, isEmpty);
  expect(old.savedLocations, isEmpty);
});
test('a new profile saves schema 2 and its sources and locations', () { ... });
```
`test/paths_test.dart`:
```dart
test('station secret files stay in the secrets folder', () {
  final file = paths.stationSecretFile('wf-1', 'token');
  expect(file.path.endsWith('/secrets/station_wf-1_token.key'), isTrue);
  expect(() => paths.stationSecretFile('../x', 'token'), throwsFormatException);
});
```

- [ ] **Step 2: Run the new tests and see them fail for missing code.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/weather_station_source_test.dart test/saved_location_test.dart test/paths_test.dart --no-pub`

- [ ] **Step 3: Implement the two model files, the profile fields and the secret path.**
  Keep every old field and old JSON key. Add `FB Changed (20261226):` notes on every new block and comment the old `schema` and list serialization lines.

- [ ] **Step 4: Run the tests and analyzer.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/weather_station_source_test.dart test/saved_location_test.dart test/settings_test.dart test/paths_test.dart --no-pub` then `/e/tools/flutter/bin/flutter.bat analyze --no-pub`. Expected: all pass, no analyzer issues.

---

### Task 2: Weather station accounts, secure credentials, and the station catalog

**Files:**
- Create: `lib/state/station_catalog.dart`, `test/station_catalog_test.dart`
- Modify: `lib/state/app_controller.dart`, `lib/data/weatherflow/models.dart`, `lib/data/weatherflow/weatherflow_client.dart` (model-aware station list and REST calls), `lib/core/weather_station_source.dart` (only if a model helper is needed)

**Interfaces:**
- `class StationKey { const StationKey({required this.sourceId, required this.stationId}); final String sourceId; final int stationId; String get id => '$sourceId:$stationId'; ... equality, hashCode, toString; static StationKey? parse(String value); }`
- `class StationListing { final StationKey key; final String stationName; final String sourceLabel; final String brand; final String model; final double latitude; final double longitude; final Station station; const ... }`
<!-- FB Changed (20261226): added brand listing and kept model listing so each account shows only its own model endpoint results. -->
- `class StationCatalog` (plain store, owned by the controller):
  - `void replaceStations(WeatherStationSource source, List<Station> stations)`
  - `void setError(String sourceId, String? message)`
  - `void removeSource(String sourceId)`
  - `List<StationListing> listingsForBrand(String brand)`
  - `List<StationListing> listingsForModel(String brand, String model)`
  - `StationListing? listingFor(StationKey key)`
  - `StationCatalog` stores only stations and errors per source id. `profile.stationSources` is the only owner of the account list; do not keep a second source list in the catalog.
- `AppController` adds:
  - `final StationCatalog stationCatalog = StationCatalog();`
  - `List<StationListing> get tempestStations => stationCatalog.listingsForBrand('weatherflow');`
  - `StationListing? stationListing(StationKey key)`
  - `String? stationSourceError(String sourceId)`
  - `Future<WeatherStationSource> addWeatherStation({required String brand, required String model, required String label, required Map<String, String> credentials})`
  - `Future<void> updateWeatherStation(String sourceId, {String? label, Map<String, String>? credentials})`
  - `Future<void> removeWeatherStation(String sourceId)`
  - `Future<void> refreshWeatherStations({String? sourceId})`
  - `Future<String?> readWeatherStationSecret(String sourceId, String fieldId)`
- `addWeatherStation` rules: validate model via `weatherStationModelFor`; label trimmed, 1..60 chars; every required credential non-empty; create id `wf-1`, `wf-2`, ... (prefix from brand: `weatherflow` -> `wf`; next free number across `profile.stationSources`); build a temporary `WeatherFlowClient(token: credentials['token']!)` with `_weatherFlowClientFor`; call `stations()`; only after success write each credential with `_secrets.write(paths.stationSecretFile(id, field.id), value)`, add the source to `profile.stationSources`, save profile, put stations into `stationCatalog`, call `_syncActiveStationRuntimes()` and `notifyListeners()`. On failure throw `WeatherStationSourceException` with the existing WeatherFlow message (`WeatherFlow rejected the token...` or a clear fetch error); write no secret and add no source.
- `updateWeatherStation`: with new credentials, validate by fetching first, then write secrets; label-only changes do not fetch; save profile, refresh catalog, notify. Errors throw `WeatherStationSourceException`.
- `removeWeatherStation`: stop the source's sockets and runtimes, delete each secret file through `_secrets.clear`, remove the source from profile, save, refresh catalog, sync runtimes, notify. Layout tiles keep their options.
- `refreshWeatherStations`: for each source in `profile.stationSources` (or one), read the token through `_secrets.read(paths.stationSecretFile(source.id, 'token'))`; missing token sets the source error `'Add the WeatherFlow token again'`; fetch stations with the brand client; on `RateLimited` keep the message and last good list; on `WeatherFlowException` store `error.message`; on other errors store `'Could not read the station list'`; never throw to the caller; notify once at the end.
- Keep `setToken` and `forgetToken` unchanged for legacy tests and legacy mode. Add a comment that the new UI uses `addWeatherStation` and `removeWeatherStation`.

- [ ] **Step 1: Write failing controller tests with a fake HTTP client**
  `test/station_catalog_test.dart`:
  - `'adding a Tempest Home account lists only Tempest Home API stations'`: fake `/stations` returns stations 111 `One` and 222 `Two`; call `addWeatherStation(brand: 'weatherflow', model: 'tempest_home', label: 'Home', credentials: {'token': 'tok-a'})`; expect source id `wf-1`, `tempestStations` has 2 entries with source label `Home`, secret file `station_wf-1_token.key` contains `tok-a`, profile JSON text does not contain `tok-a`.
  - `'a Tempest One account calls the TempestOne station endpoint and parses its shape'`: fake `/metadata/network/stations` returns `stations[]` with `station_id`, `station_name`, `lat`, `lon`, `tz`, `capabilities[]` (`device_id`) and a `next_cursor` page; expect the source lists only those stations with `model: 'tempest_one'` and all capability device ids; assert `/stations` was not called.
  - `'a Tempest Home account and a Tempest One account keep separate station lists'`: both sources present; `listingsForModel('weatherflow', 'tempest_home')` has only the Home stations and `listingsForModel('weatherflow', 'tempest_one')` has only the One stations.
  - `'a second token adds a second account and the picker lists both'`: `wf-2`, station list has stations from both sources, each listing has its own `sourceLabel`.
  - `'a rejected token adds no account and no secret file'`: fake `/stations` returns 401; expect `throwsA(isA<WeatherStationSourceException>())`, `profile.stationSources` empty, secret file does not exist.
  - `'one bad account does not hide the stations of another account'`: first account good, second returns 401; refresh stores error only for the second; `tempestStations` still has the first account's stations.
  - `'removing an account clears its secrets and keeps the other account'`.
  - `'station keys parse and round trip'` (`StationKey.parse('wf-1:111')`).
- [ ] **Step 2: Run tests and see them fail.**
- [ ] **Step 3: Implement `station_catalog.dart` and the controller methods** with `FB Changed` notes; share one helper `_weatherFlowClientForSource(WeatherStationSource)` for the new methods (legacy `_wf` stays).
- [ ] **Step 4: Run `flutter test test/station_catalog_test.dart test/settings_test.dart --no-pub` and `flutter analyze --no-pub`.** Expected: pass, no issues.

---

### Task 3: Add/edit weather stations and the Settings list

**Files:**
- Create: `lib/ui/settings/weather_station_dialog.dart`, `test/weather_station_dialog_test.dart`
- Modify: `lib/ui/settings/settings_screen.dart`, `test/settings_test.dart`

**Interfaces:**
- `Future<bool?> showWeatherStationDialog(BuildContext context, AppController controller, {WeatherStationSource? existing})` – returns `true` when saved.
- Dialog contents: Brand drop-down (unique brand labels from `weatherStationModels`), Type/model drop-down (models of the chosen brand), Name field, one field per `WeatherStationModelSpec.credentials` item (obscured with show/hide and copy for `secret: true`), Add/Save and Cancel buttons. While saving show a progress indicator and disable buttons. On `WeatherStationSourceException` or any error show the plain message in the dialog and keep it open.
- Settings "Station and credentials" section becomes "Weather stations":
  - One row per `profile.stationSources`: label, `brandLabel · modelLabel`, `'<n> stations'` when loaded or the source error in the error color, and buttons Refresh, Edit, Remove.
  - `TextButton.icon` / `OutlinedButton.icon` with key `add-weather-station` and label `Add weather station`.
  - Remove shows an `AlertDialog` confirmation: removing stops that account and its secrets. Tiles that use it keep their saved option keys and show `Needs a Tempest station`; the tile station picker shows the missing-account note and asks for a station.
  - Hint text when the list is empty: `Add a WeatherFlow token to list your stations.`
- Remove the old Station number field and single-token field from the visible form. Keep `_station`, `_token` controllers and the old `_save` lines as comments for history. `_save` no longer calls `setToken` or passes `stationId`; `_hasChanges` no longer checks those two fields (keep old lines commented).
- Keep OpenAQ key, default Location fields (rename section to "Default location"), Units and all other Settings sections. Add helper text under the default location fields: `Used by location tiles that do not set their own latitude and longitude. You can override it on each tile.`

- [ ] **Step 1: Write failing widget tests**
  - `'Settings lists the saved weather stations and has an add button'`: controller preloaded with one source; pump `SettingsScreen`; expect `add-weather-station`, source label, `'2 stations'`; expect no `'Station number'` label.
  - `'adding a WeatherFlow account lists its stations'`: open the dialog, fill Name and token with a fake client returning two stations, tap Add; expect source saved and dialog closed; reopen Settings and see `'Home'` and `'2 stations'`.
  - `'a bad token shows the WeatherFlow error in the dialog'`: fake 401; expect error text contains `WeatherFlow rejected the token`, source list empty.
  - `'removing an account asks first'`: tap Remove, expect confirm dialog, confirm, expect source gone and secret file cleared.
- [ ] **Step 2: Run the tests and see them fail.**
- [ ] **Step 3: Implement the dialog and the Settings list.** Use `TextEditingController`s disposed in `dispose`; handle async `mounted` checks; catch `FormatException`, `WeatherStationSourceException` and generic errors.
- [ ] **Step 4: Run `flutter test test/weather_station_dialog_test.dart test/settings_test.dart --no-pub` and `flutter analyze --no-pub`.** Expected: pass, no issues.

---

### Task 4: Saved locations and tile source helpers

**Files:**
- Create: `lib/state/tile_resolution.dart`, `test/tile_resolution_test.dart`
- Modify: `lib/state/app_controller.dart`, `lib/ui/settings/settings_screen.dart` (default location wording only)

**Interfaces:**
- In `tile_resolution.dart`:
  - `const String tileStationSourceKey = 'stationSource';`
  - `const String tileStationIdKey = 'stationId';`
  - `const String tileLatitudeKey = 'latitude';`
  - `const String tileLongitudeKey = 'longitude';`
  - `const String tileIssDaysKey = 'days';`
  - `const String tileIssListViewKey = 'listView';`
  - `const Set<String> tempestStationTileTypes = <String>{'temperature', 'wind', 'rain', 'lightning', 'pressure', 'forecast'};`
  - `const Set<String> locationTileTypes = <String>{'sun', 'moon', 'iss', 'santa', 'alerts', 'radar', 'localRadar', 'satellite', 'cyclone', 'air'};`
  - `LatLng? tileLocation(TileSpec tile, Profile profile)` – uses tile `latitude` and `longitude` when both are valid numbers in range; else profile `latitude`/`longitude` when valid; else null. Import `LatLng` from `../data/sources/registry.dart`.
  - `bool tileHasOwnLocation(TileSpec tile)`
  - `String tileLocationLabel(TileSpec tile, Profile profile)` – tile title when it is non-empty and not the default label (`tileTypeLabels[tile.type]`); else the name of a saved location whose point matches within `1e-5`; else `'${lat.toStringAsFixed(2)}, ${lon.toStringAsFixed(2)}'` from `tileLocation`; else `''`.
- `AppController` adds:
  - `Future<SavedLocation> saveLocation({String? id, required String name, required double latitude, required double longitude})` – validates with `savedLocationNameError`, `isValidLatitude`, `isValidLongitude`, throws `FormatException` with plain text; id `loc-1`, `loc-2`, ... when new; writes profile, notifies, returns the entry.
  - `Future<void> removeLocation(String id)` – removes matching entry, saves profile, notifies; tiles keep their own copied latitude and longitude.
- Settings: section title "Default location" with the helper text from Task 3; same keys `settings-latitude` and `settings-longitude`; tests that assert the old `Location` title are updated with an `FB Changed` note.

- [ ] **Step 1: Write failing tests**
  - `'a tile location overrides the default location'`: profile default 40,-89; tile options 35.66586,-97.50613 → returns the tile point.
  - `'a tile without options uses the default location'`.
  - `'invalid tile options fall back to the default location'`: latitude 200, longitude `'x'` → default point.
  - `'no tile point and no default gives null'`.
  - `'tile location label uses a custom title, then a saved name, then coordinates'`.
  - Controller tests: save a new location, duplicate name rejected, bad coordinate rejected, remove keeps tile options.
- [ ] **Step 2: Run and see failures.**
- [ ] **Step 3: Implement `tile_resolution.dart` and the controller location methods**, with `FB Changed` notes.
- [ ] **Step 4: Run `flutter test test/tile_resolution_test.dart test/saved_location_test.dart test/settings_test.dart --no-pub` and `flutter analyze --no-pub`.** Expected: pass.

---

### Task 5: `StationRuntime` extraction and legacy compatibility facade (behavior neutral)

**Files:**
- Create: `lib/state/station_state.dart`, `test/station_state_test.dart`
- Modify: `lib/state/app_controller.dart`

**Interfaces:**
- `class StationRuntime`:
  - Constructor: `StationRuntime({required StationKey key, required HealthRegistry health, required DateTime Function() now, String? stationDataHealthId, String? stationStatsHealthId})`.
  - Identity: `StationKey key`, `Station? station`, `bool get isLegacy => key.sourceId.isEmpty`.
  - Health ids: legacy key uses `weatherflow` and `lightning`; all others use `weatherflow:<key.id>` and `lightning:<key.id>`. Register both with `health.ensure(id, label)` where the label is `'WeatherFlow'`/`'Station statistics'` for legacy, `<station name>`/`<station name> statistics` otherwise.
  - Fields moved from `AppController`: `Observation? observation`, `Forecast? forecast`, `DateTime? forecastTime`, `RapidWind? rapidWind`, `Strike? lastStrike`, `LightningStats? lightningStats`, `DateTime? lightningStatsTime`, `String? lightningStatsMessage`, `double? rainRate`, `bool sawRainToday`, `DateTime? sawRainDay`, `int? lastStrikes1h`, `int? lastStrikes3h`, `DateTime? lastStrikes1hAt`, `DateTime? lastStrikes3hAt`, `DateTime? lastStrikeAt`, `double? lastStrikeKm`, `double? lastSeaLevelPressure`, `List<PressurePoint> pressureHistory`, `List<PressurePoint> pressureDayHistory`, `List<PressurePoint> temperatureHistory`, `double? temperature24hAgo`, `List<PressurePoint> temperature24hSamples`, `DayExtreme? todayHighMeasured`, `DayExtreme? todayLowMeasured`, `SocketState socketState`, `String? socketMessage`, `String? setupMessage`, busy flags for weather/forecast/lightning, and retry counters.
  - Methods moved from `AppController`: `_applyObservation` body as `void applyObservation(Observation value)` (sea-level pressure merge, rain rate, rain day, pressure history, temperature history, health `markOk`), `void applyForecast(Forecast? value, DateTime at)`, `void setStation(Station? value)`, plus the private helpers used by those getters: `_isToday`, `_stationLocalTime`, `_isSameStationDay`, `_isSameStationMonth`, `_isSameStationYear`, `_forecastIsCurrentStationDay`, `_hourlyHigh`, `_hourlyLow`, `_todayHours`, `_liveStrikeWindowFloor`, `_temperatureChangeOver`.
  - Public getters moved with the same names: `rainToday`, `rainYesterday`, `rainMonth`, `rainYear`, `sawRainToday` (field), `strikesLastHour`, `strikesLastThreeHours`, `lightningToday`, `lightningMonth`, `lightningYear`, `lastLightningTime`, `lastLightningDistance`, `temperatureChange24h`, `temperatureChange1h`, `temperatureChange10m`, `temperatureRate3h`, `todayHigh`, `todayLow`, `windGustToday`, `liveWind`.
  - `void clearForStationChange()` clears live data and histories as the old `updateProfile(stationId:)` block did (keep timers/retry state cleared too where owned by the controller).
- `AppController`:
  - `final Map<String, StationRuntime> _stationRuntimes = <String, StationRuntime>{};`
  - `StationRuntime get legacyStationRuntime` – creates (lazily) the runtime for key `StationKey(sourceId: '', stationId: int.tryParse(profile.stationId) ?? 0)`. The key has `stationId: 0` when no numeric station id exists, so old direct field writes still work.
  - Old public station fields become getters/setters forwarding to `legacyStationRuntime`; comment the old declarations and add `FB Changed (20261226):` getters/setters. This list is exactly: `station`, `observation`, `forecast`, `forecastTime`, `rapidWind`, `lastStrike`, `lightningStats`, `lightningStatsTime`, `lightningStatsMessage`, `setupMessage`, `socketState`, `socketMessage`, `rainRate`, `temperature24hAgo`, `todayHighMeasured`, `todayLowMeasured`, and the old getters (`rainToday`, `rainYesterday`, `rainMonth`, `rainYear`, `strikesLastHour`, `strikesLastThreeHours`, `lightningToday`, `lightningMonth`, `lightningYear`, `lastLightningTime`, `lastLightningDistance`, `temperatureChange24h`, `temperatureChange1h`, `temperatureChange10m`, `temperatureRate3h`, `todayHigh`, `todayLow`, `windGustToday`, `liveWind`, `sawRainToday`). `controller.station = Station(...)` in existing tests writes `legacyStationRuntime.station`.
  - Old private station methods keep their names as wrappers that call the legacy runtime (for example `_applyObservation` → `legacyStationRuntime.applyObservation`), so existing call sites and tests keep working until later tasks switch them.
  - `_applyObservation` wrapper still calls `notifyListeners()` after updating the runtime.
- This task changes no visible behavior and no test expectation.

- [ ] **Step 1: Write `test/station_state_test.dart`**
  - `'a station runtime merges sea-level pressure and keeps the station pressure fallback'`.
  - `'a station runtime tracks rain rate and today high and low'` (mirror existing `rain_tile_test` / `temperature_trend_test` cases).
  - `'the legacy facade forwards direct field writes'`: `controller.observation = X; expect(controller.legacyStationRuntime.observation?.time, X.time);` same for `station`, `forecast`, `lightningStats`, `rapidWind`, `setupMessage`, `socketState`, `socketMessage`.
  - `'the legacy runtime uses the old health ids and a bound runtime uses its station key'`.
- [ ] **Step 2: Run the new test and see it fail.**
- [ ] **Step 3: Move the code into `StationRuntime`.** Comment old moved private blocks and public fields; add `FB Changed` notes. Move the one-station logic intact; do not change formulas. Pass the controller's `_now` and `health` to the runtime.
- [ ] **Step 4: Run focused existing tests that cover moved logic.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/station_state_test.dart test/wind_tile_test.dart test/temperature_trend_test.dart test/rain_tile_test.dart test/sea_level_pressure_merge_test.dart test/lightning_tile_test.dart test/live_socket_path_test.dart test/station_tiles_test.dart test/settings_test.dart test/alert_ticker_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: all pass, no issues.

---

### Task 6: Station binding for tiles and multi-station rendering

**Files:**
- Modify: `lib/state/app_controller.dart`, `lib/ui/tiles/tiles.dart`, `test/station_tiles_test.dart`
- Create: `test/multi_station_tiles_test.dart`

**Interfaces:**
- `AppController`:
  - `StationKey? stationKeyForTile(TileSpec tile)` – implements the four-step order under "Station for a tile" in Compatibility Rules. Explicit options resolve only when the source exists in `profile.stationSources` and `stationId` is an integer; the source does not need its station list loaded yet. Missing source (removed account) or invalid options return null.
  - `StationRuntime? stationRuntimeForTile(TileSpec tile)` – returns null when `stationKeyForTile(tile)` is null; else returns/creates the runtime for that key. A runtime for an explicit key is created even before the station list loads; `station` stays null until `refreshWeatherStations` fills the catalog; later tasks start the socket when `station` becomes available.
  - `StationRuntime runtimeFor(StationKey key)` – get-or-create in `_stationRuntimes` with the right health ids and labels.
  - `void _syncActiveStationRuntimes()` – computes the keys used by tiles in the current layout (all pages) through `stationKeyForTile`, creates runtimes, updates each runtime's `station` from the catalog, and drops runtimes no tile uses (stop their sockets/pollers once Task 7 adds them). Called from `_loadConfig`, `updateProfile`, `saveLayout`, `refreshWeatherStations`, `addWeatherStation`, `removeWeatherStation` and after migration.
  - `DateTime? updatedForSource(TileSpec tile)` – station tiles use the bound runtime's `forecastTime ?? observation?.time`; until Task 8/9, location tiles delegate to the existing `updatedForTile(tile.type)` behavior, then Task 8/9 switch them to their location runtime data times; other types behave as `updatedForTile(type)`. Keep `updatedForTile(String type)` working over legacy/default runtimes for existing tests.
- `lib/ui/tiles/tiles.dart`:
  - In `TileBuilder._buildTile`, resolve `final station = controller.stationRuntimeForTile(tile);` for the six station tile types. When `station == null`, the tile shows exactly `Needs a Tempest station` (existing constant `_needsTempestStationMessage`); when non-null but empty, it shows the existing waiting texts/placeholders.
  - Change the six widgets and their private helper widgets to take `StationRuntime station` and read station data from it: `_TemperatureTile`, `_WindTile`, `_RainTile`, `_LightningTile`, `_PressureTile`, `_ForecastTile` (and helpers they pass `controller` to that read station fields such as the rain gauge, pressure line, forecast rows, lightning summaries). Keep `controller` only for profile, units, theme, health and formatting helpers.
  - All `controller.<station member>` reads inside those tile classes and helpers become `station.<member>`; use `grep -n "controller\\." lib/ui/tiles/tiles.dart` to audit each class range.
  - `lib/ui/shell/dashboard.dart`: `TileFrame.updatedAt` calls `controller.updatedForSource(tile)` instead of `updatedForTile(tile.type)` (keep old line commented).
  - `lib/data/weatherflow/weatherflow_socket.dart` already has one connection per instance; do not open a second channel in an instance.


- [ ] **Step 1: Write failing tests in `test/multi_station_tiles_test.dart`**
  - `'two temperature tiles show two stations at the same time'`: fake WeatherFlow HTTP client for token A returns stations 111 `Home` and 222 `Cabin`; add the account; build layout JSON with two `temperature` tiles, options `{stationSource: 'wf-1', stationId: '111'}` and `{stationSource: 'wf-1', stationId: '222'}`; set `controller` layout and call `controller.runtimeFor(key).applyObservation(obs)` for each runtime; pump both tiles; expect two different temperatures (`68°F` and `50°F` style values from the tile's formatter).
  - `'one station is the default for a Tempest tile with no station option'`: one station in catalog; tile without options shows that station's observation; `stationKeyForTile` returns its key.
  - `'two stations and no station option asks the user to pick one'`: two stations in catalog; an unbound Tempest tile shows `Needs a Tempest station`.
  - `'a tile with an explicit station option wins over the default'`.
  - `'a tile bound to a removed weather station asks for a station'`: add an account with one station, bind a tile to it, call `removeWeatherStation`; `stationKeyForTile` returns null and the tile shows `Needs a Tempest station` even while another account still has one station.
  - `'a legacy observation with no station options keeps old tile tests working'`: no station sources; `controller.observation = obs`; a tile with no options resolves the legacy runtime.
  - `'the tile update time comes from its own station'`: two stations with different observation times; `updatedForSource(tile)` returns each runtime's time.
- [ ] **Step 2: Run and see failures.**
- [ ] **Step 3: Implement the controller resolution methods and change the six station tile widgets.** Add `FB Changed` comments on changed widget constructor lines, fields and data reads.
- [ ] **Step 4: Run focused tests.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/multi_station_tiles_test.dart test/station_tiles_test.dart test/wind_tile_test.dart test/temperature_tile_test.dart test/rain_tile_test.dart test/forecast_tile_test.dart test/pressure_tile_test.dart test/lightning_tile_test.dart test/live_socket_path_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: pass. Update `station_tiles_test.dart` for the new one-station default rule with an `FB Changed` note.

---

### Task 7: Multi-device WebSocket per account and per-station pollers

**Files:**
- Modify: `lib/data/weatherflow/weatherflow_socket.dart`, `lib/state/app_controller.dart`, `test/live_socket_path_test.dart` (use new single-device constructor in `prepareSocketForTest`)
- Create: `test/multi_station_runtime_test.dart`

**Interfaces:**
- `WeatherFlowSocket`:
  - New constructor: `WeatherFlowSocket({required String token, required List<int> deviceIds, required void Function(int deviceId, Observation) onObservation, required void Function(int deviceId, RapidWind) onRapidWind, required void Function(int deviceId, Strike) onStrike, required void Function(SocketState state, String? message) onState})`. Comment the old `deviceId` field and callbacks; keep `token`, timers and backoff.
  - On connect send `{"type":"listen_start","device_id":<id>,"id":"tempest-dashboard-obs-<id>"}` and `{"type":"listen_rapid_start","device_id":<id>,"id":"tempest-dashboard-rapid-<id>"}` for every id in `deviceIds`. Do not open a second socket when `_channel != null` (existing guard).
  - `_onMessage`: read `device_id` from the decoded frame (`num`). Use it when it is in `deviceIds`; if `device_id` is missing and `deviceIds.length == 1`, use that single id; otherwise ignore the frame. Call the matching callback with that device id. Unknown device ids and malformed frames are ignored with no throw; keep the existing error/401/403 handling.
  - Add `@visibleForTesting void handleMessageForTest(dynamic raw)` unchanged.
- `AppController`:
  - `final Map<String, WeatherFlowSocket> _sourceSockets = <String, WeatherFlowSocket>{};` keyed by source id; legacy socket stays `_socket` for compatibility.
  - `prepareSocketForTest(Station station)` keeps its name and builds a single-device socket with the new constructor, routing callbacks to the legacy runtime. Add `@visibleForTesting void prepareSourceSocketForTest(String sourceId, List<int> deviceIds)` with the same fake/test socket path to route frames by device id to that source's active runtimes; `handleMessageForTest(raw)` injects into the test socket.
<!-- FB Changed (20261226): a station can have several devices, so the socket listens to every device id of each active station on the account. -->
  - `void _syncSourceSockets()` – for each source, collect the distinct device ids from `station.deviceIds` of every active station runtime bound to that source (a station with several devices contributes all of them). Build/reuse one socket per source with all those device ids. If the set of active device ids for a source changed, stop the old socket and start a new one. A device id maps back to the station runtime whose `station.deviceIds` contains it; if two active stations share a device id (never expected, but possible in bad data), the first in station id order gets the frame and a warning is logged. Callback maps `deviceId` back to the `StationRuntime`: observation → `runtime.applyObservation(obs)`, rapid wind → `runtime.rapidWind = wind`, strike → `runtime.lastStrike = strike`, state → `runtime.socketState`/`socketMessage`; then `notifyListeners()`. Catch socket start failures; set the source error and health error.
  - Legacy station without sources keeps `_startSocket`/`_makeSocket` with the new single-device constructor and the legacy runtime.
  - `Future<void> pollWeatherFor(StationRuntime runtime)`, `pollForecastFor(StationRuntime runtime)`, `loadTemperatureHistoryFor(StationRuntime runtime)`, `loadLightningStatsFor(StationRuntime runtime)` – use the source's `WeatherFlowClient` and `runtime.station.id`; busy flags live on the runtime; errors mark only that runtime's health (`weatherflow:<key.id>` or `lightning:<key.id>`); `RateLimited` calls `_pauseFor('weatherflow:<sourceId>', error)` and skips that source. A 401/403 on a source sets `stationSourceError(sourceId, error.message)` and marks that source's runtimes; other sources continue.
  - Existing public `pollWeather()`, `pollForecast()`, `pollAlerts()`, `pollRadar()`, `pollLocalRadar()`, `pollSatellite()`, `pollAir()`, `pollIss()`, `pollSanta()` keep working for the legacy/default runtime (tests). The periodic timers in `_startTimers` call the keyed methods for each active runtime/location instead of the single global methods, keeping the same intervals and `_refreshFor` values.
  - `_syncActiveStationRuntimes()` (from Task 6) now also calls `_syncSourceSockets()` and starts/stops forecast/weather/history/stats polling; a runtime whose station is not in the catalog yet has no socket and shows the waiting state; when the catalog loads after refresh, call sync again.
  - Stats wanted per runtime: a station needs stats when any active tile bound to it is `lightning`, `rain` or `wind`; keep `lightningWanted`, `rainWanted`, `windWanted`, `statsWanted` over legacy runtime for existing tests.
  - On `dispose`, stop every socket and timer in `_sourceSockets`, cancel per-runtime retry timers.
  - `_pauseFor` handles pause keys starting with `weatherflow:<sourceId>` by marking only the source's stations; keep old keys for legacy.

- [ ] **Step 1: Write failing tests in `test/multi_station_runtime_test.dart`**
  - `'one socket listens to two devices and routes frames by device id'`: add one account with stations 111 (device 101) and 222 (device 102); call `prepareSourceSocketForTest('wf-1', [101, 102])`; send `obs_st` frames for device 101 and 102 through `handleMessageForTest`; expect runtime 111 changed only for 101 and runtime 222 only for 102. Also send a rapid_wind frame for each and a frame with an unknown device id (ignored).
  - `'a station with two devices contributes both to the account socket'`: Tempest Home station 111 has devices 101 and 102 (`device_type` `HB` and `ST`); expect the source socket listens to both ids and routes a frame from each to runtime 111.
  - `'a socket frame without a device id routes only when there is one device'`.
  - `'two stations on one token poll their own endpoints'`: fake client records `/observations/station/<id>`; active layout has both station tiles; call the keyed poll methods or the timer body; expect both station ids requested and each runtime gets its own observation.
  - `'a 401 on one account does not stop a second account'`: tokens A and B, station A returns 401, station B 200; expect runtime B's observation set and source A error set.
  - `'a 429 pauses only its own account'`.
  - `'the periodic timer loop uses keyed pollers'` if the timer loop is exposed through a test hook; otherwise test the sync method that starts active runtimes.
- [ ] **Step 2: Run and see failures.**
- [ ] **Step 3: Implement the socket changes and keyed pollers, keeping legacy wrappers.** Add `FB Changed` notes on every constructor line, callback and moved poll method. Do not open more than one socket per token.
- [ ] **Step 4: Run focused tests.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/multi_station_runtime_test.dart test/live_socket_path_test.dart test/station_catalog_test.dart test/lightning_stats_test.dart test/forecast_test.dart test/temperature_trend_test.dart test/settings_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: pass.

---

### Task 8: Per-location runtime for Alerts, Air, ISS, Santa, Sun, Moon and Cyclone tiles

**Files:**
- Create: `lib/state/location_state.dart`, `test/location_runtime_test.dart`, `test/location_tiles_test.dart`
- Modify: `lib/state/app_controller.dart`, `lib/ui/tiles/tiles.dart`, `lib/ui/layout/layout_editor.dart` (remove the old profile ISS button dependency only where needed; full editor work is Task 11)

**Interfaces:**
- `class LocationKey`:
  - `final String id; final LatLng? point;`
  - `static const LocationKey none = LocationKey._('default', null);`
  - `static LocationKey fromPoint(LatLng point)` – normalizes to 5 decimal places and uses id `'35.66586,-97.50613'`; `-0.00000` becomes `0.00000`.
- `class LocationRuntime`:
  - `LocationKey key; LatLng? point;`
  - Alerts: `List<WeatherAlert> alerts = []`, `String? alertsMessage`, `bool busyAlerts = false`, `int alertsRun = 0`.
  - Air: `AirQuality? air`, `String? airMessage`, `bool busyAir = false`, `int airRun = 0`.
  - ISS: `List<IssPass> issPasses = []`, `DateTime? issPassesAt`, `String? issMessage`, `bool issBusy = false`, `int issRun = 0`, `Timer? issRecompute`.
  - (Task 9 adds image feed fields to this class.)
- `AppController`:
  - `final Map<String, LocationRuntime> _locationRuntimes = <String, LocationRuntime>{};`
  - `LocationKey get defaultLocationKey` – `LocationKey.fromPoint(LatLng(profile.latitude!, profile.longitude!))` when both valid, else `LocationKey.none`.
  - `LocationRuntime get defaultLocationRuntime` – get/create for `defaultLocationKey`. Old public fields `alerts`, `alertsMessage`, `air`, `airMessage`, `issPasses`, `issPassesAt`, `issMessage`, `issBusy` become getters/setters over this runtime (comment old declarations).
  - `LatLng? locationPointForTile(TileSpec tile) => tileLocation(tile, profile);`
  - `LocationRuntime locationRuntimeForTile(TileSpec tile)` – never returns null. When `locationPointForTile(tile)` is non-null, returns the runtime for `LocationKey.fromPoint(point)`; when the point is null, returns `defaultLocationRuntime` (`LocationKey.none` for no default point) so legacy tests that set `controller.alerts` and pump a tile keep working. Callers check `locationPointForTile(tile) == null` to decide whether to show the tile location message.
  - `void _syncLocationRuntimes()` – computes the location keys used by location tiles in the current layout (`tileLocation(tile, profile)`), creates runtimes, starts the needed pollers via timers in `_startTimers`, and disposes runtimes no tile uses. Called from `_loadConfig`, `updateProfile`, `updateLocation`, `saveLayout`, tile option updates. Keep old `_reloadLocationTiles` as a commented block and add a call to `_syncLocationRuntimes` in `updateLocation` and the legacy station-change path. In the legacy `updateProfile(stationId:)` station-change path, reset `defaultLocationRuntime` (cancel its run/pending state, clear alerts, air, ISS passes and image feed fields, bump run counters) before starting the new polls, matching the old clearing behavior that `alert_ticker_test.dart` and `local_radar_test.dart` expect.
  - Keyed pollers: `Future<void> pollAlertsFor(LocationRuntime location)`, `pollAirFor(LocationRuntime location)`, `pollIssFor(LocationRuntime location)`, `pollIssForTile(TileSpec tile)`; existing `pollAlerts()`, `pollAir()`, `pollIss()` become wrappers over `defaultLocationRuntime` (tests keep working). Per-location run counters guard late replies: a reply is applied only when its run matches `location.alertsRun`/`airRun`/`issRun`; busy flags per runtime.
  - Alerts: filters/tag logic unchanged except the point comes from `location.point`; `location.alerts` and `location.alertsMessage` set per runtime; health id `'alerts'` overall; per-tile Alerts tile shows its runtime's alerts/message (and existing "no feed" message).
  - Air: same per location; missing OpenAQ key message remains `'Add a free OpenAQ key in Settings'`; health id `'air'`.
  - ISS: fetch the TLE once globally (existing `_issTle`, `_issTleFetchedAt`, `pollIss` TLE fetch part), compute passes per `LocationRuntime` for its point. Compute passes for the maximum 14 days so each tile can show its own `days` limit; the tile display uses `tile.optionInt(tileIssDaysKey, profile.issDays)` and `tile.optionBool(tileIssListViewKey, profile.issListView)`. `controller.issPassesForTile(tile)` returns the filtered pass list for the tile, and the ISS tile computes its upcoming list, next pass and spotting state from that list through the existing pure helper instead of reading `controller.issUpcomingPasses` or `controller.issPasses`. The legacy `issPasses` and `issUpcomingPasses` facades return the default runtime's full list so old tests pass.
  - `pollStorms()` stays global (GDACS/NHC feeds); `stormTracks` stays global. Cyclone tiles read the global `storms`/`stormTracks`/`stormMessage` and filter by their own `locationPointForTile` instead of `controller.stationPoint`.
  - Santa: route fetch (`pollSanta`, `_santaRawStops`, `santaMessage`, `santaUsingFallback`) stays global; the tile receives its own point (fallback default point, then null) and computes local time/distance from that point instead of `controller.stationPoint`.
  - Sun and Moon tiles: take `point = controller.locationPointForTile(tile)` and compute with it. All location tiles with a null point show `Set a location on this tile` (old texts such as `Set latitude and longitude in Settings` are commented; update affected tests with an `FB Changed` note). Moon southern-hemisphere check uses the tile point.
- `lib/ui/tiles/tiles.dart` changes:
  - `_SunTile(controller, point)`, `_MoonTile(controller, point)`, `_AlertsTile(controller, location)`, `_AirTile(controller, location, point)`, `_IssTile(controller, location, point, days, listView)`, `_SantaTile(controller, point)`, `_CycloneTile(controller, point)`.
  - Each widget reads its location runtime's `alerts`/`air`/`issPasses`/messages instead of `controller.alerts` etc.; show no stale data from another point.
  - Alert detail/list dialog opened from the Alerts tile or ticker uses the runtime/ticker entries (Task 10 for ticker).

- [ ] **Step 1: Write failing tests in `test/location_runtime_test.dart`**
  - `'two Alerts tiles with different points keep their own alerts'`: fake NWS/alerts client returns different alerts by point; active layout has two `alerts` tiles with options 40,-89 and 35.67,-97.51; call keyed polls; expect each runtime's alerts and each tile's rendered rows to match its own point.
  - `'a late alert reply for an old location is dropped'`: start poll for point A, change tile option to point B, complete A's reply; expect B's runtime unchanged.
  - `'two Air tiles show their own station'`: fake `AirClient` returns different `AirQuality` per point.
  - `'two ISS tiles with different points get different passes'`: use the saved TLE fixture from existing ISS tests; expect pass lists differ by point and each tile applies its own days limit.
  - `'the legacy fields still show the default location data'`: set `controller.profile.latitude/longitude`, write `controller.alerts` and `controller.issPasses`, pump `_AlertsTile`/`_IssTile` via `TileBuilder` with no tile options; expect the old behavior.
  - `'a tile location change updates the poll point'`: changing tile options and calling save/sync causes a new poll for the new point.
- [ ] **Step 2: Write failing tests in `test/location_tiles_test.dart`**
  - `'two Sun tiles at different latitudes show different sunrise times'`.
  - `'the Moon tile turns the disc for its own southern point'`: one tile north, one tile south.
  - `'two Cyclone tiles filter storms by their own point'`: fake storms list; north tile shows a storm within range, far tile shows none.
  - `'Santa uses the tile point for the local time and distance'`: use the existing Santa fixture; two points produce different distances/local clock text.
  - `'a location tile without any point asks for a location on the tile'`.
- [ ] **Step 3: Implement `location_state.dart`, controller runtimes and tile changes.** Comment old global poll blocks and field declarations; add `FB Changed` notes.
- [ ] **Step 4: Run focused tests.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/location_runtime_test.dart test/location_tiles_test.dart test/alerts_test.dart test/sun_tile_test.dart test/moon_tile_test.dart test/iss_tile_test.dart test/santa_tile_test.dart test/alert_ticker_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: pass. Update tests whose messages changed with `FB Changed` notes.

---

### Task 9: Per-location image feeds for Radar, Local radar and Satellite tiles

**Files:**
- Modify: `lib/state/location_state.dart`, `lib/state/app_controller.dart`, `lib/ui/tiles/tiles.dart`
- Create: `test/image_location_tiles_test.dart`

**Interfaces:**
- Add to `location_state.dart`:
  - `class ImageFeedState { List<ImageFrame> frames = []; LatLngBounds? bounds; ImageFreshness freshness = const ImageFreshness(); String? message; int? imageHash; bool busy = false; bool pending = false; int run = 0; }`
  - In `LocationRuntime`: `final Map<String, ImageFeedState> radarFeeds = {};`, `final Map<String, ImageFeedState> satelliteFeeds = {};`, `ImageFeedState localRadarFeed = ImageFeedState();`, `ImageFrame? localRadarBorder; ImageFrame? localRadarRoads; ImageFrame? localRadarCounties; String? localRadarLabel; DateTime? roadsFailedAt; DateTime? countiesFailedAt;`.
  - Feed key helper: `String imageFeedKey(String kind, String sourceOption) => '$kind|${key.id}|$sourceOption';` where `sourceOption` is the tile's `source` option or `''` when none; the chosen source for `''` is the first enabled source whose bounds cover the point (existing `_sourceFor` rule, now taking the point).
- `AppController`:
  - `ImageFeedState radarFeedForTile(TileSpec tile)`, `satelliteFeedForTile(TileSpec tile)`, `localRadarFeedForTile(TileSpec tile)` – use `locationRuntimeForTile(tile)` (one contract: the tile point runtime, or `defaultLocationRuntime` when the point is null), resolve the source option and chosen source, and return that runtime's feed state.
  - Keyed pollers: `Future<void> pollRadarFor(LocationRuntime location, String sourceOption, String kind)`, `pollLocalRadarFor(LocationRuntime location)`, `pollSatelliteFor(LocationRuntime location, String sourceOption)`. Each uses the feed state's `run`, `busy`, `pending`, `imageHash`, `freshness` and `message`; bounds are computed from the runtime point as now; source lookup takes the point; a 429 pauses that source id globally (`radar:<sourceId>` or existing `radar` key for the default source), not other sources. Local radar keeps roads/counties retry stamps per location runtime; its nearest NWS station lookup uses the runtime point; overlays are per runtime.
  - Existing public fields `radarFrames`, `radarBounds`, `radarFreshness`, `radarMessage`, `satelliteFrames`, `satelliteBounds`, `satelliteFreshness`, `satelliteMessage`, `localRadarFrames`, `localRadarBorder`, `localRadarRoads`, `localRadarCounties`, `localRadarBounds`, `localRadarLabel`, `localRadarMessage`, `localRadarFreshness` become getters/setters over the default location runtime's `radarFeeds['radar|${defaultKey.id}|']`, `satelliteFeeds['satellite|${defaultKey.id}|']`, and `localRadarFeed`/overlay fields. Old private image hash/run/pending fields move into the feed states.
  - Existing `pollRadar()`, `pollLocalRadar()`, `pollSatellite()` wrappers call the keyed pollers for the default runtime and empty source option, so old tests pass.
  - `_sourceFor(String kind, {LatLng? point, String? wanted})` replaces the old no-point version (comment old signature and line); old default behavior with null point stays "first enabled source".
  - `_startTimers` loops active location runtimes and calls alerts, air, radar feeds, local radar feeds, satellite feeds, ISS as needed; intervals come from `_refreshFor` per feed/source as before.
- `lib/ui/tiles/tiles.dart`:
  - `_ImageTile` and its large-view overlay for `radar`/`satellite`/`localRadar` receive the feed fields (or the `ImageFeedState`) from `TileBuilder`; no tile reads shared controller radar/satellite/localRadar fields. Tile click detail dialogs receive the same feed state. `updatedForSource` returns null for these types as before.
  - Tile setup continues to support per-tile `source` option; source and location together select the feed.

- [ ] **Step 1: Write failing tests in `test/image_location_tiles_test.dart`**
  - `'two radar tiles with different points store and draw their own frames'`: fake `ImageSourceLoader` returns a distinct frame per call based on bounds; two radar tiles with different points; call keyed polls; each tile shows its own frame, and each feed's bounds center matches its point.
  - `'a late radar reply for an old point does not overwrite the new point'`.
  - `'two local radar tiles use their own nearest station and overlays'`: fake NWS radar list; two points pick different stations; labels/frames differ.
  - `'two satellite tiles keep separate frames'`.
  - `'a radar tile with a source option uses that source feed'`: same point, two source options; two feeds.
  - `'the legacy controller radar fields still serve a tile with no options'`.
- [ ] **Step 2: Run and see failures.**
- [ ] **Step 3: Implement the feed states, keyed pollers and `_ImageTile` changes.** Comment old global fields/blocks; add `FB Changed` notes; keep old wrappers.
- [ ] **Step 4: Run focused tests.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/image_location_tiles_test.dart test/overlay_test.dart test/local_radar_test.dart test/roads_test.dart test/counties_test.dart test/nexrad_level2_test.dart test/wms_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: pass.

---

### Task 10: Alert ticker follows Alerts tiles, location labels, and top bar app name

**Files:**
- Modify: `lib/state/app_controller.dart`, `lib/data/sources/alerts.dart`, `lib/ui/alerts/alert_ticker.dart`, `lib/ui/shell/dashboard.dart`, `test/alert_ticker_test.dart`
- Create: `test/alert_ticker_locations_test.dart`

**Interfaces:**
- `class LocatedAlert { final WeatherAlert alert; final String locationLabel; const ... }` in `lib/data/sources/alerts.dart` (not in the controller).
- `AppController`:
  - `List<LocatedAlert> get tickerAlerts` – iterate every tile of type `alerts` on every page of the current layout; resolve `locationRuntimeForTile(tile)` and `tileLocation(tile, profile)`; skip tiles with no point; add each alert from that runtime. Deduplicate by alert identity (`alert.id` when non-empty, else `'${alert.source}|${alert.title}|${alert.sent}|${alert.area}'`); when the same alert belongs to several Alerts tiles, merge their labels into one entry, distinct labels joined with `', '`. If the layout has no Alerts tiles, return an empty list (no ticker). Keep `controller.alerts` legacy getter for existing tests.
  - Labels: use `tileLocationLabel(tile, profile)` from Task 4 (custom tile title, else saved location name, else coordinates). Prefix the ticker segment with `'$locationLabel: '` only when the current layout has Alerts tiles at two or more distinct locations; a single Alerts location keeps the existing ticker text exactly (this keeps old ticker tests passing).
- `lib/ui/alerts/alert_ticker.dart`:
  - `AlertTicker` and `AlertListDialog`/`AlertDetailDialog` accept `List<LocatedAlert>` or keep `List<WeatherAlert>` plus an optional `Map<String, String>` of labels? Use a new optional parameter `List<LocatedAlert>? locatedAlerts`; when null, work as before over `alerts` (old tests and callers keep working). `_tickerSegment` adds the label prefix when `locationLabel` is non-empty and multiple locations exist. The full alert list shows the location label next to each alert.
- `lib/ui/shell/dashboard.dart`:
  - `_TopBar(station: ...)` call passes `appName` always (comment the old `profile.stationName` expression; keep `_TopBar` parameter name to limit churn).
  - `_StatusStrip(alerts: controller.alerts, ...)` passes `locatedAlerts: controller.tickerAlerts`. Dashboard ticker rule: show the ticker only when `locatedAlerts` is non-empty; an empty list means no Alerts tiles or no alerts, so no ticker. Direct `AlertTicker(alerts: ...)` calls with `locatedAlerts == null` keep the old behavior for existing tests.
  - `_openAlertsDialog` follows `controller.tickerAlerts`; with no Alerts tiles, the ticker and dialog do not open. Update any old dashboard test that expected a ticker without an Alerts tile (with an `FB Changed` note).
- Tests in `test/alert_ticker_locations_test.dart`:
  - `'the ticker shows alerts from every Alerts tile in the layout'`: two Alerts tiles at different points; runtimes hold different alerts; `tickerAlerts` has both with their labels; pump `AlertTicker` and expect both titles and both labels.
  - `'the ticker is empty when the layout has no Alerts tile'`.
  - `'one alert that covers both locations shows once with both labels'`.
  - `'one Alerts tile keeps the old ticker text without a label'`: pump `AlertTicker` with the existing alerts list; expect unchanged text (old tests pass).
  - `'the top bar caption shows the app name'`: pump the dashboard with a station name saved; expect `appName`, not the station name.
- Update old `alert_ticker_test.dart` cases that expected polling without an Alerts tile (if any) with `FB Changed` notes and a layout containing an Alerts tile.

- [ ] **Step 1: Write the failing tests and run them.**
- [ ] **Step 2: Implement `tickerAlerts`, labels and UI changes.**
- [ ] **Step 3: Run `flutter test test/alert_ticker_locations_test.dart test/alert_ticker_test.dart test/alerts_test.dart test/widget_test.dart --no-pub` and `flutter analyze --no-pub`.** Expected: pass.

---

### Task 11: Layout editor station picker, location editor and ISS tile options

**Files:**
- Create: `lib/ui/layout/station_picker.dart`, `lib/ui/layout/location_editor.dart`, `test/layout_tile_sources_test.dart`
- Modify: `lib/ui/layout/layout_editor.dart`, `lib/ui/iss/iss_dialog.dart`, `lib/state/app_controller.dart` (tile option save helper)

**Interfaces:**
- `StationPicker({required AppController controller, required TileSpec tile, required void Function(String? sourceId, String? stationId) onChanged})`:
  - Drop-down items from `controller.tempestStations`, sorted by station name then source label, text `'<stationName> — <sourceLabel>'`, value `'<sourceId>:<stationId>'`.
  - Current value from tile options; when the current key is missing from the list, show it as `'Saved station (not loaded)'` so a migrated tile keeps its binding while offline.
  - Placeholder `'Choose a station'`; Refresh icon button calls `controller.refreshWeatherStations()`; shows source errors (for sources with errors) below in small error text; shows `'No stations yet. Add a weather station in Settings.'` when the catalog is empty.
  - `onChanged` writes both option keys; selecting the placeholder removes both options (passes nulls).
- `LocationEditor({required AppController controller, required TileSpec tile, required void Function(double? latitude, double? longitude) onChanged})`:
  - Latitude and longitude text fields with keys `tile-latitude-<tile.id>` and `tile-longitude-<tile.id>`, initial text from tile options; when tile has no own point show a hint line `Using default location: <lat>, <lon>` or `No default location set` when profile default is null.
  - Validation uses the same messages as Settings (`Latitude must be a number from -90 to 90.`, `Longitude must be a number from -180 to 180.`, `Enter both latitude and longitude, or leave both empty.`); both empty clears the tile point (calls `onChanged(null, null)`); valid pair calls `onChanged(lat, lon)`.
  - Saved locations drop-down from `controller.profile.savedLocations`; picking one fills both fields and calls `onChanged`. `Save as` text field + Save button calls `controller.saveLocation(name: ..., latitude: ..., longitude: ...)`, handling `FormatException` with a visible message; refresh list after save. Delete icon next to a picked saved location calls `controller.removeLocation`.
  - `Use station location` drop-down listing `controller.tempestStations` (same labels as `StationPicker`); picking one fills both fields with that station's latitude/longitude and calls `onChanged`.
  - Key the widget by `tile.id` and sync its text controllers in `didUpdateWidget` when the option values change; dispose text controllers.
- `LayoutEditorScreen` and `_TileRow`:
  - `_hasOptions` and `_options(BuildContext context)` are methods on `_TileRow` (`lib/ui/layout/layout_editor.dart` lines 1588-1607), not on the editor state. `_TileRow` already holds `tile` and `onOption(key, value)`. Add `required AppController controller` and change `onOpenIss` to `ValueChanged<TileSpec>` (or pass `(tile) => _openIssDialog(tile)` as the closure). `LayoutEditorScreen` passes `controller: ref.watch(appControllerProvider)` when it builds `_TileRow` at line 855, so saved location changes rebuild the row.
  - `_TileRow._hasOptions(String type)` returns true for every type in `tempestStationTileTypes` and `locationTileTypes`; add `lightning`, `sun`, `moon`, `cyclone`, `air`, `santa` so their rows show the source controls.
  - `_TileRow._options(BuildContext context)` adds `StationPicker` for Tempest station tile types and `LocationEditor` for location tile types at the top of the option list. Existing option widgets stay, and tooltips/help icons stay. Picker/editor changes write options through the existing `onOption`; saved-location edits call controller methods directly, which notify and rebuild the row through `ref.watch`.
  - `_defaultOptions(String type)` becomes `_defaultOptions(String type, AppController controller)`: when the type is in `tempestStationTileTypes` and `controller.tempestStations.length == 1`, include `stationSource` and `stationId` for that station; otherwise `{}` (plus existing `pressure`/`clock` defaults). `_addTile` and `_changeType` pass the controller from `ref.read(appControllerProvider)`.
  - `_openIssDialog` takes the selected tile's `TileSpec` and applies the dialog result to tile options through `_setOption` (`latitude`, `longitude`, `days`, `listView`); no profile write from the layout editor path. Keep the old `IssDialog(controller:)` constructor for the legacy callers and tests, and add `IssDialog.forTile({required controller, required tile, required onApply})`. Dialog fields: location (reuse coordinate validation; empty both means use default), Days 1..14 (default `tile.optionInt(tileIssDaysKey, profile.issDays)`), list view switch (default `tile.optionBool(tileIssListViewKey, profile.issListView)`).
  - `controller.saveLayout` already reloads config and picks the layout; add `_syncActiveStationRuntimes()` and `_syncLocationRuntimes()` after the layout is picked (Task 6/8 hooks).
- No new controller tile-option save helper is needed; the editor applies changes locally and saves the layout as usual.

- [ ] **Step 1: Write failing widget tests in `test/layout_tile_sources_test.dart`**
  - `'a new Tempest tile takes the only station automatically'`: controller with one catalog station; open the editor, add `temperature`; expect the saved layout JSON tile options contain `stationSource` and `stationId` for that station.
  - `'with two stations a new Tempest tile asks for a station'`: add `wind`; options have no station keys; the row shows a station picker; choose the second station; options contain its keys.
  - `'a location tile shows the default location and saves an override'`: profile default 40,-89; add `sun`; expect the default hint; enter 35.66586 and -97.50613; save; expect options `latitude: 35.66586`, `longitude: -97.50613`.
  - `'a location tile can copy a station point and pick a saved location'`: two stations, one saved location; pick each and verify options.
  - `'a saved location can be named in tile setup'`: enter coordinates and name `Cabin`, save; `controller.profile.savedLocations` contains `Cabin`; it appears in the drop-down.
  - `'a bad tile coordinate shows a plain message and is not saved'`.
  - `'the ISS tile dialog stores days and list view on the tile'`: set values in the dialog, apply, save; expect tile options `days`/`listView`; profile `issDays`/`issListView` unchanged.
  - `'a tile whose weather station account was removed asks for a new station'`: remove the bound account; the tile row's station picker shows the missing-account note and `onChanged` can pick another station.
  - Keep existing layout editor tests passing; update any selector/title changed with `FB Changed` notes.
- [ ] **Step 2: Run and see failures.**
- [ ] **Step 3: Implement the two widgets and editor changes.** Keep option UI compact enough for a narrow editor row (wrap controls in the existing `Wrap`). Add `FB Changed` notes.
- [ ] **Step 4: Run focused tests.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/layout_tile_sources_test.dart test/layout_editor_test.dart test/iss_tile_test.dart test/help_spacer_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: pass.

---

### Task 12: One-time migration of old profile and layouts to the source model

**Files:**
- Create: `lib/state/source_migration.dart`, `test/migration_test.dart`
- Modify: `lib/state/app_controller.dart`, `test/settings_test.dart`, `test/station_tiles_test.dart`

**Interfaces:**
- `class MigrationOutcome { final bool changed; final List<LayoutSpec> layouts; final Set<String> changedLayoutIds; final bool addedLegacySource; }`
- `MigrationOutcome migrateProfileAndLayouts({required Profile profile, required List<LayoutSpec> layouts, required bool hasLegacyToken})` (pure: no file or network I/O; it may append the legacy source to `profile.stationSources`, but it never changes `profile.schema`):
  - If `profile.schema == 'tempest.profile/2'`, return `changed: false` with the input layouts unchanged.
  - Determine legacy station: `profile.stationId` parses to a positive int.
  - When legacy station exists and `hasLegacyToken` is true: ensure source id `'wf-legacy'` exists with brand `'weatherflow'`, model `'tempest_home'`, label `'WeatherFlow'` (append if missing, set `addedLegacySource: true`); binding sourceId = `'wf-legacy'`; stationId = trimmed `profile.stationId`. The old single-station app used the Tempest Home `/stations` endpoint, so the legacy source is Tempest Home. If `hasLegacyToken` is false, do not add the source or bind station tiles.
  - Build new layouts (the spec objects are immutable) and return them in `outcome.layouts`; for every layout/page/tile:
    - Tempest station tiles (`tempestStationTileTypes`): when both `stationSource` and `stationId` options are missing or invalid AND the legacy source exists, set `stationSource: 'wf-legacy'`, `stationId: <old id>` (string) and mark the layout changed.
    - ISS tiles: when no `days` option set, set `days` to `profile.issDays` clamped 1..14; when no `listView` option set, set `listView` to `profile.issListView`; mark changed if added.
    - Own location for ISS tiles: when the ISS tile has no own valid `latitude`/`longitude` option, use old profile `issLatitude`/`issLongitude` when both are valid, else the profile default latitude/longitude when both are valid. Mark the layout changed when options are added.
    - Other location tiles (`locationTileTypes` without `iss`): when the tile has no own valid `latitude`/`longitude` options AND the profile default latitude/longitude are valid, set options `latitude`/`longitude` to the profile default values; mark the layout changed.
- The pure function does not change `profile.schema`. Set `profile.schema = 'tempest.profile/2'` only in the controller after all file writes succeed. Migration is idempotent because already-bound tile options are left alone.
- `_loadConfig` keeps the source file of each loaded layout: add `final Map<String, File> _layoutFileById = <String, File>{};` filled while reading each layout file (`_layoutFileById[layout.id] = file`), and add `bool _configLoadOk = false;` set true after a good load and false after a failed load. This keeps user-renamed layout files in place; do not write migrated layouts to a new file named from the layout id.
- `AppController` bootstrap order after profile, token, openAq load and the initial `_loadConfig()`:
  - Run migration only when `_configLoadOk` is true. If config loading failed, keep `profile.schema` at `tempest.profile/1`, log a warning, and continue in legacy mode; migration retries at the next start (or after a later successful config load).
  - If `profile.schema != 'tempest.profile/2'` and `_configLoadOk`: keep a copy of the old `profile.stationSources`, pass `hasLegacyToken: token != null && token!.isNotEmpty` and the loaded `layouts` to `migrateProfileAndLayouts`. Write each changed layout to `_layoutFileById[layout.id]` using `JsonEncoder.withIndent('  ')`; never delete a layout file. Catch `FileSystemException`/`FormatException` on each write, log a warning and leave that file untouched. Only when every changed layout write succeeded: if `outcome.addedLegacySource`, copy the old token into `paths.stationSecretFile('wf-legacy', 'token')` through `_secrets.write` (keep the old token file; no delete); set `profile.schema = 'tempest.profile/2'`; save the profile; replace `layouts` with `outcome.layouts` and pick `layout` from it. When a layout write or the secret copy failed, restore `profile.stationSources` from the saved copy, leave `profile.schema` at `tempest.profile/1` and keep the old in-memory layouts, so the next start retries. Migration is idempotent because already-bound options are left alone.
  - After migration, call `refreshWeatherStations()` (await it during bootstrap in a try/catch like the old `_startWeather`), `_syncActiveStationRuntimes()`, `_syncLocationRuntimes()`, `_syncSourceSockets()`.
  - Bootstrap start rule: if `profile.stationSources` is non-empty and schema is v2 (or migration created a source and completed), do not call legacy `_startWeather`; if no sources exist and `token` + `profile.stationId` are present, keep the old `_startWeather` path for compatibility and old tests. Keep old lines commented.
  - `_stationSetupMessage` text updates to `'Add a weather station in Settings, or set a location on each tile.'` (old text commented; update `settings_test.dart` and any other test that asserts the old sentence with an `FB Changed` note).
  - After migration, the old global `profile.stationId`/`stationName` stay in profile.json for compatibility and the old token file stays; Settings no longer shows them.
- Idempotence: second bootstrap sees schema v2 and changes nothing. A user-cleared tile location (no `latitude`/`longitude` options) after migration stays cleared on reload because migration does not run again.

- [ ] **Step 1: Write failing tests in `test/migration_test.dart`**
  - `'an old layout binds Tempest tiles to the legacy station and copies the default location'`: fixture `test/fixtures/old_default_layout.json` plus an added `iss` tile and an old profile (stationId 134458, lat 40, lon -89, schema 1, hasLegacyToken true); run pure migration; expect every station tile in `outcome.layouts` has `stationSource: 'wf-legacy'` and `stationId: '134458'`, every location tile has `latitude: 40`, `longitude: -89`, the ISS tile has `days`/`listView`, and `outcome.changed` is true with the layout id listed.
  - `'an old ISS tile keeps its own ISS point before the default location'`: old profile with `issLatitude: 35.68`, `issLongitude: -97.5` and default 40, -89; legacy profile schema v1; expect the ISS tile gets 35.68, -97.5 while a Sun tile gets 40, -89.
  - `'an old profile without a token leaves station tiles unbound but still copies the default location'`.
  - `'an old profile without a default location leaves location tiles without a point'`.
  - `'a second migration changes nothing'`.
  - `'a cleared tile location stays cleared after reload'`: migrate, remove tile options, run migration again (schema v2) → options stay absent.
  - Bootstrap test with temp support dir: write old profile.json, old layout json with its file name different from `layout.id`, `secrets/weatherflow.token`, fake `/stations` client; call `bootstrap()`; expect new secret file `station_wf-legacy_token.key`, source `wf-legacy` in profile, the SAME layout file (not a new one) has the bound options, and a second bootstrap does not rewrite layout files (compare `lastModifiedSync` or file text).
  - `'a config load failure keeps schema 1 and does not migrate'`: bad layout JSON in the layouts folder; bootstrap leaves profile schema 1 and keeps the old layout file text.
  - `'the default profile has no sources and keeps old fields'` (old tests continue to pass).
- [ ] **Step 2: Run and see failures.**
- [ ] **Step 3: Implement `source_migration.dart`, bootstrap changes and message update.** Add `FB Changed` notes; keep old bootstrap lines commented.
- [ ] **Step 4: Run focused tests.**
  Run: `/e/tools/flutter/bin/flutter.bat test test/migration_test.dart test/settings_test.dart test/station_tiles_test.dart test/paths_test.dart test/layout_editor_test.dart --no-pub` then `flutter analyze --no-pub`. Expected: pass.

---

### Task 13: Help, docs, version, changelog and full verification

**Files:**
- Modify: `lib/ui/help/help_topics.dart`, `docs/First-time-setup.md`, `docs/Settings.md`, `docs/Layout-editor.md`, `docs/Dashboard-and-tiles.md`, `docs/Troubleshooting.md` (where station setup is described), `lib/core/changelog.dart`, `lib/core/app_info.dart`, `pubspec.yaml`, `windows/runner/Runner.rc`, `docs/_data/release.yml`, `README.md` (version references only if the consistency test needs them), plus tests that assert version numbers.
- Create: no new docs.

**Version choice:** `0.8.0+26`, release date `2026-12-26`, because the profile and tile model changes and old layouts are migrated on first start. If the user wants another version, use it in all places.

- [ ] **Step 1: Update help topics and user docs**
  - `station` help: How to add a weather station account (Add weather station, brand, model, API field, several tokens), where stations are listed, what a rejected token means.
  - `location` help: default location plus per-tile location, saved locations by name, station shortcut.
  - `tileoptions` and each affected `tile_<type>` help: station picker on Tempest tiles; location controls on location tiles; ISS days/list view on the ISS tile; remove any wording that says lat/long comes only from Settings.
  - `settings`/alert ticker help: ticker follows Alerts tiles and names locations when there are several.
  - `docs/Settings.md`: Weather stations section, Default location section; remove typed Station number instructions.
  - `docs/First-time-setup.md`: add WeatherFlow account, then pick the station on the tiles.
  - `docs/Layout-editor.md`: station picker, location editor, saved locations, station shortcut, ISS tile settings.
  - `docs/Dashboard-and-tiles.md`: Tempest tiles bound to stations, all location tiles, ticker behavior, top bar app name.
  - `docs/Troubleshooting.md`: rejected token per account, tiles that need a station or location.
  - Keep every doc link in `.html` form where the existing docs use it. Add `<!-- FB Changed (20261226): ... -->` notes on changed blocks.
- [ ] **Step 2: Update version and changelog**
  - `pubspec.yaml` `version: 0.8.0+26`; `lib/core/app_info.dart` `appVersion`/`appBuild`; `windows/runner/Runner.rc`; `lib/core/changelog.dart` new `AppRelease(version: '0.8.0', date: '2026-12-26', changes: [...])`; `docs/_data/release.yml` seed version and label (comment old lines); any test expectations in `test/version_consistency_test.dart` that list the current version (follow its failure messages; comment old lines and add new under `FB Changed`).
  - Changelog bullets: multiple Tempest stations at once; add weather station accounts and pick stations from the API list; per-tile station and location; saved locations; ticker follows Alerts tiles; existing layouts migrate automatically.
- [ ] **Step 3: Update help/version tests as needed** with `FB Changed` notes.
- [ ] **Step 4: Run the full checks**
  - `/e/tools/flutter/bin/flutter.bat analyze --no-pub` → no issues.
  - `/e/tools/flutter/bin/flutter.bat test --no-pub` → all tests pass. If a golden image changes on purpose, inspect it and run the named golden test with `--update-goldens`, then report the change. Do not update a golden to hide a wrong change.
  - `py -3 -m unittest discover -s tool/tests -v` → all Python tests pass (install PyYAML only if the workflow tests need it and the user agrees).
  - Check `git status` and `git diff --stat`; report files changed, test counts and any skipped check. Do not commit or push.
- [ ] **Step 5: Manual smoke test list for the user**
  - Add two WeatherFlow accounts with different tokens; open the layout editor and confirm tiles list the stations from both tokens.
  - Put two temperature tiles bound to different stations on one page; confirm different readings and update times.
  - Add two Sun tiles with different points; confirm different sunrise times. Add two Alerts tiles at different points; confirm the ticker shows both labelled.
  - Start with an old profile/layout copy; confirm Tempest tiles keep the old station and location tiles keep the old point after first start; clear one tile's location, restart, confirm it stays cleared.

---

## Out of Scope for This Plan

- Ambient Weather brand implementation: the official API documentation is offline. When it returns, add a `WeatherStationModelSpec`, credential fields, a brand client and station-specific tile types using the same source/catalog/runtime pattern; do not reuse Tempest tile types for Ambient data.
- Multiple OpenAQ keys or keys per brand other than weather station accounts. The single OpenAQ key stays in Settings for now.
- Changing the poll intervals or adding faster WeatherFlow polling. The official policy gives no numeric limit; keep the current rates and honour 429 `Retry-After` per account.
- Committing, pushing, releasing or publishing. The user asks for each of those separately.
