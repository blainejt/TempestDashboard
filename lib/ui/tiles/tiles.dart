// Tempest Console
// FB Changed (20261212): created this file. It holds the tile catalog. Every
// tile reads the controller snapshot and never starts its own network call.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

// FB Changed (20261222): the Alerts tile no longer launches links itself,
// because its details dialog owns the official page link. The old import
// line is kept, commented, for history.
// import 'package:url_launcher/url_launcher.dart';
// FB Changed (20261228): the Open-Meteo credit line on the new forecast tile
// opens the official Open-Meteo page. This import line is new.
import 'package:url_launcher/url_launcher.dart';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/log.dart';
// FB Changed (20261228): the alert overlay opacity clamp uses the shared
// opacity limits from the profile.
import '../../core/profile.dart';
// FB Changed (20261221): the ISS tile reads the pass and ground track types
// and draws the station icon and the ground track map.
import '../../core/iss_orbit.dart';
// FB Changed (20261225): the Santa tile uses the Santa route maths.
import '../../core/santa.dart';
// FB Changed (20261213): the moon tile now uses the local moon calculation.
import '../../core/lunar.dart';
// FB Changed (20261215): the day and night mask for the Earth picture in the
// Sun tile.
// FB Changed (20261221): the daylight mask moved to the shared DayNightEarth
// widget, so the Sun tile and the ISS map use one owner. The old import line
// is kept, commented, for history.
// import '../../core/daylight.dart';
// FB Changed (20261213): pressure tendency helper for the pressure tile.
import '../../core/pressure_trend.dart';
// FB Changed (20261213): the wind tile draws a sock that follows the speed.
import '../../core/wind_sock.dart';
// FB Changed (20261215): the lightning tile uses the shared fork stroke alphas.
import '../../core/lightning_icon.dart';
import '../../core/solar.dart';
import '../../core/time_format.dart';
import '../../core/units.dart';
import '../../data/map/mercator.dart';
// FB Changed (20261221): the local radar city labels were removed on request
// because the list was too small. The old import lines are kept, commented,
// for history.
// import '../../data/map/us_cities.dart';
// FB Changed (20261213): the rain look helper names Observation directly.
import '../../data/weatherflow/models.dart';
import '../../data/sources/alerts.dart';
import '../../data/sources/cyclone.dart';
import '../../data/sources/image_source.dart';
// FB Changed (20261228): the Open-Meteo tile reads the daily forecast types
// and the short credit text.
import '../../data/sources/open_meteo.dart';
import '../../data/sources/registry.dart';
import '../../state/app_controller.dart';
// FB Changed (20261226): each Tempest station tile reads its own runtime.
import '../../state/station_state.dart';
// FB Changed (20261226): location tiles read their own location runtime and
// tile option keys.
import '../../state/location_state.dart';
import '../../state/tile_resolution.dart';
// FB Changed (20261220): the ISS spotting tile opens its pass list dialog.
/*
// FB Changed (20261221): the dashboard ISS tile no longer opens the pass list
// dialog, so this import is no longer used. The old import line is kept,
// commented, for history.
// import '../iss/iss_dialog.dart';
*/
// FB Changed (20261221): the dashboard ISS tile no longer opens the pass list
// dialog. The import stays because the tile still uses issPassStartLabel and
// issDurationLabel from iss_dialog.dart. The old comment and import line are
// kept, commented, for history.
import '../iss/iss_dialog.dart';
// FB Changed (20261222): the Alerts tile opens the shared alert details
// dialog, so the full warning text and covered area are one press away.
import '../alerts/alert_ticker.dart';
// FB Changed (20261221): the shared Earth picture with the day and night mask
// is used by the Sun tile and the ISS ground track map.
// FB Changed (20261225): the Sun tile now uses the shared globe map, so this
// file no longer uses DayNightEarth. The old import line is kept, commented,
// for history.
// import '../earth/day_night_earth.dart';
// FB Changed (20261225): the Santa tracker map uses the shared globe map now.
import '../earth/globe_map.dart';
// FB Changed (20261225): the Moon tile now uses the detailed lunar disc
// painter with maria, craters and a true terminator.
// FB Changed (20261225): the tile now uses MoonDisc, which loads the NASA
// Moon picture and paints it with MoonDiscPainter. The old import is kept,
// commented, for history.
// import '../moon/moon_disc.dart';
import '../moon/moon_disc_view.dart';
// FB Changed (20261221): the ISS tile draws the station on a world map and a
// small station icon that passes overhead in the top right corner.
import '../iss/iss_globe.dart';
import '../iss/iss_icon.dart';
import '../layout/layout_spec.dart';
// import '../map/city_labels.dart';
// FB Changed (20261231): the forecast tile widgets and helpers now live in this
// part file, so they share the imports and private names of this file. This
// directive is new.
part 'forecast_tiles.dart';

// FB Changed (20261225): the Santa globe zooms in on the Arctic when Santa is
// at the North Pole. At zoom 2.0 the round frame shows the area about 30
// degrees from the pole, down to 60 N, instead of the full hemisphere.
const double _santaNorthPoleZoom = 2.0;

// FB Changed (20261222): the message shown by the station data tiles when no
// Tempest station number and token are set.
const String _needsTempestStationMessage = 'Needs a Tempest station';

// FB Changed (20261226): station binding moved to TileBuilder. // FB Changed (20261222): the waiting message for a Tempest station data tile.
// // Without a station it says it needs one.
// String _stationWaitingText(AppController controller, String waitingText) =>
//     controller.hasTempestStation ? waitingText : _needsTempestStationMessage;
// 
// // FB Changed (20261222): true when a station data tile must show the station
// // message instead of its placeholder layout.
// bool _stationMissing(AppController controller) =>
//     !controller.hasTempestStation;

class TileBuilder extends StatelessWidget {
  const TileBuilder({super.key, required this.tile, required this.controller});

  final TileSpec tile;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261214): every tile carries its own text size, so the
    // small text can grow without touching the big readings.
    return _TileTextScale(
      text: _textScaleFor(tile),
      value: _valueScaleFor(tile),
      child: _buildTile(context),
    );
  }

  // FB Changed (20261214): the old build is now _buildTile, so build can wrap
  // it with the text size. The old line is kept for history.
  // Widget build(BuildContext context) {
  Widget _buildTile(BuildContext context) {
    switch (tile.type) {
      // FB Changed (20261212): pass the tile's own JSON options to the widget.
      // The options were parsed but unused before this change.
      // FB Changed (20261214): the Now tile is retired. The parser drops it, so
      // there is no case here. The old block is kept for history.
      // case 'current':
      //   return _CurrentTile(
      //     controller: controller,
      //     showFeelsLike: tile.optionBool('showFeelsLike', true),
      //   );
      case 'temperature':
        // FB Changed (20261213): the tile has a feels like line, so it has
        // the same on and off switch as the current tile.
        // FB Changed (20261226): the tile binds to its own station runtime.
        final temperatureStation = controller.stationRuntimeForTile(tile);
        if (temperatureStation == null) {
          return const _Empty(message: _needsTempestStationMessage);
        }
        // FB Changed (20261226): the old call is kept, commented, for history.
        // return _TemperatureTile(
        return _TemperatureTile(
          controller: controller,
          station: temperatureStation,
          // FB Changed (20261214): the tile can show its own temperature unit.
          units: controller.unitsFor(tile),
          showDewPoint: tile.optionBool('showDewPoint', true),
          showHighLow: tile.optionBool('showHighLow', true),
          showDelta: tile.optionBool('showDelta', true),
          showFeelsLike: tile.optionBool('showFeelsLike', true),
          // FB Changed (20261216): optional PiConsole 3h average rate line.
          showPiConsoleTrend: tile.optionBool('showPiConsoleTrend', false),
        );
      case 'wind':
        // FB Changed (20261226): the tile binds to its own station runtime.
        final windStation = controller.stationRuntimeForTile(tile);
        if (windStation == null) {
          return const _Empty(message: _needsTempestStationMessage);
        }
        // FB Changed (20261226): the old call is kept, commented, for history.
        // return _WindTile(
        return _WindTile(
          controller: controller,
          station: windStation,
          // FB Changed (20261214): the tile can show its own wind unit.
          units: controller.unitsFor(tile),
          // FB Changed (20261215): the wind sock has its own switch, like the
          // compass rose. The old line is kept, commented, for history.
          // showRose: tile.optionBool('showRose', true),
          // FB Changed (20261216): the new wind compass replaces both the old
          // wind sock and the old compass rose, so one switch (showRose)
          // controls the whole graphic. The old two-switch lines are kept,
          // commented, for history.
          // showRose: tile.optionBool('showRose', true),
          // showSock: tile.optionBool('showSock', true),
          showRose: tile.optionBool('showRose', true),
          showSock: false,
        );
      case 'rain':
        // FB Changed (20261226): the tile binds to its own station runtime.
        final rainStation = controller.stationRuntimeForTile(tile);
        if (rainStation == null) {
          return const _Empty(message: _needsTempestStationMessage);
        }
        // FB Changed (20261226): the old call is kept, commented, for history.
        // return _RainTile(
        return _RainTile(
          controller: controller,
          station: rainStation,
          // FB Changed (20261214): the tile can show its own rain unit.
          units: controller.unitsFor(tile),
          showToday: tile.optionBool('showToday', true),
          // FB Changed (20261214): the rain source is a profile setting, so
          // every rain tile follows the same choice.
          showNearcast: controller.profile.showNearcastRain,
        );
      case 'lightning':
        // FB Changed (20261226): the tile binds to its own station runtime.
        final lightningStation = controller.stationRuntimeForTile(tile);
        if (lightningStation == null) {
          return const _Empty(message: _needsTempestStationMessage);
        }
        // FB Changed (20261226): the old call is kept, commented, for history.
        // return _LightningTile(controller: controller);
        return _LightningTile(
          controller: controller,
          station: lightningStation,
        );
      case 'pressure':
        // FB Changed (20261226): the tile binds to its own station runtime.
        final pressureStation = controller.stationRuntimeForTile(tile);
        if (pressureStation == null) {
          return const _Empty(message: _needsTempestStationMessage);
        }
        // FB Changed (20261226): the old call is kept, commented, for history.
        // return _PressureTile(
        return _PressureTile(
          controller: controller,
          station: pressureStation,
          // FB Changed (20261214): the tile can show its own pressure unit.
          units: controller.unitsFor(tile),
          // FB Changed (20261213): line is the old look; gauge is new.
          style: tile.optionString('style', 'line'),
        );
      // FB Changed (20261220): the combined Sun and moon tile is retired and
      // LayoutSpec drops it. The old case is kept, commented, for history.
      // case 'astronomy':
      //   return _AstronomyTile(controller: controller);
      case 'sun':
        // FB Changed (20261226): old call line kept, commented, for history.
        // return _SunTile(controller: controller);
        return _SunTile(
          controller: controller,
          point: controller.locationPointForTile(tile),
        );
      case 'moon':
        // FB Changed (20261226): old call line kept, commented, for history.
        // return _MoonTile(controller: controller);
        return _MoonTile(
          controller: controller,
          point: controller.locationPointForTile(tile),
        );
      case 'uv':
        // FB Changed (20261214): the UV tile is retired. Its data now lives in
        // the sun tile, so an old layout that still names a uv tile shows the
        // sun tile instead of an unknown tile. The old line is kept for
        // history.
        // return _UvTile(controller: controller);
        // FB Changed (20261226): old call line kept, commented, for history.
        // return _SunTile(controller: controller);
        return _SunTile(
          controller: controller,
          point: controller.locationPointForTile(tile),
        );
      case 'forecast':
        // FB Changed (20261226): the tile binds to its own station runtime.
        final forecastStation = controller.stationRuntimeForTile(tile);
        if (forecastStation == null) {
          return const _Empty(message: _needsTempestStationMessage);
        }
        // FB Changed (20261226): the old call is kept, commented, for history.
        // return _ForecastTile(
        return _ForecastTile(
          controller: controller,
          station: forecastStation,
          count: tile.optionInt('count', 4).clamp(1, 7),
        );
      case 'alerts':
        // FB Changed (20261226): the tile reads its own location runtime and
        // point. The old call is kept, commented, for history.
        // return _AlertsTile(
        //   controller: controller,
        //   maxItems: tile.optionInt('maxItems', 4).clamp(1, 6),
        // );
        final alertsLocation = controller.locationRuntimeForTile(tile);
        // FB Changed (20261230): rebuild the Alerts tile every 15 seconds, so
        // an alert drops at its end time without waiting for a new poll. The
        // old call lines are kept, commented, for history.
        // return _AlertsTile(
        //   controller: controller,
        //   location: alertsLocation,
        //   point: controller.locationPointForTile(tile),
        //   maxItems: tile.optionInt('maxItems', 4).clamp(1, 6),
        // );
        return AlertLiveClock(
          builder: (context) => _AlertsTile(
            controller: controller,
            location: alertsLocation,
            point: controller.locationPointForTile(tile),
            maxItems: tile.optionInt('maxItems', 4).clamp(1, 6),
          ),
        );
      // FB Changed (20261212): the image tiles take their source, frame count,
      // opacity and zoom from the tile options. The controller reads the same
      // source option, so the frames match the chosen entry.
      case 'radar':
        // FB Changed (20261226): the tile reads the feed of its own location
        // and source option. The old controller field reads are kept,
        // commented, for history.
        final radarFeed = controller.radarFeedForTile(tile);
        return _ImageTile(
          controller: controller,
          // FB Changed (20261213): the title and kind let a click open the
          // large live view. The small tile looks the same as before.
          title: tile.title,
          overlayKind: _ImageOverlayKind.radar,
          feed: radarFeed,
          // frames: controller.radarFrames,
          frames: radarFeed.frames,
          // bounds: controller.radarBounds,
          bounds: radarFeed.bounds,
          // message: controller.radarMessage,
          message: radarFeed.message,
          // FB Changed (20261214): the last fetch and no-new-image state.
          // freshness: controller.radarFreshness,
          freshness: radarFeed.freshness,
          framesLimit: tile.optionInt('frames', 0),
          opacity: tile.optionDouble('opacity', 1).clamp(0.2, 1.0).toDouble(),
          zoom: tile.optionDouble('zoom', 1).clamp(1.0, 4.0).toDouble(),
          loopMs: tile.optionInt('loopMs', controller.profile.loopMs),
        );
      // FB Changed (20261213): a separate tile for the nearest local radar
      // station. It does not replace the national mosaic tile.
      case 'localRadar':
        // FB Changed (20261226): the tile reads the feed and overlays of its
        // own location runtime. The old controller field reads are kept,
        // commented, for history.
        final localRadarLocation = controller.locationRuntimeForTile(tile);
        final localRadarFeed = localRadarLocation.localRadarFeed;
        return _ImageTile(
          controller: controller,
          title: tile.title,
          overlayKind: _ImageOverlayKind.localRadar,
          feed: localRadarFeed,
          // FB Changed (20261228): the large view reads live alert overlays
          // from this location runtime while the dialog stays open.
          location: localRadarLocation,
          // frames: controller.localRadarFrames,
          frames: localRadarFeed.frames,
          // FB Changed (20261213): the white state lines sit over the
          // super-resolution radar, which has no map of its own.
          // border: controller.localRadarBorder,
          border: localRadarLocation.localRadarBorder,
          // FB Changed (20261213): major roads sit under the state lines.
          // roads: controller.localRadarRoads,
          roads: localRadarLocation.localRadarRoads,
          // FB Changed (20261221): county lines sit under the state lines, and
          // the major city names sit on top of the map for reference.
          // counties: controller.localRadarCounties,
          counties: localRadarLocation.localRadarCounties,
          // FB Changed (20261228): pass the NWS warning and hazard overlays of
          // this location to the local radar tile.
          warnings: localRadarLocation.localRadarWarnings,
          hazards: localRadarLocation.localRadarHazards,
          // FB Changed (20261221): the city labels were removed on request
          // because the list was too small. The old line is kept, commented,
          // for history.
          // cities: controller.usCities,
          // bounds: controller.localRadarBounds,
          bounds: localRadarFeed.bounds,
          // message: controller.localRadarMessage,
          message: localRadarFeed.message,
          // FB Changed (20261214): the last fetch and no-new-image state.
          // freshness: controller.localRadarFreshness,
          freshness: localRadarFeed.freshness,
          framesLimit: tile.optionInt('frames', 0),
          opacity: tile.optionDouble('opacity', 1).clamp(0.2, 1.0).toDouble(),
          zoom: tile.optionDouble('zoom', 1).clamp(1.0, 4.0).toDouble(),
          loopMs: tile.optionInt('loopMs', controller.profile.loopMs),
        );
      case 'satellite':
        // FB Changed (20261226): the tile reads the feed of its own location
        // and source option. The old controller field reads are kept,
        // commented, for history.
        final satelliteFeed = controller.satelliteFeedForTile(tile);
        return _ImageTile(
          controller: controller,
          title: tile.title,
          overlayKind: _ImageOverlayKind.satellite,
          // FB Changed (20261213): the bundled country lines are drawn over
          // the satellite image, so no extra map request is needed.
          borders: controller.borders,
          // FB Changed (20261213): state and province lines sit under the
          // country lines at a lower strength.
          stateLines: controller.stateBorders,
          feed: satelliteFeed,
          // frames: controller.satelliteFrames,
          frames: satelliteFeed.frames,
          // bounds: controller.satelliteBounds,
          bounds: satelliteFeed.bounds,
          // message: controller.satelliteMessage,
          message: satelliteFeed.message,
          // FB Changed (20261214): the last fetch and no-new-image state.
          // freshness: controller.satelliteFreshness,
          freshness: satelliteFeed.freshness,
          framesLimit: tile.optionInt('frames', 0),
          opacity: tile.optionDouble('opacity', 1).clamp(0.2, 1.0).toDouble(),
          zoom: tile.optionDouble('zoom', 1).clamp(1.0, 4.0).toDouble(),
          loopMs: tile.optionInt('loopMs', controller.profile.loopMs),
        );
      case 'cyclone':
        // FB Changed (20261226): old call line kept, commented, for history.
        // return _CycloneTile(controller: controller);
        return _CycloneTile(
          controller: controller,
          point: controller.locationPointForTile(tile),
        );
      case 'air':
        // FB Changed (20261226): the tile reads its own location runtime and
        // point. The old call is kept, commented, for history.
        // return _AirTile(controller: controller);
        final airLocation = controller.locationRuntimeForTile(tile);
        return _AirTile(
          controller: controller,
          location: airLocation,
          point: controller.locationPointForTile(tile),
        );
      // FB Changed (20261228): the separate Open-Meteo forecast tile. It reads
      // its own location runtime like the other location tiles. This case is
      // new and leaves the Tempest forecast tile above unchanged.
      case 'openMeteo':
        return _OpenMeteoTile(
          location: controller.locationRuntimeForTile(tile),
          point: controller.locationPointForTile(tile),
          units: controller.unitsFor(tile),
          count: tile.optionInt('count', 4).clamp(1, 7).toInt(),
        );
      case 'clock':
        return _ClockTile(
          controller: controller,
          seconds: tile.optionBool('showSeconds', false),
        );
      case 'status':
        return _StatusTile(controller: controller);
      // FB Changed (20261215): a spacer tile shows nothing. It holds empty
      // space in the grid, so the owner can end a row or leave a gap.
      case 'spacer':
        return const _SpacerTile();
      // FB Changed (20261220): the ISS spotting tile shows the next visible
      // pass and opens the full list on a tap.
      // FB Changed (20261221): the ISS spotting tile no longer opens the full
      // list on a tap. It only shows the next visible pass. The old comment
      // stays above, for history.
      case 'iss':
        // FB Changed (20261224): the tile knows its column span, so a one
        // column tile can use the narrow layout that keeps its words
        // readable. The old line is kept, commented, for history.
        // return _IssTile(controller: controller);
        // FB Changed (20261226): old call line kept, commented, for history.
        // return _IssTile(controller: controller, columns: tile.w);
        return _IssTile(
          controller: controller,
          columns: tile.w,
          tile: tile,
          location: controller.locationRuntimeForTile(tile),
          point: controller.locationPointForTile(tile),
          days: tile
              .optionInt(tileIssDaysKey, controller.profile.issDays)
              .clamp(1, 14)
              .toInt(),
          listView: tile.optionBool(
            tileIssListViewKey,
            controller.profile.issListView,
          ),
        );
      // FB Changed (20261225): the Santa tracker tile shows Santa at the North
      // Pole before the trip, his position and presents during the trip, and
      // the North Pole again after the trip.
      case 'santa':
        // FB Changed (20261226): old call line kept, commented, for history.
        // return _SantaTile(controller: controller, columns: tile.w);
        return _SantaTile(
          controller: controller,
          columns: tile.w,
          point: controller.locationPointForTile(tile),
          // FB Changed (20261226): the tile spec lets the tile read a changed
          // default location on each rebuild without a parent rebuild.
          tile: tile,
        );
      default:
        return const Center(child: Text('Unknown tile type'));
    }
  }
}

TextStyle _valueStyle(BuildContext context, double size, {Color? color}) {
  return TextStyle(
    // FB Changed (20261214): the big reading follows the tile's value size.
    // fontSize: size,
    fontSize: size * _TileTextScale.valueOf(context),
    fontWeight: FontWeight.w300,
    height: 1.05,
    color: color ?? Theme.of(context).colorScheme.onSurface,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}

// FB Changed (20261225): the big values on the ISS tile follow the tile's Text
// size. The ISS tile has no Value size control, so the Value size stays at
// normal and the countdown and the max height did not change with the Text
// size. This helper keeps the big reading look and reads the Text scale.
TextStyle _issValueStyle(BuildContext context, double size, {Color? color}) {
  return TextStyle(
    fontSize: size * _TileTextScale.of(context),
    fontWeight: FontWeight.w300,
    height: 1.05,
    color: color ?? Theme.of(context).colorScheme.onSurface,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}

TextStyle _labelStyle(BuildContext context, {double size = 13}) {
  // FB Changed (20261214): the small text is bigger and follows the tile's own
  // text size. A caller that needs a smaller or larger label passes its base
  // size, and the tile scale still applies. The old lines are kept for
  // history.
  // return TextStyle(
  //   fontSize: 11,
  //   color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
  // );
  return TextStyle(
    fontSize: size * _TileTextScale.of(context),
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
  );
}

/// FB Changed (20261214): the two text sizes a tile shows, one for its labels
/// and one for its big reading. Both are steps of a quarter, so step 4 is the
/// old normal size. The owner picks them per tile in the layout editor.
class _TileTextScale extends InheritedWidget {
  // FB Changed (20261214): the old single scale is kept, commented, for
  // history.
  // const _TileTextScale({required this.scale, required super.child});
  // final double scale;
  const _TileTextScale({
    required this.text,
    required this.value,
    required super.child,
  });

  final double text;
  final double value;

  static _TileTextScale? _maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TileTextScale>();

  static double of(BuildContext context) => _maybeOf(context)?.text ?? 1.0;

  static double valueOf(BuildContext context) =>
      _maybeOf(context)?.value ?? 1.0;

  @override
  bool updateShouldNotify(_TileTextScale oldWidget) =>
      oldWidget.text != text || oldWidget.value != value;
}

/// FB Changed (20261214): a size step from 1 to 12. Step 4 is normal.
int _sizeStep(TileSpec tile, String key, int fallback) {
  final step = tile.optionInt(key, fallback);
  return step < 1 ? 1 : (step > 12 ? 12 : step);
}

/// FB Changed (20261214): the label scale for a tile. The old textScale words
/// still map to steps, so a layout saved with the old menu reads the same.
double _textScaleFor(TileSpec tile) {
  if (tile.optionInt('textSize', 0) > 0) {
    return _sizeStep(tile, 'textSize', 4) / 4.0;
  }
  switch (tile.optionString('textScale', 'normal')) {
    case 'small':
      return 3 / 4.0;
    case 'large':
      return 5 / 4.0;
    case 'xlarge':
      return 6 / 4.0;
    default:
      return 1.0;
  }
}

/// FB Changed (20261214): the big reading scale for a tile.
double _valueScaleFor(TileSpec tile) => _sizeStep(tile, 'valueSize', 4) / 4.0;

// FB Changed (20261214): only the retired Now tile used this helper. The old
// line is kept for history.
// String _windText(AppController controller, double mps) =>
//     controller.profile.units.windLabel(mps);

// FB Changed (20261214): a temperature now shows one decimal place, so 46.6
// stays 46.6 and does not become 47. The old line rounded to a whole degree.
// String _heavy(double value, AppController controller) =>
//     controller.profile.units.temperatureLabel(value, digits: 0);
// FB Changed (20261214): the big number follows the tile's units too. The old
// line always read the profile units.
// String _heavy(double value, AppController controller) =>
//     controller.profile.units.temperatureLabel(value, digits: 1);
String _heavy(double value, Units units) =>
    units.temperatureLabel(value, digits: 1);

// FB Changed (20261216): the trend tooltips give both formulas and the reason
// the numbers differ, so a comparison with PiConsole is easy to check.
const String _temperatureTrendProof1h =
    '1h change: now minus the reading 1 hour ago. PiConsole 3h rate: '
    '(now minus the reading 3 hours ago) divided by the actual hours between '
    'them. The numbers differ because one is a 1 hour change and the other is '
    'a 3 hour average rate. Both use the same station data.';
const String _temperatureTrendProof3h =
    'PiConsole 3h rate: (now minus the reading 3 hours ago) divided by the '
    'actual hours between them. 1h change: now minus the reading 1 hour ago. '
    'The numbers differ because one is a 1 hour change and the other is a 3 '
    'hour average rate. Both use the same station data.';

// FB Changed (20261214): the short temperature trend line. A missing history
// sample shows a dash, never a guessed value.
String _trendText(String label, double? value, Units units) {
  if (value == null) {
    return '$label —';
  }
  final sign = value >= 0 ? '+' : '-';
  // FB Changed (20261214): a trend is a temperature difference, so it does not
  // get the Fahrenheit offset of 32. The old line is kept for history.
  // return '$label $sign${units.temperatureLabel(value.abs())}';
  return '$label $sign${units.temperatureDeltaLabel(value.abs())}';
}

// FB Changed (20261216): the PiConsole 3h rate line. The value is a
// temperature change per hour, so the delta label gets /hr after it.
String _rateText(String label, double? value, Units units) {
  if (value == null) {
    return '$label —';
  }
  // FB Changed (20261216): PiConsole prints 0.0°F/hr with no sign when the
  // rate rounds to zero. The old sign line is kept, commented, for history.
  // final sign = value >= 0 ? '+' : '-';
  final shown = units.temperatureDelta(value.abs());
  if (shown < 0.05) {
    return '$label ${units.temperatureDeltaLabel(0)}/hr';
  }
  final sign = value >= 0 ? '+' : '-';
  return '$label $sign${units.temperatureDeltaLabel(value.abs())}/hr';
}

Color? _trendColour(double? value) {
  if (value == null || value.abs() < 0.1) {
    return null;
  }
  return value > 0 ? const Color(0xFFFFB347) : const Color(0xFF7EC8FF);
}

// FB Changed (20261214): the official five UV bands, now shared by the sun
// tile after the UV tile was retired.
String _uvBand(double uv) {
  if (uv < 3) {
    return 'Low';
  }
  if (uv < 6) {
    return 'Moderate';
  }
  if (uv < 8) {
    return 'High';
  }
  if (uv < 11) {
    return 'Very high';
  }
  return 'Extreme';
}

Color _uvBandColour(double uv) {
  if (uv < 3) {
    return const Color(0xFF58D68D);
  }
  if (uv < 6) {
    return const Color(0xFFFFD166);
  }
  if (uv < 8) {
    return const Color(0xFFFF9F43);
  }
  if (uv < 11) {
    return const Color(0xFFFF5A5A);
  }
  return const Color(0xFFB06AB3);
}

// FB Changed (20261214): the Now tile is retired. The separate temperature and
// wind tiles show the same data. The old widget is kept for history.
/*
class _CurrentTile extends StatelessWidget {
  const _CurrentTile({required this.controller, required this.showFeelsLike});

  final AppController controller;
  final bool showFeelsLike;

  @override
  Widget build(BuildContext context) {
    final obs = controller.observation;
    if (obs == null) {
      return _Empty(
        message: controller.setupMessage ?? 'Waiting for the station',
      );
    }
    final units = controller.profile.units;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _heavy(obs.temperature, controller),
          style: _valueStyle(context, 54),
        ),
        const SizedBox(height: 2),
        if (showFeelsLike)
          Text(
            'Feels like ${units.temperatureLabel(obs.feelsLike)}',
            style: _labelStyle(context),
          ),
        const Spacer(),
        Row(
          children: [
            Text(
              '${obs.humidity.toStringAsFixed(0)}% RH',
              style: _labelStyle(context),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                '${_windText(controller, obs.windAvg)} ${Units.compass(obs.windDirection)}',
                style: _labelStyle(context),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
*/

class _TemperatureTile extends StatelessWidget {
  const _TemperatureTile({
    required this.controller,
    // FB Changed (20261226): the station runtime for this tile.
    required this.station,
    // FB Changed (20261214): the units come from the tile options, with the
    // profile choice as the fallback.
    required this.units,
    required this.showDewPoint,
    required this.showHighLow,
    required this.showDelta,
    // FB Changed (20261213): new switch for the feels like line.
    required this.showFeelsLike,
    // FB Changed (20261216): the optional PiConsole 3h average rate line.
    required this.showPiConsoleTrend,
  });

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;
  final Units units;
  final bool showDewPoint;
  final bool showHighLow;
  final bool showDelta;
  final bool showFeelsLike;
  // FB Changed (20261216): true shows the PiConsole 3h average rate line.
  final bool showPiConsoleTrend;

  @override
  Widget build(BuildContext context) {
    final obs = station.observation;
    if (obs == null) {
      // FB Changed (20261222): with no Tempest station set the tile says it
      // needs one, instead of the waiting text. The old line is kept,
      // commented, for history.
      // return const _Empty(message: 'No observation yet');
      return _Empty(
        // FB Changed (20261226): the bound tile shows its waiting text.
        // message: _stationWaitingText(controller, 'No observation yet'),
        message: 'No observation yet',
      );
    }
    // FB Changed (20261214): the tile's own units. The old line read the
    // profile only.
    // final units = controller.profile.units;
    final units = this.units;
    final hour12 = controller.profile.hour12;
    final high = station.todayHigh;
    final low = station.todayLow;
    final today = station.forecast?.days.isNotEmpty == true
        ? station.forecast!.days.first
        : null;
    final delta = station.temperatureChange24h;
    // FB Changed (20261214): measured trend over the last hour and the last
    // ten minutes.
    final change1h = station.temperatureChange1h;
    final change10m = station.temperatureChange10m;
    // FB Changed (20261216): only read the PiConsole 3h average rate when the
    // switch is on, so the history scan is skipped while the switch is off.
    // The old unconditional line is kept, commented, for history.
    // final change3hRate = station.temperatureRate3h;
    final change3hRate = showPiConsoleTrend ? station.temperatureRate3h : null;
    // FB Changed (20261214): the high and low also show one decimal place and
    // put "at" before the time, so the number and the hour read as one fact.
    // The old lines are kept for history.
    // final highText = high != null
    //     ? 'H ${units.temperatureLabel(high.value, digits: 0)} '
    //           '${clock(high.time, hour12: hour12)}'
    //     : today != null
    //     ? 'H ${units.temperatureLabel(today.max, digits: 0)}'
    //     : null;
    // final lowText = low != null
    //     ? 'L ${units.temperatureLabel(low.value, digits: 0)} '
    //           '${clock(low.time, hour12: hour12)}'
    //     : today != null
    //     ? 'L ${units.temperatureLabel(today.min, digits: 0)}'
    //     : null;
    final highText = high != null
        ? 'H ${units.temperatureLabel(high.value, digits: 1)} '
              'at ${clock(high.time, hour12: hour12)}'
        : today != null
        ? 'H ${units.temperatureLabel(today.max, digits: 1)}'
        : null;
    final lowText = low != null
        ? 'L ${units.temperatureLabel(low.value, digits: 1)} '
              'at ${clock(low.time, hour12: hour12)}'
        : today != null
        ? 'L ${units.temperatureLabel(today.min, digits: 1)}'
        : null;
    // FB Changed (20261213): the tile shows today's low before the high, each
    // with its hour, the change from 24 hours ago beside the number, and the
    // feels like line. FittedBox keeps the extra lines inside a small tile.
    // Old note: the tile can now show today's high and low with
    // their hour, plus the change from 24 hours ago. FittedBox keeps the extra
    // lines inside a small tile.
    // FB Changed (20261215): the value fits its own space and the labels keep
    // their own size. The old single FittedBox wrapper is kept for history.
    // return FittedBox(
    //   fit: BoxFit.scaleDown,
    //   alignment: Alignment.centerLeft,
    //   child: Column(
    // FB Changed (20261215): the tile width caps the trends column, so a
    // narrow tile shrinks the trends instead of overflowing the row.
    return LayoutBuilder(
      builder: (context, box) {
        final tileWidth = box.maxWidth.isFinite ? box.maxWidth : 220.0;
        return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          // FB Changed (20261214): the big temperature keeps the left side
          // and the changes move to a column on its right, under a Trends
          // label. The old rows are kept, commented, for history.
          /*
          // FB Changed (20261213): the 24h change moved from its own row to
          // the right of the current temperature. Feels like joined the list,
          // and the low now comes before the high.
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _heavy(obs.temperature, controller),
                style: _valueStyle(context, 46),
              ),
            ],
          ),
          // FB Changed (20261214): the diff keeps its own line under the
          // number, and the 1h and 10m trend follows under it.
          if (showDelta)
            Text(
              delta == null
                  ? '24hr diff —'
                  : '24hr diff ${delta >= 0 ? '+' : '-'}'
                        '${units.temperatureDeltaLabel(delta.abs())}',
              style: _labelStyle(context, size: 16.5).copyWith(
                color: delta == null || delta.abs() < 0.2
                    ? null
                    : delta > 0
                    ? const Color(0xFFFFB347)
                    : const Color(0xFF7EC8FF),
                fontWeight: FontWeight.w600,
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _trendText('1h', change1h, units),
                style: _labelStyle(context, size: 13).copyWith(
                  fontWeight: FontWeight.w600,
                  color: _trendColour(change1h),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _trendText('10m', change10m, units),
                style: _labelStyle(context, size: 13).copyWith(
                  fontWeight: FontWeight.w600,
                  color: _trendColour(change10m),
                ),
              ),
            ],
          ),
          */
          Flexible(
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    // FB Changed (20261214): the tile units, not the profile
                    // units, so a Celsius tile shows Celsius here as well.
                    // _heavy(obs.temperature, controller),
                    _heavy(obs.temperature, units),
                    style: _valueStyle(context, 46),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: tileWidth * 0.55),
                child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trends',
                    style: _labelStyle(context, size: 12).copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  if (showDelta)
                    Text(
                      delta == null
                          ? '24hr diff —'
                          : '24hr diff ${delta >= 0 ? '+' : '-'}'
                                '${units.temperatureDeltaLabel(delta.abs())}',
                      style: _labelStyle(context, size: 14).copyWith(
                        fontWeight: FontWeight.w600,
                        color: delta == null || delta.abs() < 0.2
                            ? null
                            : delta > 0
                            ? const Color(0xFFFFB347)
                            : const Color(0xFF7EC8FF),
                      ),
                    ),
                  // FB Changed (20261215): the two measured trends get a hover
                  // hint, so 1h reads as the change over the last hour, not a
                  // rate over a longer time. The old block is kept,
                  // commented, for history.
                  /*
                  Text(
                    _trendText('10m', change10m, units),
                    style: _labelStyle(context, size: 14).copyWith(
                      fontWeight: FontWeight.w600,
                      color: _trendColour(change10m),
                    ),
                  ),
                  Text(
                    _trendText('1h', change1h, units),
                    style: _labelStyle(context, size: 14).copyWith(
                      fontWeight: FontWeight.w600,
                      color: _trendColour(change1h),
                    ),
                  ),
                  */
                  Tooltip(
                    message:
                        'Measured change over the last 10 minutes from the '
                        'station readings',
                    child: Text(
                      _trendText('10m', change10m, units),
                      style: _labelStyle(context, size: 14).copyWith(
                        fontWeight: FontWeight.w600,
                        color: _trendColour(change10m),
                      ),
                    ),
                  ),
                  Tooltip(
                    // FB Changed (20261216): the tooltip now gives both
                    // formulas and the reason the numbers differ. The old
                    // message is kept, commented, for history.
                    // message:
                    //     'Measured change over the last hour from the station '
                    //     'readings, not an average hourly rate',
                    message: _temperatureTrendProof1h,
                    child: Text(
                      _trendText('1h', change1h, units),
                      style: _labelStyle(context, size: 14).copyWith(
                        fontWeight: FontWeight.w600,
                        color: _trendColour(change1h),
                      ),
                    ),
                  ),
                  // FB Changed (20261216): the PiConsole 3h average rate line.
                  // The switch is off by default, so the tile keeps the 1h
                  // line alone until the owner turns it on.
                  if (showPiConsoleTrend)
                    Tooltip(
                      message: _temperatureTrendProof3h,
                      child: Text(
                        _rateText('3h', change3hRate, units),
                        style: _labelStyle(context, size: 14).copyWith(
                          fontWeight: FontWeight.w600,
                          color: _trendColour(change3hRate),
                        ),
                      ),
                    ),
                ],
              ),
              ),
              ),
            ],
          ),
          ),
          // FB Changed (20261215): the labels sit in their own FittedBox, so
          // they never shrink because of the value size.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          if (showFeelsLike)
            Text(
              'Feels like ${units.temperatureLabel(obs.feelsLike)}',
              style: _labelStyle(context),
            ),
          // FB Changed (20261214): humidity joins the dew point. The old dew
          // only line is kept for history below.
          // if (showDewPoint)
          //   Text(
          //     'Dew ${units.temperatureLabel(obs.dewPoint)}',
          //     style: _labelStyle(context),
          //   ),
          Text(
            showDewPoint
                ? 'Hum ${obs.humidity.toStringAsFixed(0)}% · '
                      'Dew ${units.temperatureLabel(obs.dewPoint)}'
                : 'Hum ${obs.humidity.toStringAsFixed(0)}%',
            style: _labelStyle(context),
          ),
          // FB Changed (20261214): this row moved up under the 24hr diff.
          // The old block is kept, commented, for history.
          // // FB Changed (20261214): the 1h and 10m measured trend. Each side
          // // keeps its own colour, so a rise and a fall are easy to read.
          // Row(
          //   mainAxisSize: MainAxisSize.min,
          //   children: [
          //     Text(
          //       _trendText('1h', change1h, units),
          //       style: _labelStyle(context).copyWith(
          //         fontSize: 11,
          //         fontWeight: FontWeight.w600,
          //         color: _trendColour(change1h),
          //       ),
          //     ),
          //     const SizedBox(width: 10),
          //     Text(
          //       _trendText('10m', change10m, units),
          //       style: _labelStyle(context).copyWith(
          //         fontSize: 11,
          //         fontWeight: FontWeight.w600,
          //         color: _trendColour(change10m),
          //       ),
          //     ),
          //   ],
          // ),
          if (showHighLow && highText != null && lowText != null)
            Text('$lowText  ·  $highText', style: _labelStyle(context)),
              ],
            ),
          ),
          // FB Changed (20261213): the old rows are kept for history. The
          // change had its own line under the number, the high came first, and
          // there was no feels like line.
          // Text(
          //   _heavy(obs.temperature, controller),
          //   style: _valueStyle(context, 46),
          // ),
          // if (showDewPoint)
          //   Text(
          //     'Dew ${units.temperatureLabel(obs.dewPoint)}',
          //     style: _labelStyle(context),
          //   ),
          // if (showHighLow && highText != null && lowText != null)
          //   Text('$highText  ·  $lowText', style: _labelStyle(context)),
          // if (showDelta)
          //   Text(
          //     delta == null
          //         ? '24h change —'
          //         : '24h ${delta >= 0 ? '+' : '-'}'
          //               '${units.temperatureLabel(delta.abs())}',
          //     style: _labelStyle(context).copyWith(
          //       color: delta == null || delta.abs() < 0.2
          //           ? null
          //           : delta > 0
          //           ? const Color(0xFFFFB347)
          //           : const Color(0xFF7EC8FF),
          //       fontWeight: FontWeight.w600,
          //     ),
          //   ),
        ],
        );
      },
    );
  }
}

class _WindTile extends StatelessWidget {
  const _WindTile({
    required this.controller,
    // FB Changed (20261226): the station runtime for this tile.
    required this.station,
    // FB Changed (20261214): the tile can show its own wind unit.
    required this.units,
    required this.showRose,
    // FB Changed (20261215): the wind sock has its own switch.
    required this.showSock,
  });

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;
  final Units units;
  final bool showRose;
  // FB Changed (20261215): true shows the wind sock.
  final bool showSock;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261223): the tile shows the live 3 second rapid wind stream
    // when it is fresh, with the minute station observation as the fallback.
    // The copy below changes only the shown wind speed and direction, so the
    // value, compass, sock and arrow all use the same live wind. The old line
    // is kept, commented, for history.
    // final obs = station.observation;
    final stationObs = station.observation;
    final liveWind = station.liveWind;
    final obs = stationObs == null
        ? null
        : liveWind == null
        ? stationObs
        : stationObs.withWind(liveWind.speed, liveWind.direction);
    if (obs == null) {
      // FB Changed (20261222): with no Tempest station set the tile says it
      // needs one, instead of the waiting text. The old line is kept,
      // commented, for history.
      // return const _Empty(message: 'No wind data yet');
      return _Empty(
        // FB Changed (20261226): the bound tile shows its waiting text.
        // message: _stationWaitingText(controller, 'No wind data yet'),
        message: 'No wind data yet',
      );
    }
    // FB Changed (20261214): the tile's own units. The old line read the
    // profile only.
    // final units = controller.profile.units;
    final units = this.units;
    // FB Changed (20261214): today's highest gust from the official station
    // statistics. Null means no usable daily row, and the tile shows a dash.
    // FB Changed (20261223): use the day-checked getter, so a stats object
    // loaded before midnight cannot show yesterday's gust after midnight. The
    // old line is kept, commented, for history.
    // final gustToday = station.lightningStats?.windGustToday;
    final gustToday = station.windGustToday;
    final direction = Units.compass(obs.windDirection);
    // FB Changed (20261213): the lull and gust cover the report interval, not
    // always one minute. A station that reports every five minutes says so.
    final window = obs.reportIntervalMinutes <= 1
        ? 'the last minute'
        : 'the last ${obs.reportIntervalMinutes} minutes';
    // FB Changed (20261213): direction got its own labels. The rose now shows
    // N, E, S and W, and the text gives the compass point and the degrees.
    // FB Changed (20261215): old layout kept, commented, for history. The
    // sock moved beside the value and the dial is bigger and inset from the
    // right edge.
    /*
    return Row(
      children: [
        Expanded(
          // FB Changed (20261215): the value fits its own share and the labels
          // keep their own size, so a larger Value size never shrinks them.
          // The old single FittedBox around the value and the labels is gone.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                flex: 4,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    units.windSpeed(obs.windAvg).toStringAsFixed(0),
                    style: _valueStyle(context, 44),
                  ),
                ),
              ),
              Flexible(
                flex: 6,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                Text(
                  units.windLabel(obs.windAvg).split(' ').last,
                  style: _labelStyle(context),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // FB Changed (20261213): old line kept for history. It
                    // pointed downwind while the label and the rose point at
                    // the source, so the two arrows disagreed.
                    // angle: (obs.windDirection + 180) * math.pi / 180,
                    Transform.rotate(
                      angle: obs.windDirection * math.pi / 180,
                      child: const Icon(
                        Icons.navigation,
                        size: 12,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'From $direction · ${obs.windDirection.toStringAsFixed(0)}°',
                      style: _labelStyle(context)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                // FB Changed (20261213): the hover text explains the two
                // short samples. Gust is the highest and lull the lowest
                // 3-second reading in the report interval.
                Tooltip(
                  message:
                      'Gust is the highest 3-second wind sample in $window',
                  child: Text(
                    'Gust ${units.windLabel(obs.windGust)}',
                    style: _labelStyle(context),
                  ),
                ),
                Tooltip(
                  message: 'Lull is the lowest 3-second wind sample in $window',
                  child: Text(
                    'Lull ${units.windLabel(obs.windLull)}',
                    style: _labelStyle(context),
                  ),
                ),
                // FB Changed (20261214): the highest gust today comes from the
                // official daily statistics row, not from the last minute.
                Tooltip(
                  message: 'Highest gust today from the station statistics',
                  child: Text(
                    'Max gust '
                    '${gustToday == null ? '—' : units.windLabel(gustToday)}',
                    style: _labelStyle(context).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // FB Changed (20261213): old block kept for history. It showed only
        // the compass rose. The new block adds a wind sock that changes shape
        // with the measured speed, above the rose.
        // if (showRose)
        //   SizedBox(
        //     width: 74,
        //     height: 74,
        //     child: CustomPaint(
        //       painter: _CompassPainter(
        //         direction: obs.windDirection,
        //         colour: Theme.of(context).colorScheme.primary,
        //       ),
        //     ),
        //   ),
        // FB Changed (20261213): the sock turns to the wind direction and is
        // bigger, so the pair scales down inside a short tile instead of
        // overflowing. The old block is kept for history.
        // Column(
        //   mainAxisSize: MainAxisSize.min,
        //   children: [
        //     _WindSock(
        //       speedMps: obs.windAvg,
        //       speedLabel: units.windLabel(obs.windAvg),
        //       colour: Theme.of(context).colorScheme.primary,
        //     ),
        //     if (showRose) ...[
        //       const SizedBox(height: 2),
        //       SizedBox(
        //         width: 64,
        //         height: 64,
        //         child: CustomPaint(
        //           painter: _CompassPainter(
        //             direction: obs.windDirection,
        //             colour: Theme.of(context).colorScheme.primary,
        //           ),
        //         ),
        //       ),
        //     ],
        //   ],
        // ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _WindSock(
                speedMps: obs.windAvg,
                speedLabel: units.windLabel(obs.windAvg),
                colour: Theme.of(context).colorScheme.primary,
                // FB Changed (20261213): the sock needs the direction.
                direction: obs.windDirection,
              ),
              if (showRose) ...[
                const SizedBox(height: 2),
                SizedBox(
                  width: 64,
                  height: 64,
                  child: CustomPaint(
                    painter: _CompassPainter(
                      direction: obs.windDirection,
                      colour: Theme.of(context).colorScheme.primary,
                      // FB Changed (20261215): the letters follow the text
                      // size.
                      labelScale: _TileTextScale.of(context),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    */
    // FB Changed (20261215): the top row holds the wind value and the wind
    // sock, centred side by side. The direction dial sits on the right, sized
    // from the tile height, with blank space before the right edge.
    return LayoutBuilder(
      builder: (context, box) {
        final maxHeight = box.maxHeight.isFinite ? box.maxHeight : 140.0;
        final maxWidth = box.maxWidth.isFinite ? box.maxWidth : 420.0;
        // FB Changed (20261215): the gap before the dial and the blank space
        // after it are shared by the layout and the sock size cap.
        const double dialGap = 8.0;
        // FB Changed (20261224): the compass now fills the space. The 22 px
        // blank space at the right edge is gone, so the compass reaches the
        // content edge. The tile frame already keeps 10 px of padding. The old
        // line is kept, commented, for history.
        // const double dialEdge = 22.0;
        const double dialEdge = 0.0;
        // FB Changed (20261215): the dial used to be 64 px. It now grows with
        // the tile height and leaves 22 px of blank space at the right edge.
        // FB Changed (20261224): the compass now grows with the tile height
        // with no 132 px cap and fills the width that the data column does
        // not need, so a larger tile gets a larger compass. On a narrow tile
        // the data column keeps at least half the width (up to 130 px), so
        // the wind value and labels stay readable. The old fixed cap lines
        // are kept, commented, for history.
        // final dial = (math.min(math.min(132.0, maxHeight - 6), maxWidth * 0.38))
        //     .clamp(0.0, 132.0)
        //     .toDouble();
        final double compassHeightFit = math.max(0.0, maxHeight);
        final double dataMinWidth = math.min(
          130.0,
          math.max(0.0, maxWidth * 0.5),
        );
        final double compassWidthFit = math.max(
          0.0,
          maxWidth - dialGap - dialEdge - dataMinWidth,
        );
        final double dial = math.min(compassHeightFit, compassWidthFit);
        // FB Changed (20261215): the sock is 64 px at the normal tile height.
        // It shrinks in a short or narrow tile, so the moved sock never
        // overflows, and it keeps at least 36 px so a one column tile still
        // shows it in the scaled row. The old line is kept, commented, for
        // history.
        // final sockSize = (maxHeight * 0.46).clamp(32.0, 64.0).toDouble();
        // FB Changed (20261215): in a wide tile the sock moves to the outer
        // row beside the dial and grows to the dial height, so it fills the
        // height of the direction dial. A narrower tile keeps the sock in the
        // top row, where it fits beside the value. The old lines are kept,
        // commented, for history.
        // final dialBlock = showRose ? dial + dialGap + dialEdge : 0.0;
        // final dataWidth = math.max(0.0, maxWidth - dialBlock);
        // final sockSize = math.min(
        //   math.min(maxHeight * 0.44, 64.0),
        //   math.max(36.0, dataWidth - 36.0),
        // );
        // FB Changed (20261215): the dial space is reserved when the rose or
        // the sock is shown, so the sock keeps the same place when the rose is
        // off. The old line is kept, commented, for history.
        // final dialBlock = showRose ? dial + dialGap + dialEdge : 0.0;
        // FB Changed (20261215): the tall sock box is narrower than its
        // height, so the sock sits near the left edge and the data column
        // keeps its full width. The old square box is kept, commented, for
        // history.
        // final tallSockWidth = dial;
        final tallSockWidth = (dial * 0.74).clamp(72.0, 100.0).toDouble();
        // FB Changed (20261215): the data column needs 80 px beside the tall
        // sock, so the real framed tile width (about 385 px) gets the full
        // height sock. The old 120 and 100 px limits are kept, commented, for
        // history.
        // final tallSock =
        //     showRose &&
        //     maxWidth - (dial * 2 + dialGap * 2 + dialEdge) >= 120.0;
        // final tallSock =
        //     showRose &&
        //     maxWidth - (dial * 2 + dialGap * 2 + dialEdge) >= 100.0;
        // final tallSock =
        //     showRose &&
        //     maxWidth - (dial * 2 + dialGap * 2 + dialEdge) >= 80.0;
        // FB Changed (20261215): the tall sock also needs a clear content
        // height, so a short wide tile keeps the top-row sock and never gets a
        // stunted cloth. The old width-only line is kept, commented, for
        // history.
        // final tallSock =
        //     showRose &&
        //     maxWidth -
        //             (dial + dialGap + dialEdge + tallSockWidth + dialGap) >=
        //         80.0;
        // FB Changed (20261215): the sock switch controls the tall sock, not
        // the compass rose. The old block is kept, commented, for history.
        // final tallSock =
        //     showRose &&
        //     maxHeight >= 96.0 &&
        //     maxWidth -
        //             (dial + dialGap + dialEdge + tallSockWidth + dialGap) >=
        //         80.0;
        final tallSock =
            showSock &&
            maxHeight >= 96.0 &&
            maxWidth -
                    (dial + dialGap + dialEdge + tallSockWidth + dialGap) >=
                80.0;
        // FB Changed (20261215): the dial space is reserved when the rose or
        // the sock is shown. The old line is kept, commented, for history.
        // final dialBlock = showRose ? dial + dialGap + dialEdge : 0.0;
        final dialBlock = showRose || showSock
            ? dial + dialGap + dialEdge
            : 0.0;
        // FB Changed (20261215): the data column leaves room for the narrower
        // sock box. The old line with the dial square is kept, commented, for
        // history.
        // maxWidth - dialBlock - (tallSock ? dial + dialGap : 0.0),
        final dataWidth = math.max(
          0.0,
          maxWidth -
              dialBlock -
              (tallSock ? tallSockWidth + dialGap : 0.0),
        );
        final sockSize = tallSock
            ? dial
            : math.min(
                math.min(maxHeight * 0.44, 64.0),
                math.max(36.0, dataWidth - 36.0),
              );
        // FB Changed (20261224): the data column is now a local builder, so
        // the side-by-side layout and the new stacked layout share one copy.
        // It holds the same content that used to sit inline in the Row below.
        Widget dataColumn(double width) {
          return SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  flex: 4,
                  child: width < 72.0
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                units.windSpeed(obs.windAvg)
                                    .toStringAsFixed(0),
                                style: _valueStyle(context, 46),
                              ),
                              if (showSock) ...[
                                const SizedBox(width: 8),
                                _WindSock(
                                  key: const ValueKey('wind-sock'),
                                  speedMps: obs.windAvg,
                                  speedLabel: units.windLabel(obs.windAvg),
                                  colour: Theme.of(
                                    context,
                                  ).colorScheme.primary,
                                  direction: obs.windDirection,
                                  size: sockSize,
                                ),
                              ],
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  units.windSpeed(obs.windAvg)
                                      .toStringAsFixed(0),
                                  style: _valueStyle(context, 46),
                                ),
                              ),
                            ),
                            if (showSock && !tallSock) ...[
                              const SizedBox(width: 8),
                              _WindSock(
                                key: const ValueKey('wind-sock'),
                                speedMps: obs.windAvg,
                                speedLabel: units.windLabel(obs.windAvg),
                                colour: Theme.of(context).colorScheme.primary,
                                direction: obs.windDirection,
                                size: sockSize,
                              ),
                            ],
                          ],
                        ),
                ),
                Flexible(
                  flex: 7,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          units.windLabel(obs.windAvg).split(' ').last,
                          style: _labelStyle(context),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Transform.rotate(
                              angle: obs.windDirection * math.pi / 180,
                              child: const Icon(
                                Icons.navigation,
                                size: 12,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'From $direction · '
                              '${obs.windDirection.toStringAsFixed(0)}°',
                              style: _labelStyle(context).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Tooltip(
                          message:
                              'Gust is the highest 3-second wind sample in '
                              '$window',
                          child: Text(
                            'Gust ${units.windLabel(obs.windGust)}',
                            style: _labelStyle(context),
                          ),
                        ),
                        Tooltip(
                          message:
                              'Lull is the lowest 3-second wind sample in '
                              '$window',
                          child: Text(
                            'Lull ${units.windLabel(obs.windLull)}',
                            style: _labelStyle(context),
                          ),
                        ),
                        Tooltip(
                          message:
                              'Highest gust today from the station '
                              'statistics',
                          child: Text(
                            'Max gust '
                            '${gustToday == null ? '—' : units.windLabel(gustToday)}',
                            style: _labelStyle(context).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        // FB Changed (20261224): a tile that is taller than it is wide stacks
        // the compass above the data, so the compass uses the tile width and
        // fills most of the height. Side by side would hold the compass to the
        // narrow width left by the data column.
        if (showRose && maxHeight > maxWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 58,
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                    final double side = math.max(
                      0.0,
                      math.min(box.maxWidth, box.maxHeight),
                    );
                    return Center(
                      child: SizedBox(
                        key: const ValueKey('wind-compass'),
                        width: side,
                        height: side,
                        child: _WindCompass(
                          speedMps: obs.windAvg,
                          direction: obs.windDirection,
                          colour: Theme.of(context).colorScheme.primary,
                          speedLabel: units.windLabel(obs.windAvg),
                          labelScale: _TileTextScale.of(context),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: dialGap),
              Expanded(flex: 42, child: dataColumn(maxWidth)),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // FB Changed (20261215): the data sits at the left edge and the
            // tall sock sits to the right of the data, beside the dial. The
            // old left-edge sock block is kept, commented, for history.
            /*
            // FB Changed (20261215): the tall sock sits at the left edge of
            // the tile, at the dial height. It used to sit beside the dial.
            // The old block is kept, commented, for history.
            if (tallSock) ...[
              _WindSock(
                key: const ValueKey('wind-sock'),
                speedMps: obs.windAvg,
                speedLabel: units.windLabel(obs.windAvg),
                colour: Theme.of(context).colorScheme.primary,
                direction: obs.windDirection,
                size: sockSize,
                // FB Changed (20261215): the tall sock box is narrower than
                // its height, so the sock stays near the left edge.
                width: tallSockWidth,
              ),
              const SizedBox(width: dialGap),
            ],
            */
            // FB Changed (20261215): the data column keeps its exact width,
            // so the sock stays in the same place when the compass rose is
            // off and its space is empty. The old Expanded is kept,
            // commented, for history.
            // Expanded(
            //   child: Column(
            // FB Changed (20261224): the data column now lives in the local
            // dataColumn builder above, so the side-by-side and the stacked
            // layouts share one copy. The old inline block is kept, commented,
            // for history.
            /*
            SizedBox(
              width: dataWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // FB Changed (20261215): the sock moved right. It now sits
                  // at the right edge of the data column, between the data
                  // and the direction dial. The value keeps the left side and
                  // shrinks if the tile is narrow. The old block is kept,
                  // commented, for history.
                  /*
                  Flexible(
                    flex: 5,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            units.windSpeed(obs.windAvg).toStringAsFixed(0),
                            style: _valueStyle(context, 44),
                          ),
                          const SizedBox(width: 8),
                          _WindSock(
                            key: const ValueKey('wind-sock'),
                            speedMps: obs.windAvg,
                            speedLabel: units.windLabel(obs.windAvg),
                            colour: Theme.of(context).colorScheme.primary,
                            direction: obs.windDirection,
                            size: sockSize,
                          ),
                        ],
                      ),
                    ),
                  ),
                  */
                  // FB Changed (20261215): a narrow data column keeps the
                  // scaled row, so the sock stays visible beside the value.
                  // A normal column uses Expanded to push the sock right, to
                  // the edge of the data column next to the dial.
                  // FB Changed (20261215): the value row gets a little more
                  // height, so the bigger value and the labels do not shrink.
                  // The old flex line is kept, commented, for history.
                  // Flexible(
                  //   flex: 5,
                  Flexible(
                    flex: 4,
                    child: dataWidth < 72.0
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // FB Changed (20261215): the value matches
                                // the temperature tile. The old size is kept,
                                // commented, for history.
                                // style: _valueStyle(context, 44),
                                Text(
                                  units.windSpeed(obs.windAvg)
                                      .toStringAsFixed(0),
                                  style: _valueStyle(context, 46),
                                ),
                                // FB Changed (20261215): the sock shows only
                                // when its switch is on. The old lines are
                                // kept, commented, for history.
                                // const SizedBox(width: 8),
                                // _WindSock(
                                //   key: const ValueKey('wind-sock'),
                                //   speedMps: obs.windAvg,
                                //   speedLabel: units.windLabel(obs.windAvg),
                                //   colour: Theme.of(
                                //     context,
                                //   ).colorScheme.primary,
                                //   direction: obs.windDirection,
                                //   size: sockSize,
                                // ),
                                if (showSock) ...[
                                  const SizedBox(width: 8),
                                  _WindSock(
                                    key: const ValueKey('wind-sock'),
                                    speedMps: obs.windAvg,
                                    speedLabel: units.windLabel(obs.windAvg),
                                    colour: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    direction: obs.windDirection,
                                    size: sockSize,
                                  ),
                                ],
                              ],
                            ),
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    units.windSpeed(obs.windAvg)
                                        .toStringAsFixed(0),
                                    // FB Changed (20261215): the value matches
                                    // the temperature tile. The old size is
                                    // kept, commented, for history.
                                    // style: _valueStyle(context, 44),
                                    style: _valueStyle(context, 46),
                                  ),
                                ),
                              ),
                              // FB Changed (20261215): the sock left this row
                              // when tallSock moved it beside the dial. The old
                              // lines are kept, commented, for history.
                              // const SizedBox(width: 8),
                              // _WindSock(
                              //   key: const ValueKey('wind-sock'),
                              //   speedMps: obs.windAvg,
                              //   speedLabel: units.windLabel(obs.windAvg),
                              //   colour: Theme.of(
                              //     context,
                              //   ).colorScheme.primary,
                              //   direction: obs.windDirection,
                              //   size: sockSize,
                              // ),
                              // FB Changed (20261215): the sock shows only
                              // when its switch is on. The old line is kept,
                              // commented, for history.
                              // if (!tallSock) ...[
                              if (showSock && !tallSock) ...[
                                const SizedBox(width: 8),
                                _WindSock(
                                  key: const ValueKey('wind-sock'),
                                  speedMps: obs.windAvg,
                                  speedLabel: units.windLabel(obs.windAvg),
                                  colour: Theme.of(
                                    context,
                                  ).colorScheme.primary,
                                  direction: obs.windDirection,
                                  size: sockSize,
                                ),
                              ],
                            ],
                          ),
                  ),
                  // FB Changed (20261215): the labels get more height, so
                  // they keep their own size. The old flex line is kept,
                  // commented, for history.
                  // Flexible(
                  //   flex: 6,
                  Flexible(
                    flex: 7,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            units.windLabel(obs.windAvg).split(' ').last,
                            style: _labelStyle(context),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // FB Changed (20261213): old line kept for
                              // history. It pointed downwind while the label
                              // and the rose point at the source, so the two
                              // arrows disagreed.
                              // angle: (obs.windDirection + 180) * math.pi / 180,
                              Transform.rotate(
                                angle: obs.windDirection * math.pi / 180,
                                child: const Icon(
                                  Icons.navigation,
                                  size: 12,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'From $direction · '
                                '${obs.windDirection.toStringAsFixed(0)}°',
                                style: _labelStyle(context).copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          // FB Changed (20261213): the hover text explains the
                          // two short samples. Gust is the highest and lull
                          // the lowest 3-second reading in the report
                          // interval.
                          Tooltip(
                            message:
                                'Gust is the highest 3-second wind sample in '
                                '$window',
                            child: Text(
                              'Gust ${units.windLabel(obs.windGust)}',
                              style: _labelStyle(context),
                            ),
                          ),
                          Tooltip(
                            message:
                                'Lull is the lowest 3-second wind sample in '
                                '$window',
                            child: Text(
                              'Lull ${units.windLabel(obs.windLull)}',
                              style: _labelStyle(context),
                            ),
                          ),
                          // FB Changed (20261214): the highest gust today
                          // comes from the official daily statistics row, not
                          // from the last minute.
                          Tooltip(
                            message:
                                'Highest gust today from the station '
                                'statistics',
                            child: Text(
                              'Max gust '
                              '${gustToday == null ? '—' : units.windLabel(gustToday)}',
                              style: _labelStyle(context).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            */
            dataColumn(dataWidth),
            // FB Changed (20261215): the tall sock now sits to the right of
            // the data and left of the dial, with a gap on each side. The old
            // left-edge sock block at the top of the Row is kept, commented,
            // for history.
            if (tallSock) ...[
              const SizedBox(width: dialGap),
              _WindSock(
                key: const ValueKey('wind-sock'),
                speedMps: obs.windAvg,
                speedLabel: units.windLabel(obs.windAvg),
                colour: Theme.of(context).colorScheme.primary,
                direction: obs.windDirection,
                size: sockSize,
                width: tallSockWidth,
              ),
            ],
            if (showRose) ...[
              // FB Changed (20261215): the gap uses the shared constant. The
              // old line is kept, commented, for history.
              // const SizedBox(width: 8),
              const SizedBox(width: dialGap),
              // FB Changed (20261215): the tall sock moved to the left edge
              // of the tile above. The old block beside the dial is kept,
              // commented, for history.
              /*
              if (tallSock) ...[
                _WindSock(
                  key: const ValueKey('wind-sock'),
                  speedMps: obs.windAvg,
                  speedLabel: units.windLabel(obs.windAvg),
                  colour: Theme.of(context).colorScheme.primary,
                  direction: obs.windDirection,
                  size: sockSize,
                ),
                const SizedBox(width: dialGap),
              ],
              */
              Padding(
                // FB Changed (20261215): the blank space at the right edge
                // keeps the dial away from the tile border. The old line is
                // kept, commented, for history.
                // padding: const EdgeInsets.only(right: 22),
                padding: const EdgeInsets.only(right: dialEdge),
                child: SizedBox(
                  // FB Changed (20261216): the new wind compass replaces both
                  // the old dial and the wind sock. It sits on the right of
                  // the data, in the place the old sock and dial held. The
                  // old dial lines are kept, commented, for history.
                  // key: const ValueKey('wind-dial'),
                  // width: dial,
                  // height: dial,
                  // child: CustomPaint(
                  //   painter: _CompassPainter(
                  //     direction: obs.windDirection,
                  //     colour: Theme.of(context).colorScheme.primary,
                  //     // FB Changed (20261215): the letters follow the text
                  //     // size.
                  //     labelScale: _TileTextScale.of(context),
                  //   ),
                  // ),
                  key: const ValueKey('wind-compass'),
                  width: dial,
                  height: dial,
                  child: _WindCompass(
                    speedMps: obs.windAvg,
                    direction: obs.windDirection,
                    colour: Theme.of(context).colorScheme.primary,
                    speedLabel: units.windLabel(obs.windAvg),
                    labelScale: _TileTextScale.of(context),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// FB Changed (20261216): the wind compass is the new wind tile graphic. It is
// one compass rose with the sock as its pointer. The filled bands lie level
// downwind, so the pointer length shows the wind value. The unfilled bands
// droop from the tip as a limp tail, so a sock that is not fully extended
// still shows its tail. It replaces the old separate wind sock and compass
// rose and keeps their place on the right of the data. A calm wind shows the
// full limp sock hanging at the hub.
class _WindCompass extends StatelessWidget {
  const _WindCompass({
    // FB Changed (20261216): the widget is only used inside the tile box, so
    // it takes no key. The old key line is kept, commented, for history.
    // super.key,
    required this.speedMps,
    required this.direction,
    required this.colour,
    required this.speedLabel,
    this.labelScale = 1.0,
  });

  final double speedMps;
  final double direction;
  final Color colour;
  final String speedLabel;
  final double labelScale;

  @override
  Widget build(BuildContext context) {
    final knots = windSockKnotsFor(speedMps);
    final filled = direction.isFinite
        ? windSockFilledBandCountForKnots(knots)
        : 0;
    final from = direction.isFinite ? Units.compass(direction) : '—';
    // FB Changed (20261216): the band count interpolation no longer uses
    // braces, as the analyzer asks. The old lines are kept, commented, for
    // history.
    // final shapeText = filled == 0
    //     ? 'limp sock'
    //     : filled >= windSockBandCount
    //     ? 'full sock, $filled of ${windSockBandCount} bands'
    //     : '$filled of ${windSockBandCount} bands out, tail down';
    final shapeText = filled == 0
        ? 'limp sock'
        : filled >= windSockBandCount
        ? 'full sock, $filled of $windSockBandCount bands'
        : '$filled of $windSockBandCount bands out, tail down';
    return Tooltip(
      message: 'Wind compass: from $from at $speedLabel · $shapeText',
      child: Semantics(
        label: 'Wind compass',
        value: 'Wind from $from at $speedLabel, $shapeText',
        child: CustomPaint(
          painter: _WindCompassPainter(
            speedMps: speedMps,
            direction: direction,
            colour: colour,
            labelScale: labelScale,
          ),
        ),
      ),
    );
  }
}

// FB Changed (20261216): draws the wind compass: rose, ticks, labels, wind
// source marker, hub and the shaded sock tube. Everything scales with the box,
// so the same painter works at 130 px and in a narrow one column tile. A bad
// value leaves the canvas blank instead of throwing.
class _WindCompassPainter extends CustomPainter {
  _WindCompassPainter({
    required this.speedMps,
    required this.direction,
    required this.colour,
    this.labelScale = 1.0,
  });

  final double speedMps;
  final double direction;
  final Color colour;
  final double labelScale;

  static const Color _orange = Color(0xFFFF8A3D);
  static const Color _white = Color(0xFFEAF2FB);
  static const Color _grey = Color(0xFF8AA4BD);
  static const Color _seam = Color(0x9404090F);

  @override
  void paint(Canvas canvas, Size size) {
    try {
      _paintCompass(canvas, size);
    } catch (_) {
      // FB Changed (20261216): a paint error must not escape and break the
      // tile. An empty canvas keeps the rest of the tile readable.
    }
  }

  void _paintCompass(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
      return;
    }
    final minDim = math.min(width, height);
    final cx = width / 2;
    final cy = height / 2;
    // FB Changed (20261216): in a small box, like a one column tile, the rose
    // drops its ticks and letters and the sock grows, so the pointer and the
    // tail stay readable. The old fixed lines are kept, commented, for
    // history.
    // final roseR = minDim * windSockCompassRoseFraction;
    // final lineScale = (minDim / 130.0).clamp(0.55, 1.6).toDouble();
    // final dirDeg =
    //     direction.isFinite ? ((direction % 360) + 360) % 360 : 0.0;
    // _paintRose(canvas, cx, cy, roseR, minDim, dirDeg, lineScale);
    // _paintHub(canvas, cx, cy, minDim, lineScale);
    // _paintSock(canvas, cx, cy, minDim, lineScale);
    final compact = minDim < 72.0;
    final roseR = minDim * (compact ? 0.40 : windSockCompassRoseFraction);
    final lineScale = (minDim / 130.0).clamp(0.55, 1.6).toDouble();
    final dirDeg = direction.isFinite ? ((direction % 360) + 360) % 360 : 0.0;
    _paintRose(canvas, cx, cy, roseR, minDim, dirDeg, lineScale, compact);
    _paintHub(canvas, cx, cy, minDim, lineScale);
    _paintSock(
      canvas,
      cx,
      cy,
      minDim,
      lineScale,
      compact ? 0.56 : windSockCompassScaleFraction,
    );
  }

  void _paintRose(
    Canvas canvas,
    double cx,
    double cy,
    double r,
    double minDim,
    double dirDeg,
    double lineScale,
    bool compact,
  ) {
    final centre = Offset(cx, cy);
    // Soft disc inside the rose.
    final discPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          const Color(0xFF122437).withValues(alpha: 0.52),
          const Color(0xFF0B1826).withValues(alpha: 0.30),
          const Color(0xFF0B1826).withValues(alpha: 0.0),
        ],
        stops: const <double>[0.0, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: centre, radius: r * 1.05));
    canvas.drawCircle(centre, r * 1.05, discPaint);

    // Outer and inner rings.
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * lineScale
        ..color = _grey.withValues(alpha: 0.50),
    );
    canvas.drawCircle(
      centre,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 * lineScale
        ..color = _grey.withValues(alpha: 0.20),
    );

    // FB Changed (20261216): in a compact box the ticks, cross axes and
    // letters are skipped, because they would blur into a smudge. The source
    // marker below still shows where the wind comes from.
    if (!compact) {
    // Ticks every 15 degrees; every third tick is a major one.
    const int steps = 24;
    final tickMinor = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 * lineScale
      ..color = _grey.withValues(alpha: 0.34);
    final tickMajor = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 * lineScale
      ..color = _grey.withValues(alpha: 0.60);
    for (var i = 0; i < steps; i++) {
      final angle = (i / steps) * 2 * math.pi;
      final major = i % 3 == 0;
      final sx = math.sin(angle);
      final sy = -math.cos(angle);
      final inner = r - (major ? r * 0.14 : r * 0.07);
      canvas.drawLine(
        Offset(cx + sx * r, cy + sy * r),
        Offset(cx + sx * inner, cy + sy * inner),
        major ? tickMajor : tickMinor,
      );
    }

    // Faint cross axes inside the inner ring.
    final crossPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = _grey.withValues(alpha: 0.10);
    canvas.drawLine(
      Offset(cx - r * 0.72, cy),
      Offset(cx + r * 0.72, cy),
      crossPaint,
    );
    canvas.drawLine(
      Offset(cx, cy - r * 0.72),
      Offset(cx, cy + r * 0.72),
      crossPaint,
    );

    // Labels. The compass point the wind comes from turns orange, like the
    // rim marker.
    final sourceName = Units.compass(dirDeg);
    final cardFont = math.min(
      18.0,
      math.max(2.0, minDim * 0.07 * labelScale),
    );
    final half = minDim / 2;
    final rCard = math.min(r + cardFont * 0.95, half - cardFont * 0.60);
    const cardinals = <(String, double)>[
      ('N', 0),
      ('E', 90),
      ('S', 180),
      ('W', 270),
    ];
    for (final item in cardinals) {
      final angle = item.$2 * math.pi / 180;
      final x = cx + math.sin(angle) * rCard;
      final y = cy - math.cos(angle) * rCard;
      final isSource = sourceName == item.$1;
      _paintCompassLabel(
        canvas,
        item.$1,
        Offset(x, y),
        cardFont,
        isSource
            ? _orange.withValues(alpha: 0.98)
            : _white.withValues(alpha: 0.86),
        FontWeight.w600,
      );
    }
    if (minDim >= 80) {
      final interFont = cardFont * 0.75;
      final rInter = r * 0.80;
      const inter = <(String, double)>[
        ('NE', 45),
        ('SE', 135),
        ('SW', 225),
        ('NW', 315),
      ];
      for (final item in inter) {
        final angle = item.$2 * math.pi / 180;
        final x = cx + math.sin(angle) * rInter;
        final y = cy - math.cos(angle) * rInter;
        final isSource = sourceName == item.$1;
        _paintCompassLabel(
          canvas,
          item.$1,
          Offset(x, y),
          interFont,
          isSource
              ? _orange.withValues(alpha: 0.92)
              : _grey.withValues(alpha: 0.58),
          FontWeight.w500,
        );
      }
    }

    // FB Changed (20261216): close the compact check that skips the ticks,
    // cross axes and letters above.
    }

    // Wind source marker: a small orange triangle on the rim at the bearing
    // the wind comes from.
    final srcRad = dirDeg * math.pi / 180;
    final mx = math.sin(srcRad);
    final my = -math.cos(srcRad);
    final tipR = r - 1.8 * lineScale;
    final baseR = r + 3.4 * lineScale;
    final halfBase = 4.4 * lineScale;
    final tip = Offset(cx + mx * tipR, cy + my * tipR);
    final base = Offset(cx + mx * baseR, cy + my * baseR);
    final tx = -my;
    final ty = mx;
    final marker = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(base.dx + tx * halfBase, base.dy + ty * halfBase)
      ..lineTo(base.dx - tx * halfBase, base.dy - ty * halfBase)
      ..close();
    canvas.drawPath(marker, Paint()..color = _orange.withValues(alpha: 0.95));
  }

  void _paintCompassLabel(
    Canvas canvas,
    String text,
    Offset centre,
    double fontSize,
    Color color,
    FontWeight weight,
  ) {
    if (!fontSize.isFinite || fontSize <= 0.5) {
      return;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(centre.dx - painter.width / 2, centre.dy - painter.height / 2),
    );
  }

  void _paintHub(
    Canvas canvas,
    double cx,
    double cy,
    double minDim,
    double lineScale,
  ) {
    final centre = Offset(cx, cy);
    final hubR = minDim * 0.050;
    canvas.drawCircle(centre, hubR, Paint()..color = const Color(0xFF081420));
    canvas.drawCircle(
      centre,
      hubR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * lineScale
        ..color = colour.withValues(alpha: 0.65),
    );
    canvas.drawCircle(
      centre,
      math.max(0.8, hubR * 0.22),
      Paint()..color = _grey.withValues(alpha: 0.60),
    );
  }

  void _paintSock(
    Canvas canvas,
    double cx,
    double cy,
    double minDim,
    double lineScale,
    double sockScaleFraction,
  ) {
    final shape = windSockCompassShapeFor(
      speedMps: speedMps,
      direction: direction,
    );
    // FB Changed (20261216): the sock scale fraction is passed in, so a small
    // box can grow the sock. The old fixed line is kept, commented, for
    // history.
    // final sockScale = minDim * windSockCompassScaleFraction;
    final sockScale = minDim * sockScaleFraction;
    const steps = windSockCompassRingSteps;

    // Project the tube rings into the box once.
    final ringScreen = <List<Offset>>[];
    final ringDepth = <List<double>>[];
    for (final ring in shape.rings) {
      final points = <Offset>[];
      final depths = <double>[];
      for (final rp in ring) {
        final q = windSockCompassProject(rp.point.x, rp.point.y, rp.point.z);
        points.add(Offset(cx + q.$1 * sockScale, cy + q.$2 * sockScale));
        depths.add(q.$3);
      }
      ringScreen.add(points);
      ringDepth.add(depths);
    }

    // Quads: one per ring segment per band. Shade each quad by how much it
    // faces the light, so the cloth reads as a shaded tube.
    final quads = <_WindCompassQuad>[];
    final tailFrom = shape.filledCount > 0 && shape.filledCount < shape.bands
        ? shape.filledCount
        : shape.bands + 1;
    const double lx = -0.4206;
    const double ly = -0.5140;
    const double lz = 0.7477;
    for (var b = 0; b < shape.bands; b++) {
      final ringA = shape.rings[b];
      final ringB = shape.rings[b + 1];
      final screenA = ringScreen[b];
      final screenB = ringScreen[b + 1];
      for (var a = 0; a < steps; a++) {
        final a2 = (a + 1) % steps;
        final p0 = ringA[a].point;
        final p1 = ringB[a].point;
        // FB Changed (20261216): the quad normal uses p0, p1 and p3, so the
        // p2 point is not read. The old line is kept, commented, for history.
        // final p2 = ringB[a2].point;
        final p3 = ringA[a2].point;
        final radialMid = _wcNorm(
          _wcAdd(
            _wcAdd(ringA[a].radial, ringA[a2].radial),
            _wcAdd(ringB[a].radial, ringB[a2].radial),
          ),
        );
        var normal = _wcNorm(_wcCross(_wcSub(p1, p0), _wcSub(p3, p0)));
        if (_wcDot(normal, radialMid) < 0) {
          normal = _wcMul(normal, -1.0);
        }
        if (_wcLen(normal) < 0.5) {
          normal = radialMid;
        }
        final lam = math.max(
          0.0,
          _wcDot(normal, const WindSockVector(lx, ly, lz)),
        );
        final shade = 0.46 + 0.60 * lam;
        final isWhite = windSockBandIsWhite[b];
        final baseR = isWhite ? 234 : 255;
        final baseG = isWhite ? 242 : 138;
        final baseB = isWhite ? 251 : 61;
        // FB Changed (20261216): clamp returns a num, so each channel is
        // converted back to an int for Color.fromARGB. The old lines without
        // the int conversion are kept, commented, for history.
        // final fill = Color.fromARGB(
        //   255,
        //   (baseR * shade).round().clamp(0, 255),
        //   (baseG * shade).round().clamp(0, 255),
        //   (baseB * shade).round().clamp(0, 255),
        // );
        final fill = Color.fromARGB(
          255,
          (baseR * shade).round().clamp(0, 255).toInt(),
          (baseG * shade).round().clamp(0, 255).toInt(),
          (baseB * shade).round().clamp(0, 255).toInt(),
        );
        final depth =
            (ringDepth[b][a] +
                ringDepth[b + 1][a] +
                ringDepth[b + 1][a2] +
                ringDepth[b][a2]) /
            4.0;
        quads.add(
          _WindCompassQuad(
            points: <Offset>[
              screenA[a],
              screenB[a],
              screenB[a2],
              screenA[a2],
            ],
            depth: depth,
            isTail: b >= tailFrom,
            fill: fill,
          ),
        );
      }
    }

    // Far quads draw first. The drooping tail draws after the pointer, so it
    // stays visible when it hangs back over the pointer on a south wind.
    quads.sort((a, b) {
      if (a.isTail != b.isTail) {
        return a.isTail ? 1 : -1;
      }
      return b.depth.compareTo(a.depth);
    });
    final quadPaint = Paint()..style = PaintingStyle.fill;
    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, 0.7 * lineScale)
      ..strokeJoin = StrokeJoin.round;
    for (final quad in quads) {
      final path = Path()
        ..moveTo(quad.points[0].dx, quad.points[0].dy)
        ..lineTo(quad.points[1].dx, quad.points[1].dy)
        ..lineTo(quad.points[2].dx, quad.points[2].dy)
        ..lineTo(quad.points[3].dx, quad.points[3].dy)
        ..close();
      quadPaint.color = quad.fill;
      canvas.drawPath(path, quadPaint);
      edgePaint.color = quad.fill;
      canvas.drawPath(path, edgePaint);
    }

    // Dark seams on the visible front half of each joint, so the bands read
    // as rings around the cloth.
    final seamPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, 1.0 * lineScale)
      ..strokeCap = StrokeCap.round
      ..color = _seam;
    for (var j = 1; j < shape.bands; j++) {
      final ring = shape.rings[j];
      final points = ringScreen[j];
      final path = Path();
      var penDown = false;
      for (var a = 0; a < steps; a++) {
        final a2 = (a + 1) % steps;
        final midRadial = _wcNorm(_wcAdd(ring[a].radial, ring[a2].radial));
        final visible = _wcDot(midRadial, shape.towardCamera) > 0.02;
        if (visible) {
          if (!penDown) {
            path.moveTo(points[a].dx, points[a].dy);
            penDown = true;
          }
          path.lineTo(points[a2].dx, points[a2].dy);
        } else {
          penDown = false;
        }
      }
      canvas.drawPath(path, seamPaint);
    }

    // Open mouth when it faces the viewer: a dark opening with a coloured rim.
    if (_wcDot(shape.mouthNormal, shape.towardCamera) > 0.06) {
      final points = ringScreen[0];
      final mouth = Path()..moveTo(points[0].dx, points[0].dy);
      for (var a = 1; a < steps; a++) {
        mouth.lineTo(points[a].dx, points[a].dy);
      }
      mouth.close();
      canvas.drawPath(mouth, Paint()..color = const Color(0xF003070B));
      canvas.drawPath(
        mouth,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, 1.5 * lineScale)
          ..strokeJoin = StrokeJoin.round
          ..color = colour.withValues(alpha: 0.95),
      );
    }

    // Tail tip opening: a small dark end when an end faces the viewer.
    if (_wcDot(shape.tailNormal, shape.towardCamera) > 0.10) {
      final points = ringScreen[shape.bands];
      final tail = Path()..moveTo(points[0].dx, points[0].dy);
      for (var a = 1; a < steps; a++) {
        tail.lineTo(points[a].dx, points[a].dy);
      }
      tail.close();
      canvas.drawPath(tail, Paint()..color = const Color(0xE603070B));
      canvas.drawPath(
        tail,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, 1.0 * lineScale)
          ..color = _white.withValues(alpha: 0.40),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WindCompassPainter oldDelegate) =>
      oldDelegate.speedMps != speedMps ||
      oldDelegate.direction != direction ||
      oldDelegate.colour != colour ||
      oldDelegate.labelScale != labelScale;
}

// FB Changed (20261216): one shaded quad of the wind compass sock tube.
class _WindCompassQuad {
  const _WindCompassQuad({
    required this.points,
    required this.depth,
    required this.isTail,
    required this.fill,
  });

  final List<Offset> points;
  final double depth;
  final bool isTail;
  final Color fill;
}

// FB Changed (20261216): small vector helpers for the wind compass painter.
WindSockVector _wcAdd(WindSockVector a, WindSockVector b) =>
    WindSockVector(a.x + b.x, a.y + b.y, a.z + b.z);

WindSockVector _wcSub(WindSockVector a, WindSockVector b) =>
    WindSockVector(a.x - b.x, a.y - b.y, a.z - b.z);

WindSockVector _wcMul(WindSockVector a, double scale) =>
    WindSockVector(a.x * scale, a.y * scale, a.z * scale);

double _wcDot(WindSockVector a, WindSockVector b) =>
    a.x * b.x + a.y * b.y + a.z * b.z;

WindSockVector _wcCross(WindSockVector a, WindSockVector b) =>
    WindSockVector(
      a.y * b.z - a.z * b.y,
      a.z * b.x - a.x * b.z,
      a.x * b.y - a.y * b.x,
    );

double _wcLen(WindSockVector a) =>
    math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z);

WindSockVector _wcNorm(WindSockVector a) {
  final length = _wcLen(a);
  if (!length.isFinite || length <= 1e-9) {
    return const WindSockVector(0.0, 0.0, 0.0);
  }
  return _wcMul(a, 1.0 / length);
}

/// FB Changed (20261213): a wind sock with seven shapes. The sock hangs down
/// when calm and points out as the wind rises. The stage is picked from the
/// measured speed, so the icon and the number always agree. The sock also
/// turns to the wind direction, like a real one on a mast.
class _WindSock extends StatefulWidget {
  // FB Changed (20261215): the sock takes a key and a box size, so the wind
  // tile can show it next to the value at 64 px. The old signature is kept,
  // commented, for history.
  // const _WindSock({
  //   required this.speedMps,
  //   required this.speedLabel,
  //   required this.colour,
  //   // FB Changed (20261213): the direction the wind comes from, in degrees.
  //   required this.direction,
  // });
  const _WindSock({
    super.key,
    required this.speedMps,
    required this.speedLabel,
    required this.colour,
    // FB Changed (20261213): the direction the wind comes from, in degrees.
    required this.direction,
    // FB Changed (20261215): the box size of the sock. The default stays
    // 88 px for any other caller.
    this.size = 88,
    // FB Changed (20261215): the tall sock box can be narrower than its
    // height. A null width keeps the square box.
    this.width,
  });

  final double speedMps;
  final String speedLabel;
  final Color colour;
  final double direction;
  // FB Changed (20261215): the width and height of the sock box.
  final double size;
  // FB Changed (20261215): optional box width. Null keeps a square box.
  final double? width;

  @override
  State<_WindSock> createState() => _WindSockState();
}

class _WindSockState extends State<_WindSock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    // FB Changed (20261215): the sock flutters from 3 knots, when it starts to
    // lift. A calm sock is still, so the tile does not tick for nothing. The
    // old note below is kept, commented, for history.
    // FB Changed (20261213): a calm or light sock is still. Only a moderate
    // or stronger sock animates, so the tile does not tick for nothing.
    _syncWave();
  }

  void _syncWave() {
    // FB Changed (20261215): the sock starts to flutter at 3 knots, when it
    // begins to lift. The old stage check is kept, commented, for history.
    // final stage = windSockStageFor(widget.speedMps);
    // if (stage.index >= WindSockStage.moderate.index) {
    if (windSockKnotsFor(widget.speedMps) >= 3) {
      if (!_wave.isAnimating) {
        _wave.repeat();
      }
      return;
    }
    _wave.stop();
    _wave.value = 0;
  }

  @override
  void didUpdateWidget(covariant _WindSock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speedMps != widget.speedMps) {
      _syncWave();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = windSockStageFor(widget.speedMps);
    final label = windSockStageLabel(stage);
    return Tooltip(
      message: 'Wind sock: $label · ${widget.speedLabel}',
      child: Semantics(
        label: 'Wind sock',
        value: '$label, ${widget.speedLabel}',
        // FB Changed (20261213): the box is square and bigger, so the sock
        // fits at every compass point. The old size is kept for history.
        // width: 64,
        // height: 60,
        // FB Changed (20261215): the box follows the size given by the tile.
        // The old fixed 88 px lines are kept, commented, for history.
        // width: 88,
        // height: 88,
        // FB Changed (20261215): the box can be narrower than its height, so
        // the left sock stays close to the edge and leaves room for the data.
        // FB Changed (20261215): the tall sock now sits right of the data, so
        // the narrower box keeps room for the data and the cloth at the top of
        // the pole. The old note above is kept for history.
        // The old square lines are kept, commented, for history.
        // width: widget.size,
        // height: widget.size,
        child: SizedBox(
          width: widget.width ?? widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: _wave,
            builder: (context, _) => CustomPaint(
              // FB Changed (20261213): the painter needs the direction. The
              // old call is kept for history.
              // painter: _WindSockPainter(
              //   stage: stage,
              //   progress: _wave.value,
              //   colour: widget.colour,
              // ),
              // FB Changed (20261215): the painter also gets the exact speed
              // for the knot angle, stripes and bridle. The old call is kept,
              // commented, for history.
              // painter: _WindSockPainter(
              //   stage: stage,
              //   progress: _wave.value,
              //   colour: widget.colour,
              //   direction: widget.direction,
              // ),
              painter: _WindSockPainter(
                stage: stage,
                progress: _wave.value,
                colour: widget.colour,
                direction: widget.direction,
                speedMps: widget.speedMps,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WindSockPainter extends CustomPainter {
  _WindSockPainter({
    required this.stage,
    required this.progress,
    required this.colour,
    // FB Changed (20261213): the source direction, in degrees.
    required this.direction,
    // FB Changed (20261215): the exact speed drives the sock lift, stripes and
    // bridle. The old painter only used the stage.
    required this.speedMps,
  });

  final WindSockStage stage;
  final double progress;
  final Color colour;
  final double direction;
  // FB Changed (20261215): the measured wind speed in m/s.
  final double speedMps;

  @override
  void paint(Canvas canvas, Size size) {
    // FB Changed (20261213): the sock turns to the wind, so the pole stands in
    // the middle of the box and the cloth can swing all round. The old lines
    // are kept for history.
    // final poleX = size.width * 0.15;
    // FB Changed (20261215): the sock drawing grows with its box, so the sock
    // at the dial height looks as tall as the dial. The height sets the scale
    // for a tall narrow box too. The old fixed stroke line and the old square
    // scale are kept, commented, for history.
    // ..strokeWidth = 1.6
    // final scale = (math.min(size.width, size.height) / 64.0)
    //     .clamp(0.5, 3.0)
    //     .toDouble();
    final scale = (size.height / 64.0).clamp(0.5, 3.0).toDouble();
    final pole = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.6 * scale
      ..strokeCap = StrokeCap.round;
    // canvas.drawLine(
    //   Offset(poleX, size.height * 0.08),
    //   Offset(poleX, size.height * 0.94),
    //   pole,
    // );
    // canvas.drawLine(
    //   Offset(poleX - 4, size.height * 0.94),
    //   Offset(poleX + 4, size.height * 0.94),
    //   pole,
    // );
    // FB Changed (20261215): the cloth attaches at the top of the pole, near
    // the top of the box, so the pole runs from the base up to the sock. The
    // old middle pivot line is kept, commented, for history.
    // final pivot = Offset(size.width / 2, size.height * 0.5);
    // FB Changed (20261215): the pivot fraction lives in wind_sock.dart so a
    // test can check the cloth sits at the top of the pole. The old inline
    // line is kept, commented, for history.
    // final pivot = Offset(size.width / 2, size.height * 0.22);
    final pivot = Offset(
      size.width / 2,
      size.height * windSockPivotFraction,
    );
    // FB Changed (20261215): the sock now has five fixed orange and white
    // bands. The wind fills them from the mouth; empty bands hang limp. The
    // shape comes from windSockShapeFor, which looks down from above so a
    // north wind comes toward the viewer and a south wind goes away behind
    // the pole. The old rigid stripe drawing is kept below, commented, for
    // history.
    final sockShape = windSockShapeFor(
      speedMps: speedMps,
      direction: direction,
      width: size.width,
      height: size.height,
      progress: progress,
    );
    void paintSock() {
      final bands = sockShape.bands;
      if (bands.isEmpty) {
        return;
      }
      final stringPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = math.max(0.8, 0.9 * scale)
        ..strokeCap = StrokeCap.round;
      final mouth = bands.first;
      final mouthA = Offset(mouth.mouthA.x, mouth.mouthA.y);
      final mouthB = Offset(mouth.mouthB.x, mouth.mouthB.y);
      canvas.drawLine(pivot, mouthA, stringPaint);
      canvas.drawLine(pivot, mouthB, stringPaint);
      final orange = Paint()..color = const Color(0xFFFF8A3D);
      final white = Paint()..color = Colors.white.withValues(alpha: 0.92);
      Path bandPath(WindSockBand band) => Path()
        ..moveTo(band.mouthA.x, band.mouthA.y)
        ..lineTo(band.tipA.x, band.tipA.y)
        ..lineTo(band.tipB.x, band.tipB.y)
        ..lineTo(band.mouthB.x, band.mouthB.y)
        ..close();
      for (final band in bands) {
        canvas.drawPath(bandPath(band), band.isWhite ? white : orange);
      }
      final outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * scale
        ..color = colour.withValues(alpha: 0.9);
      for (final band in bands) {
        canvas.drawPath(bandPath(band), outline);
      }
      canvas.drawLine(mouthA, mouthB, outline);
      // FB Changed (20261216): the mouth hoop shows the near or far depth.
      // A toward sock opens its mouth to the viewer; an away sock shows the
      // closed back of the mouth. The hoop is a ring, so the stripes still
      // wrap around the cloth from every side.
      final mouthCentre = Offset(
        (mouthA.dx + mouthB.dx) / 2,
        (mouthA.dy + mouthB.dy) / 2,
      );
      final mouthEdge = mouthB - mouthA;
      final mouthWidth = mouthEdge.distance;
      final tailMid = Offset(
        (mouth.tipA.x + mouth.tipB.x) / 2,
        (mouth.tipA.y + mouth.tipB.y) / 2,
      );
      final mouthAxis = tailMid - mouthCentre;
      if (mouthWidth > 0.5 && mouthAxis.distance > 0.5) {
        final angle = math.atan2(mouthEdge.dy, mouthEdge.dx);
        final toward = sockShape.depth;
        final open = toward.isFinite && toward > 0.05;
        final minor = open
            ? mouthWidth * (0.15 + 0.35 * toward.clamp(0.0, 1.0))
            : mouthWidth * 0.06;
        canvas.save();
        canvas.translate(mouthCentre.dx, mouthCentre.dy);
        canvas.rotate(angle);
        final opening = Rect.fromCenter(
          center: Offset.zero,
          width: mouthWidth,
          height: minor * 2,
        );
        if (open) {
          canvas.drawOval(
            opening,
            Paint()..color = Colors.black.withValues(alpha: 0.5),
          );
        }
        canvas.drawOval(
          opening,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.8, 1.0 * scale)
            ..color = colour.withValues(alpha: 0.95),
        );
        canvas.restore();
      }
    }

    // FB Changed (20261215): a sock that points away from the viewer is drawn
    // behind the pole, so the pole passes in front of it. A sock that points
    // toward the viewer is drawn after the pole, in front of it.
    if (sockShape.behindPole) {
      paintSock();
    }
    // FB Changed (20261215): the mast runs from the top of the pole (where
    // the sock attaches) to the base. The old top-of-box start is kept,
    // commented, for history.
    // canvas.drawLine(pivot, Offset(pivot.dx, size.height - 3), pole);
    // canvas.drawLine(
    //   Offset(pivot.dx - 4, size.height - 3),
    //   Offset(pivot.dx + 4, size.height - 3),
    //   pole,
    // );
    canvas.drawLine(
      // FB Changed (20261215): the mast starts at the sock attachment point
      // at the top of the pole. The old line is kept, commented, for history.
      // Offset(pivot.dx, 4 * scale),
      Offset(pivot.dx, pivot.dy),
      Offset(pivot.dx, size.height - 3),
      pole,
    );
    canvas.drawLine(
      Offset(pivot.dx - 4 * scale, size.height - 3),
      Offset(pivot.dx + 4 * scale, size.height - 3),
      pole,
    );
    if (!sockShape.behindPole) {
      paintSock();
    }

    // FB Changed (20261215): the old rigid cloth with a changing number of
    // white stripes is kept, commented, for history. The flexible five band
    // sock is drawn by paintSock above.
    /*
    // FB Changed (20261215): the sock now follows the knot table. The old
    // stage lines are kept, commented, for history.
    // final extension = windSockExtensionFor(stage);
    // // A stronger wind makes the cloth flutter more. A calm sock is still.
    // final swing = stage.index >= 3
    //     ? math.sin(progress * 2 * math.pi) * (0.02 + 0.012 * (stage.index - 2))
    //     : 0.0;
    final knots = windSockKnotsFor(speedMps);
    final extension = windSockExtensionForKnots(knots);
    // A stronger wind makes the cloth flutter more. A calm sock is still.
    final swing = extension > 0
        ? math.sin(progress * 2 * math.pi) * (0.015 + 0.03 * extension)
        : 0.0;
    // FB Changed (20261214): the sock points downwind, away from the source
    // bearing. The compass arrow still points at the source, so they differ on
    // purpose. Old notes are kept for history.
    // FB Changed (20261213): the sock points the way the compass arrow does,
    // so the two cues on the tile agree. The old lines are kept for history.
    // The first ignored the direction; the second pointed downwind, which
    // read as backwards beside the arrow and the "From" text.
    // final angle = extension * math.pi / 2 + swing;
    // final angle = extension * (-direction * math.pi / 180) + swing;
    // final start = Offset(poleX, size.height * 0.2);
    // final axis = Offset(math.sin(angle), math.cos(angle));
    // final side = Offset(math.cos(angle), -math.sin(angle));
    final start = pivot;
    // FB Changed (20261215): the speed-driven axis turns around the pole to
    // the downwind direction and lifts with the wind. The old stage axis line
    // is kept, commented, for history.
    // final axisBase = windSockAxisFor(stage, direction);
    final axisBase = windSockAxisForSpeed(speedMps, direction);
    final swingSin = math.sin(swing);
    final swingCos = math.cos(swing);
    final axis = Offset(
      axisBase.$1 * swingCos - axisBase.$2 * swingSin,
      axisBase.$1 * swingSin + axisBase.$2 * swingCos,
    );
    final side = Offset(-axis.dy, axis.dx);
    // FB Changed (20261215): the strings hold the mouth away from the pole.
    // The gap grows with the wind. The old direct attachment at the pivot is
    // kept, commented, for history.
    // final mouthCentre = start;
    final bridle = windSockBridleFor(extension, scale);
    final mouthCentre = start + axis * bridle;
    // FB Changed (20261213): cap the length so the sock stays inside the box
    // at every compass point.
    // final length = size.height - start.dy - 4;
    // FB Changed (20261215): the cloth length keeps a scaled margin, so a
    // larger sock stays inside its box. The old line is kept, commented, for
    // history.
    // final length = math.min(size.height - start.dy - 4, size.width / 2 - 8);
    // FB Changed (20261215): the cloth attaches at the top of the pole. The
    // cloth size comes first, then the length is fitted to the box so the
    // cloth stays inside at every compass point. The old middle-pivot length
    // lines are kept, commented, for history.
    // final length = math.max(
    //   0.0,
    //   math.min(
    //     size.height - start.dy - 4 * scale,
    //     size.width / 2 - 6 * scale,
    //   ),
    // );
    // FB Changed (20261213): a shorter sock, so the mouth is scaled to keep
    // the shape of a sock.
    // final mouth = windSockMouthFor(stage);
    // FB Changed (20261215): the cloth width grows with the box. The old
    // fixed lines are kept, commented, for history.
    // final mouth = windSockMouthFor(stage) * 0.62;
    // final tipHalf = 1.8 + extension * 3.4;
    // FB Changed (20261215): the mouth grows with the knot extension. The old
    // stage mouth line is kept, commented, for history.
    // final mouth = windSockMouthFor(stage) * 0.62 * scale;
    final mouth = windSockMouthForKnots(knots) * 0.62 * scale;
    final tipHalf = (1.8 + extension * 3.4) * scale;
    // FB Changed (20261215): the fitted length now comes from the pure helper
    // in wind_sock.dart, so tests check the box fit and the top pivot. The old
    // inline geometry is kept, commented, for history.
    /*
    final boxMargin = 2.0 * scale;
    double limitToBox(double baseX, double baseY) {
      var limit = size.height * 0.45;
      if (axis.dx > 0.0001) {
        limit = math.min(limit, (size.width - boxMargin - baseX) / axis.dx);
      } else if (axis.dx < -0.0001) {
        limit = math.min(limit, (boxMargin - baseX) / axis.dx);
      }
      if (axis.dy > 0.0001) {
        limit = math.min(limit, (size.height - boxMargin - baseY) / axis.dy);
      } else if (axis.dy < -0.0001) {
        limit = math.min(limit, (boxMargin - baseY) / axis.dy);
      }
      return limit;
    }

    final mouthAForLimit = start + side * mouth;
    final mouthBForLimit = start - side * mouth;
    final tipAForLimit = start + side * tipHalf;
    final tipBForLimit = start - side * tipHalf;
    final length = math.max(
      0.0,
      math.min(
        math.min(
          limitToBox(mouthAForLimit.dx, mouthAForLimit.dy),
          limitToBox(mouthBForLimit.dx, mouthBForLimit.dy),
        ),
        math.min(
          limitToBox(tipAForLimit.dx, tipAForLimit.dy),
          limitToBox(tipBForLimit.dx, tipBForLimit.dy),
        ),
      ),
    );
    */
    // FB Changed (20261215): the cloth is fitted from the mouth, which sits
    // away from the pole on its bridle. The old start lines are kept,
    // commented, for history.
    // final length = windSockFittedLength(
    //   width: size.width,
    //   height: size.height,
    //   startX: start.dx,
    //   startY: start.dy,
    //   axisX: axis.dx,
    //   axisY: axis.dy,
    //   tipHalf: tipHalf,
    //   margin: 2.0 * scale,
    // );
    // final tip = start + axis * length;
    // final mouthA = start + side * mouth;
    // final mouthB = start - side * mouth;
    final length = windSockFittedLength(
      width: size.width,
      height: size.height,
      startX: mouthCentre.dx,
      startY: mouthCentre.dy,
      axisX: axis.dx,
      axisY: axis.dy,
      tipHalf: tipHalf,
      margin: 2.0 * scale,
    );
    final tip = mouthCentre + axis * length;
    final mouthA = mouthCentre + side * mouth;
    final mouthB = mouthCentre - side * mouth;
    final tipA = tip + side * tipHalf;
    final tipB = tip - side * tipHalf;
    // FB Changed (20261215): two strings run from the pole top to the mouth
    // corners, so the sock hangs off the pole on a bridle. A calm sock has a
    // short bridle; a windy sock is held further away.
    final stringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..strokeWidth = math.max(0.8, 0.9 * scale)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(pivot, mouthA, stringPaint);
    canvas.drawLine(pivot, mouthB, stringPaint);
    final sock = Path()
      ..moveTo(mouthA.dx, mouthA.dy)
      ..lineTo(tipA.dx, tipA.dy)
      ..lineTo(tipB.dx, tipB.dy)
      ..lineTo(mouthB.dx, mouthB.dy)
      ..close();
    canvas.drawPath(sock, Paint()..color = const Color(0xFFFF8A3D));
    canvas.save();
    canvas.clipPath(sock);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.85);
    // FB Changed (20261215): one more white stripe for each 3 knots, up to
    // five. The old fixed three stripes are kept, commented, for history.
    // for (var i = 1; i <= 3; i++) {
    //   final fraction = i / 4.0;
    //   final centre = Offset.lerp(start, tip, fraction)!;
    final stripeCount = windSockStripeCountForKnots(knots);
    for (var i = 1; i <= stripeCount; i++) {
      final fraction = i / (stripeCount + 1);
      final centre = Offset.lerp(mouthCentre, tip, fraction)!;
      final half = mouth + (tipHalf - mouth) * fraction;
      final depth = length * 0.045;
      final a = centre + axis * depth + side * half;
      final b = centre + axis * depth - side * half;
      final c = centre - axis * depth - side * half;
      final d = centre - axis * depth + side * half;
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(c.dx, c.dy)
          ..lineTo(d.dx, d.dy)
          ..close(),
        stripe,
      );
    }
    canvas.restore();
    final outline = Paint()
      ..style = PaintingStyle.stroke
      // FB Changed (20261215): the outline grows with the sock. The old fixed
      // line is kept, commented, for history.
      // ..strokeWidth = 0.8
      ..strokeWidth = 0.8 * scale
      ..color = colour.withValues(alpha: 0.9);
    canvas.drawPath(sock, outline);
    // The ring at the mouth makes the shape read as a sock, not a flag.
    canvas.drawLine(mouthA, mouthB, outline);
    */
  }

  @override
  bool shouldRepaint(covariant _WindSockPainter oldDelegate) =>
      // FB Changed (20261215): the sock changes with the exact speed too, not
      // only the stage. The old check is kept, commented, for history.
      // oldDelegate.stage != stage ||
      // oldDelegate.progress != progress ||
      // oldDelegate.colour != colour ||
      // oldDelegate.direction != direction;
      oldDelegate.stage != stage ||
      oldDelegate.speedMps != speedMps ||
      oldDelegate.progress != progress ||
      oldDelegate.colour != colour ||
      // FB Changed (20261213): repaint when the wind turns.
      oldDelegate.direction != direction;
}

// FB Changed (20261216): the old compass rose painter is no longer used by the
// wind tile; the wind compass replaces it. It is kept for history and the old
// code references, so the analyzer ignores it.
// ignore: unused_element
class _CompassPainter extends CustomPainter {
  _CompassPainter({
    required this.direction,
    required this.colour,
    // FB Changed (20261215): the cardinal letters follow the tile text size.
    // FB Changed (20261216): the old painter is no longer called with a label
    // scale, so the analyzer ignores the unused parameter.
    // ignore: unused_element_parameter
    this.labelScale = 1.0,
  });

  final double direction;
  final Color colour;
  final double labelScale;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 4;
    // FB Changed (20261215): the dial is bigger now, so the ring, ticks,
    // letters and arrow grow with it. A 64 px dial keeps scale 1.0.
    final scale = (math.min(size.width, size.height) / 64.0)
        .clamp(0.5, 2.5)
        .toDouble();
    final ring = Paint()
      ..style = PaintingStyle.stroke
      // FB Changed (20261215): the ring line grows with the dial. The old
      // fixed width is kept, commented, for history.
      // ..strokeWidth = 1
      ..strokeWidth = math.max(1.0, scale)
      ..color = colour.withValues(alpha: 0.25);
    canvas.drawCircle(centre, radius, ring);
    final tick = Paint()
      // FB Changed (20261215): the tick marks grow with the dial. The old
      // fixed width is kept, commented, for history.
      // ..strokeWidth = 1
      ..strokeWidth = math.max(1.0, scale)
      ..color = colour.withValues(alpha: 0.5);
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final start = Offset(
        centre.dx + math.sin(angle) * radius * 0.85,
        centre.dy - math.cos(angle) * radius * 0.85,
      );
      final end = Offset(
        centre.dx + math.sin(angle) * radius,
        centre.dy - math.cos(angle) * radius,
      );
      canvas.drawLine(start, end, tick);
    }
    // FB Changed (20261213): cardinals make the rose readable without a
    // legend. They sit just inside the ring.
    void label(String text, double dx, double dy) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          // FB Changed (20261215): the letter grows with the text size, but
          // stays small enough to sit inside the ring.
          style: TextStyle(
            color: colour.withValues(alpha: 0.85),
            // FB Changed (20261215): the letters grow with the dial too. The
            // old line is kept, commented, for history.
            // fontSize: math.min(8 * labelScale, radius * 0.45),
            fontSize: math.min(8 * labelScale * scale, radius * 0.45),
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(
          centre.dx + dx - painter.width / 2,
          centre.dy + dy - painter.height / 2,
        ),
      );
    }

    label('N', 0, -radius * 0.78);
    label('E', radius * 0.78, 0);
    label('S', 0, radius * 0.78);
    label('W', -radius * 0.78, 0);
    final radians = direction * math.pi / 180;
    final tip = Offset(
      centre.dx + math.sin(radians) * radius * 0.7,
      centre.dy - math.cos(radians) * radius * 0.7,
    );
    final arrow = Paint()..color = colour;
    // FB Changed (20261215): the arrow line grows with the dial. The old fixed
    // width is kept, commented, for history.
    // canvas.drawLine(centre, tip, arrow..strokeWidth = 2.5);
    canvas.drawLine(centre, tip, arrow..strokeWidth = 2.5 * scale);
    // FB Changed (20261214): the arrow head points at the source bearing, so a
    // wind from the south west points it south west. The old note is kept for
    // history.
    // A small arrow head shows the direction the wind blows toward.
    // FB Changed (20261215): the arrow head and centre dot grow with the
    // dial.
    // The old fixed size lines are kept, commented, for history.
    // final head = Path()
    //   ..moveTo(tip.dx, tip.dy)
    //   ..lineTo(
    //     tip.dx - math.sin(radians + 0.5) * 6,
    //     tip.dy + math.cos(radians + 0.5) * 6,
    //   )
    //   ..lineTo(
    //     tip.dx - math.sin(radians - 0.5) * 6,
    //     tip.dy + math.cos(radians - 0.5) * 6,
    //   )
    //   ..close();
    // canvas.drawPath(head, arrow);
    // canvas.drawCircle(centre, 3, arrow);
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        tip.dx - math.sin(radians + 0.5) * 6 * scale,
        tip.dy + math.cos(radians + 0.5) * 6 * scale,
      )
      ..lineTo(
        tip.dx - math.sin(radians - 0.5) * 6 * scale,
        tip.dy + math.cos(radians - 0.5) * 6 * scale,
      )
      ..close();
    canvas.drawPath(head, arrow);
    canvas.drawCircle(centre, 3 * scale, arrow);
  }

  @override
  bool shouldRepaint(covariant _CompassPainter oldDelegate) =>
      oldDelegate.direction != direction ||
      oldDelegate.colour != colour ||
      // FB Changed (20261215): repaint when the text size changes.
      oldDelegate.labelScale != labelScale;
}

class _RainTile extends StatefulWidget {
  // FB Changed (20261214): the old constructor and fields are kept for history.
  // const _RainTile({required this.controller, required this.showToday});
  //
  // final AppController controller;
  // final bool showToday;
  const _RainTile({
    required this.controller,
    // FB Changed (20261226): the station runtime for this tile.
    required this.station,
    // FB Changed (20261214): the tile can show its own rain unit.
    required this.units,
    required this.showToday,
    // FB Changed (20261214): true shows the nearcast total and says so.
    required this.showNearcast,
  });

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;
  final Units units;
  final bool showToday;
  final bool showNearcast;

  @override
  State<_RainTile> createState() => _RainTileState();
}

class _RainTileState extends State<_RainTile>
    with SingleTickerProviderStateMixin {
  // FB Changed (20261228): the drops ticker starts only while rain is
  // measured. The old field always repeated, so a clear-day sun still ran a
  // ticker every frame. The old field lines are kept, commented, for history.
  // late final AnimationController _drops = AnimationController(
  //   vsync: this,
  //   duration: const Duration(milliseconds: 1400),
  // )..repeat();
  late final AnimationController _drops = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool? _dropsRaining;

  // FB Changed (20261228): starts the drops for rain and stops them for every
  // dry look. This method is new.
  void _syncDrops(bool raining) {
    if (raining) {
      if (!_drops.isAnimating) {
        _drops.repeat();
      }
      return;
    }
    if (_drops.isAnimating || _drops.value != 0) {
      _drops.stop();
      _drops.value = 0;
    }
  }

  @override
  void dispose() {
    _drops.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): TileBuilder shows the needs-a-station message when
    // the tile has no station runtime, so the bound tile only checks its data.
    // The old check is kept, commented, for history.
    // if (_stationMissing(widget.controller)) {
    //   return const _Empty(message: _needsTempestStationMessage);
    // }
    final obs = widget.station.observation;
    final rate = widget.station.rainRate ?? 0;
    // FB Changed (20261214): the tile's own units. The old line read the
    // profile only.
    // final units = widget.controller.profile.units;
    final units = widget.units;
    final intensity = (rate / 10).clamp(0.0, 1.0);
    // FB Changed (20261213): the drops and the sky icon now read the same
    // look, so they can never disagree. The old drops test was rate > 0.05
    // while the icon used a wider test, which left the icon raining with no
    // drops on screen.
    final look = rainLookFor(
      night: _isNight(widget.controller, widget.station.forecast),
      rate: rate,
      precipType: obs?.precipType ?? 0,
      icon: widget.station.forecast?.current?.icon ?? '',
      cloudCover: widget.station.forecast?.days.isNotEmpty == true
          ? (widget.station.forecast!.days.first.cloudCover ?? 0)
          : 0,
    );
    final raining = look == RainLook.rain;
    // FB Changed (20261228): start or stop the drops after the frame, so a
    // clear-day sun has no running ticker. These lines are new.
    if (_dropsRaining != raining) {
      _dropsRaining = raining;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _syncDrops(raining);
      });
    }
    // FB Changed (20261213): today's total says Trace when it rained but the
    // amount is below the measurable limit.
    // FB Changed (20261214): the old line used the station daily value, which
    // WeatherFlow now fills with the Rain Check (nearcast) total. The selected
    // source gives the measured value by default. The old block is kept for
    // history.
    // final todayText = rainTotalLabel(
    //   units,
    //   dayRain: obs?.dayRain,
    //   precipType: obs?.precipType ?? 0,
    //   rate: rate,
    //   sawRain: widget.station.sawRainToday,
    // );
    final todayText = rainTotalLabel(
      units,
      dayRain: widget.station.rainToday,
      precipType: obs?.precipType ?? 0,
      rate: rate,
      // FB Changed (20261213): the station remembers a little rain today.
      sawRain: widget.station.sawRainToday,
    );
    // FB Changed (20261213): yesterday's total comes from the official current
    // conditions, so the tile does not need a second call for it.
    // FB Changed (20261214): the selected rain source also chooses yesterday's
    // total. The old line is kept for history.
    // final yesterday = widget.station.forecast?.current?.yesterdayRain;
    final yesterday = widget.station.rainYesterday;
    final yesterdayText = yesterday == null
        ? '—'
        : rainTotalLabel(
            units,
            dayRain: yesterday,
            precipType: 0,
            rate: 0,
            sawRain: false,
          );
    // FB Changed (20261214): the tile now puts its parts in a column, so the
    // big total, the gauge with the live condition, and the period totals do
    // not overlap in a short tile. The old Stack is kept for history.
    // return Stack(
    //   children: [
    //     if (raining)
    //       Positioned.fill(
    //         child: AnimatedBuilder(
    //           animation: _drops,
    //           builder: (context, _) => CustomPaint(
    //             painter: _RainPainter(
    //               progress: _drops.value,
    //               intensity: intensity,
    //               colour: Theme.of(context).colorScheme.primary,
    //             ),
    //           ),
    //         ),
    //       ),
    //     if (widget.showToday)
    //       Positioned(
    //         top: 0,
    //         left: 0,
    //         child: Column(
    //           mainAxisSize: MainAxisSize.min,
    //           crossAxisAlignment: CrossAxisAlignment.start,
    //           children: [
    //             Text(todayText, style: _valueStyle(context, 40)),
    //             Text('${_rainUnit(units)} today', style: _labelStyle(context)),
    //             if (widget.showNearcast)
    //               Text('Nearcast', style: _labelStyle(context)),
    //           ],
    //         ),
    //       ),
    //     Positioned.fill(
    //       child: Padding(
    //         padding: const EdgeInsets.symmetric(vertical: 6),
    //         child: Center(
    //           child: FittedBox(
    //             fit: BoxFit.scaleDown,
    //             child: Column(
    //               mainAxisSize: MainAxisSize.min,
    //               children: [
    //                 _RainGauge(
    //                   fraction:
    //                       (units.rainAmount(widget.station.rainToday ?? 0) /
    //                               _rainGaugeMax(units))
    //                           .clamp(0.0, 1.0)
    //                           .toDouble(),
    //                   colour: Theme.of(context).colorScheme.primary,
    //                   valueLabel: '$todayText today',
    //                 ),
    //                 const SizedBox(height: 2),
    //                 Text(
    //                   '${units.rainAmount(rate).toStringAsFixed(2)} '
    //                   '${_rainUnit(units)}/h',
    //                   style: _labelStyle(context),
    //                 ),
    //               ],
    //             ),
    //           ),
    //         ),
    //       ),
    //     ),
    //     Positioned(
    //       top: 0,
    //       right: 0,
    //       child: _RainConditionIcon(look: look),
    //     ),
    //     Positioned(
    //       left: 0,
    //       bottom: 0,
    //       child: Text('Yest $yesterdayText', style: _labelStyle(context)),
    //     ),
    //   ],
    // );
    final precipType = obs?.precipType ?? 0;
    // FB Changed (20261214): the current condition in words, with the rain
    // rate when rain is falling.
    final condition = rainConditionLabel(
      rate: rate,
      precipType: precipType,
      look: look,
    );
    final falling = rainIsMeasured(rate, precipType);
    final conditionText = falling
        ? '$condition · ${units.rainAmount(rate).toStringAsFixed(2)} '
              '${_rainUnit(units)}/h'
        : condition;
    // FB Changed (20261214): the month and year totals from the official
    // station statistics. A missing total says so with a dash.
    final monthText = widget.station.rainMonth == null
        ? '—'
        : units.rainLabel(widget.station.rainMonth!);
    final yearText = widget.station.rainYear == null
        ? '—'
        : units.rainLabel(widget.station.rainYear!);
    // FB Changed (20261214): the gauge starts at 2 inches, 50 mm or 5 cm and
    // grows with a wetter day, so a big storm never fills it to the top.
    final gaugeMax = _rainGaugeMax(
      units,
      todayMm: widget.station.rainToday ?? 0,
    );
    final gaugeLabels = _rainGaugeLabels(units, gaugeMax);
    return Stack(
      children: [
        if (raining)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _drops,
              builder: (context, _) => CustomPaint(
                painter: _RainPainter(
                  progress: _drops.value,
                  intensity: intensity,
                  colour: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
        // FB Changed (20261214): the status now sits at the left edge and the
        // gauge runs the full height of the tile on the right. The old column
        // is kept, commented, for history.
        /*
        // FB Changed (20261214): every part is flexible and scales down, so a
        // one row tile never overflows. The old fixed blocks are kept for
        // history.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              flex: 5,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.showToday) ...[
                          Text(
                            todayText,
                            style: _valueStyle(context, 40),
                          ),
                          Text(
                            '${_rainUnit(units)} today',
                            style: _labelStyle(context),
                          ),
                          if (widget.showNearcast)
                            Text('Nearcast', style: _labelStyle(context)),
                        ],
                      ],
                    ),
                    const SizedBox(width: 8),
                    _RainConditionIcon(look: look),
                  ],
                ),
              ),
            ),
            Flexible(
              flex: 5,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RainGauge(
                      fraction: (units.rainAmount(
                                widget.station.rainToday ?? 0,
                              ) /
                              _rainGaugeMax(units))
                          .clamp(0.0, 1.0)
                          .toDouble(),
                      colour: Theme.of(context).colorScheme.primary,
                      valueLabel: '$todayText today',
                    ),
                    const SizedBox(width: 8),
                    Text(
                      conditionText,
                      style: _labelStyle(context).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // FB Changed (20261214): the period totals share one line at the
            // bottom. "Yesterday" is written in full.
            Flexible(
              flex: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Yesterday $yesterdayText   '
                  'Month $monthText   Year $yearText',
                  maxLines: 1,
                  style: _labelStyle(context, size: 12),
                ),
              ),
            ),
          ],
        ),
        */
        // FB Changed (20261215): the condition and the sky icon moved to the
        // centre section. The condition sits at the top, centred, and the icon
        // fills the space below it. The old Row is kept, commented, for
        // history.
        /*
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // FB Changed (20261214): Expanded gives each part a tight
                  // share of the tile height, so the totals line reaches the
                  // bottom edge next to the full height gauge. Flexible left
                  // the line floating above the bottom.
                  // Flexible(
                  //   flex: 5,
                  Expanded(
                    flex: 5,
                    // FB Changed (20261215): the value fits its own share and
                    // the labels keep their own size, so a larger Value size
                    // never shrinks them. The old single FittedBox is kept,
                    // commented, for history.
                    /*
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.showToday) ...[
                            Text(
                              todayText,
                              style: _valueStyle(context, 40),
                            ),
                            Text(
                              '${_rainUnit(units)} today',
                              style: _labelStyle(context),
                            ),
                            if (widget.showNearcast)
                              Text('Nearcast', style: _labelStyle(context)),
                          ],
                        ],
                      ),
                    ),
                    */
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.showToday) ...[
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                todayText,
                                style: _valueStyle(context, 40),
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_rainUnit(units)} today',
                                  style: _labelStyle(context),
                                ),
                                if (widget.showNearcast)
                                  Text(
                                    'Nearcast',
                                    style: _labelStyle(context),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  // FB Changed (20261214): tight height, same reason as above.
                  // Flexible(
                  //   flex: 4,
                  Expanded(
                    flex: 4,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _RainConditionIcon(look: look),
                          const SizedBox(width: 6),
                          Text(
                            conditionText,
                            style: _labelStyle(context).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // FB Changed (20261214): the spacer is not needed now that
                  // the totals block fills the rest of the height. The old
                  // line is kept for history.
                  // const Spacer(),
                  Expanded(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        'Yesterday $yesterdayText   '
                        'Month $monthText   Year $yearText',
                        maxLines: 1,
                        style: _labelStyle(context, size: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // FB Changed (20261214): the gauge is wider, because it now prints
            // a scale beside the tube. The old width is kept for history.
            // width: 34,
            SizedBox(
              width: 60,
              child: _RainGauge(
                key: const ValueKey('rain-gauge'),
                fraction: (units.rainAmount(widget.station.rainToday ?? 0) /
                        gaugeMax)
                    .clamp(0.0, 1.0)
                    .toDouble(),
                colour: Theme.of(context).colorScheme.primary,
                valueLabel: '$todayText today',
                labels: gaugeLabels,
              ),
            ),
          ],
        ),
        */
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (widget.showToday) ...[
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      todayText,
                                      style: _valueStyle(context, 40),
                                    ),
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${_rainUnit(units)} today',
                                        style: _labelStyle(context),
                                      ),
                                      // FB Changed (20261223): when the Nearcast
                                      // total falls back to the live measured
                                      // total, the label says Measured to match
                                      // the source. The old lines are kept,
                                      // commented, for history.
                                      // if (widget.showNearcast)
                                      //   Text(
                                      //     'Nearcast',
                                      //     style: _labelStyle(context),
                                      //   ),
                                      if (widget.showNearcast)
                                        Text(
                                          widget.station
                                                  .nearcastRainUsesMeasuredFallback
                                              ? 'Measured'
                                              : 'Nearcast',
                                          style: _labelStyle(context),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // FB Changed (20261215): the current state is at the top of
                  // the centre section and the sky icon fills the space below
                  // it.
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            conditionText,
                            textAlign: TextAlign.center,
                            style: _labelStyle(context).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Expanded(
                          // FB Changed (20261215): SizedBox.expand gives the
                          // FittedBox the whole centre area, so the icon grows
                          // to fill it. The old Center wrapper is kept,
                          // commented, for history.
                          // child: Center(
                          //   child: FittedBox(
                          child: SizedBox.expand(
                            // FB Changed (20261215): the area has a key, so the
                            // rain tile test can check the space the icon
                            // fills.
                            key: const ValueKey('rain-condition-area'),
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: _RainConditionIcon(
                                key: const ValueKey('rain-condition-icon'),
                                look: look,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 60,
                    child: _RainGauge(
                      key: const ValueKey('rain-gauge'),
                      fraction:
                          (units.rainAmount(widget.station.rainToday ?? 0) /
                                  gaugeMax)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                      colour: Theme.of(context).colorScheme.primary,
                      valueLabel: '$todayText today',
                      labels: gaugeLabels,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            // FB Changed (20261215): the period totals keep the full width at
            // the bottom, under the centre section.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Yesterday $yesterdayText   '
                'Month $monthText   Year $yearText',
                maxLines: 1,
                style: _labelStyle(context, size: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _rainUnit(Units units) {
  switch (units.rain) {
    case RainUnit.inch:
      return 'in';
    case RainUnit.mm:
      return 'mm';
    case RainUnit.cm:
      return 'cm';
  }
}

// FB Changed (20261213): the rainfall limit below which the National Weather
// Service calls the day a trace, as 0.01 inch in millimetres. The old public
// name is kept for history.
// const double rainTraceLimitMm = 0.254;
const double _rainTraceLimitMm = 0.254;

/// FB Changed (20261213): the words for today's rain total. A day below the
/// measurable limit says Trace. A day at zero says Trace while rain falls, or
/// after a little fell earlier today. A dry day says 0.00. Public so the table
/// test can read it.
String rainTotalLabel(
  Units units, {
  required double? dayRain,
  required int precipType,
  required double rate,
  // FB Changed (20261213): a little rain earlier today keeps the Trace word
  // after the rain stops.
  required bool sawRain,
}) {
  // FB Changed (20261214): an unknown measured total is not a dry day. The
  // old line said 0.00 for a value that was never measured.
  // if (dayRain == null) {
  //   return units.rainLabel(0);
  // }
  if (dayRain == null) {
    return '—';
  }
  final fellToday = dayRain > 0;
  // FB Changed (20261213): the shared test replaces the old line.
  // final fallingNow = rate > 0.02 || precipType != 0;
  final fallingNow = rainIsMeasured(rate, precipType);
  if (fellToday && dayRain < _rainTraceLimitMm) {
    return 'Trace';
  }
  if (!fellToday && (fallingNow || sawRain)) {
    return 'Trace';
  }
  return units.rainLabel(dayRain);
}

class _RainPainter extends CustomPainter {
  _RainPainter({
    required this.progress,
    required this.intensity,
    required this.colour,
  });

  final double progress;
  final double intensity;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final count = (8 + intensity * 26).round();
    final paint = Paint()
      ..color = colour.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final offset = random.nextDouble();
      final y = ((offset + progress) % 1.0) * size.height;
      canvas.drawLine(Offset(x, y), Offset(x - 1.5, y + 7), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.intensity != intensity;
}

// FB Changed (20261213): rain tile sky icon, gauge and their helpers. No new
// network call is made; the look uses the live rate and the loaded forecast.
// The old private enum is kept as a record.
// enum _RainLook { clearDay, clearNight, cloudyDay, cloudyNight, rain }
// FB Changed (20261213): snow now has its own look. Public so the table test
// can check every state without building a widget.
enum RainLook { clearDay, clearNight, cloudyDay, cloudyNight, rain, snow }

// FB Changed (20261213): a possible-rain or possible-snow forecast is not
// measured rain. Only the live rate, the precipitation type, or an actual
// rainy/snowy forecast icon can show drops or flakes.
// _RainLook _rainLook(AppController controller, Observation? obs, double rate) {
//   final icon = controller.forecast?.current?.icon ?? '';
//   final night = _isNight(controller);
//   final raining =
//       rate > 0.02 ||
//       (obs?.precipType ?? 0) != 0 ||
//       icon.contains('rain') ||
//       icon.contains('snow');
//   if (raining) {
//     return _RainLook.rain;
//   }
//   final cloudy = icon.contains('cloudy') || icon.contains('partly');
//   if (cloudy) {
//     return night ? _RainLook.cloudyNight : _RainLook.cloudyDay;
//   }
//   return night ? _RainLook.clearNight : _RainLook.clearDay;
// }
// FB Changed (20261213): one test for "the station measures precipitation
// now". The icon, the drops and the Trace word all call it, so they cannot
// disagree.
bool rainIsMeasured(double rate, int precipType) =>
    rate > 0.02 || precipType != 0;

/// FB Changed (20261214): the current rain condition in words. Rain uses the
/// National Weather Service rate bands, so "Light rain" is a measured fact,
/// not a guess. Snow and hail are named from the station and the sky.
String rainConditionLabel({
  required double rate,
  required int precipType,
  required RainLook look,
}) {
  if (look == RainLook.snow) {
    return 'Snow';
  }
  if (precipType == 2 || precipType == 3) {
    return 'Hail';
  }
  if (!rainIsMeasured(rate, precipType)) {
    return 'No rain';
  }
  // Light: under 2.5 mm/h. Moderate: 2.5 to 7.6 mm/h. Heavy: above 7.6 mm/h.
  if (rate < 2.5) {
    return 'Light rain';
  }
  if (rate <= 7.6) {
    return 'Moderate rain';
  }
  return 'Heavy rain';
}

RainLook rainLookFor({
  required bool night,
  required double rate,
  required int precipType,
  required String icon,
  // FB Changed (20261213): daily cloud cover helps when the icon is missing.
  double cloudCover = 0,
}) {
  final possible = icon.contains('possibly');
  // FB Changed (20261213): the shared test replaces the old line, which is
  // kept for history.
  // final measured = rate > 0.02 || precipType != 0;
  final measured = rainIsMeasured(rate, precipType);
  final snowIcon = icon.contains('snow');
  if (snowIcon && (measured || !possible)) {
    return RainLook.snow;
  }
  if (measured) {
    return RainLook.rain;
  }
  // FB Changed (20261213): the forecast icon alone no longer shows rain. The
  // tile said rain while the station measured none and the drops stopped, so
  // the two disagreed. The old lines are kept for history.
  // final actualRain =
  //     !possible && (icon.contains('rain') || icon.contains('thunder'));
  // final actualRain =
  //     !possible &&
  //     rate > 0 &&
  //     (icon.contains('rain') || icon.contains('thunder'));
  // if (actualRain) {
  //   return RainLook.rain;
  // }
  final cloudy =
      icon.contains('cloudy') ||
      icon.contains('partly') ||
      // FB Changed (20261213): a forecast that says rain but measures none is
      // a cloudy sky, not a clear one.
      (!possible && (icon.contains('rain') || icon.contains('thunder'))) ||
      possible ||
      snowIcon ||
      // FB Changed (20261213): a mostly covered sky is cloudy even if the
      // icon is missing.
      (icon.isEmpty && cloudCover >= 60);
  if (cloudy) {
    return night ? RainLook.cloudyNight : RainLook.cloudyDay;
  }
  return night ? RainLook.clearNight : RainLook.clearDay;
}

// FB Changed (20261213): spoken names for the six sky states.
String _rainLookLabel(RainLook look) {
  switch (look) {
    case RainLook.clearDay:
      return 'Clear day';
    case RainLook.clearNight:
      return 'Clear night';
    case RainLook.cloudyDay:
      return 'Cloudy day';
    case RainLook.cloudyNight:
      return 'Cloudy night';
    case RainLook.rain:
      return 'Rain';
    case RainLook.snow:
      return 'Snow';
  }
}

// FB Changed (20261226): a bound rain tile passes its own station forecast.
// The old call with one argument still works.
bool _isNight(AppController controller, [Forecast? stationForecast]) {
  final point = controller.stationPoint;
  final now = DateTime.now();
  if (point != null) {
    final times = Solar.times(now, point.latitude, point.longitude);
    // FB Changed (20261213): prefer the official daily sun times when loaded.
    // FB Changed (20261226): the bound station forecast comes first. The old
    // line is kept, commented, for history.
    // final day = controller.forecast?.days.isNotEmpty == true
    //     ? controller.forecast!.days.first
    //     : null;
    final sourceForecast = stationForecast ?? controller.forecast;
    final day = sourceForecast?.days.isNotEmpty == true
        ? sourceForecast!.days.first
        : null;
    final sunrise = day?.sunrise ?? times.sunrise;
    final sunset = day?.sunset ?? times.sunset;
    if (sunrise == null && times.polarDay) {
      return false;
    }
    if (sunrise == null && times.polarNight) {
      return true;
    }
    if (sunrise != null && sunset != null) {
      final utc = now.toUtc();
      return utc.isBefore(sunrise) || utc.isAfter(sunset);
    }
  }
  return now.hour < 6 || now.hour >= 20;
}

// FB Changed (20261214): the gauge starts at 2 inches, 50 mm or 5 cm, and
// grows with a wetter day. The old fixed maximum is kept for history.
// double _rainGaugeMax(Units units) {
//   switch (units.rain) {
//     case RainUnit.inch:
//       return 2.5;
//     case RainUnit.mm:
//       return 50;
//     case RainUnit.cm:
//       return 5;
//   }
// }
double _rainGaugeMax(Units units, {double todayMm = 0}) {
  final base = switch (units.rain) {
    RainUnit.inch => 2.0,
    RainUnit.mm => 50.0,
    RainUnit.cm => 5.0,
  };
  final value = units.rainAmount(todayMm);
  if (value <= base) {
    return base;
  }
  final step = switch (units.rain) {
    RainUnit.inch => 0.5,
    RainUnit.mm => 10.0,
    RainUnit.cm => 0.5,
  };
  return (value / step).ceil() * step;
}

/// FB Changed (20261214): five scale labels from the bottom to the top of the
/// tube, in the tile's rain unit.
List<String> _rainGaugeLabels(Units units, double max) {
  final labels = <String>[];
  for (var i = 0; i <= 4; i++) {
    final value = max * i / 4;
    labels.add(
      (value - value.roundToDouble()).abs() < 0.05
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(1),
    );
  }
  return labels;
}

class _RainGauge extends StatelessWidget {
  const _RainGauge({
    super.key,
    required this.fraction,
    required this.colour,
    required this.valueLabel,
    // FB Changed (20261214): the number scale from the bottom to the top.
    this.labels = const <String>[],
  });

  final double fraction;
  final Color colour;
  final String valueLabel;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Rain gauge',
      // FB Changed (20261213): the total is spoken, not just the word gauge.
      value: valueLabel,
      // FB Changed (20261213): a wider tube with a clear outline is readable
      // in the owner's 2x2 rain tile. The old size was 22 by 56.
      // width: 22,
      // height: 56,
      // FB Changed (20261214): the gauge fills the space its parent gives it,
      // so the rain tile can run it from the top edge to the bottom edge. The
      // old fixed box is kept for history.
      // child: SizedBox(
      //   width: 30,
      //   height: 66,
      //   child: CustomPaint(
      //     painter: _RainGaugePainter(fraction: fraction, colour: colour),
      //   ),
      // ),
      child: CustomPaint(
        painter: _RainGaugePainter(
          fraction: fraction,
          colour: colour,
          labels: labels,
          // FB Changed (20261215): the scale numbers follow the text size.
          labelScale: _TileTextScale.of(context),
        ),
      ),
    );
  }
}

class _RainGaugePainter extends CustomPainter {
  _RainGaugePainter({
    required this.fraction,
    required this.colour,
    // FB Changed (20261214): five scale labels, bottom to top.
    this.labels = const <String>[],
    // FB Changed (20261215): the scale numbers follow the tile text size.
    this.labelScale = 1.0,
  });

  final double fraction;
  final Color colour;
  final List<String> labels;
  final double labelScale;

  @override
  void paint(Canvas canvas, Size size) {
    // FB Changed (20261214): a very small box gets no tube instead of a
    // rectangle with a negative height.
    if (size.width < 10 || size.height < 10) {
      return;
    }
    // FB Changed (20261214): a straight tube with a flat top and a flat
    // bottom, like a real rain gauge. The old rounded tube is kept for
    // history.
    // final body = Rect.fromLTWH(4, 2, size.width - 8, size.height - 4);
    // final radius = Radius.circular(body.width / 2);
    // canvas.drawRRect(RRect.fromRectAndRadius(body, radius), track);
    // canvas.drawRRect(
    //   RRect.fromRectAndRadius(body, radius),
    //   Paint()
    //     ..style = PaintingStyle.stroke
    //     ..strokeWidth = 1
    //     ..color = colour.withValues(alpha: 0.55),
    // );
    // canvas.drawRRect(
    //   RRect.fromRectAndRadius(fill, radius),
    //   Paint()..color = colour,
    // );
    // FB Changed (20261215): the label strip grows with the text size, up to
    // what the box can hold.
    final labelWidth = labels.isEmpty
        ? 0.0
        : math.min(24.0 * labelScale, size.width * 0.42);
    final tubeWidth = math.max(10.0, size.width - labelWidth - 6);
    final body = Rect.fromLTWH(3, 2, tubeWidth, size.height - 4);
    final track = Paint()..color = colour.withValues(alpha: 0.22);
    canvas.drawRect(body, track);
    canvas.drawRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colour.withValues(alpha: 0.55),
    );
    final height = body.height * fraction.clamp(0.0, 1.0);
    if (height > 0) {
      canvas.drawRect(
        Rect.fromLTWH(body.left, body.bottom - height, body.width, height),
        Paint()..color = colour,
      );
    }
    final tick = Paint()
      ..color = colour.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    final style = TextStyle(
      // FB Changed (20261215): the number size follows the text size.
      fontSize: math.min(6.5 * labelScale, labelWidth * 0.42),
      color: colour.withValues(alpha: 0.8),
    );
    for (var i = 0; i <= 4; i++) {
      final y = body.bottom - body.height * i / 4;
      canvas.drawLine(
        Offset(body.right + 1, y),
        Offset(body.right + 3, y),
        tick,
      );
      if (labels.length == 5) {
        final painter = TextPainter(
          text: TextSpan(text: labels[i], style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: labelWidth);
        final top = (y - painter.height / 2)
            .clamp(0.0, size.height - painter.height)
            .toDouble();
        painter.paint(canvas, Offset(body.right + 4, top));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RainGaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.colour != colour ||
      // FB Changed (20261215): repaint when the text size changes.
      oldDelegate.labelScale != labelScale ||
      oldDelegate.labels.join('|') != labels.join('|');
}

// FB Changed (20261228): true when the sky icon needs motion frames. A clear
// day is just the sun, so it stays still and needs no animation timer. This
// helper is new.
bool rainLookAnimates(RainLook look) => look != RainLook.clearDay;

class _RainConditionIcon extends StatefulWidget {
  // FB Changed (20261215): the icon takes a key, so the rain tile test can
  // find it in the centre section. The old constructor is kept, commented,
  // for history.
  // const _RainConditionIcon({required this.look});
  const _RainConditionIcon({super.key, required this.look});

  final RainLook look;

  @override
  State<_RainConditionIcon> createState() => _RainConditionIconState();
}

class _RainConditionIconState extends State<_RainConditionIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  // FB Changed (20261228): the old field started the animation for every look.
  // The new init starts it only when the look has moving parts. The old field
  // lines are kept, commented, for history.
  // late final AnimationController _motion = AnimationController(
  //   vsync: this,
  //   duration: const Duration(milliseconds: 3200),
  // )..repeat();
  @override
  void initState() {
    super.initState();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _RainConditionIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    // FB Changed (20261228): a weather change starts or stops the motion.
    if (oldWidget.look != widget.look) {
      _syncMotion();
    }
  }

  // FB Changed (20261228): starts the motion for an animated look and stops
  // it at frame zero for a clear day. This method is new.
  void _syncMotion() {
    if (rainLookAnimates(widget.look)) {
      _motion.repeat();
    } else {
      _motion.stop();
      _motion.value = 0;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = !rainLookAnimates(widget.look);
    // FB Changed (20261228): a clear day builds one still painter with no
    // ticker listener. The old builder is kept, commented, for history.
    // child: AnimatedBuilder(
    //   animation: _motion,
    //   builder: (context, _) => CustomPaint(
    //     painter: _WeatherIconPainter(
    //       look: widget.look,
    //       progress: _motion.value,
    //     ),
    //   ),
    // ),
    final icon = still
        ? CustomPaint(
            painter: _WeatherIconPainter(look: widget.look, progress: 0),
          )
        : AnimatedBuilder(
            animation: _motion,
            builder: (context, _) => CustomPaint(
              painter: _WeatherIconPainter(
                look: widget.look,
                progress: _motion.value,
              ),
            ),
          );
    return Semantics(
      label: 'Sky condition',
      // FB Changed (20261213): speak the actual sky, not a generic label.
      value: _rainLookLabel(widget.look),
      child: SizedBox(
        width: 46,
        height: 46,
        child: icon,
      ),
    );
  }
}

class _WeatherIconPainter extends CustomPainter {
  _WeatherIconPainter({required this.look, required this.progress});

  final RainLook look;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final drift = math.sin(progress * 2 * math.pi) * 1.5;
    switch (look) {
      case RainLook.clearDay:
        // FB Changed (20261228): the sun-only icon passes frame zero, so the
        // rays stay at one angle. The old line is kept, commented, for history.
        // _sun(canvas, Offset(w / 2, h / 2), w * 0.32);
        _sun(canvas, Offset(w / 2, h / 2), w * 0.32, rotation: 0);
        break;
      case RainLook.clearNight:
        _moon(canvas, Offset(w / 2, h / 2), w * 0.3);
        _stars(canvas, w, h);
        break;
      case RainLook.cloudyDay:
        // FB Changed (20261228): the sun rays stay fixed while the cloud
        // drifts. The old line is kept, commented, for history.
        // _sun(canvas, Offset(w * 0.34, h * 0.35), w * 0.24);
        _sun(canvas, Offset(w * 0.34, h * 0.35), w * 0.24, rotation: 0);
        _cloud(
          canvas,
          Offset(w * 0.55 + drift, h * 0.64),
          w * 0.72,
          const Color(0xFFE3EDF7),
        );
        break;
      case RainLook.cloudyNight:
        _moon(canvas, Offset(w * 0.32, h * 0.34), w * 0.2);
        _cloud(
          canvas,
          Offset(w * 0.55 + drift, h * 0.64),
          w * 0.72,
          const Color(0xFFE3EDF7),
        );
        _stars(canvas, w, h);
        break;
      case RainLook.rain:
        _cloud(
          canvas,
          Offset(w * 0.5 + drift, h * 0.38),
          w * 0.78,
          const Color(0xFFB9CBDD),
        );
        final drop = Paint()
          ..color = const Color(0xFF7EC8FF)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 3; i++) {
          final phase = (progress + i / 3) % 1.0;
          final x = w * (0.34 + 0.16 * i);
          final y = h * 0.62 + phase * h * 0.28;
          canvas.drawLine(Offset(x, y), Offset(x - 1.5, y + 4.5), drop);
        }
        break;
      case RainLook.snow:
        _cloud(
          canvas,
          Offset(w * 0.5 + drift, h * 0.38),
          w * 0.78,
          const Color(0xFFD7E6F2),
        );
        // FB Changed (20261213): snow shows slow flakes, not rain drops.
        final flake = Paint()..color = Colors.white.withValues(alpha: 0.9);
        for (var i = 0; i < 3; i++) {
          final phase = (progress + i / 3) % 1.0;
          final x = w * (0.34 + 0.16 * i);
          final y = h * 0.62 + phase * h * 0.28;
          canvas.drawCircle(Offset(x, y), 1.6, flake);
        }
        break;
    }
  }

  // FB Changed (20261228): the sun takes a fixed ray rotation. The old method
  // spun the rays with progress, which made the sun look like a gear. The old
  // signature and rotation lines are kept, commented, for history.
  // void _sun(Canvas canvas, Offset centre, double radius) {
  void _sun(
    Canvas canvas,
    Offset centre,
    double radius, {
    double rotation = 0,
  }) {
    final ray = Paint()
      ..color = const Color(0xFFFFC857)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    // final rotation = progress * 2 * math.pi;
    for (var i = 0; i < 8; i++) {
      final angle = rotation + i * math.pi / 4;
      final start =
          centre + Offset(math.cos(angle), math.sin(angle)) * (radius * 1.05);
      final end =
          centre + Offset(math.cos(angle), math.sin(angle)) * (radius * 1.38);
      canvas.drawLine(start, end, ray);
    }
    canvas.drawCircle(centre, radius, Paint()..color = const Color(0xFFFFC857));
  }

  void _moon(Canvas canvas, Offset centre, double radius) {
    final disc = Path()
      ..addOval(Rect.fromCircle(center: centre, radius: radius));
    final cut = Path()
      ..addOval(
        Rect.fromCircle(
          center: centre.translate(radius * 0.42, -radius * 0.12),
          radius: radius * 0.92,
        ),
      );
    canvas.drawPath(
      Path.combine(PathOperation.difference, disc, cut),
      Paint()..color = const Color(0xFFEAF4FF),
    );
  }

  void _cloud(Canvas canvas, Offset centre, double width, Color colour) {
    final paint = Paint()..color = colour;
    canvas.drawCircle(
      centre.translate(-width * 0.22, -width * 0.12),
      width * 0.2,
      paint,
    );
    canvas.drawCircle(
      centre.translate(width * 0.02, -width * 0.22),
      width * 0.27,
      paint,
    );
    canvas.drawCircle(
      centre.translate(width * 0.26, -width * 0.08),
      width * 0.18,
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: centre.translate(0, width * 0.08),
          width: width,
          height: width * 0.34,
        ),
        Radius.circular(width * 0.16),
      ),
      paint,
    );
  }

  void _stars(Canvas canvas, double width, double height) {
    final alpha = 0.35 + 0.35 * ((math.sin(progress * 2 * math.pi) + 1) / 2);
    final paint = Paint()..color = Colors.white.withValues(alpha: alpha);
    canvas.drawCircle(Offset(width * 0.78, height * 0.2), 1.1, paint);
    canvas.drawCircle(Offset(width * 0.86, height * 0.42), 0.8, paint);
    canvas.drawCircle(Offset(width * 0.7, height * 0.08), 0.7, paint);
  }

  @override
  bool shouldRepaint(covariant _WeatherIconPainter oldDelegate) =>
      oldDelegate.look != look || oldDelegate.progress != progress;
}

class _LightningTile extends StatefulWidget {
  const _LightningTile({
    required this.controller,
    required this.station,
  });

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;

  @override
  State<_LightningTile> createState() => _LightningTileState();
}

class _LightningTileState extends State<_LightningTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  DateTime? _seen;

  // FB Changed (20261215): remember a strike that is already present when the
  // tile first appears, so it does not flash again on the next rebuild.
  @override
  void initState() {
    super.initState();
    _seen = widget.station.lastStrike?.time;
  }

  @override
  void didUpdateWidget(covariant _LightningTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final strike = widget.station.lastStrike;
    if (strike != null && strike.time != _seen) {
      _seen = strike.time;
      _flash.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  // FB Changed (20261214): the old build showed only the station interval
  // count under the words "strikes today", which was not a daily total, and
  // the last distance. It is kept for history.
  // @override
  // Widget build(BuildContext context) {
  //   final obs = widget.station.observation;
  //   return AnimatedBuilder(
  //     animation: _flash,
  //     builder: (context, _) {
  //       final glow = (1 - _flash.value) * 0.5;
  //       return Container(
  //         decoration: BoxDecoration(
  //           color: glow > 0
  //               ? const Color(0xFFFFF3C4).withValues(alpha: glow * 0.25)
  //               : null,
  //           borderRadius: BorderRadius.circular(6),
  //         ),
  //         child: Column(
  //           crossAxisAlignment: CrossAxisAlignment.start,
  //           mainAxisAlignment: MainAxisAlignment.center,
  //           children: [
  //             Text(
  //               '${obs?.strikeCount ?? 0}',
  //               style: _valueStyle(
  //                 context,
  //                 40,
  //                 color: glow > 0 ? const Color(0xFFFFE082) : null,
  //               ),
  //             ),
  //             Text('strikes today', style: _labelStyle(context)),
  //             Text(
  //               obs == null || obs.strikeDistance <= 0
  //                   ? 'No strike data'
  //                   : 'Last ${obs.strikeDistance.toStringAsFixed(1)} km',
  //               style: _labelStyle(context),
  //             ),
  //           ],
  //         ),
  //       );
  //     },
  //   );
  // }

  // FB Changed (20261214): the official counts for today, the last hour, the
  // last three hours, this month and this year, plus the strike frequency for
  // each period and the time and distance of the last strike.
  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    // FB Changed (20261226): the lightning tile reads its own runtime.
    final station = widget.station;
    // FB Changed (20261226): TileBuilder shows the needs-a-station message when
    // the tile has no station runtime, so the bound tile only checks its data.
    // The old check is kept, commented, for history.
    // if (_stationMissing(controller)) {
    //   return const _Empty(message: _needsTempestStationMessage);
    // }
    final now = DateTime.now();
    final today = station.lightningToday;
    final last1 = station.strikesLastHour;
    final last3 = station.strikesLastThreeHours;
    final month = station.lightningMonth;
    final year = station.lightningYear;
    final monthDays = now.day < 1 ? 1 : now.day;
    final yearDays =
        DateTime(now.year, now.month, now.day)
            .difference(DateTime(now.year, 1, 1))
            .inDays +
        1;
    final lastTime = station.lastLightningTime;
    final lastKm = station.lastLightningDistance;
    final statsKnown = today != null || month != null || year != null;
    // FB Changed (20261214): a stats object from an older period shows a stale
    // note, not yesterday's total as today's count.
    final statsMessage = statsKnown
        ? (station.lightningStatsMessage != null
              ? 'Strike stats are stale'
              : null)
        : station.lightningStats != null
        ? 'Strike stats are stale'
        : station.lightningStatsMessage != null
        ? 'Strike stats unavailable'
        : 'Strike stats loading';
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, _) {
        // FB Changed (20261215): the glow is zero when no strike is
        // animating. The old line kept a pale background all the time, so the
        // tile did not match the others. The old line is kept, commented, for
        // history.
        // final glow = (1 - _flash.value) * 0.5;
        final glow = _flash.isAnimating ? (1 - _flash.value) * 0.5 : 0.0;
        // FB Changed (20261215): the bolt icon pulses when a strike is
        // detected.
        final pulse = _flash.isAnimating
            ? math.sin(_flash.value * math.pi)
            : 0.0;
        return Container(
          // FB Changed (20261215): the flash container has a key, so the
          // lightning tile test can check its background.
          key: const ValueKey('lightning-flash'),
          decoration: BoxDecoration(
            color: glow > 0
                ? const Color(0xFFFFF3C4).withValues(alpha: glow * 0.25)
                : null,
            borderRadius: BorderRadius.circular(6),
          ),
          // FB Changed (20261215): the bolt icon sits at the right and the
          // text keeps the left. The old direct FittedBox child is kept,
          // commented, for history.
          // child: FittedBox(
          // FB Changed (20261215): LayoutBuilder gives the row the content
          // width, so the icon width can shrink on a narrow tile. The old Row
          // is kept, commented, for history.
          // child: Row(
          child: LayoutBuilder(
            builder: (context, iconBox) {
              // FB Changed (20261215): the icon width shrinks on a narrow
              // tile, so a one-column lightning tile never overflows. The
              // old fixed width is kept, commented, for history.
              // final iconWidth = 84.0;
              final iconWidth = math
                  .max(0.0, math.min(84.0, iconBox.maxWidth * 0.42))
                  .toDouble();
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      today == null ? '—' : '$today',
                      style: _valueStyle(
                        context,
                        40,
                        color: glow > 0 ? const Color(0xFFFFE082) : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text('strikes today', style: _labelStyle(context)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Last 1h ${_lightningCount(last1)} '
                  '(${_lightningRate(last1, 1)}/h)   '
                  'Last 3h ${_lightningCount(last3)} '
                  '(${_lightningRate(last3, 3)}/h)',
                  style: _labelStyle(context, size: 12),
                ),
                Text(
                  'Month ${_lightningCount(month)} '
                  '(${_lightningRate(month, monthDays)}/d)   '
                  'Year ${_lightningCount(year)} '
                  '(${_lightningRate(year, yearDays)}/d)',
                  style: _labelStyle(context, size: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  _lightningLastLine(
                    lastTime,
                    lastKm,
                    controller.profile.hour12,
                  ),
                  style: _labelStyle(context, size: 12).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                // FB Changed (20261214): say when the stats are loading or
                // out of date, so old month and year totals never look fresh.
                if (statsMessage != null)
                  Text(
                    statsMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _labelStyle(context, size: 10.5),
                  ),
              ],
            ),
          ),
              ),
              const SizedBox(width: 8),
              // FB Changed (20261215): the old Material bolt is kept,
              // commented, for history. The new drawn bolt is bigger, has a
              // glow and adds forked strokes during a strike.
              /*
              // FB Changed (20261215): a lightning bolt shows the tile at a
              // glance. It grows and brightens when a strike is detected.
              SizedBox(
                width: 52,
                child: Center(
                  child: Transform.scale(
                    // FB Changed (20261215): the pulse transform has a key, so
                    // the lightning tile test can check the scale.
                    key: const ValueKey('lightning-bolt-pulse'),
                    scale: 1.0 + 0.18 * pulse,
                    child: Icon(
                      Icons.bolt,
                      key: const ValueKey('lightning-icon'),
                      size: 44,
                      // FB Changed (20261215): the bolt is warm gold so it
                      // reads as lightning when no strike is active. The old
                      // primary colour is kept, commented, for history.
                      // color: Color.lerp(
                      //   Theme.of(context).colorScheme.primary.withValues(
                      //     alpha: 0.55,
                      //   ),
                      //   const Color(0xFFFFE082),
                      //   pulse,
                      // ),
                      color: Color.lerp(
                        const Color(0xFFFFD166).withValues(alpha: 0.7),
                        const Color(0xFFFFE082),
                        pulse,
                      ),
                    ),
                  ),
                ),
              ),
              */
              SizedBox(
                // FB Changed (20261215): the width comes from the row width,
                // so a narrow tile shrinks the icon. The old fixed 84 is kept,
                // commented, for history.
                // width: 84,
                width: iconWidth,
                // FB Changed (20261215): the clip now wraps the full icon area,
                // so the whole bolt grows on a normal tile and only short
                // tiles clip. The old Center and ClipRect lines are kept,
                // commented, for history.
                // child: Center(
                //   // FB Changed (20261215): ClipRect keeps the pulse inside
                //   // the fitted icon box on a short tile. The old direct
                //   // child is kept, commented, for history.
                //   // child: Transform.scale(
                //   child: ClipRect(
                //     child: Transform.scale(
                child: ClipRect(
                  // FB Changed (20261215): the area key lets the lightning tile
                  // test check that the clip covers the full icon area.
                  key: const ValueKey('lightning-icon-area'),
                  child: Center(
                    // FB Changed (20261215): the clip moved to the full icon
                    // area above. The old ClipRect line is kept, commented, for
                    // history.
                    // child: ClipRect(
                    //   child: Transform.scale(
                    child: Transform.scale(
                    // FB Changed (20261215): the pulse transform has a key, so
                    // the lightning tile test can check the scale.
                    key: const ValueKey('lightning-bolt-pulse'),
                    scale: 1.0 + 0.14 * pulse,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: 72,
                        height: 112,
                        child: CustomPaint(
                          key: const ValueKey('lightning-icon'),
                          painter: _LightningBoltPainter(
                            progress: _flash.value,
                            animating: _flash.isAnimating,
                          ),
                        ),
                      ),
                    ),
                    ),
                  ),
                ),
              ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

// FB Changed (20261215): a drawn lightning bolt with a glow, a white-hot core
// and three forked strokes that flicker during a strike.
class _LightningBoltPainter extends CustomPainter {
  _LightningBoltPainter({required this.progress, required this.animating});

  final double progress;
  final bool animating;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    final w = size.width;
    final h = size.height;
    // The main bolt runs from the top to the bottom in sharp steps.
    final main = Path()
      ..moveTo(w * 0.58, h * 0.02)
      ..lineTo(w * 0.40, h * 0.34)
      ..lineTo(w * 0.62, h * 0.31)
      ..lineTo(w * 0.36, h * 0.64)
      ..lineTo(w * 0.55, h * 0.60)
      ..lineTo(w * 0.31, h * 0.98);
    // Three forks branch off the main bolt and show during a strike.
    final left = Path()
      ..moveTo(w * 0.40, h * 0.34)
      ..lineTo(w * 0.22, h * 0.47)
      ..lineTo(w * 0.31, h * 0.50)
      ..lineTo(w * 0.12, h * 0.70);
    final right = Path()
      ..moveTo(w * 0.62, h * 0.31)
      ..lineTo(w * 0.83, h * 0.43)
      ..lineTo(w * 0.72, h * 0.47)
      ..lineTo(w * 0.92, h * 0.63);
    final lower = Path()
      ..moveTo(w * 0.36, h * 0.64)
      ..lineTo(w * 0.20, h * 0.78)
      ..lineTo(w * 0.27, h * 0.81);
    final t = progress.isFinite
        ? progress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final strike = animating ? math.sin(t * math.pi) : 0.0;
    final forks = lightningForkAlphas(progress);
    // The main bolt is always visible. It turns white hot during a strike.
    final idleColour = const Color(0xFFFFD166).withValues(alpha: 0.72);
    final hotColour = const Color(0xFFFFF7D6);
    final coreColour = Color.lerp(idleColour, hotColour, strike) ?? hotColour;
    // A soft gold halo sits behind the core.
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w * 0.11
      ..color = const Color(0xFFFFC857).withValues(alpha: 0.16 + 0.22 * strike);
    canvas.drawPath(main, halo);
    final core = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w * 0.045
      ..color = coreColour;
    canvas.drawPath(main, core);
    // During a strike, extra strokes flicker at different times, so the bolt
    // reads as a real multi-stroke flash.
    void branch(Path path, double alpha, double width) {
      if (alpha <= 0.0) {
        return;
      }
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = w * width * 2.2
        ..color = const Color(0xFFFFC857).withValues(alpha: 0.22 * alpha);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = w * width
        ..color = const Color(0xFFFFF7D6).withValues(alpha: 0.92 * alpha);
      canvas.drawPath(path, glow);
      canvas.drawPath(path, line);
    }

    branch(left, forks[0], 0.028);
    branch(right, forks[1], 0.026);
    branch(lower, forks[2], 0.024);
  }

  @override
  bool shouldRepaint(covariant _LightningBoltPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.animating != animating;
}

// FB Changed (20261214): a count with an em dash when the feed has no value.
String _lightningCount(int? value) => value == null ? '—' : '$value';

// FB Changed (20261214): strikes per hour for 1h and 3h, and per day for the
// month and year. The period is never zero.
String _lightningRate(int? count, int span) {
  if (count == null) {
    return '—';
  }
  final divisor = span < 1 ? 1 : span;
  return (count / divisor).toStringAsFixed(1);
}

// FB Changed (20261214): the last strike time and distance. A short date is
// used when the strike was before today.
String _lightningLastLine(
  DateTime? time,
  double? distance,
  bool hour12,
) {
  final when = time == null
      ? '—'
      : DateUtils.isSameDay(time.toLocal(), DateTime.now())
      ? clock(time, hour12: hour12)
      : '${dayMonth(time)} ${clock(time, hour12: hour12)}';
  final km = distance == null
      ? '—'
      : distance <= 0
      ? '<1 km'
      : '${distance.toStringAsFixed(0)} km';
  return 'Last $when · $km';
}

class _PressureTile extends StatelessWidget {
  const _PressureTile({
    required this.controller,
    // FB Changed (20261226): the station runtime for this tile.
    required this.station,
    // FB Changed (20261214): the tile can show its own pressure unit.
    required this.units,
    required this.style,
  });

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;
  final Units units;
  final String style;

  @override
  Widget build(BuildContext context) {
    final obs = station.observation;
    if (obs == null) {
      // FB Changed (20261222): with no Tempest station set the tile says it
      // needs one, instead of the waiting text. The old line is kept,
      // commented, for history.
      // return const _Empty(message: 'No pressure yet');
      return _Empty(
        // FB Changed (20261226): the bound tile shows its waiting text.
        // message: _stationWaitingText(controller, 'No pressure yet'),
        message: 'No pressure yet',
      );
    }
    final history = station.pressureHistory;
    // FB Changed (20261213): old block kept for history. It only showed a
    // signed rate and never named the tendency. The new helper uses the
    // sample nearest to three hours ago, not the oldest buffered sample.
    // double? trend;
    // if (history.length > 2) {
    //   final first = history.first.value;
    //   final last = history.last.value;
    //   final hours =
    //       history.last.time.difference(history.first.time).inMinutes / 60.0;
    //   if (hours > 0.2) {
    //     trend = (last - first) / hours * 3;
    //   }
    // }
    // FB Changed (20261214): a one hour trend sits beside the three hour
    // trend. Both use the same samples and the tile's unit.
    final samples = history
        .map((point) => PressureSample(point.time, point.value))
        .toList(growable: false);
    final trend = pressureTrendFor(samples);
    // FB Changed (20261214): the one hour row reports a one hour change, with
    // a tighter steady band than the three hour row.
    final trend1 = pressureTrendFor(
      samples,
      window: const Duration(hours: 1),
      steadyBand: 0.2,
      per: const Duration(hours: 1),
    );
    // FB Changed (20261214): the old colour and rate strings are not used by
    // the picture side any more; the trend lines below build their own.
    // final trendColour = switch (trend?.tendency) {
    //   PressureTendency.rising => const Color(0xFF8BE28B),
    //   PressureTendency.falling => const Color(0xFFFFB347),
    //   _ => Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
    // };
    // // FB Changed (20261214): the three hour rate is a pressure difference, so
    // // it follows the tile's unit instead of always saying hPa.
    // final rateText = trend == null
    //     ? ''
    //     : '${trend.changePer3h >= 0 ? '+' : '-'}'
    //           '${units.pressure(trend.changePer3h.abs()).toStringAsFixed(units.pressureDigits)} '
    //           '${units.pressureSuffix} / 3h';
    final gauge = style == 'gauge';
    // FB Changed (20261214): the trend words and the rate moved above the
    // gauge or line, so the right side reads trend, rate, picture. The old row
    // is kept, commented, for history.
    /*
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  units.pressure(obs.pressure).toStringAsFixed(
                    units.pressureDigits,
                  ),
                  style: _valueStyle(context, 38),
                ),
                Text(units.pressureSuffix, style: _labelStyle(context)),
                if (trend == null)
                  Text('Trend collecting', style: _labelStyle(context))
                else ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        trend.tendency == PressureTendency.rising
                            ? Icons.arrow_upward
                            : trend.tendency == PressureTendency.falling
                            ? Icons.arrow_downward
                            : Icons.trending_flat,
                        size: 13,
                        color: trendColour,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        trend.label,
                        style: _labelStyle(context, size: 14).copyWith(
                          fontWeight: FontWeight.w700,
                          color: trendColour,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    rateText,
                    style: _labelStyle(context, size: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (gauge)
          SizedBox(
            width: 96,
            height: 58,
            child: CustomPaint(
              painter: _GaugePainter(
                value: obs.pressure,
                min: 960,
                max: 1040,
                colour: Theme.of(context).colorScheme.primary,
                minLabel: _pressureScale(units, 960),
                maxLabel: _pressureScale(units, 1040),
              ),
            ),
          )
        else if (history.length > 3)
          SizedBox(
            width: 96,
            height: 44,
            child: CustomPaint(
              painter: _SparkPainter(
                values: history.map((point) => point.value).toList(),
                colour: Theme.of(context).colorScheme.primary,
                minLabel: _pressureScale(
                  units,
                  history.map((point) => point.value).reduce(math.min),
                ),
                maxLabel: _pressureScale(
                  units,
                  history.map((point) => point.value).reduce(math.max),
                ),
              ),
            ),
          ),
      ],
    );
    */
    // FB Changed (20261214): the line graph keeps its own low, middle and high
    // numbers, in the tile's unit.
    final graphValues = history.map((point) => point.value).toList();
    final graphLow = graphValues.isEmpty
        ? obs.pressure
        : graphValues.reduce(math.min);
    final graphHigh = graphValues.isEmpty
        ? obs.pressure
        : graphValues.reduce(math.max);
    // FB Changed (20261214): today's high and low, with the time each one
    // happened, from the day rows the controller keeps.
    PressurePoint? dayHigh;
    PressurePoint? dayLow;
    for (final point in station.pressureDayHistory) {
      if (dayHigh == null || point.value > dayHigh.value) {
        dayHigh = point;
      }
      if (dayLow == null || point.value < dayLow.value) {
        dayLow = point;
      }
    }
    final hour12 = controller.profile.hour12;
    // FB Changed (20261214): the small rows follow the tile's text size
    // through _labelStyle. The old line is kept for history.
    // final textScale = _TileTextScale.of(context);
    // FB Changed (20261214): one compact line per trend.
    Widget trendLine(String window, PressureTrend? value) {
      if (value == null) {
        return Text(
          '$window collecting',
          style: _labelStyle(context, size: 11),
        );
      }
      final colour = switch (value.tendency) {
        PressureTendency.rising => const Color(0xFF8BE28B),
        PressureTendency.falling => const Color(0xFFFFB347),
        _ => Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
      };
      // FB Changed (20261214): convert the change to the tile's unit before
      // the digits, or an inch row would show the millibar number.
      final rate = units
          .pressure(value.changePer.abs())
          .toStringAsFixed(units.pressureDigits);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(window, style: _labelStyle(context, size: 11)),
          const SizedBox(width: 4),
          Icon(
            value.tendency == PressureTendency.rising
                ? Icons.arrow_upward
                : value.tendency == PressureTendency.falling
                ? Icons.arrow_downward
                : Icons.trending_flat,
            size: 11,
            color: colour,
          ),
          Text(
            value.label,
            style: _labelStyle(context, size: 12).copyWith(
              fontWeight: FontWeight.w700,
              color: colour,
            ),
          ),
          Text(
            // FB Changed (20261214): the row names its unit.
            ' ${value.changePer >= 0 ? '+' : '-'}$rate '
            '${units.pressureSuffix}',
            style: _labelStyle(context, size: 12),
          ),
        ],
      );
    }

    // FB Changed (20261214): the day's high or low and its time.
    Widget hiloLine(String tag, PressurePoint point) {
      final text =
          '$tag ${units.pressure(point.value).toStringAsFixed(units.pressureDigits)} '
          '${clock(point.time, hour12: hour12)}';
      return Text(text, style: _labelStyle(context, size: 12));
    }

    // FB Changed (20261214): the block fills the tile width, so the graph
    // reaches the right edge. A short tile still scales the block down.
    // FB Changed (20261214): the value column takes at most half the tile, so
    // a narrow tile scales it instead of overflowing the row.
    Widget body(double maxText, double maxHeight) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // FB Changed (20261214): the value side takes only the width its text
        // needs, so the picture fills every pixel after the text. The old flex
        // split is kept for history.
        // Expanded(
        //   flex: 5,
        //   child: FittedBox(
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxText, maxHeight: maxHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // FB Changed (20261215): the value fits only its own box, so a
              // larger Value size grows the number without shrinking the
              // labels below it. The old single FittedBox around the whole
              // column is kept, commented, for history.
              /*
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      units.pressure(obs.pressure).toStringAsFixed(
                        units.pressureDigits,
                      ),
                      style: _valueStyle(context, 38),
                    ),
                    Text(units.pressureSuffix, style: _labelStyle(context)),
                    const SizedBox(height: 2),
                    trendLine('1h', trend1),
                    trendLine('3h', trend),
                    if (dayHigh != null || dayLow != null)
                      const SizedBox(height: 2),
                    if (dayHigh != null) hiloLine('H', dayHigh),
                    if (dayLow != null) hiloLine('L', dayLow),
                  ],
                ),
              ),
              */
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight * 0.5),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    units.pressure(obs.pressure).toStringAsFixed(
                      units.pressureDigits,
                    ),
                    style: _valueStyle(context, 38),
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        units.pressureSuffix,
                        style: _labelStyle(context),
                      ),
                      // FB Changed (20261214): both trends sit under the
                      // current value, and the day's high and low follow.
                      const SizedBox(height: 2),
                      trendLine('1h', trend1),
                      trendLine('3h', trend),
                      if (dayHigh != null || dayLow != null)
                        const SizedBox(height: 2),
                      if (dayHigh != null) hiloLine('H', dayHigh),
                      if (dayLow != null) hiloLine('L', dayLow),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // FB Changed (20261214): only the picture stays on this side. The
        // trend block that sat above it is kept, commented, for history.
        /*
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (trend == null)
              Text(
                'Trend collecting',
                style: _labelStyle(context, size: 12),
              )
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    trend.tendency == PressureTendency.rising
                        ? Icons.arrow_upward
                        : trend.tendency == PressureTendency.falling
                        ? Icons.arrow_downward
                        : Icons.trending_flat,
                    size: 12,
                    color: trendColour,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    trend.label,
                    style: _labelStyle(context, size: 13).copyWith(
                      fontWeight: FontWeight.w700,
                      color: trendColour,
                    ),
                  ),
                ],
              ),
            if (trend != null)
              Text(
                rateText,
                style: _labelStyle(context, size: 11),
              ),
            const SizedBox(height: 2),
            */
        // FB Changed (20261214): the picture takes the rest of the row, so it
        // reaches the right edge of the tile. The old fixed width block is
        // kept, commented, for history.
        /*
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (gauge)
              SizedBox(
                key: const ValueKey('pressure-graph'),
                width: 104,
                height: 58,
                child: CustomPaint(
                  painter: _GaugePainter(
                    value: obs.pressure,
                    min: 960,
                    max: 1040,
                    colour: Theme.of(context).colorScheme.primary,
                    minLabel: _pressureScale(units, 960),
                    midLabel: _pressureScale(units, 1000),
                    maxLabel: _pressureScale(units, 1040),
                  ),
                ),
              )
            else if (history.length > 3)
              SizedBox(
                key: const ValueKey('pressure-graph'),
                width: 104,
                height: 52,
                child: CustomPaint(
                  painter: _SparkPainter(
                    values: graphValues,
                    colour: Theme.of(context).colorScheme.primary,
                    minLabel: _pressureScale(units, graphLow),
                    midLabel: _pressureScale(
                      units,
                      (graphLow + graphHigh) / 2,
                    ),
                    maxLabel: _pressureScale(units, graphHigh),
                    axisStart: clock(history.first.time, hour12: hour12),
                    axisMid: clock(
                      history.first.time.add(
                        history.last.time.difference(history.first.time) ~/ 2,
                      ),
                      hour12: hour12,
                    ),
                    axisEnd: clock(history.last.time, hour12: hour12),
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
          ],
        ),
        */
        // FB Changed (20261214): the picture takes every pixel the text leaves.
        // Expanded(
        //   flex: 4,
        //   child: SizedBox(
        // FB Changed (20261215): the value text ends, then three characters of
        // empty space, then the graph or gauge starts. 24 px is about three
        // characters at the normal label size. The key lets a test measure it.
        const SizedBox(key: ValueKey('pressure-gap'), width: 24),
        Expanded(
          child: SizedBox(
            // FB Changed (20261215): the line graph fills the tile height.
            // The old fixed 52 px height is kept, commented, for history.
            // height: gauge ? 58 : 52,
            // FB Changed (20261221): the gauge box fills the tile height now,
            // like the line graph. The old fixed 58 px gauge height is kept,
            // commented, for history.
            // height: gauge ? 58 : maxHeight,
            height: maxHeight,
            child: gauge
                ? CustomPaint(
                    key: const ValueKey('pressure-graph'),
                    painter: _GaugePainter(
                      value: obs.pressure,
                      min: 960,
                      max: 1040,
                      colour: Theme.of(context).colorScheme.primary,
                      minLabel: _pressureScale(units, 960),
                      // FB Changed (20261214): the middle of the dial.
                      midLabel: _pressureScale(units, 1000),
                      maxLabel: _pressureScale(units, 1040),
                      // FB Changed (20261215): the dial numbers follow the
                      // text size.
                      labelScale: _TileTextScale.of(context),
                    ),
                  )
                : history.length > 3
                ? CustomPaint(
                    key: const ValueKey('pressure-graph'),
                    painter: _SparkPainter(
                      values: graphValues,
                      colour: Theme.of(context).colorScheme.primary,
                      minLabel: _pressureScale(units, graphLow),
                      midLabel: _pressureScale(
                        units,
                        (graphLow + graphHigh) / 2,
                      ),
                      maxLabel: _pressureScale(units, graphHigh),
                      // FB Changed (20261214): the axis times, so the line
                      // shows when its samples were taken.
                      axisStart: clock(history.first.time, hour12: hour12),
                      axisMid: clock(
                        history.first.time.add(
                          history.last.time.difference(history.first.time) ~/
                              2,
                        ),
                        hour12: hour12,
                      ),
                      axisEnd: clock(history.last.time, hour12: hour12),
                      // FB Changed (20261215): the graph numbers and times
                      // follow the text size.
                      labelScale: _TileTextScale.of(context),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
    // FB Changed (20261214): the row is measured against the tile width, so
    // the value column can take at most half of it.
    return LayoutBuilder(
      builder: (context, box) {
        final maxText = box.maxWidth.isFinite
            ? math.min(220.0, box.maxWidth * 0.5)
            : 220.0;
        final maxHeight = box.maxHeight.isFinite ? box.maxHeight : 150.0;
        return body(maxText, maxHeight);
      },
    );
  }
}

// FB Changed (20261216): old doc lines kept, commented, for history.
// /// FB Changed (20261214): a short scale label in the tile's pressure unit.
// /// Whole numbers for millibar, hectopascal and millimetres of mercury; one
// /// place for inches of mercury, where 29.9 would hide a real change.
// /// FB Changed (20261215): inches of mercury now keep two decimal places on
// /// the graph and gauge scales, like the value and the trend rows. The old
// /// one place lines are kept, commented, for history.
// String _pressureScale(Units units, double mbar) {
//   final digits = units.pressureUnit == PressureUnit.inhg ? 1 : 0;
//   return units.pressure(mbar).toStringAsFixed(digits);
// }
/// FB Changed (20261216): a short scale label in the tile's pressure unit.
/// Whole numbers for mbar, hPa and mmHg; inHg uses three decimal places, like
/// the value and the trend rows.
String _pressureScale(Units units, double mbar) {
  // FB Changed (20261215): Units picks zero places for mbar, hPa and mmHg and
  // two places for inHg, so every pressure number in the tile agrees.
  // FB Changed (20261216): Units now picks three places for inHg, so every
  // pressure number in the tile agrees.
  return units.pressureScaleLabel(mbar);
}

// FB Changed (20261221): the dial centre, radius and scale number size for the
// pressure gauge inside its box. The dial is the largest round dial that fits
// above the scale numbers, so the gauge fills its box like the line graph
// does. The arc ends point down and out, so the visible dial runs from the
// top of the circle down to those ends: 1 + sin(144 degrees) = about 1.588
// radius. A box with no room gives a zero radius, and the painter draws
// nothing.
({Offset centre, double radius, double labelSize}) pressureGaugeGeometry(
  Size size,
  double labelScale,
) {
  if (!size.width.isFinite ||
      !size.height.isFinite ||
      size.width <= 0 ||
      size.height <= 0) {
    return (centre: Offset.zero, radius: 0.0, labelSize: 0.0);
  }
  final safeScale = labelScale.isFinite && labelScale > 0 ? labelScale : 1.0;
  // FB Changed (20261221): the edge gap grows a little with the box, so the
  // ring and the ticks of a very large dial stay inside the box. The old fixed
  // 6 px gap is kept, commented, for history.
  // const edge = 6.0;
  final edge = math.max(6.0, math.min(size.width, size.height) * 0.04);
  const arcSpan = 1.588;
  final labelSize = math.max(
    0.0,
    math.min(9.0 * safeScale, size.height * 0.16),
  );
  final labelBand = labelSize * 1.3 + 6.0;
  final top = edge;
  final bottom = math.max(edge, size.height - labelBand);
  final fitHeight = math.max(0.0, (bottom - top) / arcSpan);
  final fitWidth = math.max(0.0, size.width / 2.0 - edge);
  final radius = math.min(fitWidth, fitHeight);
  final centre = Offset(
    size.width / 2.0,
    (top + bottom) / 2.0 + radius * (2.0 - arcSpan) / 2.0,
  );
  return (centre: centre, radius: radius, labelSize: labelSize);
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.min,
    required this.max,
    required this.colour,
    // FB Changed (20261214): the scale end and middle labels.
    this.minLabel = '',
    this.midLabel = '',
    this.maxLabel = '',
    // FB Changed (20261215): the scale numbers follow the tile text size.
    this.labelScale = 1.0,
  });

  final double value;
  final double min;
  final double max;
  final Color colour;
  final String minLabel;
  final String midLabel;
  final String maxLabel;
  final double labelScale;

  @override
  void paint(Canvas canvas, Size size) {
    // FB Changed (20261214): a smaller dial keeps the full arc and the two
    // scale labels inside the box. The old lines are kept for history.
    // final centre = Offset(size.width / 2, size.height * 0.86);
    // final radius = math.min(size.width * 0.46, size.height * 0.78);
    // FB Changed (20261214): the dial fits its box, so the arc no longer runs
    // below the bottom edge. The old lines are kept for history.
    // final centre = Offset(size.width / 2, size.height * 0.62);
    // final radius = math.min(size.width * 0.42, size.height * 0.50);
    // FB Changed (20261221): the gauge box now fills the tile height, so the
    // dial is the largest round dial that fits above the scale numbers. The
    // ring, ticks, needle and hub grow with the radius. The old fixed
    // geometry and 4 px stroke are kept, commented, for history.
    /*
    final centre = Offset(size.width / 2, size.height * 0.56);
    final radius = math.min(size.width * 0.42, size.height * 0.42);
    const start = math.pi * 0.8;
    const sweep = math.pi * 1.4;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = colour.withValues(alpha: 0.18);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = colour;
    */
    final geometry = pressureGaugeGeometry(size, labelScale);
    final centre = geometry.centre;
    final radius = geometry.radius;
    final baseLabelSize = geometry.labelSize;
    if (radius < 3.0) {
      return;
    }
    const start = math.pi * 0.8;
    const sweep = math.pi * 1.4;
    final ringWidth = math.max(4.0, radius * 0.10);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..strokeCap = StrokeCap.round
      ..color = colour.withValues(alpha: 0.18);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..strokeCap = StrokeCap.round
      ..color = colour;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      start,
      sweep,
      false,
      track,
    );
    // FB Changed (20261214): five tick marks turn the two end numbers into a
    // real scale.
    // FB Changed (20261221): the tick length and stroke follow the dial size,
    // so the ticks stay clear on a big dial and do not spill out of a small
    // one. The old fixed sizes are kept, commented, for history.
    // final tick = Paint()
    //   ..color = colour.withValues(alpha: 0.45)
    //   ..strokeWidth = 1;
    final tickLength = math.max(4.0, radius * 0.09);
    final tick = Paint()
      ..color = colour.withValues(alpha: 0.45)
      ..strokeWidth = math.max(1.0, radius * 0.03);
    for (var i = 0; i <= 4; i++) {
      final a = start + sweep * i / 4;
      // FB Changed (20261221): the old fixed inner and outer points are kept,
      // commented, for history.
      // final inner = Offset(
      //   centre.dx + math.cos(a) * (radius - 4),
      //   centre.dy + math.sin(a) * (radius - 4),
      // );
      // final outer = Offset(
      //   centre.dx + math.cos(a) * (radius + 2),
      //   centre.dy + math.sin(a) * (radius + 2),
      // );
      final inner = Offset(
        centre.dx + math.cos(a) * (radius - tickLength),
        centre.dy + math.sin(a) * (radius - tickLength),
      );
      final outer = Offset(
        centre.dx + math.cos(a) * (radius + tickLength * 0.5),
        centre.dy + math.sin(a) * (radius + tickLength * 0.5),
      );
      canvas.drawLine(inner, outer, tick);
    }
    final fraction = ((value - min) / (max - min)).clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      start,
      sweep * fraction,
      false,
      arc,
    );
    final angle = start + sweep * fraction;
    final tip = Offset(
      centre.dx + math.cos(angle) * radius * 0.82,
      centre.dy + math.sin(angle) * radius * 0.82,
    );
    // FB Changed (20261221): the needle and the hub follow the dial size too.
    // The old fixed 2 px needle and 2.5 px hub are kept, commented, for
    // history.
    // canvas.drawLine(
    //   centre,
    //   tip,
    //   Paint()
    //     ..color = colour
    //     ..strokeWidth = 2,
    // );
    // canvas.drawCircle(centre, 2.5, Paint()..color = colour);
    canvas.drawLine(
      centre,
      tip,
      Paint()
        ..color = colour
        ..strokeWidth = math.max(2.0, radius * 0.05),
    );
    canvas.drawCircle(
      centre,
      math.max(2.5, radius * 0.06),
      Paint()..color = colour,
    );
    // FB Changed (20261214): print the two ends of the scale.
    // FB Changed (20261216): three decimal inHg numbers can be wider than the
    // dial. The font shrinks until the left, middle and right numbers fit on
    // one row, and the middle number is dropped if even the small font cannot
    // hold all three. The old lines are kept, commented, for history.
    /*
    final style = TextStyle(
      // FB Changed (20261215): the number size follows the text size, up to
      // what the dial height can hold.
      fontSize: math.min(7.5 * labelScale, size.height * 0.2),
      color: colour.withValues(alpha: 0.8),
    );
    // FB Changed (20261215): the label row sits above the bottom edge by the
    // text height, so a larger text size cannot spill out of the dial.
    final labelY = size.height - (style.fontSize ?? 7.5) * 1.3 - 1;
    _drawLabel(canvas, minLabel, style, Offset(1, labelY));
    final wide = _measure(maxLabel, style);
    _drawLabel(
      canvas,
      maxLabel,
      style,
      Offset(size.width - wide - 1, labelY),
    );
    // FB Changed (20261214): the middle number, so the dial has three numbers
    // like the line graph.
    if (midLabel.isNotEmpty) {
      final midWide = _measure(midLabel, style);
      _drawLabel(
        canvas,
        midLabel,
        style,
        Offset(size.width / 2 - midWide / 2, labelY),
      );
    }
    */
    // FB Changed (20261221): the number size now comes from the dial layout,
    // so it grows with the bigger dial. The old lines are kept, commented,
    // for history.
    // var fontSize = math.min(7.5 * labelScale, size.height * 0.2);
    var fontSize = baseLabelSize;
    var style = TextStyle(
      fontSize: fontSize,
      color: colour.withValues(alpha: 0.8),
    );
    var minWide = _measure(minLabel, style);
    var midWide = _measure(midLabel, style);
    var maxWide = _measure(maxLabel, style);
    var showMid = midLabel.isNotEmpty;
    const gap = 4.0;
    var total = minWide + maxWide +
        (showMid ? midWide + gap * 2 : gap);
    if (total > size.width && total > 0) {
      final fit = math.max(0.1, (size.width - 2) / total);
      fontSize = fontSize * fit;
      style = TextStyle(
        fontSize: fontSize,
        color: colour.withValues(alpha: 0.8),
      );
      minWide = _measure(minLabel, style);
      midWide = _measure(midLabel, style);
      maxWide = _measure(maxLabel, style);
      total = minWide + maxWide +
          (showMid ? midWide + gap * 2 : gap);
    }
    if (showMid && minWide + midWide + maxWide + gap * 2 > size.width) {
      showMid = false;
    }
    final labelY = size.height - fontSize * 1.3 - 1;
    _drawLabel(canvas, minLabel, style, Offset(1, labelY));
    _drawLabel(
      canvas,
      maxLabel,
      style,
      Offset(size.width - maxWide - 1, labelY),
    );
    // FB Changed (20261214): the middle number, so the dial has three numbers
    // like the line graph.
    if (showMid) {
      _drawLabel(
        canvas,
        midLabel,
        style,
        Offset(size.width / 2 - midWide / 2, labelY),
      );
    }
  }

  void _drawLabel(Canvas canvas, String text, TextStyle style, Offset at) {
    if (text.isEmpty) {
      return;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at);
  }

  double _measure(String text, TextStyle style) {
    if (text.isEmpty) {
      return 0;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width;
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.colour != colour ||
      oldDelegate.minLabel != minLabel ||
      oldDelegate.midLabel != midLabel ||
      oldDelegate.maxLabel != maxLabel ||
      // FB Changed (20261215): repaint when the text size changes.
      oldDelegate.labelScale != labelScale;
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({
    required this.values,
    required this.colour,
    // FB Changed (20261214): the scale ends and the middle in the tile's
    // unit.
    this.minLabel = '',
    this.midLabel = '',
    this.maxLabel = '',
    // FB Changed (20261214): the times along the bottom axis.
    this.axisStart = '',
    this.axisMid = '',
    this.axisEnd = '',
    // FB Changed (20261215): the scale and time numbers follow the tile text
    // size.
    this.labelScale = 1.0,
  });

  final List<double> values;
  final Color colour;
  final String minLabel;
  final String midLabel;
  final String maxLabel;
  final String axisStart;
  final String axisMid;
  final String axisEnd;
  final double labelScale;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) {
      return;
    }
    final min = values.reduce(math.min);
    final max = values.reduce(math.max);
    // FB Changed (20261214): a flat history draws at the middle, not on the
    // bottom edge where half the line would be cut.
    final flat = (max - min).abs() < 0.1;
    final span = flat ? 1.0 : max - min;
    // FB Changed (20261214): keep a strip on the right for the scale labels.
    // The old line used the full width and left no room.
    // final path = Path();
    // FB Changed (20261215): the value and time strips grow with the text
    // size, up to a share of the box.
    // FB Changed (20261216): size the value strip from the widest scale
    // number and shrink the font when three decimal inHg numbers would take
    // more than half the box. The old fixed strip lines are kept, commented,
    // for history.
    // final valueStrip = maxLabel.isEmpty
    //     ? 0.0
    //     : math.min(30.0 * labelScale, size.width * 0.4);
    var valueFontSize = math.min(6.5 * labelScale, size.height * 0.15);
    var valueStyle = TextStyle(
      fontSize: valueFontSize,
      color: colour.withValues(alpha: 0.8),
    );
    var widestValue = maxLabel.isEmpty
        ? 0.0
        : math.max(
            _measure(maxLabel, valueStyle),
            math.max(
              _measure(midLabel, valueStyle),
              _measure(minLabel, valueStyle),
            ),
          );
    final maxStrip = size.width * 0.5;
    if (widestValue + 3 > maxStrip && widestValue > 0) {
      valueFontSize = valueFontSize * (maxStrip - 3) / widestValue;
      valueStyle = TextStyle(
        fontSize: valueFontSize,
        color: colour.withValues(alpha: 0.8),
      );
      widestValue = math.max(
        _measure(maxLabel, valueStyle),
        math.max(
          _measure(midLabel, valueStyle),
          _measure(minLabel, valueStyle),
        ),
      );
    }
    final valueStrip = maxLabel.isEmpty
        ? 0.0
        : math.min(widestValue + 3, maxStrip);
    final timeStyle = TextStyle(
      fontSize: math.min(6.5 * labelScale, size.height * 0.2),
      color: colour.withValues(alpha: 0.75),
    );
    final timeStrip = axisStart.isEmpty
        ? 0.0
        : math.min(11.0 * labelScale, size.height * 0.35);
    final plotWidth = size.width - valueStrip;
    // FB Changed (20261214): a strip along the bottom holds the axis times.
    final plotHeight = size.height - timeStrip;
    // FB Changed (20261214): horizontal graph lines behind the trace, so the
    // eye can read a level.
    final grid = Paint()
      ..color = colour.withValues(alpha: 0.12)
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 4; i++) {
      final y = plotHeight * i / 4;
      canvas.drawLine(Offset(0, y), Offset(plotWidth, y), grid);
    }
    // FB Changed (20261214): vertical graph lines at the start, middle and end
    // of the time axis.
    for (var i = 0; i <= 2; i++) {
      final x = plotWidth * i / 2;
      canvas.drawLine(Offset(x, 0), Offset(x, plotHeight), grid);
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = i / (values.length - 1) * plotWidth;
      final y = flat
          ? plotHeight / 2
          : plotHeight - ((values[i] - min) / span) * plotHeight;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = colour,
    );
    // FB Changed (20261214): the top and bottom of the line, in the unit.
    // FB Changed (20261216): use the fitted style from above. The old lines
    // are kept, commented, for history.
    /*
    final style = TextStyle(
      // FB Changed (20261215): the number size follows the text size, up to a
      // share that leaves room for the time strip below.
      fontSize: math.min(6.5 * labelScale, size.height * 0.15),
      color: colour.withValues(alpha: 0.8),
    );
    final valueFont = style.fontSize ?? 6.5;
    */
    final style = valueStyle;
    final valueFont = valueFontSize;
    _drawLabel(canvas, maxLabel, style, Offset(plotWidth + 2, 0));
    // FB Changed (20261214): the middle of the scale, so the line has three
    // numbers.
    // FB Changed (20261215): the middle and low numbers sit by the text
    // height, so a larger text size cannot reach the time strip.
    _drawLabel(
      canvas,
      midLabel,
      style,
      Offset(plotWidth + 2, plotHeight / 2 - valueFont * 0.6),
    );
    _drawLabel(
      canvas,
      minLabel,
      style,
      Offset(plotWidth + 2, plotHeight - valueFont * 1.3),
    );
    // FB Changed (20261214): the times under the graph, left, middle and right.
    if (axisStart.isNotEmpty) {
      final startWide = _measure(axisStart, timeStyle);
      final midWide = _measure(axisMid, timeStyle);
      final endWide = _measure(axisEnd, timeStyle);
      _drawLabel(canvas, axisStart, timeStyle, Offset(0, plotHeight + 1));
      // FB Changed (20261214): the middle time only when it cannot touch the
      // other two. Twelve hour times are wide, so a narrow graph drops it.
      if (startWide + midWide + endWide + 10 <= plotWidth) {
        _drawLabel(
          canvas,
          axisMid,
          timeStyle,
          Offset(plotWidth / 2 - midWide / 2, plotHeight + 1),
        );
      }
      _drawLabel(
        canvas,
        axisEnd,
        timeStyle,
        Offset(plotWidth - endWide, plotHeight + 1),
      );
    }
  }

  void _drawLabel(Canvas canvas, String text, TextStyle style, Offset at) {
    if (text.isEmpty) {
      return;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at);
  }

  // FB Changed (20261214): the time labels need a width.
  double _measure(String text, TextStyle style) {
    if (text.isEmpty) {
      return 0;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width;
  }

  @override
  bool shouldRepaint(covariant _SparkPainter oldDelegate) => true;
}

// FB Changed (20261220): the combined Sun and moon tile is retired. The old
// class is kept, commented, for history.
/*
class _AstronomyTile extends StatelessWidget {
  const _AstronomyTile({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final point = controller.stationPoint;
    if (point == null) {
      return const _Empty(message: 'No station position');
    }
    final times = Solar.times(DateTime.now(), point.latitude, point.longitude);
    final phase = Solar.moonPhase(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          times.polarDay
              ? 'Sun up all day'
              : times.polarNight
              ? 'Sun down all day'
              : 'Rise ${_time(times.sunrise)}  Set ${_time(times.sunset)}',
          style: _labelStyle(context),
        ),
        const SizedBox(height: 6),
        Text(Solar.moonName(phase), style: _labelStyle(context)),
        Text(
          '${(phase * 100).toStringAsFixed(0)}% through the cycle',
          style: _labelStyle(context, size: 12),
        ),
      ],
    );
  }

  String _time(DateTime? value) =>
      value == null ? '--:--' : clock(value, hour12: controller.profile.hour12);
}
*/

/// FB Changed (20261213): separate sun tile. The old astronomy tile still
/// exists, but the owner asked for a sun tile of its own.
// FB Changed (20261220): the old astronomy tile above is retired now.
class _SunTile extends StatelessWidget {
  // FB Changed (20261226): the tile takes its own point. The old constructor
  // line is kept, commented, for history.
  // const _SunTile({required this.controller});
  const _SunTile({required this.controller, required this.point});

  final AppController controller;
  // FB Changed (20261226): the tile's own point, or null when it has none.
  final LatLng? point;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): old line kept, commented, for history.
    // final point = controller.stationPoint;
    final point = this.point;
    if (point == null) {
      // FB Changed (20261222): the message names the location fields, because
      // the Sun tile works without a Tempest station. The old message is kept,
      // commented, for history.
      // message: 'No station position',
      // FB Changed (20261226): old return block kept, commented, for history.
      // return const _Empty(
      //   message: 'Set latitude and longitude in Settings',
      //   icon: Icons.wb_sunny_outlined,
      // );
      return const _Empty(
        message: 'Set a location on this tile',
        icon: Icons.wb_sunny_outlined,
      );
    }
    final times = Solar.times(DateTime.now(), point.latitude, point.longitude);
    final hour12 = controller.profile.hour12;
    final length = times.sunrise != null && times.sunset != null
        ? times.sunset!.difference(times.sunrise!)
        : null;
    // FB Changed (20261214): the UV data moved here from the retired UV tile.
    // The station value wins, then the forecast current block, then today's
    // daily forecast value.
    final obs = controller.observation;
    final fallback = controller.forecast?.current;
    final today = controller.forecast?.days.isNotEmpty == true
        ? controller.forecast!.days.first
        : null;
    final uv = (obs?.uv ?? fallback?.uv ?? today?.uv ?? 0)
        .clamp(0, 20)
        .toDouble();
    final uvBand = _uvBand(uv);
    final uvColour = _uvBandColour(uv);
    final radiation =
        obs?.solarRadiation ??
        fallback?.solarRadiation ??
        today?.solarRadiation;
    // FB Changed (20261226): old line kept, commented, for history.
    // final solar = _solarInfo(controller);
    final solar = _solarInfo(controller, point);
    // FB Changed (20261215): the old FittedBox wrapper is kept, commented,
    // for history. LayoutBuilder places the Earth daylight picture beside the
    // data in a wide tile, and under it in a narrow or tall tile.
    // return FittedBox(
    //   fit: BoxFit.scaleDown,
    //   alignment: Alignment.centerLeft,
    //   child: Column(
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wb_sunny_outlined,
                size: 18,
                color: Color(0xFFFFC857),
              ),
              const SizedBox(width: 6),
              Text(
                times.polarDay
                    ? 'Sun up all day'
                    : times.polarNight
                    ? 'Sun down all day'
                    : 'Daylight',
                // FB Changed (20261214): follow the tile text size.
                style: _labelStyle(
                  context,
                  size: 15,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (!times.polarDay && !times.polarNight) ...[
            Text(
              'Rise ${_time(times.sunrise, hour12)}',
              style: _labelStyle(context),
            ),
            Text(
              'Set  ${_time(times.sunset, hour12)}',
              style: _labelStyle(context),
            ),
            if (length != null)
              Text(
                'Length ${durationLabel(length)}',
                style: _labelStyle(context)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
          ],
          // FB Changed (20261214): the UV index, its official band, the scale
          // bar and the solar radiation now live in this tile. The old UV
          // tile is retired from the layout picker.
          const SizedBox(height: 6),
          Text(
            'UV ${uv.toStringAsFixed(1)} · $uvBand',
            style: _labelStyle(context, size: 14).copyWith(
              fontWeight: FontWeight.w700,
              color: uvColour,
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: 130,
            height: 6,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: uvColour.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: (uv / 12).clamp(0.02, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: uvColour,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Radiation '
            '${radiation == null ? '—' : radiation.toStringAsFixed(0)} W/m²',
            style: _labelStyle(context, size: 12),
          ),
          if (solar.nextLabel != null && solar.until != null)
            Text(
              '${solar.nextLabel} in ${durationLabel(solar.until!)}',
              style: _labelStyle(context).copyWith(fontWeight: FontWeight.w600),
            ),
        ],
      // FB Changed (20261215): the old wrapper closing lines are kept,
      // commented, for history.
      // ),
      // );
    );
    // FB Changed (20261215): the Earth picture shows the daylight and night
    // sides for the current time. A wide tile puts the data on the left and
    // the picture on the right. A narrow or tall tile stacks them.
    return LayoutBuilder(
      builder: (context, box) {
        final widthOk = box.maxWidth.isFinite;
        final heightOk = box.maxHeight.isFinite;
        final maxWidth = widthOk ? box.maxWidth : 320.0;
        final maxHeight = heightOk ? box.maxHeight : 140.0;
        // FB Changed (20261215): a standard two column tile, about 200 px
        // wide, also uses the side by side layout so its text stays full size.
        // The old width limit is kept, commented, for history.
        // final wide = widthOk &&
        //     heightOk &&
        //     maxWidth >= 220 &&
        //     maxWidth >= maxHeight * 1.3;
        final wide = widthOk &&
            heightOk &&
            maxWidth >= 200 &&
            maxWidth >= maxHeight * 1.3;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // FB Changed (20261215): the data column keeps its natural width,
              // capped at a little over half the tile, so the Earth picture
              // gets the rest of the row. The old Flexible child is kept,
              // commented, for history.
              // Flexible(
              //   child: FittedBox(
              //     fit: BoxFit.scaleDown,
              //     alignment: Alignment.centerLeft,
              //     child: info,
              //   ),
              // ),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth * 0.55),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: info,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.center,
                  // FB Changed (20261225): the Earth picture is a globe now, so
                  // it keeps a square shape and turns with the station
                  // location as its centre. The old 2 to 1 flat picture lines
                  // are kept, commented, for history.
                  // child: AspectRatio(
                  //   aspectRatio: 2,
                  //   child: const _DaylightEarth(
                  //     key: ValueKey('sun-earth'),
                  //   ),
                  // ),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: _DaylightEarth(
                      key: const ValueKey('sun-earth'),
                      centerLatitude: point.latitude,
                      centerLongitude: point.longitude,
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        // FB Changed (20261215): a narrow or tall tile gets the picture under
        // the data with a small share of the height, so the words stay
        // readable.
        // FB Changed (20261215): the stacked picture takes a smaller share of
        // the height, so the data text keeps its size. The old share is kept,
        // commented, for history.
        // math.min(maxHeight * 0.38, maxWidth / 2),
        // FB Changed (20261225): the square globe takes a little more room in
        // a stacked tile, so it stays clear at small sizes. The old 2 to 1
        // picture height is kept, commented, for history.
        // final earthHeight = math.max(
        //   24.0,
        //   math.min(maxHeight * 0.28, maxWidth / 2),
        // );
        final earthHeight = math.max(
          24.0,
          math.min(maxHeight * 0.38, maxWidth * 0.75),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: info,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: earthHeight,
              child: Center(
                // FB Changed (20261225): the stacked Earth picture is the
                // square globe now. The old 2 to 1 flat picture lines are
                // kept, commented, for history.
                // child: AspectRatio(
                //   aspectRatio: 2,
                //   child: const _DaylightEarth(
                //     key: ValueKey('sun-earth'),
                //   ),
                // ),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: _DaylightEarth(
                    key: const ValueKey('sun-earth'),
                    centerLatitude: point.latitude,
                    centerLongitude: point.longitude,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _time(DateTime? value, bool hour12) =>
      value == null ? '--:--' : clock(value, hour12: hour12);
}

/// FB Changed (20261215): the Earth picture with the current daylight and
/// night sides. The base map is NASA GIBS Blue Marble (public domain) bundled
/// in assets/earth/earth_day.jpg. A night mask is rebuilt every minute from
/// the NOAA solar position, so the bright side follows the real daylight.
// FB Changed (20261221): the picture and mask now come from the shared
// DayNightEarth widget, so the Sun tile and the ISS ground track map use one
// mask builder. The old stateful widget is kept, commented, for history.
/*
class _DaylightEarth extends StatefulWidget {
  const _DaylightEarth({super.key});

  @override
  State<_DaylightEarth> createState() => _DaylightEarthState();
}

class _DaylightEarthState extends State<_DaylightEarth> {
  ui.Image? _mask;
  Timer? _timer;
  int _run = 0;
  bool _busy = false;
  bool _warned = false;

  @override
  void initState() {
    super.initState();
    // FB Changed (20261215): build the night mask now, then every two minutes
    // so the daylight edge stays current. The old one minute timer is kept,
    // commented, for history. The edge moves only a quarter degree a minute.
    // _timer = Timer.periodic(const Duration(minutes: 1), (_) {
    unawaited(_refreshMask());
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      unawaited(_refreshMask());
    });
  }

  Future<void> _refreshMask() async {
    if (_busy) {
      return;
    }
    _busy = true;
    final run = ++_run;
    try {
      final pixels = daylightMaskPixels(DateTime.now().toUtc());
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        daylightMaskWidth,
        daylightMaskHeight,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );
      final image = await completer.future;
      if (!mounted || run != _run) {
        image.dispose();
        return;
      }
      final old = _mask;
      setState(() => _mask = image);
      old?.dispose();
    } catch (error) {
      // FB Changed (20261215): the Earth picture still shows without the
      // night shade. The warning is logged once, so a broken build cannot
      // fill the log.
      if (!_warned) {
        _warned = true;
        AppLog.instance.warn('Daylight mask failed: $error');
      }
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _run++;
    _timer?.cancel();
    _mask?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final border = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.18);
    return Semantics(
      label: 'Earth daylight map',
      image: true,
      child: Tooltip(
        message: 'Earth now · light is day, dark is night',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/earth/earth_day.jpg',
                fit: BoxFit.fill,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stack) => const _Empty(
                  message: 'Earth image unavailable',
                  icon: Icons.public,
                ),
              ),
              if (_mask != null)
                RawImage(
                  image: _mask,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.low,
                ),
              // FB Changed (20261215): a thin edge helps the map sit on the
              // dark tile background.
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: border),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
*/
// FB Changed (20261221): created this small wrapper. It keeps the Sun tile
// look, the old key and the old accessibility labels, and passes the drawing
// to the shared Earth picture.
// FB Changed (20261225): the Sun tile now draws the shared globe view instead
// of the flat Earth picture. The old wrapper is kept, commented, for history.
/*
class _DaylightEarth extends StatelessWidget {
  const _DaylightEarth({super.key});

  @override
  Widget build(BuildContext context) {
    return const DayNightEarth(
      semanticsLabel: 'Earth daylight map',
      tooltip: 'Earth now · light is day, dark is night',
    );
  }
}
*/
// FB Changed (20261225): the Sun tile globe. It centers the globe on the
// station location, so the local day and night edge is easy to see, and
// refreshes the day and night shade every two minutes. The old DayNightEarth
// mask timer did the same work; this state owns the clock for the globe.
class _DaylightEarth extends StatefulWidget {
  const _DaylightEarth({
    super.key,
    required this.centerLatitude,
    required this.centerLongitude,
  });

  final double centerLatitude;
  final double centerLongitude;

  @override
  State<_DaylightEarth> createState() => _DaylightEarthState();
}

class _DaylightEarthState extends State<_DaylightEarth> {
  Timer? _timer;
  DateTime _timeUtc = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    // FB Changed (20261225): the day and night edge moves a quarter degree a
    // minute, so a two minute refresh keeps it current without extra work.
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (mounted) {
        setState(() => _timeUtc = DateTime.now().toUtc());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double lat = widget.centerLatitude.isFinite
        ? widget.centerLatitude.clamp(-90.0, 90.0).toDouble()
        : 0.0;
    final double lon = widget.centerLongitude.isFinite
        ? widget.centerLongitude
        : 0.0;
    return GlobeMap(
      key: const ValueKey('sun-globe'),
      centerLatitude: lat,
      centerLongitude: lon,
      timeUtc: _timeUtc,
      semanticsLabel: 'Earth daylight map',
      tooltip: 'Earth now · light is day, dark is night',
    );
  }
}

/// FB Changed (20261213): separate moon tile with a drawn phase disc.
class _MoonTile extends StatelessWidget {
  // FB Changed (20261226): the tile takes its own point. The old constructor
  // line is kept, commented, for history.
  // const _MoonTile({required this.controller});
  const _MoonTile({required this.controller, required this.point});

  final AppController controller;
  // FB Changed (20261226): the tile's own point, or null when it has none.
  final LatLng? point;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): a location tile with no point asks for one on the
    // tile.
    final point = this.point;
    if (point == null) {
      return const _Empty(
        message: 'Set a location on this tile',
        icon: Icons.nightlight_round,
      );
    }
    final now = DateTime.now();
    final phase = Solar.moonPhase(now);
    final lit = ((1 - math.cos(phase * 2 * math.pi)) / 2 * 100).clamp(0, 100);
    final toFull = phase < 0.5
        ? (0.5 - phase) * 29.530588853
        : (1.5 - phase) * 29.530588853;
    // FB Changed (20261213): rise, set and the next two phase dates. The moon
    // positions are computed on the device; WeatherFlow does not send them.
    // FB Changed (20261226): old line kept, commented, for history. The point
    // comes from the tile now.
    // final point = controller.stationPoint;
    // FB Changed (20261225): observers south of the equator see the Moon
    // turned half a circle from the northern view. A missing or invalid
    // latitude keeps the northern view, the old look.
    final bool southernMoon = isSouthernHemisphere(point.latitude);
    // FB Changed (20261226): old nullable lines kept, commented, for history.
    // final moonTimes = point == null
    //     ? null
    //     : Lunar.riseSet(now, point.latitude, point.longitude);
    final moonTimes = Lunar.riseSet(now, point.latitude, point.longitude);
    final nextFull = Lunar.nextFullMoon(now);
    final nextNew = Lunar.nextNewMoon(now);
    final hour12 = controller.profile.hour12;
    // FB Changed (20261213): the owner's saved date style applies here too.
    final dateStyle = controller.profile.dateStyle;
    // FB Changed (20261213): old row layout kept for history. The owner asked
    // for the moon in the centre, next new at the top left, next full at the
    // top right, and rise and set at the bottom left and right.
    // return Row(
    //   children: [
    //     SizedBox(
    //       width: 56,
    //       height: 56,
    //       child: CustomPaint(painter: _MoonPainter(phase: phase)),
    //     ),
    //     const SizedBox(width: 10),
    //     Expanded(
    //       child: FittedBox(
    //         fit: BoxFit.scaleDown,
    //         alignment: Alignment.centerLeft,
    //         child: Column(
    //           mainAxisSize: MainAxisSize.min,
    //           crossAxisAlignment: CrossAxisAlignment.start,
    //           children: [
    //             Text(
    //               Solar.moonName(phase),
    //               style: _labelStyle(context)
    //                   .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
    //             ),
    //             Text(
    //               '${lit.toStringAsFixed(0)}% lit',
    //               style: _labelStyle(context),
    //             ),
    //             Text(
    //               'Full in ${toFull.toStringAsFixed(0)} days',
    //               style: _labelStyle(context, size: 12),
    //             ),
    //             if (moonTimes != null)
    //               Text(
    //                 'Rise ${_moonClock(moonTimes.rise, hour12)}  '
    //                 'Set ${_moonClock(moonTimes.set, hour12)}',
    //                 style: _labelStyle(context, size: 12),
    //               ),
    //             Text(
    //               'Full ${dateLabel(nextFull, dateStyle)} '
    //               '${clock(nextFull, hour12: hour12)}',
    //               style: _labelStyle(context, size: 12),
    //             ),
    //             Text(
    //               'New ${dateLabel(nextNew, dateStyle)} '
    //               '${clock(nextNew, hour12: hour12)}',
    //               style: _labelStyle(context, size: 12),
    //             ),
    //           ],
    //         ),
    //       ),
    //     ),
    //   ],
    // );
    final newText =
        '${dateLabel(nextNew, dateStyle)} ${clock(nextNew, hour12: hour12)}';
    final fullText =
        '${dateLabel(nextFull, dateStyle)} ${clock(nextFull, hour12: hour12)}';
    // FB Changed (20261226): old nullable lines kept, commented, for history.
    // The tile has a point now, so the moon times are calculated.
    // final riseText = moonTimes == null
    //     ? '--:--'
    //     : _moonClock(moonTimes.rise, hour12);
    // final setText = moonTimes == null
    //     ? '--:--'
    //     : _moonClock(moonTimes.set, hour12);
    final riseText = _moonClock(moonTimes.rise, hour12);
    final setText = _moonClock(moonTimes.set, hour12);
    // FB Changed (20261215): the moon disc now fills the tile. A wide tile
    // puts the data on the left and the moon on the right at the tile height,
    // like the Sun tile. A narrow or tall tile stacks the data, with the disc
    // taking the free middle space. The old layout is kept, commented, for
    // history.
    /*
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MoonPhaseCell(label: 'NEW', value: newText),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MoonPhaseCell(
                label: 'FULL',
                value: fullText,
                alignEnd: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 64,
                    height: 64,
                    child: CustomPaint(painter: _MoonPainter(phase: phase)),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    Solar.moonName(phase),
                    textAlign: TextAlign.center,
                    // FB Changed (20261214): follow the tile text size.
                    style: _labelStyle(
                      context,
                      size: 15,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${lit.toStringAsFixed(0)}% lit · full in '
                    '${toFull.toStringAsFixed(0)} days',
                    textAlign: TextAlign.center,
                    style: _labelStyle(context, size: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: _MoonEventCell(label: 'RISE', value: riseText),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MoonEventCell(
                label: 'SET',
                value: setText,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ],
    );
    */
    Widget disc(double side) => SizedBox(
      key: const ValueKey('moon-disc'),
      width: side,
      height: side,
      // FB Changed (20261225): the Moon disc now uses MoonDiscPainter, which
      // draws a detailed lunar surface with a true terminator. The old line
      // is kept, commented, for history.
      // child: CustomPaint(painter: _MoonPainter(phase: phase)),
      // FB Changed (20261225): the disc now shows the real NASA Moon picture.
      // The old drawn disc line is kept, commented, for history.
      // child: CustomPaint(painter: MoonDiscPainter(phase: phase)),
      // FB Changed (20261225): pass the hemisphere so the Moon turns for the
      // southern hemisphere. The old line is kept, commented, for history.
      // child: MoonDisc(phase: phase),
      child: MoonDisc(phase: phase, southern: southernMoon),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final maxWidth = box.maxWidth.isFinite ? box.maxWidth : 220.0;
        final maxHeight = box.maxHeight.isFinite ? box.maxHeight : 150.0;
        final wide = maxWidth >= 280.0 && maxWidth >= maxHeight * 1.6;
        if (wide) {
          // FB Changed (20261215): the moon sits in the centre of the tile.
          // The next new moon and moonrise sit on the left side; the next
          // full moon and moonset sit on the right side. The old left column
          // and right disc layout is kept, commented, for history.
          /*
          final moonSide = math.min(maxHeight, maxWidth * 0.48);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MoonPhaseCell(label: 'NEW', value: newText),
                          const SizedBox(width: 20),
                          _MoonPhaseCell(label: 'FULL', value: fullText),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        Solar.moonName(phase),
                        style: _labelStyle(context, size: 20).copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${lit.toStringAsFixed(0)}% lit · full in '
                        '${toFull.toStringAsFixed(0)} days',
                        style: _labelStyle(context, size: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MoonEventCell(label: 'RISE', value: riseText),
                          const SizedBox(width: 20),
                          _MoonEventCell(label: 'SET', value: setText),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              disc(moonSide),
            ],
          );
          */
          final sideWidth = (maxWidth * 0.25).clamp(88.0, 120.0).toDouble();
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: sideWidth,
                height: maxHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MoonPhaseCell(label: 'NEW', value: newText),
                    _MoonEventCell(label: 'RISE', value: riseText),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, inner) {
                    // Room for the two text lines under the disc.
                    final discSide = math.max(
                      24.0,
                      math.min(inner.maxWidth, inner.maxHeight - 42.0),
                    );
                    // FB Changed (20261225): the two text lines under the
                    // disc now scale on their own when they are wider than
                    // the middle room. Before, a wide caption (for example
                    // "99% lit · full in 28 days" in the wide test font) made
                    // the FittedBox scale the disc down too, so the disc size
                    // changed with the moon phase. The old block is kept,
                    // commented, for history.
                    /*
                    return Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            disc(discSide),
                            const SizedBox(height: 2),
                            Text(
                              Solar.moonName(phase),
                              textAlign: TextAlign.center,
                              style: _labelStyle(context, size: 15).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${lit.toStringAsFixed(0)}% lit · full in '
                              '${toFull.toStringAsFixed(0)} days',
                              textAlign: TextAlign.center,
                              style: _labelStyle(context, size: 12),
                            ),
                          ],
                        ),
                      ),
                    );
                    */
                    return Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            disc(discSide),
                            const SizedBox(height: 2),
                            // FB Changed (20261225): the caption box keeps the
                            // full middle width, and only the text scales down
                            // when the words are wider than that room.
                            SizedBox(
                              width: inner.maxWidth,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      Solar.moonName(phase),
                                      textAlign: TextAlign.center,
                                      style: _labelStyle(
                                        context,
                                        size: 15,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      '${lit.toStringAsFixed(0)}% lit · full in '
                                      '${toFull.toStringAsFixed(0)} days',
                                      textAlign: TextAlign.center,
                                      style: _labelStyle(context, size: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                width: sideWidth,
                height: maxHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MoonPhaseCell(
                      label: 'FULL',
                      value: fullText,
                      alignEnd: true,
                    ),
                    _MoonEventCell(
                      label: 'SET',
                      value: setText,
                      alignEnd: true,
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _MoonPhaseCell(label: 'NEW', value: newText),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MoonPhaseCell(
                    label: 'FULL',
                    value: fullText,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              child: LayoutBuilder(
                builder: (context, inner) {
                  // FB Changed (20261215): the disc takes the largest square
                  // that fits the middle area, and FittedBox scales the whole
                  // stack, so the disc is never smaller than the old 64 px
                  // box after scaling. The old line is kept, commented, for
                  // history.
                  // math.min(inner.maxWidth, inner.maxHeight - 34.0),
                  final side = math.max(
                    24.0,
                    math.min(inner.maxWidth, inner.maxHeight),
                  );
                  return Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          disc(side),
                          const SizedBox(height: 3),
                          Text(
                            Solar.moonName(phase),
                            textAlign: TextAlign.center,
                            // FB Changed (20261214): follow the tile text size.
                            style: _labelStyle(
                              context,
                              size: 15,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${lit.toStringAsFixed(0)}% lit · full in '
                            '${toFull.toStringAsFixed(0)} days',
                            textAlign: TextAlign.center,
                            style: _labelStyle(context, size: 12),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _MoonEventCell(label: 'RISE', value: riseText),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MoonEventCell(
                    label: 'SET',
                    value: setText,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  static String _moonClock(DateTime? value, bool hour12) =>
      value == null ? '--:--' : clock(value, hour12: hour12);
}

/// FB Changed (20261213): one next phase, new on the left and full on the
/// right. The date uses the owner's saved date style and hour setting.
class _MoonPhaseCell extends StatelessWidget {
  const _MoonPhaseCell({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261213): the shared cell removes the duplicate layout code.
    return _moonCell(
      context,
      label: label,
      value: value,
      alignEnd: alignEnd,
      valueSize: 10,
    );
  }
}

/// FB Changed (20261213): moonrise on the left and moonset on the right.
class _MoonEventCell extends StatelessWidget {
  const _MoonEventCell({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261213): the shared cell removes the duplicate layout code.
    return _moonCell(
      context,
      label: label,
      value: value,
      alignEnd: alignEnd,
      valueSize: 12,
    );
  }
}

/// FB Changed (20261213): one label and value layout for the four moon
/// positions. The labels share the same size and the values differ slightly.
Widget _moonCell(
  BuildContext context, {
  required String label,
  required String value,
  required bool alignEnd,
  required double valueSize,
}) {
  return Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: _labelStyle(context, size: 10.5).copyWith(
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 1),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
        child: Text(
          value,
          textAlign: alignEnd ? TextAlign.right : TextAlign.left,
          // FB Changed (20261214): follow the tile text size.
          style: _labelStyle(
            context,
            size: valueSize,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

// FB Changed (20261225): the old flat two circle Moon painter is replaced by
// MoonDiscPainter in ui/moon/moon_disc.dart. The old class is kept,
// commented, for history.
/*
class _MoonPainter extends CustomPainter {
  _MoonPainter({required this.phase});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 2;
    canvas.drawCircle(centre, radius, Paint()..color = const Color(0xFF16273A));
    // FB Changed (20261213): two overlapping circles give a believable
    // crescent. Waxing light grows on the right, waning on the left.
    final illumination = (1 - math.cos(phase * 2 * math.pi)) / 2;
    final shift = (phase <= 0.5 ? -1 : 1) * 2 * radius * illumination;
    final lit = Path()
      ..addOval(Rect.fromCircle(center: centre, radius: radius))
      ..close();
    canvas.save();
    canvas.clipPath(lit);
    canvas.drawCircle(centre, radius, Paint()..color = const Color(0xFFEAF4FF));
    canvas.drawCircle(
      centre.translate(shift, 0),
      radius,
      Paint()..color = const Color(0xFF16273A),
    );
    canvas.restore();
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.25),
    );
  }

  @override
  bool shouldRepaint(covariant _MoonPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
*/

// FB Changed (20261214): the UV tile is retired. Its data now lives in the
// sun tile, so the old class is kept for history and is not built.
/*
/// FB Changed (20261213): UV tile with the official five bands.
class _UvTile extends StatelessWidget {
  const _UvTile({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final obs = controller.observation;
    // FB Changed (20261213): the forecast current sky can fill the UV and
    // radiation values while the next station observation is on its way.
    final fallback = controller.forecast?.current;
    final today = controller.forecast?.days.isNotEmpty == true
        ? controller.forecast!.days.first
        : null;
    // if (obs == null) {
    //   return const _Empty(
    //     message: 'No UV data yet',
    //     icon: Icons.wb_sunny_outlined,
    //   );
    // }
    if (obs == null && fallback == null) {
      return const _Empty(
        message: 'No UV data yet',
        icon: Icons.wb_sunny_outlined,
      );
    }
    // final uv = obs.uv.clamp(0, 20).toDouble();
    final uv = (obs?.uv ?? fallback?.uv ?? today?.uv ?? 0)
        .clamp(0, 20)
        .toDouble();
    final band = _band(uv);
    final colour = _bandColour(uv);
    // FB Changed (20261213): add the sun and solar details the owner asked
    // for: radiation, daylight and night lengths, and the next sun event.
    // FB Changed (20261226): old line kept, commented, for history.
    // final solar = _solarInfo(controller);
    final solar = _solarInfo(controller, controller.stationPoint);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(uv.toStringAsFixed(1), style: _valueStyle(context, 38)),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  band,
                  style: _labelStyle(context)
                      .copyWith(color: colour, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 120,
            height: 7,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: colour.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: (uv / 12).clamp(0.02, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colour,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Index 0 to 11+',
            style: _labelStyle(context, size: 12),
          ),
          // FB Changed (20261213): solar radiation and day/night length. The
          // values come from the live station observation and NOAA equations.
          Text(
            'Radiation '
            '${(obs?.solarRadiation ?? fallback?.solarRadiation ?? today?.solarRadiation ?? 0).toStringAsFixed(0)}'
            ' W/m²',
            style: _labelStyle(context),
          ),
          if (solar.daylight != null && solar.night != null)
            Text(
              'Day ${durationLabel(solar.daylight!)}  '
              'Night ${durationLabel(solar.night!)}',
              style: _labelStyle(context),
            ),
          if (solar.nextLabel != null && solar.until != null)
            Text(
              '${solar.nextLabel} in ${durationLabel(solar.until!)}',
              style: _labelStyle(context).copyWith(fontWeight: FontWeight.w600),
            ),
        ],
      ),
    );
  }

  static String _band(double uv) {
    if (uv < 3) {
      return 'Low';
    }
    if (uv < 6) {
      return 'Moderate';
    }
    if (uv < 8) {
      return 'High';
    }
    if (uv < 11) {
      return 'Very high';
    }
    return 'Extreme';
  }

  static Color _bandColour(double uv) {
    if (uv < 3) {
      return const Color(0xFF58D68D);
    }
    if (uv < 6) {
      return const Color(0xFFFFD166);
    }
    if (uv < 8) {
      return const Color(0xFFFF9F43);
    }
    if (uv < 11) {
      return const Color(0xFFFF5A5A);
    }
    return const Color(0xFFB06AB3);
  }
}
*/

// FB Changed (20261213): one shared sun summary for the solar tile. It gives
// daylight and night length plus the time to sunrise or sunset. All times are
// computed from the station position and are for display only.
class _SolarInfo {
  const _SolarInfo({this.daylight, this.night, this.nextLabel, this.until});

  final Duration? daylight;
  final Duration? night;
  final String? nextLabel;
  final Duration? until;
}

// FB Changed (20261226): the helper takes the point so a location tile uses
// its own point. The old signature line is kept, commented, for history.
// _SolarInfo _solarInfo(AppController controller) {
_SolarInfo _solarInfo(AppController controller, LatLng? point) {
  // FB Changed (20261226): old line kept, commented, for history.
  // final point = controller.stationPoint;
  if (point == null) {
    return const _SolarInfo();
  }
  final now = DateTime.now();
  final times = Solar.times(now, point.latitude, point.longitude);
  final tomorrow = Solar.times(
    now.add(const Duration(days: 1)),
    point.latitude,
    point.longitude,
  );
  // FB Changed (20261213): use the official WeatherFlow daily sun times when
  // they are present, and the NOAA calculation only as a fallback.
  final forecastDays = controller.forecast?.days ?? const <ForecastDay>[];
  final today = forecastDays.isNotEmpty ? forecastDays.first : null;
  final tomorrowDay = forecastDays.length > 1 ? forecastDays[1] : null;
  final sunrise = today?.sunrise ?? times.sunrise;
  final sunset = today?.sunset ?? times.sunset;
  final tomorrowSunrise = tomorrowDay?.sunrise ?? tomorrow.sunrise;
  Duration? daylight;
  Duration? night;
  if (sunrise == null && times.polarDay) {
    daylight = const Duration(hours: 24);
    night = Duration.zero;
  } else if (sunrise == null && times.polarNight) {
    daylight = Duration.zero;
    night = const Duration(hours: 24);
  } else if (sunrise != null && sunset != null) {
    daylight = sunset.difference(sunrise);
    night = const Duration(hours: 24) - daylight;
  }
  final utc = now.toUtc();
  DateTime? next;
  String? label;
  if (sunrise == null && times.polarDay) {
    label = 'Sun up all day';
  } else if (sunrise == null && times.polarNight) {
    label = 'Sun down all day';
  } else if (sunrise != null && utc.isBefore(sunrise)) {
    next = sunrise;
    label = 'Dawn';
  } else if (sunset != null && utc.isBefore(sunset)) {
    next = sunset;
    label = 'Sunset';
  } else if (tomorrowSunrise != null) {
    next = tomorrowSunrise;
    label = 'Dawn';
  }
  return _SolarInfo(
    daylight: daylight,
    night: night,
    nextLabel: label,
    until: next?.difference(utc),
  );
}

/*
// FB Changed (20261231): the forecast tile widgets and helpers moved to
// lib/ui/tiles/forecast_tiles.dart, a part of this library. The old active
// lines are kept, commented, for history.
class _ForecastTile extends StatelessWidget {
  const _ForecastTile({required this.controller, required this.station, required this.count});

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;
  final int count;

  @override
  Widget build(BuildContext context) {
    final days = station.forecast?.days ?? const [];
    if (days.isEmpty) {
      // FB Changed (20261222): with no Tempest station set the tile says it
      // needs one, instead of the waiting text. The old line is kept,
      // commented, for history.
      // return const _Empty(message: 'Forecast not loaded');
      return _Empty(
        // FB Changed (20261226): the bound tile shows its waiting text.
        // message: _stationWaitingText(controller, 'Forecast not loaded'),
        message: 'Forecast not loaded',
      );
    }
    final units = controller.profile.units;
    // FB Changed (20261215): the forecast rows get a sky icon, rounded
    // temperatures and a soft rounded background. The old rows are kept,
    // commented, for history.
    /*
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final day in days.take(count))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  child: Text(dayShort(day.time), style: _labelStyle(context)),
                ),
                Expanded(
                  child: Text(
                    '${day.precipProbability}% ${units.rainLabel(day.precipMm, digits: 1)}',
                    style: _labelStyle(context),
                  ),
                ),
                // FB Changed (20261214): the daily high and low also show
                // one decimal place. The old line is kept for history.
                // Text(
                //   '${units.temperatureLabel(day.max, digits: 0)} / '
                //   '${units.temperatureLabel(day.min, digits: 0)}',
                //   style: _labelStyle(context, size: 13.5),
                // ),
                Text(
                  '${units.temperatureLabel(day.max, digits: 1)} / '
                  '${units.temperatureLabel(day.min, digits: 1)}',
                  style: _labelStyle(context, size: 13.5),
                ),
              ],
            ),
          ),
      ],
    );
    */
    // FB Changed (20261231): the old Tempest forecast row list is kept,
    // commented, while the tile moves to the shared six-column layout. These
    // lines are new.
    /*
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final day in days.take(count))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  // FB Changed (20261215): the day label stays on one line
                  // in a wider box. The old narrow wrapping box is kept,
                  // commented, for history.
                  // SizedBox(
                  //   width: 52,
                  //   child: Text(
                  //     dayShort(day.time),
                  //     style: _labelStyle(context),
                  //   ),
                  // ),
                  SizedBox(
                    width: 68,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        dayShort(day.time),
                        maxLines: 1,
                        style: _labelStyle(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  // FB Changed (20261215): a small sky icon for the day.
                  _ForecastIcon(
                    key: ValueKey<String>(
                      'forecast-icon-${day.time.millisecondsSinceEpoch}',
                    ),
                    icon: day.icon,
                    label: day.conditions,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${day.precipProbability}% '
                      '${units.rainLabel(day.precipMm, digits: 1)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _labelStyle(context),
                    ),
                  ),
                  const SizedBox(width: 4),
                  // FB Changed (20261215): the high and low are rounded to
                  // whole degrees. The old one decimal lines are kept,
                  // commented, for history.
                  // Text(
                  //   '${units.temperatureLabel(day.max, digits: 1)} / '
                  //   '${units.temperatureLabel(day.min, digits: 1)}',
                  //   style: _labelStyle(context, size: 13.5),
                  // ),
                  // FB Changed (20261215): Expanded makes the temperature
                  // pair fill its share and reach the right edge. The old
                  // loose Flexible is kept, commented, for history.
                  // Flexible(
                  //   flex: 2,
                  Expanded(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${units.temperatureLabel(day.max, digits: 0)} / '
                        '${units.temperatureLabel(day.min, digits: 0)}',
                        style: _labelStyle(context, size: 13.5).copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    */
    // FB Changed (20261231): the Tempest forecast tile now uses the same six
    // columns and icon headings as the Open-Meteo forecast tile: the day, the
    // sky icon, the conditions, the precipitation chance with amount and type,
    // the high and low, and the wind speed with direction. A short tile hides
    // the heading row. The old row list above is kept, commented, for history.
    final shown = days.take(count).toList(growable: false);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final Widget list = ListView.builder(
          padding: EdgeInsets.zero,
          itemCount: shown.length,
          itemBuilder: (context, index) {
            final day = shown[index];
            final chance = day.precipProbability.clamp(0, 100).toInt();
            // FB Changed (20261231): missing wind or rain values now show a
            // dash, and the direction comes from the shared helper so both
            // forecast tiles hide the direction on a calm day. The old lines
            // are kept, commented, for history.
            // final amount = units.rainLabel(day.precipMm, digits: 1);
            // final direction = day.windDirectionDeg;
            // final windDirection = day.windAvg <= 0 || direction == null
            //     ? ''
            //     : Units.compass(direction);
            final amount = day.precipKnown
                ? units.rainLabel(day.precipMm, digits: 1)
                : '—';
            final windSpeed = day.windKnown
                ? units.windLabel(day.windAvg)
                : '—';
            final windDirection = _forecastWindDirectionLabel(
              day.windKnown ? day.windAvg : null,
              day.windDirectionDeg,
            );
            return _ForecastColumnDayRow(
              key: ValueKey<String>(
                'forecast-day-${day.time.millisecondsSinceEpoch}',
              ),
              keyPrefix: 'forecast',
              dayMs: day.time.millisecondsSinceEpoch,
              dayLabel: dayShort(day.time),
              icon: day.icon,
              iconLabel: day.conditions,
              conditions: day.conditions.isEmpty ? '—' : day.conditions,
              precipitation: '$chance% $amount',
              precipitationType: _forecastPrecipTypeLabel(
                day.precipType,
                chance: chance,
                amountMm: day.precipKnown ? day.precipMm : null,
              ),
              high: units.temperatureLabel(day.max, digits: 0),
              low: units.temperatureLabel(day.min, digits: 0),
              // FB Changed (20261231): the wind speed text follows the missing
              // value rule above. The old line is kept, commented, for history.
              // windSpeed: units.windLabel(day.windAvg),
              windSpeed: windSpeed,
              windDirection: windDirection,
            );
          },
        );
        // FB Changed (20261231): a tile body under 64 pixels is too short for
        // the heading block, so only the day list shows, like the Open-Meteo
        // tile. These lines are new.
        if (box.maxHeight < 64.0) {
          return list;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // FB Changed (20261231): the Tempest wind value is the daily
            // average, so the wind tooltip names it. The old line is kept,
            // commented, for history.
            // const _ForecastColumnHeadingRow(keyPrefix: 'forecast'),
            const _ForecastColumnHeadingRow(
              keyPrefix: 'forecast',
              windTooltip: 'Average wind speed and direction',
            ),
            const SizedBox(height: 3),
            Container(
              height: 1,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.10),
            ),
            const SizedBox(height: 2),
            Expanded(child: list),
          ],
        );
      },
    );
  }
}

// FB Changed (20261231): both forecast tiles now share one precipitation type
// rule, so a dry day hides the type on both. The Tempest only helper it
// replaces is kept, commented, for history.
/*
// FB Changed (20261231): the Tempest precipitation type in the short title form
// the forecast tile shows, such as Rain, Snow, Sleet or Storm. The API sends
// the type in lower case. A day with no chance and no rain total shows no type,
// so a dry day does not look wet. This helper is new.
String _tempestPrecipTypeLabel(
  String rawType, {
  required int chance,
  required double amountMm,
}) {
  final trimmed = rawType.trim();
  if (trimmed.isEmpty || (chance <= 0 && amountMm <= 0)) {
    return '';
  }
  final lower = trimmed.toLowerCase();
  return '${lower[0].toUpperCase()}${lower.substring(1)}';
}
*/

// FB Changed (20261231): the precipitation type in the short title form both
// forecast tiles show, such as Rain, Snow, Sleet, Storm or Freezing rain. The
// API sends the Tempest type in lower case and Open-Meteo sends None on a dry
// day. A day with no chance and no rain total shows no type, so a dry day does
// not look wet. Blank means no type line. This helper is new.
String _forecastPrecipTypeLabel(
  String rawType, {
  required num? chance,
  required double? amountMm,
}) {
  final trimmed = rawType.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'none') {
    return '';
  }
  final noChance = chance != null && chance <= 0;
  final noAmount = amountMm == null || amountMm <= 0;
  if (noChance && noAmount) {
    return '';
  }
  return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
}

// FB Changed (20261231): the wind direction text both forecast tiles show. A
// missing speed, a calm day, or a missing direction shows no compass point.
// This helper is new.
String _forecastWindDirectionLabel(double? speed, double? directionDeg) {
  if (speed == null || speed <= 0 || directionDeg == null) {
    return '';
  }
  return Units.compass(directionDeg);
}

/// FB Changed (20261215): the forecast icon string to the sky look used by the
/// rain tile painter. A forecast icon is a sky state, not measured rain, so
/// this mapping is separate from rainLookFor.
RainLook _forecastLook(String icon) {
  final night = icon.contains('night');
  if (icon.contains('snow')) {
    return RainLook.snow;
  }
  // FB Changed (20261231): Open-Meteo drizzle uses the rain look. The old line
  // is kept, commented, for history.
  // if (icon.contains('rain') || icon.contains('thunder')) {
  if (icon.contains('rain') ||
      icon.contains('thunder') ||
      icon.contains('drizzle')) {
    return RainLook.rain;
  }
  if (icon.contains('cloudy') ||
      icon.contains('partly') ||
      icon.contains('fog') ||
      icon.contains('wind') ||
      icon.isEmpty ||
      icon == 'unknown') {
    return night ? RainLook.cloudyNight : RainLook.cloudyDay;
  }
  return night ? RainLook.clearNight : RainLook.clearDay;
}

/// FB Changed (20261215): a small forecast sky icon.
class _ForecastIcon extends StatelessWidget {
  const _ForecastIcon({
    super.key,
    required this.icon,
    required this.label,
  });

  final String icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Forecast sky',
      value: label,
      child: SizedBox(
        width: 24,
        height: 24,
        child: CustomPaint(
          painter: _WeatherIconPainter(
            look: _forecastLook(icon),
            progress: 0.0,
          ),
        ),
      ),
    );
  }
}

*/
// FB Changed (20261229): one place for the loading or failure note of a local
// radar alert's full record, so the map tap, the single badge alert and the
// badge list use the same words. An alert with full details gets no note, and
// a lookup failure is logged and gives no note so the dialog still opens.
// This helper is new.
String _localRadarAlertDetailsNotice(
  AppController controller,
  WeatherAlert alert,
) {
  try {
    // FB Changed (20261229): the full details check comes first, so a loaded
    // alert shows no loading or failure note. This line is new.
    if (controller.localRadarAlertHasFullDetails(alert)) {
      return '';
    }
    if (controller.localRadarAlertDetailsLoading(alert.id)) {
      return 'Loading full alert details...';
    }
    if (controller.localRadarAlertDetailsFailed(alert.id)) {
      return 'Full alert details are not available right now.';
    }
    return '';
  } catch (error) {
    AppLog.instance.warn(
      'Local radar tile: alert details notice failed ($error)',
    );
    return '';
  }
}

// FB Changed (20261229): the box only alert ids of the shown list that still
// need their full record, in list order. A location alert carries its own
// record, and an alert with full details or a running request needs no new
// ask. A failed alert is skipped only when skipFailed is true, so reopening
// the badge list still retries a failed alert while an open list does not
// retry it on every rebuild. The pre-dialog prefetch and the open dialog
// share this rule. This helper is new.
List<String> _localRadarAlertIdsToLoad(
  AppController controller,
  LocationRuntime location,
  List<WeatherAlert> alerts, {
  required bool skipFailed,
}) {
  final wanted = <String>[];
  try {
    final locationAlertIds = <String>{
      for (final item in location.alerts) item.id,
    };
    for (final alert in alerts) {
      if (locationAlertIds.contains(alert.id) ||
          controller.localRadarAlertHasFullDetails(alert) ||
          controller.localRadarAlertDetailsLoading(alert.id)) {
        continue;
      }
      if (skipFailed && controller.localRadarAlertDetailsFailed(alert.id)) {
        continue;
      }
      wanted.add(alert.id);
    }
  } catch (error) {
    AppLog.instance.warn(
      'Local radar tile: alert details list failed ($error)',
    );
    return <String>[];
  }
  return wanted;
}

// FB Changed (20261229): starts the full alert request for each box only alert
// in the open local radar badge dialog that has no full record yet and no
// request running or failed. The requests start after the current build ends,
// because starting one now would notify listeners during the build. A box
// alert that appears while the list is open loads its details without closing
// and reopening the list. A failure is logged and never stops the dialog.
// This helper is new.
void _scheduleMissingLocalRadarAlertDetails(
  AppController controller,
  LocationRuntime location,
  List<WeatherAlert> alerts,
) {
  try {
    // FB Changed (20261229): the shared rule helper picks the alerts to load.
    // The old inline loop lines are kept, commented, for history.
    // final wanted = <String>[];
    // final locationAlertIds = <String>{
    //   for (final item in location.alerts) item.id,
    // };
    // for (final alert in alerts) {
    //   if (locationAlertIds.contains(alert.id) ||
    //       controller.localRadarAlertHasFullDetails(alert) ||
    //       controller.localRadarAlertDetailsLoading(alert.id) ||
    //       controller.localRadarAlertDetailsFailed(alert.id)) {
    //     continue;
    //   }
    //   wanted.add(alert.id);
    // }
    final wanted = _localRadarAlertIdsToLoad(
      controller,
      location,
      alerts,
      skipFailed: true,
    );
    if (wanted.isEmpty) {
      return;
    }
    // FB Changed (20261229): wait for the end of this frame, so the load call
    // and its listener notice run outside the build. These lines are new.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        for (final id in wanted) {
          unawaited(controller.loadLocalRadarAlertDetails(id));
        }
      } catch (error) {
        AppLog.instance.warn(
          'Local radar tile: alert details load failed ($error)',
        );
      }
    });
  } catch (error) {
    AppLog.instance.warn(
      'Local radar tile: alert details load failed ($error)',
    );
  }
}

// FB Changed (20261228): opens one alert's details dialog from an alert list
// and follows controller updates, so a changed alert updates and a gone alert
// shows the empty alert list. The Alerts tile and the local radar alert tap
// share this dialog. A dialog that fails to open is logged and never stops
// the tile.
// FB Changed (20261228): the dialog can also follow an alert from the box
// areas of the local radar map (includeRadarAreas). The Alerts tile keeps the
// default false, so it still shows only the location alert list. A lookup
// failure is logged and shows the empty list, never stops the tile.
Future<void> _showLiveAlertDetails(
  BuildContext context, {
  required AppController controller,
  required LocationRuntime location,
  required WeatherAlert alert,
  bool includeRadarAreas = false,
}) async {
  try {
    // FB Changed (20261228): an alert tapped on the local radar map away from
    // the tile point has only its area record at first. Start the full alert
    // request by id before the dialog opens, so the dialog shows the full
    // warning text, safety steps, severity and area when the answer arrives.
    // A location alert and a zone alert with full details start no request.
    // These lines are new.
    if (includeRadarAreas) {
      var inLocationAlerts = false;
      for (final item in location.alerts) {
        if (item.id == alert.id) {
          inLocationAlerts = true;
          break;
        }
      }
      if (!inLocationAlerts) {
        final areaAlert = controller.localRadarAlertAreaById(
          location,
          alert.id,
        );
        if (areaAlert != null &&
            !controller.localRadarAlertHasFullDetails(areaAlert)) {
          unawaited(controller.loadLocalRadarAlertDetails(alert.id));
        }
      }
    }
    // FB Changed (20261230): remember the last known alert record, so when the
    // alert ends the dialog keeps its title and issue time with an ended
    // banner instead of swapping to an empty list. This line is new.
    var lastKnown = alert;
    await showDialog<void>(
      context: context,
      // FB Changed (20261230): the dialog rebuilds every 15 seconds, so an alert
      // that ends while it is open drops or shows its ended banner. The old
      // builder line is kept, commented, for history.
      // builder: (_) => AnimatedBuilder(
      // FB Changed (20261230): use the shared alert clock, so one clock widget
      // serves the Alerts tile, the footer and this dialog. The old call line
      // is kept, commented, for history.
      // builder: (_) => _LocalRadarAlertLive(
      builder: (_) => AlertLiveClock(
        builder: (context) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          // FB Changed (20261230): a local radar tap now reads the shared alert
          // list, so ended or hidden alerts and the badge agree. These lines
          // are new.
          if (includeRadarAreas) {
            final found = controller.localRadarAlertById(location, alert.id);
            if (found != null) {
              lastKnown = found;
              final atPoint = controller
                  .localRadarAlertsAtPoint(location)
                  .any((item) => item.id == found.id);
              return AlertDetailDialog(
                alert: found,
                hour12: controller.profile.hour12,
                notice: _localRadarAlertDetailsNotice(controller, found),
                scopeText: atPoint
                    ? 'At the set point'
                    : 'In the radar view',
              );
            }
          }
          for (final item in location.alerts) {
            // FB Changed (20261230): a local radar dialog follows only the
            // shared list above, so an ended point alert goes to the ended
            // banner. Other alert dialogs also skip an ended record so the
            // ended banner shows at its end time. The old condition line is
            // kept, commented, for history.
            // if (item.id == alert.id) {
            // if (!includeRadarAreas && item.id == alert.id) {
            if (!includeRadarAreas &&
                item.id == alert.id &&
                alertIsActiveAt(item, DateTime.now())) {
              // FB Changed (20261230): keep the latest full record. This line
              // is new.
              lastKnown = item;
              return AlertDetailDialog(
                alert: item,
                hour12: controller.profile.hour12,
              );
            }
          }
          // FB Changed (20261228): an alert drawn on the map away from the
          // tile point is found in the loaded box areas of the shown layers.
          if (includeRadarAreas) {
            final areaAlert = controller.localRadarAlertAreaById(
              location,
              alert.id,
            );
            if (areaAlert != null) {
              // FB Changed (20261230): keep the latest drawn area record. This
              // line is new.
              lastKnown = areaAlert;
              // FB Changed (20261228): show a loading or failure note while the
              // full alert record has no text yet. The old return lines are
              // kept, commented, for history.
              // return AlertDetailDialog(
              //   alert: areaAlert,
              //   hour12: controller.profile.hour12,
              // );
              // FB Changed (20261229): the loading or failure note now comes
              // from the shared helper, so the map tap and the badge list use
              // the same words. The old lines are kept, commented, for history.
              // final fullDetails = controller.localRadarAlertHasFullDetails(
              //   areaAlert,
              // );
              // final notice = fullDetails
              //     ? ''
              //     : controller.localRadarAlertDetailsLoading(alert.id)
              //     ? 'Loading full alert details...'
              //     : controller.localRadarAlertDetailsFailed(alert.id)
              //     ? 'Full alert details are not available right now.'
              //     : '';
              final notice = _localRadarAlertDetailsNotice(
                controller,
                areaAlert,
              );
              return AlertDetailDialog(
                alert: areaAlert,
                hour12: controller.profile.hour12,
                notice: notice,
              );
            }
          }
          // FB Changed (20261230): the alert ended while the dialog was open,
          // so keep its last known title and issue time with an ended banner.
          // The old empty alert list return is kept, commented, for history.
          // return AlertListDialog(
          //   alerts: const <WeatherAlert>[],
          //   hour12: controller.profile.hour12,
          // );
          // FB Changed (20261230): notice follows the radar details rule and
          // ended shows the banner. These lines are new.
          return AlertDetailDialog(
            alert: lastKnown,
            hour12: controller.profile.hour12,
            notice: includeRadarAreas
                ? _localRadarAlertDetailsNotice(controller, lastKnown)
                : '',
            ended: true,
          );
        },
      ),
      ),
    );
  } catch (error) {
    AppLog.instance.warn('Alert details dialog failed: $error');
  }
}

// FB Changed (20261230): _LocalRadarAlertLive is replaced by the shared
// AlertLiveClock in alert_ticker.dart, so one clock widget serves the tile,
// the footer and the radar dialog. The old class is kept, commented, for
// history.
/*
// FB Changed (20261230): rebuilds a local radar alert dialog every 15 seconds,
// so ended alerts drop without waiting for the next poll. The timer is
// cancelled when the dialog closes. This widget is new.
class _LocalRadarAlertLive extends StatefulWidget {
  const _LocalRadarAlertLive({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_LocalRadarAlertLive> createState() => _LocalRadarAlertLiveState();
}

class _LocalRadarAlertLiveState extends State<_LocalRadarAlertLive> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    try {
      return widget.builder(context);
    } catch (error) {
      AppLog.instance.warn('Local radar alert dialog rebuild failed: $error');
      return const SizedBox.shrink();
    }
  }
}
*/

class _AlertsTile extends StatelessWidget {
  // FB Changed (20261226): the tile reads its own location runtime and point.
  // The old constructor line is kept, commented, for history.
  // const _AlertsTile({required this.controller, required this.maxItems});
  const _AlertsTile({
    required this.controller,
    required this.location,
    required this.point,
    required this.maxItems,
  });

  final AppController controller;
  // FB Changed (20261226): the runtime and point of this tile's location.
  final LocationRuntime location;
  final LatLng? point;
  final int maxItems;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): old lines kept, commented, for history.
    // final alerts = controller.alerts;
    // if (alerts.isEmpty) {
    //   return _Empty(
    //     message: controller.alertsMessage ?? 'No active alerts',
    //     icon: Icons.verified_outlined,
    //   );
    // }
    // FB Changed (20261226): a location tile with no point asks for a location
    // on the tile, even when the default runtime holds legacy data.
    if (point == null) {
      return const _Empty(
        message: 'Set a location on this tile',
        icon: Icons.verified_outlined,
      );
    }
    // FB Changed (20261230): drop alerts at or past their end time, so the
    // tile drops an ended alert on its 15 second clock without waiting for a
    // new poll. The old line is kept, commented, for history.
    // final alerts = location.alerts;
    final now = DateTime.now().toUtc();
    // FB Changed (20261230): use the shared active-only filter helper, so the
    // rule has one owner. The old filter lines are kept, commented, for
    // history.
    // final alerts = location.alerts
    //     .where((alert) => alertIsActiveAt(alert, now))
    //     .toList(growable: false);
    final alerts = activeAlertsAt(location.alerts, now);
    if (alerts.isEmpty) {
      // FB Changed (20261226): the point is always here after the no-point
      // return. The old lines are kept, commented, for history.
      // final message =
      //     location.alertsMessage ??
      //     (point == null
      //         ? 'Set a location on this tile'
      //         : 'No active alerts');
      final message = location.alertsMessage ?? 'No active alerts';
      return _Empty(message: message, icon: Icons.verified_outlined);
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: alerts.length.clamp(0, maxItems),
      itemBuilder: (context, index) {
        final alert = alerts[index];
        final severe = alert.severity.toLowerCase();
        final colour = severe.contains('severe') || severe.contains('extreme')
            ? const Color(0xFFFF5A5A)
            : severe.contains('moderate')
            ? const Color(0xFFFFB347)
            : const Color(0xFF58D68D);
        // FB Changed (20261212): show the issue time, the source and a tap
        // target that opens the official alert page when the feed gives one.
        // FB Changed (20261222): each alert now takes one line: a short colour
        // bar, the title, the source and issue time in small text, then the
        // open icon. The old two-line row is kept, commented, for history.
        /*
        return InkWell(
          onTap: alert.url == null ? null : () => _openAlert(alert.url!),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 4,
                  height: 34,
                  margin: const EdgeInsets.only(right: 8, top: 2),
                  color: colour,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alert.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _labelStyle(context, size: 13),
                      ),
                      Text(
                        _alertMeta(alert),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _labelStyle(context, size: 10.5),
                      ),
                    ],
                  ),
                ),
                if (alert.url != null)
                  const Icon(
                    Icons.open_in_new,
                    size: 11,
                    color: Colors.white54,
                  ),
              ],
            ),
          ),
        );
        */
        // FB Changed (20261222): one line per alert. The title shares the
        // line with the source and issue time, so more alerts fit in the
        // tile. Long text is cut with an ellipsis, never wrapped.
        return InkWell(
          // FB Changed (20261222): a press now opens the alert details dialog
          // with the covered area, full warning text and safety steps. The
          // official page opens from the dialog row. The old direct browser
          // opener is kept, commented, for history.
          // onTap: alert.url == null ? null : () => _openAlert(alert.url!),
          onTap: () => _openAlertDetails(context, alert),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 4,
                  height: 16,
                  margin: const EdgeInsets.only(right: 8),
                  color: colour,
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    alert.title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: _labelStyle(context, size: 13),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Text(
                    _alertMeta(alert),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: _labelStyle(context, size: 10.5),
                  ),
                ),
                // FB Changed (20261222): the row now opens the in-app alert
                // details, not the browser, so a chevron replaces the old
                // open-in-new icon and shows for every alert. The old block
                // is kept, commented, for history.
                /*
                if (alert.url != null)
                  const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.open_in_new,
                      size: 11,
                      color: Colors.white54,
                    ),
                  ),
                */
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: Colors.white54,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // FB Changed (20261222): opens the details dialog for one alert. A dialog
  // that fails to open is logged and never stops the tile.
  Future<void> _openAlertDetails(
    BuildContext context,
    WeatherAlert alert,
  ) async {
    // FB Changed (20261228): the live details dialog moved to the shared
    // _showLiveAlertDetails helper, so the Alerts tile and the local radar
    // alert tap use one dialog. The old body is kept, commented, for history.
    /*
    try {
      await showDialog<void>(
        context: context,
        // FB Changed (20261222): the details dialog follows controller
        // updates, so a changed or expired alert does not stay stale. The old
        // fixed builder is kept, commented, for history.
        // builder: (_) => AlertDetailDialog(
        //   alert: alert,
        //   hour12: controller.profile.hour12,
        // ),
        builder: (_) => AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            // FB Changed (20261226): old line kept, commented, for history.
            // for (final item in controller.alerts) {
            for (final item in location.alerts) {
              if (item.id == alert.id) {
                return AlertDetailDialog(
                  alert: item,
                  hour12: controller.profile.hour12,
                );
              }
            }
            return AlertListDialog(
              alerts: const <WeatherAlert>[],
              hour12: controller.profile.hour12,
            );
          },
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Alert details dialog failed: $error');
    }
    */
    await _showLiveAlertDetails(
      context,
      controller: controller,
      location: location,
      alert: alert,
    );
  }

  // FB Changed (20261213): alert times follow the 12/24-hour choice too.
  String _alertMeta(WeatherAlert alert) {
    // FB Changed (20261212): the label says issued, so use the sent time when
    // the feed has one. Fall back to onset only when sent is missing.
    final issued = alert.sent ?? alert.onset;
    if (issued == null) {
      return alert.source;
    }
    return '${alert.source} · issued '
        '${clock(issued.toLocal(), hour12: controller.profile.hour12)}';
  }

  // FB Changed (20261222): the tile now opens the alert details dialog, which
  // opens the official page from its row. The old direct browser opener is
  // kept, commented, for history.
  /*
  static Future<void> _openAlert(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.isScheme('https')) {
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        AppLog.instance.warn('Alert link did not open');
      }
    } catch (error) {
      AppLog.instance.warn('Alert link failed: $error');
    }
  }
  */
}

class _ImageTile extends StatefulWidget {
  const _ImageTile({
    required this.controller,
    required this.frames,
    required this.bounds,
    required this.message,
    this.framesLimit = 0,
    this.opacity = 1,
    this.zoom = 1,
    this.loopMs = 900,
    // FB Changed (20261213): a radar or satellite tile opens a large view.
    // The dialog's own copy is read only, so it cannot open another dialog.
    this.title = 'Radar',
    this.overlayKind,
    this.readOnly = false,
    // FB Changed (20261213): an optional line overlay for the local radar.
    this.border,
    // FB Changed (20261213): the white road image for the local radar.
    this.roads,
    // FB Changed (20261221): the county line image for the local radar map.
    // The city list was removed on request; the old line is kept, commented,
    // for history.
    this.counties,
    // FB Changed (20261228): the NWS warning and hazard map overlays for the
    // local radar.
    this.warnings,
    this.hazards,
    // this.cities = const <CityReference>[],
    // FB Changed (20261213): bundled country lines for the satellite tile.
    this.borders = const <List<LatLng>>[],
    // FB Changed (20261213): bundled state and province lines.
    this.stateLines = const <List<LatLng>>[],
    // FB Changed (20261214): when the frame was last fetched and when the
    // newest image last changed.
    this.freshness = const ImageFreshness(),
    // FB Changed (20261226): the feed state of the tile location and source,
    // so the large view shows the same feed as the tile.
    this.feed,
    // FB Changed (20261228): the location runtime, so the large view reads
    // live alert overlays.
    this.location,
  });

  final AppController controller;
  // FB Changed (20261226): feed state shared with the large view.
  final ImageFeedState? feed;
  // FB Changed (20261228): the live location runtime for the large view.
  final LocationRuntime? location;
  final List<ImageFrame> frames;
  final LatLngBounds? bounds;
  final String? message;
  // FB Changed (20261212): 0 means every frame. Opacity and zoom come from
  // the tile's JSON options and are clamped by the caller.
  final int framesLimit;
  final double opacity;
  final double zoom;
  // FB Changed (20261213): how long each frame stays on screen.
  final int loopMs;
  final String title;
  final _ImageOverlayKind? overlayKind;
  final bool readOnly;
  final ImageFrame? border;
  final ImageFrame? roads;
  // FB Changed (20261221): the county line image under the state lines.
  final ImageFrame? counties;
  // FB Changed (20261228): the NWS warning and hazard overlay images for the
  // local radar tile, drawn over the base map when the setting is on.
  final ImageFrame? warnings;
  final ImageFrame? hazards;
  // FB Changed (20261221): the city list was removed on request. The old line
  // is kept, commented, for history.
  // final List<CityReference> cities;
  final List<List<LatLng>> borders;
  final List<List<LatLng>> stateLines;
  final ImageFreshness freshness;

  int get visibleCount {
    if (framesLimit <= 0) {
      return frames.length;
    }
    return math.min(framesLimit, frames.length);
  }

  @override
  State<_ImageTile> createState() => _ImageTileState();
}

class _ImageTileState extends State<_ImageTile> {
  // FB Changed (20261213): a timer replaces the fixed 900 ms animation, so
  // the loop speed follows the owner's setting. Animated NOAA GIFs use the
  // same speed in _AnimatedGif below.
  Timer? _timer;
  int _frame = 0;
  // FB Changed (20261213): the expand button is brighter on hover.
  bool _hovering = false;
  // FB Changed (20261228): the map box key maps a tap on the local radar
  // image to the latitude and longitude under the finger.
  final GlobalKey _mapBoxKey = GlobalKey();
  // FB Changed (20261230): the alert area under the open details dialog is
  // highlighted on the map. This field is new.
  WeatherAlert? _highlightedAlert;
  // FB Changed (20261230): a 15 second clock drops ended alerts from the badge
  // and map without a new poll. This field is new.
  Timer? _alertClockTimer;

  // FB Changed (20261213): opens the radar or satellite frame in a large
  // dialog. The dialog listens to the controller, so new frames show up while
  // it is open.
  void _openLarge() {
    final kind = widget.overlayKind;
    if (kind == null) {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (context) => _ImageOverlay(
        controller: widget.controller,
        kind: kind,
        title: widget.title,
        framesLimit: widget.framesLimit,
        opacity: widget.opacity,
        loopMs: widget.loopMs,
        // FB Changed (20261226): the large view receives the tile's own feed
        // and overlays instead of reading the shared controller fields.
        feed: widget.feed,
        // FB Changed (20261228): the open large view follows live alert
        // overlays from the location runtime.
        location: widget.location,
        border: widget.border,
        roads: widget.roads,
        counties: widget.counties,
        borders: widget.borders,
        stateLines: widget.stateLines,
        // FB Changed (20261228): the alert overlays travel to the large view.
        warnings: widget.warnings,
        hazards: widget.hazards,
      ),
    );
  }

  // FB Changed (20261228): builds the alert badge for the local radar tile
  // from the alerts already loaded for the tile location. The badge shows the
  // count and the colour of the most serious alert. It returns null when this
  // is not a local radar tile, in the read-only large view, when the local
  // radar alert setting is off, or when the location has no active alert.
  Widget? _buildLocalRadarAlertBadge() {
    final location = widget.location;
    // FB Changed (20261230): the large radar view now shows the alert badge
    // too, so users can open all active alerts there. The old read-only guard
    // is kept, commented, for history.
    // if (widget.overlayKind != _ImageOverlayKind.localRadar ||
    //     widget.readOnly ||
    //     location == null ||
    //     !widget.controller.profile.showLocalRadarAlerts) {
    if (widget.overlayKind != _ImageOverlayKind.localRadar ||
        location == null ||
        !widget.controller.profile.showLocalRadarAlerts) {
      return null;
    }
    // FB Changed (20261228): the badge count now comes from every alert drawn
    // in the radar box, not only the location alert list. The old line is
    // kept, commented, for history.
    // final sorted = sortedAlertsNewestFirst(location.alerts);
    final sorted = widget.controller.localRadarAlertsInBox(location);
    if (sorted.isEmpty) {
      return null;
    }
    // FB Changed (20261228): the alert kind values run from warning to other,
    // so the first kind with an alert sets the badge colour.
    // FB Changed (20261228): the severity order is now written out here, like
    // the ticker order, so a later enum reorder cannot change the badge
    // colour. The old loop lines are kept, commented, for history.
    // var primaryKind = WeatherAlertKind.other;
    // for (final kind in WeatherAlertKind.values) {
    //   if (sorted.any((alert) => alert.kind == kind)) {
    //     primaryKind = kind;
    //     break;
    //   }
    // }
    var primaryKind = WeatherAlertKind.other;
    for (final kind in const <WeatherAlertKind>[
      WeatherAlertKind.warning,
      WeatherAlertKind.watch,
      WeatherAlertKind.advisory,
      WeatherAlertKind.statement,
      WeatherAlertKind.other,
    ]) {
      if (sorted.any((alert) => alert.kind == kind)) {
        primaryKind = kind;
        break;
      }
    }
    final accent = alertKindColor(primaryKind);
    // FB Changed (20261230): the badge now says if the count is at the set point
    // or in the radar view, and the tooltip gives both counts. The old lines
    // are kept, commented, for history.
    // final countLabel = alertCountLabel(sorted);
    // final summary = alertSummaryLabel(sorted);
    final scopeCounts = widget.controller.localRadarAlertScopeCounts(location);
    final countLabel = alertScopeCountLabel(
      atPoint: scopeCounts.atPoint,
      inView: sorted.length,
    );
    final summary = '${alertSummaryLabel(sorted)} · '
        '${scopeCounts.atPoint} at the set point · '
        '${sorted.length} in the radar view';
    final openHint = sorted.length > 1
        ? 'Press to see all alerts.'
        : 'Press to see the alert details.';
    return Semantics(
      container: true,
      button: true,
      label: '$summary. $openHint',
      child: Tooltip(
        message: summary,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            // FB Changed (20261228): the badge key lets tests find and press
            // the badge.
            // FB Changed (20261230): the large view keeps its own badge key so
            // tests can tell the two views apart. The old key line is kept,
            // commented, for history.
            // key: const ValueKey<String>('local-radar-alerts-badge'),
            key: ValueKey<String>(
              widget.readOnly
                  ? 'local-radar-alerts-badge-large'
                  : 'local-radar-alerts-badge',
            ),
            onTap: () => _openLocalRadarAlertDetails(),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              // FB Changed (20261228): a slightly larger badge gives a steadier
              // touch target, so a near miss is less likely to open the large
              // radar view. The old line is kept, commented, for history.
              // padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.62),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: accent.withValues(alpha: 0.7)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // FB Changed (20261228): the icon grows with the badge
                  // padding. The old line is kept, commented, for history.
                  // Icon(Icons.warning_amber_rounded, size: 13, color: accent),
                  Icon(Icons.warning_amber_rounded, size: 15, color: accent),
                  const SizedBox(width: 4),
                  Text(
                    countLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      // FB Changed (20261228): the count grows with the badge
                      // padding. The old line is kept, commented, for history.
                      // fontSize: 10.5,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // FB Changed (20261230): links a list row to the radar map. It closes the
  // list, finds the drawn area of the alert and keeps its highlight until the
  // Clear highlight button is pressed. This method is new.
  void _showLocalRadarAlertOnMap(
    AppController controller,
    LocationRuntime location,
    WeatherAlert chosen,
  ) {
    try {
      Navigator.of(context, rootNavigator: true).pop();
    } catch (error) {
      AppLog.instance.warn('Local radar alert show on map close failed: $error');
    }
    try {
      final area = controller.localRadarAlertAreaById(location, chosen.id);
      // FB Changed (20261230): an alert with no map area shows a short
      // message instead of a highlight that paints nothing. The old lines are
      // kept, commented, for history.
      // final highlight = area != null && area.areas.isNotEmpty ? area : chosen;
      // if (mounted) {
      //   setState(() => _highlightedAlert = highlight);
      // }
      if (area == null || area.areas.isEmpty) {
        if (mounted) {
          // FB Changed (20261230): a point alert without a polygon still has
          // a marker at the set point on the map, so the message names that
          // mark. The old lines are kept, commented, for history.
          // ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          //   const SnackBar(content: Text('This alert has no map area.')),
          // );
          final marked = controller
              .localRadarPointAlertsWithoutArea(location)
              .any((alert) => alert.id == chosen.id);
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                marked
                    ? 'This alert has no map area. It is marked at the set point.'
                    : 'This alert has no map area.',
              ),
            ),
          );
        }
        return;
      }
      if (mounted) {
        setState(() => _highlightedAlert = area);
      }
    } catch (error) {
      AppLog.instance.warn('Local radar alert show on map failed: $error');
    }
  }

  // FB Changed (20261228): opens the alert details from the badge. One active
  // alert opens its details dialog; two or more open the full alert list, the
  // same rule as the footer alert ticker. The dialog listens to the controller,
  // so a changed or expired alert does not stay stale. A dialog that fails to
  // open is logged and never stops the tile.
  Future<void> _openLocalRadarAlertDetails() async {
    final location = widget.location;
    if (location == null) {
      return;
    }
    final controller = widget.controller;
    // FB Changed (20261228): a single box alert opened from the badge loads
    // its full record by id, so the badge details match the map tap details.
    // These lines are new.
    final initial = controller.localRadarAlertsInBox(location);
    // FB Changed (20261229): every box-only alert in the badge list now loads
    // its full record by id, so a list of several alerts shows the same full
    // details as one alert and a map tap. The old single alert guard is kept,
    // commented, for history.
    // if (initial.length == 1 &&
    //     !location.alerts.any((item) => item.id == initial.first.id) &&
    //     !controller.localRadarAlertHasFullDetails(initial.first)) {
    //   unawaited(controller.loadLocalRadarAlertDetails(initial.first.id));
    // }
    // FB Changed (20261229): the box only alerts that need their full record
    // now come from the shared rule helper, so the pre-dialog prefetch and
    // the open dialog skip the same alerts. The old lines are kept,
    // commented, for history.
    // final locationAlertIds = <String>{
    //   for (final item in location.alerts) item.id,
    // };
    // for (final alert in initial) {
    //   if (locationAlertIds.contains(alert.id) ||
    //       controller.localRadarAlertHasFullDetails(alert)) {
    //     continue;
    //   }
    //   unawaited(controller.loadLocalRadarAlertDetails(alert.id));
    // }
    final initialToLoad = _localRadarAlertIdsToLoad(
      controller,
      location,
      initial,
      skipFailed: false,
    );
    for (final id in initialToLoad) {
      unawaited(controller.loadLocalRadarAlertDetails(id));
    }
    // FB Changed (20261230): remember the last single alert, so when it ends
    // the dialog shows the ended state with its last known details. This line
    // is new.
    WeatherAlert? lastSingle;
    try {
      await showDialog<void>(
        context: context,
        // FB Changed (20261230): a 15 second rebuild drops ended alerts while
        // the list stays open. The old builder line is kept, commented, for
        // history.
        // builder: (_) => AnimatedBuilder(
        // FB Changed (20261230): use the shared alert clock. The old call line
        // is kept, commented, for history.
        // builder: (_) => _LocalRadarAlertLive(
        builder: (_) => AlertLiveClock(
          builder: (context) => AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            // FB Changed (20261228): the badge list follows the same radar box
            // alerts as the badge count. The old line is kept, commented, for
            // history.
            // final current = sortedAlertsNewestFirst(location.alerts);
            final current = controller.localRadarAlertsInBox(location);
            // FB Changed (20261230): the list shows the point count, the radar
            // view count, a scope label on each row, and groups rows by kind.
            // These lines are new.
            final scopeCounts = controller.localRadarAlertScopeCounts(
              location,
            );
            final pointIds = controller
                .localRadarAlertsAtPoint(location)
                .map((item) => item.id)
                .toSet();
            final scopeById = <String, String>{
              for (final alert in current)
                alert.id: pointIds.contains(alert.id)
                    ? 'At the set point'
                    : 'In the radar view',
            };
            // FB Changed (20261230): each radar view row also shows its
            // distance from the set point, so rows can be judged by type and
            // distance. These lines are new.
            final distanceById = <String, String>{
              for (final alert in current)
                if (!pointIds.contains(alert.id))
                  alert.id: switch (controller.localRadarAlertNearestMiles(
                    location,
                    alert,
                  )) {
                    null => '',
                    0 => 'Less than 1 mi from the set point',
                    final miles => 'About $miles mi from the set point',
                  },
            };
            // FB Changed (20261229): a box only alert that appears while the
            // dialog is open now starts its full alert request after this
            // build, so the row loads its details without closing and
            // reopening the list. This line is new.
            _scheduleMissingLocalRadarAlertDetails(
              controller,
              location,
              current,
            );
            if (current.length == 1) {
              // FB Changed (20261228): show a loading or failure note while the
              // full alert record has no text yet. The old return lines are
              // kept, commented, for history.
              // return AlertDetailDialog(
              //   alert: current.first,
              //   hour12: controller.profile.hour12,
              // );
              final only = current.first;
              // FB Changed (20261230): keep the latest single alert record. This
              // line is new.
              lastSingle = only;
              // FB Changed (20261229): the loading or failure note now comes
              // from the shared helper, so the single badge alert and the
              // badge list use the same words. The old lines are kept,
              // commented, for history.
              // final notice = controller.localRadarAlertHasFullDetails(only)
              //     ? ''
              //     : controller.localRadarAlertDetailsLoading(only.id)
              //     ? 'Loading full alert details...'
              //     : controller.localRadarAlertDetailsFailed(only.id)
              //     ? 'Full alert details are not available right now.'
              //     : '';
              final notice = _localRadarAlertDetailsNotice(controller, only);
              return AlertDetailDialog(
                alert: only,
                hour12: controller.profile.hour12,
                notice: notice,
                // FB Changed (20261230): say if this alert is at the point or in
                // the radar view. This line is new.
                scopeText: controller
                        .localRadarAlertsAtPoint(location)
                        .any((item) => item.id == only.id)
                    ? 'At the set point'
                    : 'In the radar view',
              );
            }
            // FB Changed (20261230): a single alert that disappears keeps its
            // last known details with an ended banner. This block is new.
            if (current.isEmpty && lastSingle != null) {
              return AlertDetailDialog(
                alert: lastSingle!,
                hour12: controller.profile.hour12,
                notice: '',
                ended: true,
              );
            }
            // FB Changed (20261229): the badge list now shows the severity and
            // the loading or failure note of each alert, so a box-only alert
            // matches the single alert and map tap details. The old return
            // lines are kept, commented, for history.
            // return AlertListDialog(
            //   alerts: current,
            //   hour12: controller.profile.hour12,
            // );
            // FB Changed (20261229): each row note now comes from the shared
            // helper, so the badge list uses the same words as the map tap and
            // the single badge alert. The old lines are kept, commented, for
            // history.
            // final notices = <String, String>{};
            // for (final alert in current) {
            //   if (controller.localRadarAlertHasFullDetails(alert)) {
            //     continue;
            //   }
            //   if (controller.localRadarAlertDetailsLoading(alert.id)) {
            //     notices[alert.id] = 'Loading full alert details...';
            //   } else if (controller.localRadarAlertDetailsFailed(alert.id)) {
            //     notices[alert.id] =
            //         'Full alert details are not available right now.';
            //   }
            // }
            final notices = <String, String>{};
            for (final alert in current) {
              final notice = _localRadarAlertDetailsNotice(controller, alert);
              if (notice.isNotEmpty) {
                notices[alert.id] = notice;
              }
            }
            return AlertListDialog(
              alerts: current,
              hour12: controller.profile.hour12,
              showSeverity: true,
              notices: notices,
              // FB Changed (20261230): show scope counts, group by kind, label
              // each row and let a row send its area to the map. These lines
              // are new.
              scopeText: 'Counts: ${scopeCounts.atPoint} at the set point · '
                  '${current.length} in the radar view',
              scopeById: scopeById,
              // FB Changed (20261230): pass the distance text per row. This
              // line is new.
              distanceById: distanceById,
              groupByKind: true,
              onShowOnMap: (chosen) => _showLocalRadarAlertOnMap(
                controller,
                location,
                chosen,
              ),
            );
          },
        ),
      ),
        // FB Changed (20261230): this extra close came with the live clock
        // wrapper and is kept, commented, for history.
        // ),
      );
    } catch (error) {
      AppLog.instance.warn('Local radar alert details dialog failed: $error');
    }
  }

  // FB Changed (20261228): the local radar map alert dialog now uses the
  // shared _showLiveAlertDetails helper, and the tap handler moved its map
  // point conversion into _localRadarMapPointAt. The old lines are kept,
  // commented, for history.
  /*
  // FB Changed (20261228): opens the details dialog for the alert under a tap
  // on the local radar map. The dialog listens to the controller and looks the
  // alert up by id, so a changed alert updates and a gone alert shows the
  // empty alert list, the same rule as the Alerts tile. A failure is logged
  // and never stops the tile.
  Future<void> _openLocalRadarMapAlertDetails(WeatherAlert alert) async {
    final location = widget.location;
    if (location == null) {
      return;
    }
    final controller = widget.controller;
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            for (final item in location.alerts) {
              if (item.id == alert.id) {
                return AlertDetailDialog(
                  alert: item,
                  hour12: controller.profile.hour12,
                );
              }
            }
            return AlertListDialog(
              alerts: const <WeatherAlert>[],
              hour12: controller.profile.hour12,
            );
          },
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Local radar alert details dialog failed: $error');
    }
  }

  // FB Changed (20261228): handles a tap on the local radar image area. It
  // converts the finger position into the map point with the same linear
  // longitude and latitude box as the drawn plate carree map. A tap inside an
  // alert area opens that alert's details; any other tap keeps the old tile
  // behavior and opens the large view. In the read-only large view a tap
  // outside an alert area does nothing. The controller lookup keeps the
  // setting guard and the layer guards: a failed or paused layer has no image
  // and is not tappable, and the tap starts no load, so the busy guard stays.
  void _handleLocalRadarMapTap(TapUpDetails details) {
    WeatherAlert? alert;
    try {
      final location = widget.location;
      final bounds = widget.bounds;
      final box = _mapBoxKey.currentContext?.findRenderObject();
      if (location != null &&
          bounds != null &&
          box is RenderBox &&
          box.attached &&
          box.hasSize &&
          box.size.width > 0 &&
          box.size.height > 0) {
        final local = box.globalToLocal(details.globalPosition);
        final width = box.size.width;
        final height = box.size.height;
        final spanX = bounds.east - bounds.west;
        final spanY = bounds.north - bounds.south;
        if (local.dx >= 0 &&
            local.dx <= width &&
            local.dy >= 0 &&
            local.dy <= height &&
            spanX.abs() >= 0.0001 &&
            spanY.abs() >= 0.0001) {
          final longitude = bounds.west + (local.dx / width) * spanX;
          final latitude = bounds.north - (local.dy / height) * spanY;
          alert = widget.controller.localRadarAlertAtTap(
            location,
            LatLng(latitude, longitude),
          );
        }
      }
    } catch (error) {
      AppLog.instance.warn('Local radar alert tap failed: $error');
    }
    if (alert != null) {
      unawaited(_openLocalRadarMapAlertDetails(alert));
      return;
    }
    if (!widget.readOnly) {
      _openLarge();
    }
  }
  */

  // FB Changed (20261228): converts a finger position on the local radar image
  // into the map point with the same linear longitude and latitude box as the
  // drawn plate carree map. It returns null when the map box is not laid out,
  // the bounds are empty or the tap is outside the map box.
  LatLng? _localRadarMapPointAt(Offset globalPosition) {
    final bounds = widget.bounds;
    final box = _mapBoxKey.currentContext?.findRenderObject();
    if (bounds == null || box is! RenderBox || !box.attached || !box.hasSize) {
      return null;
    }
    final width = box.size.width;
    final height = box.size.height;
    final spanX = bounds.east - bounds.west;
    final spanY = bounds.north - bounds.south;
    if (width <= 0 ||
        height <= 0 ||
        spanX.abs() < 0.0001 ||
        spanY.abs() < 0.0001) {
      return null;
    }
    final local = box.globalToLocal(globalPosition);
    if (local.dx < 0 ||
        local.dx > width ||
        local.dy < 0 ||
        local.dy > height) {
      return null;
    }
    return LatLng(
      bounds.north - (local.dy / height) * spanY,
      bounds.west + (local.dx / width) * spanX,
    );
  }

  // FB Changed (20261230): opens one tapped alert with its area highlighted
  // while the details dialog stays open. The highlight clears when the dialog
  // closes. This method is new.
  Future<void> _openTappedLocalRadarAlert(
    LocationRuntime location,
    WeatherAlert alert,
  ) async {
    if (mounted) {
      // FB Changed (20261230): a zone alert has no polygon of its own, so use
      // the drawn area record with the same id for the highlight. The old line
      // is kept, commented, for history.
      // setState(() => _highlightedAlert = alert);
      final areaAlert = alert.areas.isEmpty
          ? widget.controller.localRadarAlertAreaById(location, alert.id)
          : null;
      // FB Changed (20261230): a point alert without a polygon has no area to
      // highlight, so open its details without an empty Clear highlight chip.
      // The old lines are kept, commented, for history.
      // final highlight =
      //     areaAlert != null && areaAlert.areas.isNotEmpty ? areaAlert : alert;
      // setState(() => _highlightedAlert = highlight);
      final highlight =
          areaAlert != null && areaAlert.areas.isNotEmpty ? areaAlert : alert;
      setState(
        () => _highlightedAlert = highlight.areas.isEmpty ? null : highlight,
      );
    }
    try {
      await _showLiveAlertDetails(
        context,
        controller: widget.controller,
        location: location,
        alert: alert,
        includeRadarAreas: true,
      );
    } finally {
      if (mounted) {
        setState(() => _highlightedAlert = null);
      }
    }
  }

  // FB Changed (20261230): when two or more alert areas overlap the tap, show
  // a choice list instead of always taking the most serious one. A dismissed
  // choice opens nothing. This method is new.
  Future<void> _chooseLocalRadarAlertAtTap(
    LocationRuntime location,
    List<WeatherAlert> hits,
  ) async {
    try {
      final chosen = await showDialog<WeatherAlert>(
        context: context,
        builder: (_) => _LocalRadarAlertChoiceDialog(alerts: hits),
      );
      if (chosen != null && mounted) {
        await _openTappedLocalRadarAlert(location, chosen);
      }
    } catch (error) {
      AppLog.instance.warn('Local radar alert choice failed: $error');
    }
  }

  // FB Changed (20261230): the tap handler from before the multi alert lookup
  // is kept, commented, for history. It is replaced below.
  /*
  // FB Changed (20261228): handles a tap on the local radar image area. A tap
  // inside an alert area opens that alert's details; any other tap keeps the
  // old tile behavior and opens the large view. In the read-only large view a
  // tap outside an alert area does nothing. The controller lookup keeps the
  // setting guard and the layer guards: a failed or paused layer has no image
  // and is not tappable, and the tap starts no load, so the busy guard stays.
  void _handleLocalRadarMapTap(TapUpDetails details) {
    final location = widget.location;
    WeatherAlert? alert;
    try {
      final point = _localRadarMapPointAt(details.globalPosition);
      if (location != null && point != null) {
        alert = widget.controller.localRadarAlertAtTap(location, point);
      }
    } catch (error) {
      AppLog.instance.warn('Local radar alert tap failed: $error');
    }
    if (alert != null && location != null) {
      unawaited(
        // FB Changed (20261228): the map tap dialog also follows the box alert
        // areas, so an alert away from the tile point keeps its details while
        // its layer stays shown and loaded.
        _showLiveAlertDetails(
          context,
          controller: widget.controller,
          location: location,
          alert: alert,
          includeRadarAreas: true,
        ),
      );
      return;
    }
    if (!widget.readOnly) {
      _openLarge();
    }
  }
  */

  // FB Changed (20261230): handles a tap on the local radar image area. A tap
  // near an alert area gets up to 12 pixels of slop, and a tap under several
  // overlapping alerts shows a choice list. Any other tap keeps the old tile
  // behavior and opens the large view. In the read-only large view a tap
  // outside an alert area does nothing. This handler replaces the old one.
  void _handleLocalRadarMapTap(TapUpDetails details) {
    final location = widget.location;
    var hits = const <WeatherAlert>[];
    try {
      final point = _localRadarMapPointAt(details.globalPosition);
      if (location != null && point != null) {
        // FB Changed (20261230): turn the 12 pixel tap slop into latitude and
        // longitude degrees for the shown map box. This block is new.
        var slopLat = 0.0;
        var slopLon = 0.0;
        final bounds = widget.bounds;
        final box = _mapBoxKey.currentContext?.findRenderObject();
        if (bounds != null &&
            box is RenderBox &&
            box.hasSize &&
            box.size.width > 0 &&
            box.size.height > 0) {
          const slopPixels = 12.0;
          slopLat =
              (bounds.north - bounds.south).abs() *
              (slopPixels / box.size.height);
          slopLon =
              (bounds.east - bounds.west).abs() *
              (slopPixels / box.size.width);
        }
        hits = widget.controller.localRadarAlertsAtTap(
          location,
          point,
          slopLat: slopLat,
          slopLon: slopLon,
        );
      }
    } catch (error) {
      AppLog.instance.warn('Local radar alert tap failed: $error');
    }
    if (hits.isNotEmpty && location != null) {
      if (hits.length == 1) {
        unawaited(_openTappedLocalRadarAlert(location, hits.first));
      } else {
        unawaited(_chooseLocalRadarAlertAtTap(location, hits));
      }
      return;
    }
    if (!widget.readOnly) {
      _openLarge();
    }
  }

  @override
  void initState() {
    super.initState();
    _startTimer();
    // FB Changed (20261230): local radar alert badges and areas refresh on a
    // 15 second clock, so an alert end time takes effect without the next
    // poll. These lines are new.
    if (widget.overlayKind == _ImageOverlayKind.localRadar) {
      _alertClockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) {
          setState(() {
            // FB Changed (20261230): a kept highlight clears when its alert
            // ends or leaves the shared list, so an old area cannot stay
            // painted. These lines are new.
            final highlighted = _highlightedAlert;
            final location = widget.location;
            if (highlighted != null && location != null) {
              final area = widget.controller.localRadarAlertAreaById(
                location,
                highlighted.id,
              );
              if (area == null || area.areas.isEmpty) {
                _highlightedAlert = null;
              }
            }
          });
        }
      });
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.visibleCount < 2) {
      return;
    }
    _timer = Timer.periodic(
      Duration(milliseconds: widget.loopMs.clamp(200, 5000)),
      (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _frame = (_frame + 1) % widget.visibleCount;
        });
      },
    );
  }

  @override
  void didUpdateWidget(covariant _ImageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.frames.length != oldWidget.frames.length ||
        widget.loopMs != oldWidget.loopMs ||
        widget.framesLimit != oldWidget.framesLimit) {
      _frame = 0;
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    // FB Changed (20261230): cancel the alert expiry clock with the tile. This
    // line is new.
    _alertClockTimer?.cancel();
    _alertClockTimer = null;
    super.dispose();
  }

  // FB Changed (20261214): the fetch line names the newest scan and the wall
  // clock time of the last successful fetch.
  String _fetchLine([DateTime? frameTime]) {
    final hour12 = widget.controller.profile.hour12;
    final fetched = widget.freshness.lastFetch;
    // FB Changed (20261214): the frame and fetch times now sit on two lines in
    // a left column, and the fetch time says Updated. The old line is kept for
    // history.
    // return 'Frame ${frameTime == null ? '—' : clock(frameTime, hour12: hour12)} '
    //     '· Got ${fetched == null ? '—' : clock(fetched, hour12: hour12)}';
    return 'Frame ${frameTime == null ? '—' : clock(frameTime, hour12: hour12)}\n'
        'Updated ${fetched == null ? '—' : clock(fetched, hour12: hour12)}';
  }

  // FB Changed (20261214): a failed fetch and a repeated image are different
  // problems, but both mean the loop is not showing new weather.
  String? _freshnessWarning({bool hasImage = true}) {
    if (widget.freshness.fetchFailed) {
      return hasImage ? 'Fetch failed · showing last image' : 'Fetch failed';
    }
    if (widget.freshness.isStale(DateTime.now())) {
      return 'No new image · ${age(widget.freshness.lastNew)}';
    }
    return null;
  }

  Color _warningColour() => widget.freshness.fetchFailed
      ? const Color(0xFFFF8A8A)
      : const Color(0xFFFFD08A);

  // FB Changed (20261228): the status note for the alert areas on the local
  // radar tile and its large view. The controller decides when the areas are
  // old, failed to load or paused. Other tiles and a failed read give no note.
  String? _alertStatusNote() {
    if (widget.overlayKind != _ImageOverlayKind.localRadar) {
      return null;
    }
    // FB Changed (20261228): the controller method handles its own errors and
    // returns null, so the tile wrapper needs no second try block. The old
    // lines are kept, commented, for history.
    // try {
    //   return widget.controller.localRadarAlertStatusNote(widget.location);
    // } catch (error) {
    //   AppLog.instance.warn('Local radar alert status note failed: $error');
    //   return null;
    // }
    return widget.controller.localRadarAlertStatusNote(widget.location);
  }

  @override
  Widget build(BuildContext context) {
    final frames = widget.frames;
    if (frames.isEmpty) {
      // FB Changed (20261214): an empty tile still says when the last fetch
      // happened, so the owner can tell a source failure from a slow start.
      final hint = Theme.of(
        context,
      ).colorScheme.onSurface.withValues(alpha: 0.55);
      final warning = _freshnessWarning(hasImage: false);
      // FB Changed (20261228): the empty tile content is kept in a local
      // variable, so the alert badge can sit over it while the radar image
      // is still loading or failed. The old return line is kept, commented,
      // for history.
      // return Column(
      final emptyContent = Column(
        children: [
          Expanded(
            child: _Empty(
              message: widget.message ?? 'Waiting for the first image',
              icon: Icons.map_outlined,
            ),
          ),
          // FB Changed (20261214): the left alignment matches the two time
          // lines in the loaded tile. The old line is kept for history.
          // Text(_fetchLine(), style: TextStyle(fontSize: 9, color: hint)),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                _fetchLine(),
                textAlign: TextAlign.left,
                // FB Changed (20261214): follow the tile text size.
                style: _labelStyle(context, size: 11).copyWith(color: hint),
              ),
            ),
          ),
          if (warning != null)
            Text(
              warning,
              textAlign: TextAlign.center,
              // FB Changed (20261214): follow the tile text size.
              style: _labelStyle(
                context,
                size: 11,
              ).copyWith(color: _warningColour()),
            ),
          const SizedBox(height: 2),
        ],
      );
      // FB Changed (20261228): the alert badge also shows while the radar
      // image is loading or failed, so active alerts stay one press away.
      // The badge keeps its own press for the alert details.
      final emptyBadge = _buildLocalRadarAlertBadge();
      if (emptyBadge == null) {
        return emptyContent;
      }
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          emptyContent,
          Positioned(top: 6, left: 6, child: emptyBadge),
        ],
      );
    }
    // FB Changed (20261212): old line kept for history.
    // final frame = frames[_frame.clamp(0, frames.length - 1)];
    // FB Changed (20261213): old lines kept for history. They took the first
    // frames, which are now the oldest, so a frames limit would hide the
    // newest scan.
    // final visible = widget.framesLimit <= 0
    //     ? frames
    //     : frames.take(widget.framesLimit).toList(growable: false);
    // FB Changed (20261213): a frames limit keeps the newest frames, and they
    // still play from the oldest of them to the newest.
    final visible =
        widget.framesLimit <= 0 || widget.framesLimit >= frames.length
        ? frames
        : frames.sublist(frames.length - widget.framesLimit);
    final frame = visible[_frame.clamp(0, visible.length - 1)];
    final animatedGif = _isGif(frame.bytes);
    // FB Changed (20261213): a WMS frame is drawn into the bounds box, so it
    // must fill that box. A self-mapped GIF is contained in the tile as before.
    final fit = widget.bounds == null ? BoxFit.contain : BoxFit.fill;
    // FB Changed (20261213): the NWS state lines are black on transparent.
    // This copy is tinted white so they show on the dark radar tile.
    final borderImage = widget.border == null
        ? null
        : Opacity(
            opacity: 0.55,
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
              child: Image.memory(
                widget.border!.bytes,
                fit: BoxFit.fill,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          );
    // FB Changed (20261213): the US Census road lines, tinted white so they
    // read on the dark radar. Roads sit under the state lines.
    final roadImage = widget.roads == null
        ? null
        : Opacity(
            opacity: 0.38,
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
              child: Image.memory(
                widget.roads!.bytes,
                key: const ValueKey<String>('local-radar-roads'),
                fit: BoxFit.fill,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          );
    // FB Changed (20261221): the county lines are tinted white at a lower
    // strength than the state lines, so the states stay easy to see. They sit
    // over the roads and under the state lines.
    final countyImage = widget.counties == null
        ? null
        : Opacity(
            opacity: 0.30,
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
              child: Image.memory(
                widget.counties!.bytes,
                key: const ValueKey<String>('local-radar-counties'),
                fit: BoxFit.fill,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          );
    // FB Changed (20261228): the NWS alert overlay images use the layer's own
    // colors and sit over the local radar map when the setting is on.
    final showRadarAlerts = widget.controller.profile.showLocalRadarAlerts;
    // FB Changed (20261230): the NWS raster alert layer images fill their
    // areas with a 60% colour, which hides the radar data. They are no longer
    // built or painted. The alert areas paint as vector outlines only, with
    // point markers for alerts without a polygon. The old switch and image
    // lines are kept, commented, for history.
    // // FB Changed (20261228): each alert layer follows its own switch, and the
    // // opacity slider sets how solid both layers look. The old line checked
    // // only the master switch and drew both layers at full opacity. It is kept,
    // // commented, for history.
    // // final warningImage = !showRadarAlerts || widget.warnings == null
    // final showRadarWarnings =
    //     showRadarAlerts &&
    //     widget.controller.profile.showLocalRadarAlertWarnings;
    // final showRadarHazards =
    //     showRadarAlerts &&
    //     widget.controller.profile.showLocalRadarAlertHazards;
    // FB Changed (20261228): the clamp now uses the shared profile limits, so
    // the tile, the slider and the saved value cannot drift apart. The old
    // lines are kept, commented, for history.
    // final radarAlertOpacity = widget.controller.profile.localRadarAlertOpacity
    //     .clamp(0.1, 1.0)
    //     .toDouble();
    final radarAlertOpacity = widget.controller.profile.localRadarAlertOpacity
        .clamp(localRadarAlertMinOpacity, localRadarAlertMaxOpacity)
        .toDouble();
    // final warningImage = !showRadarWarnings || widget.warnings == null
    //     ? null
    //     : Image.memory(
    //         widget.warnings!.bytes,
    //         key: const ValueKey<String>('local-radar-alerts-warnings'),
    //         fit: BoxFit.fill,
    //         gaplessPlayback: true,
    //         errorBuilder: (context, error, stack) => const SizedBox.shrink(),
    //       );
    // // FB Changed (20261228): the hazards layer follows its own switch. The old
    // // line is kept, commented, for history.
    // // final hazardImage = !showRadarAlerts || widget.hazards == null
    // final hazardImage = !showRadarHazards || widget.hazards == null
    //     ? null
    //     : Image.memory(
    //         widget.hazards!.bytes,
    //         key: const ValueKey<String>('local-radar-alerts-hazards'),
    //         fit: BoxFit.fill,
    //         gaplessPlayback: true,
    //         errorBuilder: (context, error, stack) => const SizedBox.shrink(),
    //       );
    // FB Changed (20261228): both alert layers now draw at the saved opacity.
    // The old block drew them at full opacity. It is kept, commented, for
    // history.
    /*
    final alertOverlay = (warningImage == null && hazardImage == null)
        ? null
        : IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (hazardImage != null) hazardImage,
                if (warningImage != null) warningImage,
              ],
            ),
          );
    */
    // FB Changed (20261230): the loaded alert areas now paint as vector shapes
    // with the legend colours, so an alert stays visible when the NWS raster
    // layer image is missing, empty or does not include it. The old overlay
    // block is kept, commented, for history.
    /*
    final alertOverlay = (warningImage == null && hazardImage == null)
        ? null
        : Opacity(
            // FB Changed (20261228): the key lets tests read the overlay
            // opacity on the tile and in the large view.
            key: const ValueKey<String>('local-radar-alerts-opacity'),
            opacity: radarAlertOpacity,
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (hazardImage != null) hazardImage,
                  if (warningImage != null) warningImage,
                ],
              ),
            ),
          );
    */
    final drawnAlerts =
        widget.overlayKind == _ImageOverlayKind.localRadar
        ? widget.controller.localRadarDrawnAlerts(widget.location)
        : const <WeatherAlert>[];
    // FB Changed (20261230): the overlay stack already ignores pointers, so
    // the alert areas need no second pointer guard. The old lines are kept,
    // commented, for history.
    // final alertAreas = drawnAlerts.isEmpty || widget.bounds == null
    //     ? null
    //     : IgnorePointer(
    //         child: CustomPaint(
    //           key: const ValueKey<String>('local-radar-alert-areas'),
    //           painter: _LocalRadarAlertAreasPainter(
    //             alerts: drawnAlerts,
    //             bounds: widget.bounds!,
    //           ),
    //         ),
    //       );
    final alertAreas = drawnAlerts.isEmpty || widget.bounds == null
        ? null
        : CustomPaint(
            key: const ValueKey<String>('local-radar-alert-areas'),
            painter: _LocalRadarAlertAreasPainter(
              alerts: drawnAlerts,
              bounds: widget.bounds!,
            ),
          );
    // FB Changed (20261230): point alerts without a polygon have no vector
    // area to draw, so mark them at the set point. This keeps every alert the
    // badge counts visible on the map when vector alert areas replace the
    // raster image. These lines are new.
    final markerLocation = widget.location;
    final markerPoint = markerLocation?.point;
    final pointMarkerAlerts =
        widget.overlayKind == _ImageOverlayKind.localRadar &&
            widget.bounds != null &&
            markerLocation != null &&
            markerPoint != null
        ? widget.controller.localRadarPointAlertsWithoutArea(markerLocation)
        : const <WeatherAlert>[];
    final alertPointMarkers = pointMarkerAlerts.isEmpty
        ? null
        : Semantics(
            label: pointMarkerAlerts.length == 1
                ? '1 alert at the set point has no map area and shows as a '
                      'point marker.'
                : '${pointMarkerAlerts.length} alerts at the set point have '
                      'no map area and show as point markers.',
            child: CustomPaint(
              key: const ValueKey<String>('local-radar-alert-points'),
              painter: _LocalRadarAlertPointsPainter(
                alerts: pointMarkerAlerts,
                point: markerPoint!,
                bounds: widget.bounds!,
              ),
            ),
          );
    // FB Changed (20261230): the overlay paints only the vector alert outlines
    // and point markers now. The raster alert layers are gone, so no alert
    // area has a fill. The old condition and child lines are kept, commented,
    // for history.
    // final alertOverlay =
    //     warningImage == null &&
    //         hazardImage == null &&
    //         alertAreas == null &&
    //         alertPointMarkers == null
    //     ? null
    //     : Opacity(
    //         // FB Changed (20261228): the key lets tests read the overlay
    //         // opacity on the tile and in the large view.
    //         key: const ValueKey<String>('local-radar-alerts-opacity'),
    //         opacity: radarAlertOpacity,
    //         child: IgnorePointer(
    //           child: Stack(
    //             fit: StackFit.expand,
    //             children: <Widget>[
    //               // FB Changed (20261230): one alert look at a time. When the
    //               // vector alert areas paint, the NWS raster alert layers are
    //               // not drawn too, so outlines and fills are not doubled. The
    //               // point alert markers paint with the vector areas or the
    //               // raster fallback, so an alert the badge counts never drops
    //               // off the map. The old child lines above are kept, commented,
    //               // for history.
    //               if (alertAreas != null)
    //                 alertAreas
    //               else ...<Widget>[
    //                 if (hazardImage != null) hazardImage,
    //                 if (warningImage != null) warningImage,
    //               ],
    //               if (alertPointMarkers != null) alertPointMarkers,
    //             ],
    //           ),
    //         ),
    //       );
    final alertOverlay =
        alertAreas == null && alertPointMarkers == null
        ? null
        : Opacity(
            // FB Changed (20261228): the key lets tests read the overlay
            // opacity on the tile and in the large view.
            key: const ValueKey<String>('local-radar-alerts-opacity'),
            opacity: radarAlertOpacity,
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (alertAreas != null) alertAreas,
                  if (alertPointMarkers != null) alertPointMarkers,
                ],
              ),
            ),
          );
    // FB Changed (20261230): build the tapped alert highlight and the compact
    // legend for the local radar alert layers. The highlight shows which area
    // was tapped, and the legend explains both layers with text and screen
    // reader labels. These lines are new.
    final highlightedAlert = _highlightedAlert;
    final alertHighlight =
        highlightedAlert != null &&
            widget.overlayKind == _ImageOverlayKind.localRadar &&
            widget.bounds != null
        ? IgnorePointer(
            child: CustomPaint(
              key: const ValueKey<String>('local-radar-alert-highlight'),
              painter: _AlertAreaPainter(
                alert: highlightedAlert,
                bounds: widget.bounds!,
                colour: alertKindColor(highlightedAlert.kind),
              ),
            ),
          )
        : null;
    // FB Changed (20261230): the legend shows when a vector alert outline or
    // a point alert marker paints on the local radar map. The raster layers
    // are no longer painted, so they no longer show the legend. The old lines
    // are kept, commented, for history.
    // final showAlertLegend =
    //     widget.overlayKind == _ImageOverlayKind.localRadar &&
    //     showRadarAlerts &&
    //     (warningImage != null ||
    //         hazardImage != null ||
    //         alertAreas != null ||
    //         alertPointMarkers != null);
    // FB Changed (20261230): the legend now also shows when the alert overlay
    // is on and an enabled NWS alert layer has loaded a frame, even when no
    // alert is active now, so a clear day still shows the moved legend beside
    // the frame and update times. The old condition lines are kept, commented,
    // for history.
    // final showAlertLegend =
    //     widget.overlayKind == _ImageOverlayKind.localRadar &&
    //     showRadarAlerts &&
    //     (alertAreas != null || alertPointMarkers != null);
    final showAlertLegend =
        widget.overlayKind == _ImageOverlayKind.localRadar &&
        showRadarAlerts &&
        (alertAreas != null ||
            alertPointMarkers != null ||
            widget.controller.localRadarAlertLegendShown(widget.location));
    // FB Changed (20261213): roads first, then the state lines on top.
    // FB Changed (20261221): the county lines sit between the roads and the
    // state lines. The old block is kept, commented, for history.
    /*
    final overlay = (roadImage == null && borderImage == null)
        ? null
        : Stack(
            fit: StackFit.expand,
            children: [
              if (roadImage != null) roadImage,
              if (borderImage != null) borderImage,
            ],
          );
    */
    final overlay =
        (roadImage == null && countyImage == null && borderImage == null)
        ? null
        : Stack(
            fit: StackFit.expand,
            children: [
              if (roadImage != null) roadImage,
              if (countyImage != null) countyImage,
              if (borderImage != null) borderImage,
            ],
          );
    // FB Changed (20261214): build the warning once for this frame.
    final freshnessWarning = _freshnessWarning();
    // FB Changed (20261228): build the alert area status note once for this
    // frame. It is null when the alert areas are current or the overlay is
    // off.
    final alertStatusNote = _alertStatusNote();
    final image = animatedGif
        // A NOAA RIDGE loop is one animated GIF. The decoder honours the
        // owner's loop speed.
        ? _AnimatedGif(
            key: ValueKey<String>(
              'gif-${frame.sourceId}-${frame.time.millisecondsSinceEpoch}',
            ),
            bytes: frame.bytes,
            frameMs: widget.loopMs,
            fit: fit,
          )
        : Image.memory(
            frame.bytes,
            fit: fit,
            gaplessPlayback: true,
            errorBuilder: (context, error, stack) =>
                const _Empty(message: 'Image could not be read'),
          );
    // FB Changed (20261213): old inner layer block kept for history. It gave
    // the land and the image different sizes, so a WMS frame with bounds did
    // not line up with the coastline.
    // if (widget.bounds != null)
    //   CustomPaint(
    //     painter: _LandPainter(
    //       rings: widget.controller.land.rings,
    //       bounds: widget.bounds!,
    //       colour: Colors.white.withValues(alpha: 0.25),
    //     ),
    //   ),
    // if (animatedGif)
    //   _AnimatedGif(
    //     key: ValueKey<String>(
    //       'gif-${frame.sourceId}-${frame.time.millisecondsSinceEpoch}',
    //     ),
    //     bytes: frame.bytes,
    //     frameMs: widget.loopMs,
    //   )
    // else
    //   Image.memory(
    //     frame.bytes,
    //     fit: BoxFit.contain,
    //     gaplessPlayback: true,
    //     errorBuilder: (context, error, stack) =>
    //         const _Empty(message: 'Image could not be read'),
    //   ),
    // FB Changed (20261213): old line kept for history. The map and the image
    // had different sizes inside this Stack.
    // return Stack(
    // FB Changed (20261214): the frame and update times move into a left
    // column beside the image. The old line is kept for history.
    // final content = Stack(
    // FB Changed (20261228): build the tile alert badge once for this frame.
    // It reads the alerts already loaded for the tile location.
    final alertBadge = _buildLocalRadarAlertBadge();
    final imageContent = Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          // FB Changed (20261228): a tap on the local radar image now checks
          // the alert areas under the finger before it opens the large view.
          // The old block is kept, commented, for history.
          /*
          child: Opacity(
            opacity: widget.opacity,
            child: ClipRect(
              child: Transform.scale(
                scale: widget.zoom,
                child: _FrameImage(
                  bounds: widget.bounds,
                  rings: widget.controller.land.rings,
                  colour: Colors.white.withValues(alpha: 0.25),
                  overlay: overlay,
                  lines: widget.borders,
                  stateLines: widget.stateLines,
                  // FB Changed (20261228): the NWS alert overlay sits over the
                  // map lines, so warnings stay easy to see.
                  alertOverlay: alertOverlay,
                  // FB Changed (20261221): the city labels were removed on
                  // request. The old line is kept, commented, for history.
                  // cities: widget.cities,
                  child: image,
                ),
              ),
            ),
          ),
          */
          child: GestureDetector(
            key: widget.overlayKind == _ImageOverlayKind.localRadar
                ? const ValueKey<String>('local-radar-map-tap')
                : null,
            behavior: HitTestBehavior.opaque,
            onTapUp:
                widget.overlayKind == _ImageOverlayKind.localRadar &&
                    widget.location != null
                ? _handleLocalRadarMapTap
                : null,
            child: Opacity(
              opacity: widget.opacity,
              child: ClipRect(
                child: Transform.scale(
                  scale: widget.zoom,
                  child: _FrameImage(
                    bounds: widget.bounds,
                    rings: widget.controller.land.rings,
                    colour: Colors.white.withValues(alpha: 0.25),
                    overlay: overlay,
                    lines: widget.borders,
                    stateLines: widget.stateLines,
                    // FB Changed (20261228): the NWS alert overlay sits over
                    // the map lines, so warnings stay easy to see.
                    alertOverlay: alertOverlay,
                    // FB Changed (20261230): draw the tapped alert area above
                    // the alert overlay. This line is new.
                    alertHighlight: alertHighlight,
                    // FB Changed (20261228): the map box key maps a tap on the
                    // image to the alert area bounds.
                    boxKey:
                        widget.overlayKind == _ImageOverlayKind.localRadar
                        ? _mapBoxKey
                        : null,
                    // FB Changed (20261221): the city labels were removed on
                    // request. The old line is kept, commented, for history.
                    // cities: widget.cities,
                    child: image,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            color: Colors.black.withValues(alpha: 0.45),
            // FB Changed (20261214): the last fetch time is always on screen,
            // with a warning when the source sends no new image or fails.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        frame.attribution,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    // FB Changed (20261214): the frame and update times moved
                    // to the left of the image, so this right side is empty.
                    // The old block is kept for history.
                    // const SizedBox(width: 6),
                    // Flexible(
                    //   child: Text(
                    //     _fetchLine(frame.time),
                    //     maxLines: 1,
                    //     overflow: TextOverflow.ellipsis,
                    //     textAlign: TextAlign.right,
                    //     style: const TextStyle(
                    //       fontSize: 9,
                    //       color: Colors.white70,
                    //     ),
                    //   ),
                    // ),
                  ],
                ),
                if (freshnessWarning != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      freshnessWarning,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        color: _warningColour(),
                      ),
                    ),
                  ),
                // FB Changed (20261228): a short note tells when the alert
                // areas are old, failed to load or paused. It shows on the
                // tile and in the large view, below the radar freshness note.
                if (alertStatusNote != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      alertStatusNote,
                      key: const ValueKey<String>(
                        'local-radar-alerts-status',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // FB Changed (20261228): a failed load note is red like a
                      // failed radar fetch; old and paused notes stay amber.
                      // The old single-colour style lines are kept, commented,
                      // for history.
                      // style: const TextStyle(
                      //   fontSize: 9,
                      //   color: Color(0xFFFFD08A),
                      // ),
                      style: TextStyle(
                        fontSize: 9,
                        color: alertStatusNote.endsWith(
                          localRadarAlertFailedSuffix,
                        )
                            ? const Color(0xFFFF8A8A)
                            : const Color(0xFFFFD08A),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        // FB Changed (20261228): the alert badge sits on the map corner of the
        // local radar tile. It is the last child, so it paints over the radar
        // image and its own press opens the alert details, not the large
        // radar view.
        if (alertBadge != null)
          Positioned(top: 6, left: 6, child: alertBadge),
        // FB Changed (20261230): the legend moved off the radar into the time
        // rail beside the frame and update times, so it no longer covers the
        // radar data. The old position lines are kept, commented, for history.
        // // FB Changed (20261230): the compact legend sits outside the alert
        // // overlay opacity, so its text keeps full contrast at any opacity.
        // // It is the last child and ignores pointers, so map taps pass through.
        // // These lines are new.
        // if (showAlertLegend)
        //   Positioned(
        //     top: 44,
        //     left: 6,
        //     child: IgnorePointer(
        //       child: _LocalRadarAlertLegend(opacity: radarAlertOpacity),
        //     ),
        //   ),
        // FB Changed (20261230): a highlighted area picked from the alert list
        // stays highlighted until this button clears it. These lines are new.
        if (_highlightedAlert != null &&
            widget.overlayKind == _ImageOverlayKind.localRadar &&
            widget.bounds != null)
          Positioned(
            top: 44,
            right: 6,
            child: Material(
              color: Colors.black.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                key: const ValueKey<String>(
                  'local-radar-alert-highlight-clear',
                ),
                onTap: () {
                  if (mounted) {
                    setState(() => _highlightedAlert = null);
                  }
                },
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  child: Text(
                    'Clear highlight',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    // FB Changed (20261214): the two times sit at the left edge, outside the
    // image. They stay visible when the image is dark or busy. A very narrow
    // tile has no room for a 94 px rail, so the same lines sit over the bottom
    // left corner instead of making the image zero width.
    // FB Changed (20261230): the alert colour legend now sits with the frame
    // and update times in that same space, never on the radar image. The wide
    // tile puts it in the left rail below the times. The narrow tile puts the
    // times and a short horizontal legend in a footer below the radar. The old
    // stack and rail lines are kept, commented, for history.
    /*
    final content = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 260) {
          return Stack(
            fit: StackFit.expand,
            children: [
              imageContent,
              Positioned(
                left: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  color: Colors.black.withValues(alpha: 0.55),
                  child: Text(
                    _fetchLine(frame.time),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 8,
                      height: 1.3,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 94,
              child: Padding(
                padding: const EdgeInsets.only(left: 6, right: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _fetchLine(frame.time),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9,
                      height: 1.4,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: imageContent),
          ],
        );
      },
    );
    */
    // FB Changed (20261230): the new time rail and footer layout applies to
    // the local radar tile only, so radar and satellite tiles keep their old
    // time placement. This line is new.
    final isLocalRadar = widget.overlayKind == _ImageOverlayKind.localRadar;
    final content = LayoutBuilder(
      builder: (context, constraints) {
        // FB Changed (20261230): non local radar image tiles keep the old time
        // layout from before this change. These lines are new.
        if (!isLocalRadar) {
          if (constraints.maxWidth < 260) {
            return Stack(
              fit: StackFit.expand,
              children: [
                imageContent,
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    color: Colors.black.withValues(alpha: 0.55),
                    child: Text(
                      _fetchLine(frame.time),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8,
                        height: 1.3,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 94,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, right: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _fetchLine(frame.time),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        height: 1.4,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: imageContent),
            ],
          );
        }
        if (constraints.maxWidth < 260) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: imageContent),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.55,
                ),
                child: Container(
                  key: const ValueKey<String>('local-radar-time-rail'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  color: Colors.black.withValues(alpha: 0.55),
                  child: SingleChildScrollView(
                    primary: false,
                    // FB Changed (20261230): SingleChildScrollView has no
                    // scrollbars parameter, so the old line is kept, commented,
                    // for history.
                    // scrollbars: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _fetchLine(frame.time),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            height: 1.3,
                            color: Colors.white70,
                          ),
                        ),
                        if (showAlertLegend) ...[
                          const SizedBox(height: 4),
                          _LocalRadarAlertLegend(
                            opacity: radarAlertOpacity,
                            horizontal: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey<String>('local-radar-time-rail'),
              width: 94,
              child: Padding(
                padding: const EdgeInsets.only(left: 6, right: 6),
                child: SingleChildScrollView(
                  primary: false,
                  // FB Changed (20261230): SingleChildScrollView has no
                  // scrollbars parameter, so the old line is kept, commented,
                  // for history.
                  // scrollbars: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 2),
                      Text(
                        _fetchLine(frame.time),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          height: 1.4,
                          color: Colors.white70,
                        ),
                      ),
                      if (showAlertLegend) ...[
                        const SizedBox(height: 6),
                        _LocalRadarAlertLegend(opacity: radarAlertOpacity),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: imageContent),
          ],
        );
      },
    );
    // FB Changed (20261213): a radar or satellite tile now opens a large live
    // view on a click. The dialog's read-only copy returns the content above.
    if (widget.readOnly || widget.overlayKind == null) {
      return content;
    }
    return Semantics(
      button: true,
      label: 'Open large ${widget.title} view',
      child: Tooltip(
        message: 'Open large ${widget.title} view',
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _openLarge,
            onHover: (value) {
              if (mounted && value != _hovering) {
                setState(() => _hovering = value);
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                content,
                Positioned(
                  top: 6,
                  right: 6,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _hovering ? 1 : 0.72,
                      duration: const Duration(milliseconds: 120),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: const Icon(
                          Icons.open_in_full,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// FB Changed (20261213): keeps a WMS frame and its land outline in the same
/// box. The frame is in EPSG:4326, so the outline uses the same linear
/// longitude and latitude scale as the image. Without this the coastline and
/// the radar echoes would not line up in a wide tile.
class _FrameImage extends StatelessWidget {
  const _FrameImage({
    required this.bounds,
    required this.rings,
    required this.colour,
    required this.child,
    this.overlay,
    // FB Changed (20261228): the NWS alert overlay above the map lines.
    this.alertOverlay,
    // FB Changed (20261230): the tapped alert area highlight. This parameter
    // is new.
    this.alertHighlight,
    // FB Changed (20261213): open country boundary lines drawn over the image.
    this.lines = const <List<LatLng>>[],
    // FB Changed (20261213): state and province lines, drawn under the country
    // lines.
    this.stateLines = const <List<LatLng>>[],
    // FB Changed (20261221): the city labels were removed on request. The old
    // line is kept, commented, for history.
    // this.cities = const <CityReference>[],
    // FB Changed (20261228): the map box key lets a tap find the map box size
    // and position. A null key leaves the old layout unchanged.
    this.boxKey,
  });

  final LatLngBounds? bounds;
  final List<List<LatLng>> rings;
  final Color colour;
  final Widget child;
  final Widget? overlay;
  // FB Changed (20261228): the NWS alert overlay above the map lines.
  final Widget? alertOverlay;
  // FB Changed (20261230): the tapped alert area highlight. This field is new.
  final Widget? alertHighlight;
  // FB Changed (20261228): the map box key lets a tap find the map box size
  // and position. A null key leaves the old layout unchanged.
  final Key? boxKey;
  final List<List<LatLng>> lines;
  final List<List<LatLng>> stateLines;
  // FB Changed (20261221): the city list was removed on request. The old line
  // is kept, commented, for history.
  // final List<CityReference> cities;

  @override
  Widget build(BuildContext context) {
    final box = bounds;
    if (box == null) {
      return child;
    }
    final spanX = (box.east - box.west).abs();
    final spanY = (box.north - box.south).abs();
    if (spanX < 0.0001 || spanY < 0.0001) {
      return child;
    }
    return Center(
      child: AspectRatio(
        // FB Changed (20261228): the map box key lets a tap find the map box
        // size and position. A null key leaves the old layout unchanged.
        key: boxKey,
        aspectRatio: spanX / spanY,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _LandPainter(
                rings: rings,
                bounds: box,
                colour: colour,
                plateCarree: true,
              ),
            ),
            child,
            // FB Changed (20261213): the state lines go under the country
            // lines, and both sit over the image so clouds cannot hide them.
            if (stateLines.isNotEmpty)
              Positioned.fill(
                child: CustomPaint(
                  key: const ValueKey<String>('state-lines'),
                  painter: _LandPainter(
                    rings: stateLines,
                    bounds: box,
                    colour: Colors.white.withValues(alpha: 0.28),
                    plateCarree: true,
                    strokeWidth: 0.6,
                  ),
                ),
              ),
            if (lines.isNotEmpty)
              Positioned.fill(
                child: CustomPaint(
                  key: const ValueKey<String>('country-lines'),
                  painter: _LandPainter(
                    rings: lines,
                    bounds: box,
                    colour: Colors.white.withValues(alpha: 0.5),
                    plateCarree: true,
                    strokeWidth: 0.9,
                  ),
                ),
              ),
            if (overlay != null) Positioned.fill(child: overlay!),
            // FB Changed (20261228): the NWS alert overlay sits over the map
            // lines, so warnings stay easy to see.
            if (alertOverlay != null)
              Positioned.fill(child: alertOverlay!),
            // FB Changed (20261230): the tapped alert highlight sits over the
            // alert overlay, so the choice stays easy to see. This block is
            // new.
            if (alertHighlight != null)
              Positioned.fill(child: alertHighlight!),
            // FB Changed (20261221): the city labels were removed on request
            // because the list was too small. The old block is kept,
            // commented, for history.
            /*
            if (cities.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey<String>('local-radar-cities'),
                    painter: CityLabelsPainter(cities: cities, bounds: box),
                  ),
                ),
              ),
            */
          ],
        ),
      ),
    );
  }
}

/// FB Changed (20261213): which live frames the large view should show.
enum _ImageOverlayKind { radar, localRadar, satellite }

/// FB Changed (20261213): the large radar or satellite view. It rebuilds from
/// the controller, so the frame, the time and the attribution stay current.
class _ImageOverlay extends StatelessWidget {
  const _ImageOverlay({
    required this.controller,
    required this.kind,
    required this.title,
    required this.framesLimit,
    required this.opacity,
    required this.loopMs,
    // FB Changed (20261226): the tile feed and overlay fields travel to the
    // large view, so each location and source keeps its own images.
    this.feed,
    this.border,
    this.roads,
    this.counties,
    // FB Changed (20261228): live location runtime for alert overlays.
    this.location,
    // FB Changed (20261228): the NWS alert overlays travel with the tile.
    this.warnings,
    this.hazards,
    this.borders = const <List<LatLng>>[],
    this.stateLines = const <List<LatLng>>[],
  });

  final AppController controller;
  final _ImageOverlayKind kind;
  final String title;
  final int framesLimit;
  final double opacity;
  final int loopMs;
  final ImageFeedState? feed;
  final ImageFrame? border;
  final ImageFrame? roads;
  final ImageFrame? counties;
  // FB Changed (20261228): live location runtime for alert overlays.
  final LocationRuntime? location;
  // FB Changed (20261228): the NWS warning and hazard overlays of the tile.
  final ImageFrame? warnings;
  final ImageFrame? hazards;
  final List<List<LatLng>> borders;
  final List<List<LatLng>> stateLines;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final width = math.min(media.width * 0.94, 1400.0);
    final height = math.min(media.height * 0.9, 980.0);
    final surface = controller.theme?.surface ?? const Color(0xFF0B1826);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: surface,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        height: height,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            // FB Changed (20261226): the large view reads the tile feed when
            // it has one. The old shared controller field reads are kept,
            // commented, for history.
            final feed = this.feed;
            final frames = feed != null
                ? feed.frames
                : switch (kind) {
                    _ImageOverlayKind.radar => controller.radarFrames,
                    _ImageOverlayKind.localRadar =>
                      controller.localRadarFrames,
                    _ImageOverlayKind.satellite => controller.satelliteFrames,
                  };
            final bounds = feed != null
                ? feed.bounds
                : switch (kind) {
                    _ImageOverlayKind.radar => controller.radarBounds,
                    _ImageOverlayKind.localRadar => controller.localRadarBounds,
                    _ImageOverlayKind.satellite => controller.satelliteBounds,
                  };
            final message = feed != null
                ? feed.message
                : switch (kind) {
                    _ImageOverlayKind.radar => controller.radarMessage,
                    _ImageOverlayKind.localRadar =>
                      controller.localRadarMessage,
                    _ImageOverlayKind.satellite => controller.satelliteMessage,
                  };
            // FB Changed (20261226): a tile feed never falls back to the
            // default location overlays. The old lines are kept, commented,
            // for history.
            // final border = kind == _ImageOverlayKind.localRadar
            //     ? (this.border ?? controller.localRadarBorder)
            //     : null;
            final border = kind == _ImageOverlayKind.localRadar
                ? (feed != null
                      ? this.border
                      : (this.border ?? controller.localRadarBorder))
                : null;
            // FB Changed (20261221): the large local radar view also shows the
            // county lines and the major city labels.
            // FB Changed (20261226): same as border, no default fallback when
            // the tile has its own feed. The old lines are kept, commented,
            // for history.
            // final counties = kind == _ImageOverlayKind.localRadar
            //     ? (this.counties ?? controller.localRadarCounties)
            //     : null;
            final counties = kind == _ImageOverlayKind.localRadar
                ? (feed != null
                      ? this.counties
                      : (this.counties ?? controller.localRadarCounties))
                : null;
            // FB Changed (20261228): the open large view reads live alert
            // overlays from the location runtime when it has one, so new
            // warnings, failures and the off switch show without reopening
            // the dialog. The old snapshot lines are kept, commented, for
            // history.
            // final warnings = kind == _ImageOverlayKind.localRadar
            //     ? (feed != null
            //           ? this.warnings
            //           : (this.warnings ?? controller.localRadarWarnings))
            //     : null;
            // final hazards = kind == _ImageOverlayKind.localRadar
            //     ? (feed != null
            //           ? this.hazards
            //           : (this.hazards ?? controller.localRadarHazards))
            //     : null;
            final liveLocation = kind == _ImageOverlayKind.localRadar
                ? location
                : null;
            final warnings = kind == _ImageOverlayKind.localRadar
                ? (liveLocation != null
                      ? liveLocation.localRadarWarnings
                      : (feed != null
                            ? this.warnings
                            : (this.warnings ??
                                  controller.localRadarWarnings)))
                : null;
            final hazards = kind == _ImageOverlayKind.localRadar
                ? (liveLocation != null
                      ? liveLocation.localRadarHazards
                      : (feed != null
                            ? this.hazards
                            : (this.hazards ??
                                  controller.localRadarHazards)))
                : null;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 4, 6),
                  child: Row(
                    children: [
                      Icon(
                        kind == _ImageOverlayKind.satellite
                            ? Icons.satellite_alt
                            : Icons.radar,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: onSurface,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: _ImageTile(
                      controller: controller,
                      title: title,
                      frames: frames,
                      border: border,
                      // FB Changed (20261228): the large view keeps the tile's
                      // overlay kind, so the alert status note treats it as a
                      // local radar view and not as another tile type.
                      overlayKind: kind,
                      // FB Changed (20261228): the large view gets the live
                      // location runtime, so its alert status note reads the
                      // same failure and pause state as the tile.
                      location: liveLocation,
                      // FB Changed (20261226): the overlay roads come from the
                      // tile feed. The old line is kept, commented, for
                      // history.
                      // roads: kind == _ImageOverlayKind.localRadar
                      //     ? controller.localRadarRoads
                      //     : null,
                      // FB Changed (20261226): with a tile feed, use only the
                      // tile roads, never the default location fallback. The
                      // old line is kept, commented, for history.
                      // roads: kind == _ImageOverlayKind.localRadar
                      //     ? (roads ?? controller.localRadarRoads)
                      //     : null,
                      roads: kind == _ImageOverlayKind.localRadar
                          ? (feed != null
                                ? roads
                                : (roads ?? controller.localRadarRoads))
                          : null,
                      counties: counties,
                      // FB Changed (20261228): pass the alert overlays to the
                      // large local radar view.
                      warnings: warnings,
                      hazards: hazards,
                      // FB Changed (20261221): the city labels were removed on
                      // request. The old lines are kept, commented, for
                      // history.
                      // cities: kind == _ImageOverlayKind.localRadar
                      //     ? controller.usCities
                      //     : const <CityReference>[],
                      // FB Changed (20261226): the satellite lines come from
                      // the tile. The old controller reads are kept, commented,
                      // for history.
                      // borders: kind == _ImageOverlayKind.satellite
                      //     ? controller.borders
                      //     : const <List<LatLng>>[],
                      // stateLines: kind == _ImageOverlayKind.satellite
                      //     ? controller.stateBorders
                      //     : const <List<LatLng>>[],
                      borders: kind == _ImageOverlayKind.satellite
                          ? borders
                          : const <List<LatLng>>[],
                      stateLines: kind == _ImageOverlayKind.satellite
                          ? stateLines
                          : const <List<LatLng>>[],
                      bounds: bounds,
                      message: message,
                      // FB Changed (20261214): the large view shows the same
                      // fetch state as the small tile.
                      // FB Changed (20261226): the freshness comes from the
                      // tile feed when present. The old switch is kept,
                      // commented, for history.
                      // freshness: switch (kind) {
                      //   _ImageOverlayKind.radar => controller.radarFreshness,
                      //   _ImageOverlayKind.localRadar =>
                      //     controller.localRadarFreshness,
                      //   _ImageOverlayKind.satellite =>
                      //     controller.satelliteFreshness,
                      // },
                      freshness: feed != null
                          ? feed.freshness
                          : switch (kind) {
                              _ImageOverlayKind.radar =>
                                controller.radarFreshness,
                              _ImageOverlayKind.localRadar =>
                                controller.localRadarFreshness,
                              _ImageOverlayKind.satellite =>
                                controller.satelliteFreshness,
                            },
                      framesLimit: framesLimit,
                      opacity: opacity,
                      // The large view shows the whole frame, not the tile crop.
                      zoom: 1,
                      loopMs: loopMs,
                      readOnly: true,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Live view. Press Esc or click outside to close.',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: onSurface.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                      Text(
                        clock(
                          DateTime.now(),
                          hour12: controller.profile.hour12,
                        ),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

bool _isGif(List<int> bytes) =>
    bytes.length > 3 &&
    bytes[0] == 0x47 &&
    bytes[1] == 0x49 &&
    bytes[2] == 0x46;

/// Draws each frame of an animated GIF at the owner's loop speed. Flutter's
/// Image widget plays a GIF at the speed inside the file; this widget lets the
/// loop speed setting win.
class _AnimatedGif extends StatefulWidget {
  const _AnimatedGif({
    super.key,
    required this.bytes,
    required this.frameMs,
    // FB Changed (20261213): a GIF inside a map box fills that box.
    this.fit = BoxFit.contain,
  });

  final List<int> bytes;
  final int frameMs;
  final BoxFit fit;

  @override
  State<_AnimatedGif> createState() => _AnimatedGifState();
}

class _AnimatedGifState extends State<_AnimatedGif> {
  final List<ui.Image> _images = <ui.Image>[];
  Timer? _timer;
  int _index = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(
        widget.bytes is Uint8List
            ? widget.bytes as Uint8List
            : Uint8List.fromList(widget.bytes),
      );
      final images = <ui.Image>[];
      for (var i = 0; i < codec.frameCount; i++) {
        final frame = await codec.getNextFrame();
        images.add(frame.image);
      }
      codec.dispose();
      if (!mounted) {
        for (final image in images) {
          image.dispose();
        }
        return;
      }
      setState(() => _images.addAll(images));
      _startTimer();
    } catch (_) {
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (_images.length < 2) {
      return;
    }
    _timer = Timer.periodic(
      Duration(milliseconds: widget.frameMs.clamp(200, 5000)),
      (_) {
        if (!mounted) {
          return;
        }
        setState(() => _index = (_index + 1) % _images.length);
      },
    );
  }

  @override
  void didUpdateWidget(covariant _AnimatedGif oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frameMs != widget.frameMs) {
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final image in _images) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const _Empty(message: 'Image could not be read');
    }
    if (_images.isEmpty) {
      return const _Empty(message: 'Loading radar loop');
    }
    return RawImage(
      image: _images[_index.clamp(0, _images.length - 1)],
      // FB Changed (20261213): old line kept for history.
      // fit: BoxFit.contain,
      fit: widget.fit,
    );
  }
}

// FB Changed (20261213): old painter kept for history. _LandPainter already
// draws open lines and supports plateCarree, so it now draws the borders too.
/*
class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.rings,
    required this.bounds,
    required this.colour,
  });

  final List<List<LatLng>> rings;
  final LatLngBounds bounds;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    if (rings.isEmpty) {
      return;
    }
    final spanX = bounds.east - bounds.west;
    final spanY = bounds.north - bounds.south;
    if (spanX.abs() < 0.0001 || spanY.abs() < 0.0001) {
      return;
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = colour;
    for (final ring in rings) {
      final path = Path();
      var started = false;
      for (final point in ring) {
        if (point.longitude < bounds.west ||
            point.longitude > bounds.east ||
            point.latitude < bounds.south ||
            point.latitude > bounds.north) {
          started = false;
          continue;
        }
        final offset = Offset(
          (point.longitude - bounds.west) / spanX * size.width,
          (bounds.north - point.latitude) / spanY * size.height,
        );
        if (!started) {
          path.moveTo(offset.dx, offset.dy);
          started = true;
        } else {
          path.lineTo(offset.dx, offset.dy);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.rings != rings ||
      oldDelegate.bounds.west != bounds.west ||
      oldDelegate.bounds.south != bounds.south ||
      oldDelegate.bounds.east != bounds.east ||
      oldDelegate.bounds.north != bounds.north ||
      oldDelegate.colour != colour;
}
*/

// FB Changed (20261230): builds the plate carree path of one alert area in the
// local radar map box. The first ring is the outer edge and any other rings
// are holes, so the even-odd fill rule cuts the holes out. It returns null
// when the area has no ring with three or more points or the box is empty.
// This helper is new.
// FB Changed (20261230): the area path helper now caches paths per area and
// map box, skips rings outside the view and simplifies very dense rings. Small
// screens redraw the same alert areas often, so this saves work. The old body
// is kept, commented, for history.
/*
Path? _localRadarAlertAreaPath(
  WeatherAlertArea area,
  LatLngBounds bounds,
  Size size,
) {
  final spanX = bounds.east - bounds.west;
  final spanY = bounds.north - bounds.south;
  if (spanX.abs() < 0.0001 || spanY.abs() < 0.0001) {
    return null;
  }
  final path = Path()..fillType = PathFillType.evenOdd;
  var hasRing = false;
  for (final ring in area.rings) {
    if (ring.length < 3) {
      continue;
    }
    hasRing = true;
    for (var i = 0; i < ring.length; i++) {
      final point = ring[i];
      final offset = Offset(
        (point.longitude - bounds.west) / spanX * size.width,
        (bounds.north - point.latitude) / spanY * size.height,
      );
      if (i == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    path.close();
  }
  return hasRing ? path : null;
}
*/
final Expando<Map<String, Path>> _localRadarAlertAreaPathCache =
    Expando<Map<String, Path>>('localRadarAlertAreaPath');

// FB Changed (20261230): true when a ring's latitude and longitude box touches
// the radar view, so a ring wholly outside the view is skipped. This helper is
// new.
bool _localRadarAlertRingVisible(List<LatLng> ring, LatLngBounds bounds) {
  var minLon = ring.first.longitude;
  var maxLon = ring.first.longitude;
  var minLat = ring.first.latitude;
  var maxLat = ring.first.latitude;
  for (final point in ring) {
    if (point.longitude < minLon) minLon = point.longitude;
    if (point.longitude > maxLon) maxLon = point.longitude;
    if (point.latitude < minLat) minLat = point.latitude;
    if (point.latitude > maxLat) maxLat = point.latitude;
  }
  return !(maxLon < bounds.west ||
      minLon > bounds.east ||
      maxLat < bounds.south ||
      minLat > bounds.north);
}

// FB Changed (20261230): drops points closer than the tolerance in screen
// pixels from the last kept point. Dense rings become light paths that look
// the same at screen size. The first and last points stay. This helper is new.
List<Offset> _localRadarAlertSimplifyRing(
  List<Offset> points,
  double tolerance,
) {
  if (points.length <= 64) {
    return points;
  }
  final limit = tolerance * tolerance;
  final kept = <Offset>[points.first];
  for (var i = 1; i < points.length; i++) {
    final point = points[i];
    final last = kept.last;
    final dx = point.dx - last.dx;
    final dy = point.dy - last.dy;
    if (i == points.length - 1 || dx * dx + dy * dy >= limit) {
      kept.add(point);
    }
  }
  return kept.length >= 3 ? kept : points;
}

// FB Changed (20261230): builds the plate carree path of one alert area in the
// local radar map box. The first ring is the outer edge and any other rings
// are holes, so the even-odd fill rule cuts the holes out. It returns null
// when the area has no ring with three or more points or the box is empty.
// The cached path is reused while the area and map box stay the same.
// This helper is new.
Path? _localRadarAlertAreaPath(
  WeatherAlertArea area,
  LatLngBounds bounds,
  Size size,
) {
  final spanX = bounds.east - bounds.west;
  final spanY = bounds.north - bounds.south;
  if (spanX.abs() < 0.0001 || spanY.abs() < 0.0001) {
    return null;
  }
  final key =
      '${bounds.west}|${bounds.south}|${bounds.east}|${bounds.north}|'
      '${size.width}|${size.height}';
  var cache = _localRadarAlertAreaPathCache[area];
  final cached = cache?[key];
  if (cached != null) {
    return cached;
  }
  final path = Path()..fillType = PathFillType.evenOdd;
  var hasRing = false;
  for (final ring in area.rings) {
    if (ring.length < 3) {
      continue;
    }
    if (!_localRadarAlertRingVisible(ring, bounds)) {
      continue;
    }
    final raw = <Offset>[
      for (final point in ring)
        Offset(
          (point.longitude - bounds.west) / spanX * size.width,
          (bounds.north - point.latitude) / spanY * size.height,
        ),
    ];
    final offsets = _localRadarAlertSimplifyRing(raw, 0.75);
    if (offsets.length < 3) {
      continue;
    }
    hasRing = true;
    for (var i = 0; i < offsets.length; i++) {
      final offset = offsets[i];
      if (i == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    path.close();
  }
  if (!hasRing) {
    return null;
  }
  if (cache == null) {
    cache = <String, Path>{};
    _localRadarAlertAreaPathCache[area] = cache;
  }
  if (cache.length >= 12) {
    cache.clear();
  }
  cache[key] = path;
  return path;
}

// FB Changed (20261230): draws an alert area outline with a second cue beyond
// colour: warnings are solid, watches are dashed, and advisories, statements
// and other alerts use shorter dashes or dots. This helper is new.
double _localRadarAlertDash(WeatherAlertKind kind) {
  switch (kind) {
    case WeatherAlertKind.warning:
      return 0;
    case WeatherAlertKind.watch:
      return 10;
    case WeatherAlertKind.advisory:
      return 5;
    case WeatherAlertKind.statement:
      return 3;
    case WeatherAlertKind.other:
      return 1.5;
  }
}

void _drawLocalRadarAlertOutline(
  Canvas canvas,
  Path path,
  WeatherAlertKind kind,
  Paint edge,
  Paint stroke,
) {
  final dash = _localRadarAlertDash(kind);
  if (dash <= 0) {
    canvas.drawPath(path, edge);
    canvas.drawPath(path, stroke);
    return;
  }
  final gap = kind == WeatherAlertKind.watch
      ? 6.0
      : kind == WeatherAlertKind.advisory
      ? 5.0
      : 4.0;
  for (final metric in path.computeMetrics()) {
    var distance = 0.0;
    var draw = true;
    while (distance < metric.length) {
      final step = draw ? dash : gap;
      final end = math.min(distance + step, metric.length);
      if (draw) {
        final part = metric.extractPath(distance, end);
        canvas.drawPath(part, edge);
        canvas.drawPath(part, stroke);
      }
      distance = end;
      draw = !draw;
    }
  }
}

// FB Changed (20261230): paints point alert markers at the set point for
// alerts that have no polygon of their own, so an alert the badge counts stays
// visible on the local radar map while vector alert areas are drawn. One
// target ring is drawn per alert in its kind colour, with the most serious
// kind in the centre. This class is new.
class _LocalRadarAlertPointsPainter extends CustomPainter {
  _LocalRadarAlertPointsPainter({
    required this.alerts,
    required this.point,
    required this.bounds,
  });

  final List<WeatherAlert> alerts;
  final LatLng point;
  final LatLngBounds bounds;

  @override
  void paint(Canvas canvas, Size size) {
    try {
      if (alerts.isEmpty) {
        return;
      }
      final spanX = bounds.east - bounds.west;
      final spanY = bounds.north - bounds.south;
      if (spanX.abs() < 0.0001 || spanY.abs() < 0.0001) {
        return;
      }
      final centre = Offset(
        (point.longitude - bounds.west) / spanX * size.width,
        (bounds.north - point.latitude) / spanY * size.height,
      );
      if (centre.dx < 0 ||
          centre.dy < 0 ||
          centre.dx > size.width ||
          centre.dy > size.height) {
        return;
      }
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      // Draw the outer rings first, so the most serious kind stays on top.
      for (var i = alerts.length - 1; i >= 0; i--) {
        final colour = alertKindColor(alerts[i].kind);
        final radius = 7.0 + i * 4.5;
        final edge = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..color = Colors.black.withValues(alpha: 0.65);
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = colour.withValues(alpha: 0.98);
        canvas.drawCircle(centre, radius, edge);
        canvas.drawCircle(centre, radius, stroke);
      }
      final topColour = alertKindColor(alerts.last.kind);
      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = topColour.withValues(alpha: 0.98);
      canvas.drawCircle(centre, 4.0, fill);
      canvas.restore();
    } catch (error) {
      AppLog.instance.warn('Local radar alert point marker failed: $error');
    }
  }

  @override
  bool shouldRepaint(covariant _LocalRadarAlertPointsPainter oldDelegate) =>
      oldDelegate.alerts != alerts ||
      oldDelegate.point.latitude != point.latitude ||
      oldDelegate.point.longitude != point.longitude ||
      oldDelegate.bounds.west != bounds.west ||
      oldDelegate.bounds.south != bounds.south ||
      oldDelegate.bounds.east != bounds.east ||
      oldDelegate.bounds.north != bounds.north;
}

// FB Changed (20261230): the old comment said the areas paint as a fill and an
// outline. The areas are now outline only, so the radar data stays clear. The
// old lines are kept, commented, for history.
// // FB Changed (20261230): paints every loaded local radar alert area as a fill
// // and a bright outline in the legend colour for its kind. This keeps the alert
// // FB Changed (20261230): paints every loaded local radar alert area as a fill
// // and a bright outline in the legend colour for its kind. This keeps the alert
// // areas visible on the radar map even when the NWS raster layer image is
// // missing, empty or does not include an alert. This class is new.
// FB Changed (20261230): paints every loaded local radar alert area as an
// outline in the legend colour and kind pattern, with no fill, so the radar
// data stays clear under the area. This keeps the alert areas visible on the
// radar map even when the NWS raster layer image is missing, empty or does not
// include an alert. This class is new.
class _LocalRadarAlertAreasPainter extends CustomPainter {
  _LocalRadarAlertAreasPainter({required this.alerts, required this.bounds});

  final List<WeatherAlert> alerts;
  final LatLngBounds bounds;

  @override
  void paint(Canvas canvas, Size size) {
    // FB Changed (20261230): the area path now comes from the shared helper,
    // so the painted areas and the tap highlight use one map projection and
    // holes cut out the same way. The old body is kept, commented, for history.
    /*
    final spanX = bounds.east - bounds.west;
    final spanY = bounds.north - bounds.south;
    if (alerts.isEmpty || spanX.abs() < 0.0001 || spanY.abs() < 0.0001) {
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final alert in alerts) {
      final colour = alertKindColor(alert.kind);
      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = colour.withValues(alpha: 0.26);
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.black.withValues(alpha: 0.55);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..color = colour.withValues(alpha: 0.98);
      for (final area in alert.areas) {
        final path = Path()..fillType = PathFillType.evenOdd;
        var hasRing = false;
        for (final ring in area.rings) {
          if (ring.length < 3) {
            continue;
          }
          hasRing = true;
          for (var i = 0; i < ring.length; i++) {
            final point = ring[i];
            final offset = Offset(
              (point.longitude - bounds.west) / spanX * size.width,
              (bounds.north - point.latitude) / spanY * size.height,
            );
            if (i == 0) {
              path.moveTo(offset.dx, offset.dy);
            } else {
              path.lineTo(offset.dx, offset.dy);
            }
          }
          path.close();
        }
        if (!hasRing) {
          continue;
        }
        canvas.drawPath(path, fill);
        canvas.drawPath(path, edge);
        canvas.drawPath(path, stroke);
      }
    }
    canvas.restore();
    */
    if (alerts.isEmpty) {
      return;
    }
    canvas.save();
    // FB Changed (20261230): the draw body now runs in a try/catch/finally, so
    // a bad area is logged and the canvas is always restored. This line is new.
    try {
    canvas.clipRect(Offset.zero & size);
    for (final alert in alerts) {
      final colour = alertKindColor(alert.kind);
      // FB Changed (20261230): the alert area is now outline only, with no
      // fill, so the alert colour never hides the radar data. The old fill
      // lines are kept, commented, for history.
      // final fill = Paint()
      //   ..style = PaintingStyle.fill
      //   // FB Changed (20261230): a lighter fill keeps the radar image under the
      //   // alert colour readable. The old alpha line is kept, commented, for
      //   // history.
      //   // ..color = colour.withValues(alpha: 0.26);
      //   ..color = colour.withValues(alpha: 0.16);
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.black.withValues(alpha: 0.55);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..color = colour.withValues(alpha: 0.98);
      for (final area in alert.areas) {
        final path = _localRadarAlertAreaPath(area, bounds, size);
        if (path == null) {
          continue;
        }
        // FB Changed (20261230): the alert area is outline only, so the fill
        // draw line is gone. The old line is kept, commented, for history.
        // canvas.drawPath(path, fill);
        // FB Changed (20261230): the outline now uses a kind pattern as a
        // second cue beyond colour. The old solid draw lines are kept,
        // commented, for history.
        // canvas.drawPath(path, edge);
        // canvas.drawPath(path, stroke);
        _drawLocalRadarAlertOutline(canvas, path, alert.kind, edge, stroke);
      }
    }
    // FB Changed (20261230): the old restore line is kept, commented, for
    // history, and the restore now runs in the finally block below.
    // canvas.restore();
    } catch (error) {
      AppLog.instance.warn('Local radar alert area paint failed: $error');
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LocalRadarAlertAreasPainter oldDelegate) =>
      oldDelegate.alerts != alerts ||
      oldDelegate.bounds.west != bounds.west ||
      oldDelegate.bounds.south != bounds.south ||
      oldDelegate.bounds.east != bounds.east ||
      oldDelegate.bounds.north != bounds.north;
}

// FB Changed (20261230): the old comment said the highlight has a light fill.
// The highlight is now outline only, so the radar data stays clear. The old
// lines are kept, commented, for history.
// // FB Changed (20261230): draws the tapped alert area as a bright outline and
// // a light fill on the local radar map. This class is new.
// FB Changed (20261230): draws the tapped alert area as a bright outline with
// no fill on the local radar map. This class is new.
class _AlertAreaPainter extends CustomPainter {
  _AlertAreaPainter({
    required this.alert,
    required this.bounds,
    required this.colour,
  });

  final WeatherAlert alert;
  final LatLngBounds bounds;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    // FB Changed (20261230): the area path now comes from the shared helper,
    // so the highlight and the painted alert areas use one map projection and
    // holes cut out the same way. The old body is kept, commented, for history.
    /*
    final spanX = bounds.east - bounds.west;
    final spanY = bounds.north - bounds.south;
    if (spanX.abs() < 0.0001 || spanY.abs() < 0.0001) {
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final fill = Paint()
      ..style = PaintingStyle.fill
      ..color = colour.withValues(alpha: 0.20);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black.withValues(alpha: 0.7);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..color = colour.withValues(alpha: 0.98);
    for (final area in alert.areas) {
      for (final ring in area.rings) {
        if (ring.length < 3) {
          continue;
        }
        final path = Path();
        var first = true;
        for (final point in ring) {
          final offset = Offset(
            (point.longitude - bounds.west) / spanX * size.width,
            (bounds.north - point.latitude) / spanY * size.height,
          );
          if (first) {
            path.moveTo(offset.dx, offset.dy);
            first = false;
          } else {
            path.lineTo(offset.dx, offset.dy);
          }
        }
        path.close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, edge);
        canvas.drawPath(path, stroke);
      }
    }
    canvas.restore();
    */
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // FB Changed (20261230): the draw body now runs in a try/catch/finally, so
    // a bad area is logged and the canvas is always restored. This line is new.
    try {
    // FB Changed (20261230): the tapped alert highlight is now outline only,
    // with no fill, so it never hides the radar data. The old fill lines are
    // kept, commented, for history.
    // final fill = Paint()
    //   ..style = PaintingStyle.fill
    //   ..color = colour.withValues(alpha: 0.20);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black.withValues(alpha: 0.7);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..color = colour.withValues(alpha: 0.98);
    for (final area in alert.areas) {
      final path = _localRadarAlertAreaPath(area, bounds, size);
      if (path == null) {
        continue;
      }
      // FB Changed (20261230): the tapped alert highlight is outline only, so
      // the fill draw line is gone. The old line is kept, commented, for
      // history.
      // canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
      canvas.drawPath(path, stroke);
    }
    // FB Changed (20261230): the old restore line is kept, commented, for
    // history, and the restore now runs in the finally block below.
    // canvas.restore();
    } catch (error) {
      AppLog.instance.warn('Local radar alert highlight paint failed: $error');
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _AlertAreaPainter oldDelegate) =>
      oldDelegate.alert != alert ||
      oldDelegate.colour != colour ||
      oldDelegate.bounds.west != bounds.west ||
      oldDelegate.bounds.south != bounds.south ||
      oldDelegate.bounds.east != bounds.east ||
      oldDelegate.bounds.north != bounds.north;
}

// FB Changed (20261230): the old legend class is kept, commented, for history.
// The new legend sits in the time rail beside the frame and update times and
// uses a compact vertical list that fits the rail, with a horizontal form for
// the narrow tile footer below the map. This class is new.
/*
// FB Changed (20261230): a compact legend for the local radar alert layers.
// It names both layers, explains each colour with visible text and one screen
// reader label, and sits on an opaque dark card outside the alert overlay
// opacity, so its contrast stays high at every chosen opacity. This class is
// new.
class _LocalRadarAlertLegend extends StatelessWidget {
  const _LocalRadarAlertLegend({required this.opacity});

  final double opacity;

  static const Color _background = Color(0xD9000000);
  static const Color _primaryText = Color(0xFFFFFFFF);
  static const Color _detailText = Color(0xFFE6EDF5);

  Widget _swatch(Color colour) => Container(
    width: 9,
    height: 9,
    margin: const EdgeInsets.only(right: 3),
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(2),
      border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final percent = (opacity.clamp(0.1, 1.0) * 100).round();
    final label =
        'Radar alert legend. Short-fuse warnings layer uses red for tornado, '
        'severe thunderstorm, flash flood and snow squall warnings. Watches '
        'and advisories layer uses amber for watches, green for advisories, '
        'blue for statements and grey for other alerts. Outlines are solid for '
        'warnings, dashed for watches and short dashes for the other kinds. '
        'Alert overlay opacity $percent percent.';
    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(
        child: Container(
          key: const ValueKey<String>('local-radar-alerts-legend'),
          width: 216,
          padding: const EdgeInsets.fromLTRB(7, 5, 7, 6),
          decoration: BoxDecoration(
            color: _background,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Radar alert layers',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _primaryText,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: <Widget>[
                  _swatch(alertKindColor(WeatherAlertKind.warning)),
                  const Expanded(
                    child: Text(
                      'Short-fuse warnings layer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _primaryText,
                      ),
                    ),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(left: 12, top: 1),
                child: Text(
                  'Red: tornado, severe storm, flash flood, snow squall',
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.2,
                    color: _detailText,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: <Widget>[
                  _swatch(alertKindColor(WeatherAlertKind.watch)),
                  _swatch(alertKindColor(WeatherAlertKind.advisory)),
                  _swatch(alertKindColor(WeatherAlertKind.statement)),
                  _swatch(alertKindColor(WeatherAlertKind.other)),
                  const Expanded(
                    child: Text(
                      'Watches and advisories layer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _primaryText,
                      ),
                    ),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(left: 12, top: 1),
                child: Text(
                  'Amber: watch · Green: advisory · Blue: statement · '
                  'Grey: other',
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.2,
                    color: _detailText,
                  ),
                ),
              ),
              // FB Changed (20261230): the legend names the outline patterns,
              // so the second cue does not depend on colour alone. These lines
              // are new.
              const Padding(
                padding: EdgeInsets.only(top: 3),
                child: Text(
                  'Outline: solid warning · dashed watch · short dash other',
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.2,
                    color: _detailText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
*/
class _LocalRadarAlertLegend extends StatelessWidget {
  const _LocalRadarAlertLegend({
    required this.opacity,
    this.horizontal = false,
  });

  final double opacity;
  // FB Changed (20261230): true lays the legend out as a short horizontal
  // block for the narrow tile footer below the map. This field is new.
  final bool horizontal;

  static const Color _background = Color(0xD9000000);
  static const Color _primaryText = Color(0xFFFFFFFF);
  static const Color _detailText = Color(0xFFE6EDF5);

  Widget _swatch(Color colour) => Container(
    width: 9,
    height: 9,
    margin: const EdgeInsets.only(right: 3),
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(2),
      border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
    ),
  );

  // FB Changed (20261230): one colour swatch with its kind name. This helper
  // is new.
  Widget _item(WeatherAlertKind kind, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      _swatch(alertKindColor(kind)),
      // FB Changed (20261230): the label is now flexible with an ellipsis, so
      // the narrow rail or a large text size never overflows. The old Text
      // lines are kept, commented, for history.
      // Text(
      //   label,
      //   maxLines: 1,
      //   softWrap: false,
      //   style: const TextStyle(
      //     fontSize: 10,
      //     fontWeight: FontWeight.w600,
      //     color: _primaryText,
      //   ),
      // ),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: _primaryText,
          ),
        ),
      ),
    ],
  );

  // FB Changed (20261230): the old comment said the rail is 82 px wide. The
  // rail is 94 px wide with 68 px of content room. The old lines are kept,
  // commented, for history.
  // // FB Changed (20261230): the vertical legend for the 82 px wide time rail.
  // // It lists the colour for each kind and the line pattern for each kind, and
  // // fits beside the two time lines. This helper is new.
  // FB Changed (20261230): the vertical legend for the narrow time rail. It
  // lists the colour for each kind and the line pattern for each kind, and
  // fits beside the two time lines. This helper is new.
  Widget _vertical() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const Text(
        'Radar alerts',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: _primaryText,
        ),
      ),
      const SizedBox(height: 3),
      _item(WeatherAlertKind.warning, 'Warning'),
      const Padding(
        padding: EdgeInsets.only(left: 12, top: 1),
        child: Text(
          'Tornado, severe storm, flash flood, snow squall',
          style: TextStyle(fontSize: 8.5, height: 1.2, color: _detailText),
        ),
      ),
      const SizedBox(height: 2),
      _item(WeatherAlertKind.watch, 'Watch'),
      const SizedBox(height: 1),
      _item(WeatherAlertKind.advisory, 'Advisory'),
      const SizedBox(height: 1),
      _item(WeatherAlertKind.statement, 'Statement'),
      const SizedBox(height: 1),
      _item(WeatherAlertKind.other, 'Other'),
      const SizedBox(height: 3),
      const Text(
        'Outline: solid warning, dashed watch, short dash other',
        style: TextStyle(fontSize: 8.5, height: 1.2, color: _detailText),
      ),
    ],
  );

  // FB Changed (20261230): the horizontal legend for the narrow tile footer
  // below the map. This helper is new.
  Widget _horizontal() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Wrap(
        spacing: 8,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          _item(WeatherAlertKind.warning, 'Warning'),
          _item(WeatherAlertKind.watch, 'Watch'),
          _item(WeatherAlertKind.advisory, 'Advisory'),
          _item(WeatherAlertKind.statement, 'Statement'),
          _item(WeatherAlertKind.other, 'Other'),
        ],
      ),
      const SizedBox(height: 2),
      const Text(
        'Outline: solid warning, dashed watch, short dash other',
        style: TextStyle(fontSize: 8.5, height: 1.2, color: _detailText),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final percent = (opacity.clamp(0.1, 1.0) * 100).round();
    // FB Changed (20261230): the screen reader label now gives the colour and
    // kind list and the outline patterns without the old layer names. The old
    // label lines are kept, commented, for history.
    // final label =
    //     'Radar alert legend. Short-fuse warnings layer uses red for tornado, '
    //     'severe thunderstorm, flash flood and snow squall warnings. Watches '
    //     'and advisories layer uses amber for watches, green for advisories, '
    //     'blue for statements and grey for other alerts. Outlines are solid for '
    //     'warnings, dashed for watches and short dashes for the other kinds. '
    //     'Alert overlay opacity $percent percent.';
    final label =
        'Radar alert legend. Red is a warning for tornado, severe storm, '
        'flash flood or snow squall. Amber is a watch, green is an advisory, '
        'blue is a statement and grey is another alert. Outlines are solid for '
        'warnings, dashed for watches and short dashes for the other kinds. '
        'Alert overlay opacity $percent percent.';
    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(
        child: Container(
          key: const ValueKey<String>('local-radar-alerts-legend'),
          // FB Changed (20261230): the legend now stretches across the time
          // rail instead of a fixed 216 px card on the map. The old width line
          // is kept, commented, for history.
          // width: 216,
          width: horizontal ? null : double.infinity,
          padding: const EdgeInsets.fromLTRB(6, 5, 6, 6),
          decoration: BoxDecoration(
            color: _background,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
          ),
          child: horizontal ? _horizontal() : _vertical(),
        ),
      ),
    );
  }
}


// FB Changed (20261230): the choice dialog shown when several local radar alert
// areas overlap the tap point. Each row keeps a stable key, and a tap returns
// the chosen alert. This class is new.
class _LocalRadarAlertChoiceDialog extends StatelessWidget {
  const _LocalRadarAlertChoiceDialog({required this.alerts});

  final List<WeatherAlert> alerts;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('local-radar-alert-choice'),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Choose an alert',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('local-radar-alert-choice-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Several alert areas touch this point. Choose one to open its '
                'details.',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                itemCount: alerts.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                itemBuilder: (context, index) {
                  final alert = alerts[index];
                  final colour = alertKindColor(alert.kind);
                  return ListTile(
                    key: Key('local-radar-alert-choice-${alert.id}'),
                    onTap: () => Navigator.of(context).pop(alert),
                    leading: Container(
                      width: 4,
                      height: 34,
                      color: colour,
                    ),
                    title: Text(
                      alert.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      alertKindLabel(alert.kind),
                      style: TextStyle(
                        fontSize: 11,
                        color: colour,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LandPainter extends CustomPainter {
  _LandPainter({
    required this.rings,
    required this.bounds,
    required this.colour,
    // FB Changed (20261213): a WMS frame in EPSG:4326 is not Mercator, so its
    // outline must use the same linear scale as the image.
    this.plateCarree = false,
    // FB Changed (20261213): country lines need a heavier stroke than the land
    // outline, so the width is a parameter.
    this.strokeWidth = 0.7,
  });

  final List<List<LatLng>> rings;
  final LatLngBounds bounds;
  final Color colour;
  final bool plateCarree;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (rings.isEmpty) {
      return;
    }
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = colour;
    for (final ring in rings) {
      final path = Path();
      var started = false;
      for (final point in ring) {
        if (point.longitude < bounds.west ||
            point.longitude > bounds.east ||
            point.latitude < bounds.south ||
            point.latitude > bounds.north) {
          started = false;
          continue;
        }
        // FB Changed (20261213): old line kept for history. It always used
        // Mercator, which did not match an EPSG:4326 WMS image.
        // final offset = Mercator.projectInBox(point, bounds, rect);
        final Offset offset;
        if (plateCarree) {
          final spanX = bounds.east - bounds.west;
          final spanY = bounds.north - bounds.south;
          offset = Offset(
            (point.longitude - bounds.west) /
                (spanX == 0 ? 1 : spanX) *
                size.width,
            (bounds.north - point.latitude) /
                (spanY == 0 ? 1 : spanY) *
                size.height,
          );
        } else {
          offset = Mercator.projectInBox(point, bounds, rect);
        }
        if (!started) {
          path.moveTo(offset.dx, offset.dy);
          started = true;
        } else {
          path.lineTo(offset.dx, offset.dy);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LandPainter oldDelegate) =>
      oldDelegate.rings != rings ||
      oldDelegate.bounds.west != bounds.west ||
      oldDelegate.bounds.south != bounds.south ||
      oldDelegate.bounds.east != bounds.east ||
      oldDelegate.bounds.north != bounds.north ||
      oldDelegate.colour != colour ||
      oldDelegate.plateCarree != plateCarree ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _CycloneTile extends StatelessWidget {
  // FB Changed (20261226): the tile takes its own point. The old constructor
  // line is kept, commented, for history.
  // const _CycloneTile({required this.controller});
  const _CycloneTile({required this.controller, required this.point});

  final AppController controller;
  // FB Changed (20261226): the tile's own point, or null when it has none.
  final LatLng? point;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): old lines kept, commented, for history. With a
    // point, the tile keeps only storms within 2500 km of it.
    // final storms = controller.storms;
    // if (storms.isEmpty) {
    //   return _Empty(
    //     message: controller.stormMessage ?? 'No active tropical storms',
    //     icon: Icons.cyclone,
    //   );
    // }
    // final point = controller.stationPoint;
    final allStorms = controller.storms;
    // FB Changed (20261226): old lines kept, commented, for history. A tile
    // with no point asks for a location on the tile instead of showing every
    // storm.
    // final point = this.point;
    // final storms = point == null
    //     ? allStorms
    //     : allStorms
    //           .where((storm) => _stormDistanceKm(point, storm) <= 2500)
    //           .toList(growable: false);
    final point = this.point;
    if (point == null) {
      return const _Empty(
        message: 'Set a location on this tile',
        icon: Icons.cyclone,
      );
    }
    final storms = allStorms
        .where((storm) => _stormDistanceKm(point, storm) <= 2500)
        .toList(growable: false);
    if (storms.isEmpty) {
      // FB Changed (20261226): a tile without a point returned above, so the
      // point is always here. The old lines are kept, commented, for history.
      // final message =
      //     controller.stormMessage ??
      //     (point != null && allStorms.isNotEmpty
      //         ? 'No tropical storms nearby'
      //         : 'No active tropical storms');
      final message =
          controller.stormMessage ??
          (allStorms.isNotEmpty
              ? 'No tropical storms nearby'
              : 'No active tropical storms');
      return _Empty(message: message, icon: Icons.cyclone);
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final storm in storms.take(3))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Icon(
                  Icons.cyclone,
                  size: 14,
                  color: storm.windKph > 119
                      ? const Color(0xFFFF5A5A)
                      : const Color(0xFFFFB347),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        storm.name,
                        overflow: TextOverflow.ellipsis,
                        // FB Changed (20261214): follow the tile text size.
                        style: _labelStyle(
                          context,
                          size: 14,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        // FB Changed (20261212): Saffir-Simpson categories are
                        // only correct for NHC basins. GDACS storms show the
                        // agency's own terms.
                        '${storm.windKph.toStringAsFixed(0)} km/h · '
                        '${storm.source == 'NHC' ? storm.category : (storm.classification ?? storm.alertLevel)}',
                        style: _labelStyle(context, size: 12),
                      ),
                    ],
                  ),
                ),
                // FB Changed (20261226): the point is always here after the
                // no-point return. The old condition line is kept, commented,
                // for history.
                // if (point != null)
                Text(
                  _distanceLabel(point, storm),
                  style: _labelStyle(context, size: 12),
                ),
              ],
            ),
          ),
        if (storms.any((storm) => controller.stormTracks.containsKey(storm.id)))
          Expanded(
            child: CustomPaint(
              painter: _TrackPainter(
                storms: storms,
                tracks: controller.stormTracks,
                point: point,
                colour: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
      ],
    );
  }

  // FB Changed (20261226): the distance helper is split out so the tile can
  // filter storms by its own point.
  static double _stormDistanceKm(LatLng point, Storm storm) {
    final dLat = storm.latitude - point.latitude;
    // FB Changed (20261212): scale longitude by latitude. A raw degree delta
    // was up to about twice too wide near the poles.
    final scale = math.cos(
      (storm.latitude + point.latitude) / 2 * math.pi / 180,
    );
    final dLon = (storm.longitude - point.longitude) * scale;
    return math.sqrt(dLat * dLat + dLon * dLon) * 111;
  }

  static String _distanceLabel(LatLng point, Storm storm) {
    // FB Changed (20261226): old line kept, commented, for history.
    // final km = math.sqrt(dLat * dLat + dLon * dLon) * 111;
    // return '${km.toStringAsFixed(0)} km';
    return '${_stormDistanceKm(point, storm).toStringAsFixed(0)} km';
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter({
    required this.storms,
    required this.tracks,
    required this.point,
    required this.colour,
  });

  final List<Storm> storms;
  final Map<String, StormTrack> tracks;
  final LatLng? point;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final points = <LatLng>[
      for (final storm in storms) LatLng(storm.latitude, storm.longitude),
      for (final track in tracks.values) ...track.lines.expand((line) => line),
      if (point != null) point!,
    ];
    if (points.length < 2) {
      return;
    }
    var south = points.first.latitude;
    var north = points.first.latitude;
    var west = points.first.longitude;
    var east = points.first.longitude;
    for (final item in points) {
      south = math.min(south, item.latitude);
      north = math.max(north, item.latitude);
      west = math.min(west, item.longitude);
      east = math.max(east, item.longitude);
    }
    final bounds = LatLngBounds(
      south: south - 1,
      west: west - 1,
      north: north + 1,
      east: east + 1,
    );
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = colour;
    for (final track in tracks.values) {
      for (final line in track.lines) {
        final path = Path();
        for (var i = 0; i < line.length; i++) {
          final offset = Mercator.projectInBox(line[i], bounds, rect);
          if (i == 0) {
            path.moveTo(offset.dx, offset.dy);
          } else {
            path.lineTo(offset.dx, offset.dy);
          }
        }
        canvas.drawPath(path, paint);
      }
    }
    for (final storm in storms) {
      final offset = Mercator.projectInBox(
        LatLng(storm.latitude, storm.longitude),
        bounds,
        rect,
      );
      canvas.drawCircle(offset, 3.5, Paint()..color = colour);
    }
    if (point != null) {
      final offset = Mercator.projectInBox(point!, bounds, rect);
      canvas.drawCircle(offset, 4, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackPainter oldDelegate) =>
      oldDelegate.storms != storms ||
      oldDelegate.tracks != tracks ||
      oldDelegate.point != point ||
      oldDelegate.colour != colour;
}

class _AirTile extends StatelessWidget {
  // FB Changed (20261226): the tile reads its own location runtime and point.
  // The old constructor line is kept, commented, for history.
  // const _AirTile({required this.controller});
  const _AirTile({
    required this.controller,
    required this.location,
    required this.point,
  });

  final AppController controller;
  // FB Changed (20261226): the runtime and point of this tile's location.
  final LocationRuntime location;
  final LatLng? point;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261226): old lines kept, commented, for history.
    // final air = controller.air;
    // if (air == null) {
    //   return _Empty(
    //     message: controller.airMessage ?? 'No air quality data',
    //     icon: Icons.air,
    //   );
    // }
    // FB Changed (20261226): a location tile with no point asks for a location
    // on the tile, even when the default runtime holds legacy data.
    if (point == null) {
      return const _Empty(message: 'Set a location on this tile', icon: Icons.air);
    }
    final air = location.air;
    if (air == null) {
      // FB Changed (20261226): the point is always here after the no-point
      // return. The old lines are kept, commented, for history.
      // final message =
      //     location.airMessage ??
      //     (point == null
      //         ? 'Set a location on this tile'
      //         : 'No air quality data');
      final message = location.airMessage ?? 'No air quality data';
      return _Empty(message: message, icon: Icons.air);
    }
    // FB Changed (20261213): old block kept for history. A one-row Air tile
    // overflowed when data arrived.
    // return Column(
    //   crossAxisAlignment: CrossAxisAlignment.start,
    //   mainAxisAlignment: MainAxisAlignment.center,
    //   children: [
    //     Text(
    //       air.pm25?.toStringAsFixed(0) ?? '--',
    //       style: _valueStyle(context, 36),
    //     ),
    //     Text('PM2.5 ${air.pm25Unit}', style: _labelStyle(context)),
    //     Text(air.band, style: _labelStyle(context)),
    //     Text(
    //       '${air.stationName} · ${air.distanceKm.toStringAsFixed(1)} km',
    //       maxLines: 1,
    //       overflow: TextOverflow.ellipsis,
    //       style: _labelStyle(context, size: 12),
    //     ),
    //   ],
    // );
    // FB Changed (20261227): the big value is PM2.5 when it is present, else
    // PM10, else "--". PM10 shows on a second line when PM2.5 is the big
    // value. The old lines are kept, commented, for history.
    // return FittedBox(
    //   fit: BoxFit.scaleDown,
    //   alignment: Alignment.centerLeft,
    //   child: Column(
    //     mainAxisSize: MainAxisSize.min,
    //     crossAxisAlignment: CrossAxisAlignment.start,
    //     children: [
    //       Text(
    //         air.pm25?.toStringAsFixed(0) ?? '--',
    //         style: _valueStyle(context, 36),
    //       ),
    //       Text('PM2.5 ${air.pm25Unit}', style: _labelStyle(context)),
    //       Text(air.band, style: _labelStyle(context)),
    //       Text(
    //         '${air.stationName} · ${air.distanceKm.toStringAsFixed(1)} km',
    //         maxLines: 1,
    //         overflow: TextOverflow.ellipsis,
    //         style: _labelStyle(context, size: 12),
    //       ),
    //     ],
    //   ),
    // );
    final pm25Value = air.pm25;
    final pm10Value = air.pm10;
    final String value;
    final String unitLabel;
    String? pm10Line;
    if (pm25Value != null) {
      value = pm25Value.toStringAsFixed(0);
      unitLabel = 'PM2.5 ${air.pm25Unit}';
      if (pm10Value != null) {
        pm10Line = 'PM10 ${pm10Value.toStringAsFixed(0)} ${air.pm10Unit}';
      }
    } else if (pm10Value != null) {
      value = pm10Value.toStringAsFixed(0);
      unitLabel = 'PM10 ${air.pm10Unit}';
    } else {
      value = '--';
      unitLabel = 'PM2.5 ${air.pm25Unit}';
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: _valueStyle(context, 36),
          ),
          Text(unitLabel, style: _labelStyle(context)),
          // FB Changed (20261227): the PM10 reading shows when PM2.5 is the
          // big value.
          if (pm10Line != null) Text(pm10Line, style: _labelStyle(context)),
          Text(air.band, style: _labelStyle(context)),
          Text(
            '${air.stationName} · ${air.distanceKm.toStringAsFixed(1)} km',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _labelStyle(context, size: 12),
          ),
        ],
      ),
    );
  }
}

/*
// FB Changed (20261231): the Open-Meteo tile and the shared forecast column
// widgets moved to lib/ui/tiles/forecast_tiles.dart. The old active lines are
// kept, commented, for history.
// FB Changed (20261228): the separate Open-Meteo forecast tile. Each day shows
// the low and high temperature, the maximum wind with its direction, and the
// precipitation chance with its type. The Open-Meteo credit line sits at the
// bottom of the tile and opens https://open-meteo.com/. This class is new.
// FB Changed (20261231): the wind is now the daily hourly average with the
// speed weighted mean direction, so it has the same meaning as the Tempest
// forecast tile. The old comment lines are kept above for history.
// FB Changed (20261231): the tile now puts each day on one line in six columns
// under an icon heading row: day, sky icon, conditions, precipitation chance
// and type, high and low temperature, and wind speed and direction. Related
// values stack inside their column. These comment lines are new.
class _OpenMeteoTile extends StatelessWidget {
  const _OpenMeteoTile({
    required this.location,
    required this.point,
    required this.units,
    required this.count,
  });

  final LocationRuntime location;
  final LatLng? point;
  final Units units;
  final int count;

  @override
  Widget build(BuildContext context) {
    final days = location.openMeteo?.days ?? const <OpenMeteoDay>[];
    final Widget body;
    if (point == null) {
      body = const _Empty(
        message: 'Set a location on this tile',
        icon: Icons.cloud_outlined,
      );
    } else if (days.isEmpty) {
      body = _Empty(
        message: location.openMeteoMessage ?? 'Forecast not loaded',
        icon: Icons.cloud_outlined,
      );
    } else {
      final shown = days.take(count).toList(growable: false);
      // FB Changed (20261231): the tile now has a heading row with an icon for
      // each column, so every day is one line in fixed columns. The old list
      // is kept, commented, for history.
      /*
      body = ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: shown.length,
        itemBuilder: (context, index) {
          final day = shown[index];
          return _OpenMeteoDayRow(
            key: ValueKey<String>(
              'open-meteo-day-${day.date.millisecondsSinceEpoch}',
            ),
            day: day,
            units: units,
          );
        },
      );
      */
      // FB Changed (20261231): a very short tile hides the heading row, so the
      // heading and divider never overflow the small body. The first column
      // version is kept, commented, for history.
      /*
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _OpenMeteoHeadingRow(),
          const SizedBox(height: 3),
          Container(
            height: 1,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.10),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: shown.length,
              itemBuilder: (context, index) {
                final day = shown[index];
                return _OpenMeteoDayRow(
                  key: ValueKey<String>(
                    'open-meteo-day-${day.date.millisecondsSinceEpoch}',
                  ),
                  day: day,
                  units: units,
                );
              },
            ),
          ),
        ],
      );
      */
      body = LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final Widget list = ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: shown.length,
            itemBuilder: (context, index) {
              final day = shown[index];
              return _OpenMeteoDayRow(
                key: ValueKey<String>(
                  'open-meteo-day-${day.date.millisecondsSinceEpoch}',
                ),
                day: day,
                units: units,
              );
            },
          );
          // FB Changed (20261231): the heading block takes 19 pixels, so below
          // 64 pixels the tile shows the list only. These lines are new.
          if (box.maxHeight < 64.0) {
            return list;
          }
          // FB Changed (20261231): the heading row now uses the shared forecast
          // column heading, so both forecast tiles have the same look. The old
          // call line is kept, commented, for history.
          // const _OpenMeteoHeadingRow(),
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // FB Changed (20261231): the Open-Meteo wind value is the daily
              // maximum, so the wind tooltip names it. The old line is kept,
              // commented, for history.
              // const _ForecastColumnHeadingRow(keyPrefix: 'open-meteo'),
              const _ForecastColumnHeadingRow(
                keyPrefix: 'open-meteo',
                // FB Changed (20261231): the Open-Meteo tile now shows the daily
                // average wind, like the Tempest tile, so the tooltip names the
                // average. The old line is kept, commented, for history.
                // windTooltip: 'Maximum wind speed and direction',
                windTooltip: 'Average wind speed and direction',
              ),
              const SizedBox(height: 3),
              Container(
                height: 1,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.10),
              ),
              const SizedBox(height: 2),
              Expanded(child: list),
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: body),
        const _OpenMeteoCredit(),
      ],
    );
  }
}

// FB Changed (20261231): the first Open-Meteo only column helpers are kept,
// commented, while both forecast tiles share one set below. These lines are
// new.
/*
// FB Changed (20261231): the flex shares of the six Open-Meteo tile columns.
// The order is day, sky icon, conditions, precipitation, temperature and wind.
// The heading row and every day row use the same shares, so their columns line
// up at any tile width. This constant is new.
const List<int> _openMeteoColumnFlex = <int>[16, 7, 24, 17, 11, 17];

// FB Changed (20261231): one cell of the Open-Meteo column layout. It gets a
// flex share of the row and scales its content down, so a narrow tile never
// overflows. The heading row and the day rows share it, so their columns line
// up. This widget is new.
class _OpenMeteoCell extends StatelessWidget {
  const _OpenMeteoCell({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: _openMeteoColumnFlex[index],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

// FB Changed (20261231): two values stacked inside one Open-Meteo column, such
// as the chance over the type, the high over the low, or the wind speed over
// the direction. An empty second value keeps a blank line, so the top values
// stay on the same line across all days. This widget is new.
class _OpenMeteoStack extends StatelessWidget {
  const _OpenMeteoStack({
    required this.top,
    required this.bottom,
    required this.topStyle,
    required this.bottomStyle,
  });

  final String top;
  final String bottom;
  final TextStyle topStyle;
  final TextStyle bottomStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Text(top, maxLines: 1, style: topStyle),
        Text(bottom.isEmpty ? ' ' : bottom, maxLines: 1, style: bottomStyle),
      ],
    );
  }
}
*/

// FB Changed (20261231): the flex shares of the six forecast tile columns. The
// Tempest forecast tile and the Open-Meteo forecast tile both use them. The
// order is day, sky icon, conditions, precipitation, temperature and wind. The
// heading row and every day row use the same shares, so their columns line up
// at any tile width. This constant is new.
const List<int> _forecastColumnFlex = <int>[16, 7, 24, 17, 11, 17];

// FB Changed (20261231): one cell of the shared forecast column layout. It gets
// a flex share of the row and scales its content down, so a narrow tile never
// overflows. The heading row and the day rows share it, so their columns line
// up. This widget is new.
class _ForecastColumnCell extends StatelessWidget {
  const _ForecastColumnCell({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: _forecastColumnFlex[index],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

// FB Changed (20261231): two values stacked inside one forecast column, such as
// the chance and amount over the type, the high over the low, or the wind
// speed over the direction. An empty second value keeps a blank line, so the
// top values stay on the same line across all days. This widget is new.
class _ForecastColumnStack extends StatelessWidget {
  const _ForecastColumnStack({
    required this.top,
    required this.bottom,
    required this.topStyle,
    required this.bottomStyle,
  });

  final String top;
  final String bottom;
  final TextStyle topStyle;
  final TextStyle bottomStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Text(top, maxLines: 1, style: topStyle),
        Text(bottom.isEmpty ? ' ' : bottom, maxLines: 1, style: bottomStyle),
      ],
    );
  }
}

// FB Changed (20261231): the heading row shared by both forecast tiles. Each
// column has an icon heading with a tooltip. The key prefix names the tile in
// the heading keys, such as forecast-heading-day or open-meteo-heading-day.
// This widget is new.
class _ForecastColumnHeadingRow extends StatelessWidget {
  // FB Changed (20261231): each tile now passes its own wind tooltip, so the
  // tooltip says if the wind value is the average or the maximum. The old
  // constructor line is kept, commented, for history.
  // const _ForecastColumnHeadingRow({required this.keyPrefix});
  const _ForecastColumnHeadingRow({
    required this.keyPrefix,
    required this.windTooltip,
  });

  final String keyPrefix;
  // FB Changed (20261231): the wind tooltip text for this tile. This line is
  // new.
  final String windTooltip;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    // FB Changed (20261231): the heading row has the same 2 pixel side padding
    // as a day row, so every heading sits exactly over its column. These lines
    // are new.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: <Widget>[
          _ForecastColumnCell(
            index: 0,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-day'),
              message: 'Day',
              child: Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: color,
              ),
            ),
          ),
          _ForecastColumnCell(
            index: 1,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-sky'),
              message: 'Sky',
              child: Icon(Icons.cloud_outlined, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 2,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-conditions'),
              message: 'Conditions',
              child: Icon(Icons.notes, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 3,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-precipitation'),
              message: 'Precipitation chance, amount and type',
              child: Icon(Icons.water_drop_outlined, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 4,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-temperature'),
              message: 'High and low temperature',
              child: Icon(Icons.thermostat, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 5,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-wind'),
              // FB Changed (20261231): the wind tooltip comes from the tile, so
              // it names the average or the maximum wind. The old line is kept,
              // commented, for history.
              // message: 'Wind speed and direction',
              message: windTooltip,
              child: Icon(Icons.air, size: 13, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// FB Changed (20261231): one shared day row for both forecast tiles. It keeps
// the row style of the Open-Meteo tile: one line in six columns under the icon
// headings, with the chance and amount over the type, the high over the low,
// and the wind speed over the direction. The key prefix names the tile in the
// sky icon key. This widget is new.
class _ForecastColumnDayRow extends StatelessWidget {
  const _ForecastColumnDayRow({
    super.key,
    required this.keyPrefix,
    required this.dayMs,
    required this.dayLabel,
    required this.icon,
    required this.iconLabel,
    required this.conditions,
    required this.precipitation,
    required this.precipitationType,
    required this.high,
    required this.low,
    required this.windSpeed,
    required this.windDirection,
  });

  final String keyPrefix;
  final int dayMs;
  final String dayLabel;
  final String icon;
  final String iconLabel;
  final String conditions;
  final String precipitation;
  final String precipitationType;
  final String high;
  final String low;
  final String windSpeed;
  final String windDirection;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Tooltip(
        message: conditions,
        // FB Changed (20261231): the conditions text is visible in its column,
        // so the tooltip does not repeat it to screen readers. This line is
        // new.
        excludeFromSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            _ForecastColumnCell(
              index: 0,
              child: Text(
                dayLabel,
                maxLines: 1,
                style: _labelStyle(context, size: 12),
              ),
            ),
            _ForecastColumnCell(
              index: 1,
              child: _ForecastIcon(
                key: ValueKey<String>('$keyPrefix-icon-$dayMs'),
                icon: icon,
                label: iconLabel,
              ),
            ),
            _ForecastColumnCell(
              index: 2,
              child: Text(
                conditions,
                maxLines: 1,
                style: _labelStyle(context, size: 11.5),
              ),
            ),
            _ForecastColumnCell(
              index: 3,
              child: _ForecastColumnStack(
                top: precipitation,
                bottom: precipitationType,
                topStyle: _labelStyle(
                  context,
                  size: 12,
                ).copyWith(fontWeight: FontWeight.w600),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
            _ForecastColumnCell(
              index: 4,
              child: _ForecastColumnStack(
                top: high,
                bottom: low,
                topStyle: _labelStyle(
                  context,
                  size: 12.5,
                ).copyWith(fontWeight: FontWeight.w600),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
            _ForecastColumnCell(
              index: 5,
              child: _ForecastColumnStack(
                top: windSpeed,
                bottom: windDirection,
                topStyle: _labelStyle(context, size: 12),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// FB Changed (20261231): the heading row class moved to the shared forecast
// column heading above. The old class is kept, commented, for history.
/*
// FB Changed (20261231): the heading row of the Open-Meteo tile. Each column
// has an icon heading with a tooltip, so the row is easy to read and needs
// little width. The day rows use the same column shares. This widget is new.
class _OpenMeteoHeadingRow extends StatelessWidget {
  const _OpenMeteoHeadingRow();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    // FB Changed (20261231): the heading row now has the same 2 pixel side
    // padding as a day row, so every heading sits exactly over its column. The
    // old return line is kept, commented, for history.
    // return Row(
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
      children: <Widget>[
        _OpenMeteoCell(
          index: 0,
          child: Tooltip(
            key: const ValueKey<String>('open-meteo-heading-day'),
            message: 'Day',
            child: Icon(Icons.calendar_today_outlined, size: 13, color: color),
          ),
        ),
        _OpenMeteoCell(
          index: 1,
          child: Tooltip(
            key: const ValueKey<String>('open-meteo-heading-sky'),
            message: 'Sky',
            child: Icon(Icons.cloud_outlined, size: 13, color: color),
          ),
        ),
        _OpenMeteoCell(
          index: 2,
          child: Tooltip(
            key: const ValueKey<String>('open-meteo-heading-conditions'),
            message: 'Conditions',
            child: Icon(Icons.notes, size: 13, color: color),
          ),
        ),
        _OpenMeteoCell(
          index: 3,
          child: Tooltip(
            key: const ValueKey<String>('open-meteo-heading-precipitation'),
            message: 'Precipitation chance and type',
            child: Icon(Icons.water_drop_outlined, size: 13, color: color),
          ),
        ),
        _OpenMeteoCell(
          index: 4,
          child: Tooltip(
            key: const ValueKey<String>('open-meteo-heading-temperature'),
            message: 'High and low temperature',
            child: Icon(Icons.thermostat, size: 13, color: color),
          ),
        ),
        _OpenMeteoCell(
          index: 5,
          child: Tooltip(
            key: const ValueKey<String>('open-meteo-heading-wind'),
            message: 'Wind speed and direction',
            child: Icon(Icons.air, size: 13, color: color),
          ),
        ),
      ],
      ),
    );
  }
}
*/

// FB Changed (20261228): one day row of the Open-Meteo forecast tile. This
// class is new.
class _OpenMeteoDayRow extends StatelessWidget {
  const _OpenMeteoDayRow({super.key, required this.day, required this.units});

  final OpenMeteoDay day;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final high = day.tempMaxC == null
        ? '—'
        : units.temperatureLabel(day.tempMaxC!, digits: 0);
    final low = day.tempMinC == null
        ? '—'
        : units.temperatureLabel(day.tempMinC!, digits: 0);
    // FB Changed (20261231): the tile now shows the daily hourly average wind
    // speed, like the Tempest forecast tile. The old line is kept, commented,
    // for history.
    // final speed = day.windMaxMps;
    final speed = day.windAvgMps;
    final direction = day.windDirectionDeg;
    // FB Changed (20261231): wind speed and direction now stack in one column,
    // and a day with no precipitation leaves out the None type. The old lines
    // are kept, commented, for history.
    // final wind = speed == null
    //     ? 'Wind —'
    //     : 'Wind ${direction == null ? '' : '${Units.compass(direction)} '}'
    //           '${units.windLabel(speed)}';
    final windSpeedText = speed == null ? '—' : units.windLabel(speed);
    // FB Changed (20261231): calm wind now hides the direction on both tiles,
    // through the shared helper. The old lines are kept, commented, for history.
    // final windDirectionText = speed == null || direction == null
    //     ? ''
    //     : Units.compass(direction);
    final windDirectionText = _forecastWindDirectionLabel(speed, direction);
    final chance = day.precipProbabilityMax;
    final chanceText = chance == null
        ? '—'
        : '${chance.round().clamp(0, 100)}%';
    // FB Changed (20261231): the precipitation column now shows the rain total
    // after the chance, like the Tempest forecast tile. A missing total shows a
    // dash. These lines are new.
    final precipTotal = day.precipitationSumMm;
    final amountText = precipTotal == null
        ? '—'
        : units.rainLabel(precipTotal, digits: 1);
    // final precipitation = '$chanceText ${day.precipitationType}';
    // FB Changed (20261231): the type now follows the shared dry day rule, so a
    // rainy sky code with no chance and no rain total shows no type, like the
    // Tempest tile. The old lines are kept, commented, for history.
    // final precipitationType = day.precipitationType == 'None'
    //     ? ''
    //     : day.precipitationType;
    final precipitationType = _forecastPrecipTypeLabel(
      day.precipitationType,
      chance: chance,
      amountMm: precipTotal,
    );
    // FB Changed (20261231): each day row now matches the Tempest forecast
    // tile style and shows a sky icon from the WMO weather code. The first
    // line holds the date, icon, precipitation chance and type, and the high
    // and low. The second line holds the wind and the conditions text. The old
    // row is kept, commented, for history.
    /*
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      // FB Changed (20261228): the row tooltip shows the official WMO weather
      // description, so the conditions text has a visible use. The old return
      // line is kept, commented, for history.
      // child: Column(
      child: Tooltip(
        message: day.conditions,
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 64,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    dayShort(day.date),
                    maxLines: 1,
                    style: _labelStyle(context, size: 12),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$high / $low',
                    maxLines: 1,
                    style: _labelStyle(context, size: 13.5).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  wind,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _labelStyle(context, size: 11.5),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    precipitation,
                    maxLines: 1,
                    style: _labelStyle(context, size: 11.5),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
    */
    // FB Changed (20261231): the old six-column return is kept, commented,
    // while the row moves to the shared forecast column row. These lines are
    // new.
    /*
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Tooltip(
        message: day.conditions,
        // FB Changed (20261231): the conditions text is visible in its column
        // now, so the tooltip does not repeat it to screen readers. This line
        // is new.
        excludeFromSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            _OpenMeteoCell(
              index: 0,
              child: Text(
                dayShort(day.date),
                maxLines: 1,
                style: _labelStyle(context, size: 12),
              ),
            ),
            _OpenMeteoCell(
              index: 1,
              child: _ForecastIcon(
                key: ValueKey<String>(
                  'open-meteo-icon-${day.date.millisecondsSinceEpoch}',
                ),
                icon: openMeteoWeatherIcon(day.weatherCode),
                label: day.conditions,
              ),
            ),
            _OpenMeteoCell(
              index: 2,
              child: Text(
                day.conditions,
                maxLines: 1,
                style: _labelStyle(context, size: 11.5),
              ),
            ),
            _OpenMeteoCell(
              index: 3,
              child: _OpenMeteoStack(
                top: chanceText,
                bottom: precipitationType,
                topStyle: _labelStyle(
                  context,
                  size: 12,
                ).copyWith(fontWeight: FontWeight.w600),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
            _OpenMeteoCell(
              index: 4,
              child: _OpenMeteoStack(
                top: high,
                bottom: low,
                topStyle: _labelStyle(
                  context,
                  size: 12.5,
                ).copyWith(fontWeight: FontWeight.w600),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
            _OpenMeteoCell(
              index: 5,
              child: _OpenMeteoStack(
                top: windSpeedText,
                bottom: windDirectionText,
                topStyle: _labelStyle(context, size: 12),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
          ],
        ),
      ),
    );
    */
    // FB Changed (20261231): the row now uses the shared forecast column row,
    // so the Tempest forecast tile and the Open-Meteo tile have the same look.
    // The old six-column return above is kept, commented, for history.
    return _ForecastColumnDayRow(
      keyPrefix: 'open-meteo',
      dayMs: day.date.millisecondsSinceEpoch,
      dayLabel: dayShort(day.date),
      icon: openMeteoWeatherIcon(day.weatherCode),
      iconLabel: day.conditions,
      conditions: day.conditions,
      precipitation: '$chanceText $amountText',
      precipitationType: precipitationType,
      high: high,
      low: low,
      windSpeed: windSpeedText,
      windDirection: windDirectionText,
    );
    /*
    // FB Changed (20261231): a narrow tile uses a compact row, so the date, icon
    // and temperatures never overflow the tile. The normal row stays below.
    // These lines are new.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxWidth < 190.0) {
          return Container(
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(
                alpha: 0.06,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Tooltip(
              message: day.conditions,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      _ForecastIcon(
                        key: ValueKey<String>(
                          'open-meteo-icon-${day.date.millisecondsSinceEpoch}',
                        ),
                        icon: openMeteoWeatherIcon(day.weatherCode),
                        label: day.conditions,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                dayShort(day.date),
                                maxLines: 1,
                                style: _labelStyle(context, size: 12),
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '$high / $low',
                                maxLines: 1,
                                style: _labelStyle(context, size: 13.5)
                                    .copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      precipitation,
                      maxLines: 1,
                      style: _labelStyle(context, size: 11.5),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      wind,
                      maxLines: 1,
                      style: _labelStyle(context, size: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Tooltip(
        message: day.conditions,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                SizedBox(
                  width: 64,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      dayShort(day.date),
                      maxLines: 1,
                      style: _labelStyle(context, size: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _ForecastIcon(
                  key: ValueKey<String>(
                    'open-meteo-icon-${day.date.millisecondsSinceEpoch}',
                  ),
                  icon: openMeteoWeatherIcon(day.weatherCode),
                  label: day.conditions,
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      precipitation,
                      maxLines: 1,
                      style: _labelStyle(context, size: 11.5),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$high / $low',
                      maxLines: 1,
                      style: _labelStyle(context, size: 13.5).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 1),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: Text(
                    wind,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _labelStyle(context, size: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  flex: 3,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      day.conditions,
                      maxLines: 1,
                      style: _labelStyle(context, size: 11.5),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
      },
    );
    */
  }
}

// FB Changed (20261228): the credit line on the Open-Meteo forecast tile. The
// Open-Meteo licence asks for a link next to displayed data. This class is
// new.
class _OpenMeteoCredit extends StatelessWidget {
  const _OpenMeteoCredit();

  Future<void> _openOpenMeteo() async {
    try {
      final opened = await launchUrl(
        Uri.parse(openMeteoHomeUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        AppLog.instance.warn('Open-Meteo link did not open: $openMeteoHomeUrl');
      }
    } catch (error) {
      AppLog.instance.warn('Open-Meteo link failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: openMeteoAttribution,
      child: Tooltip(
        message: 'Open open-meteo.com',
        child: InkWell(
          key: const ValueKey<String>('open-meteo-attribution'),
          onTap: _openOpenMeteo,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Align(
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  openMeteoAttribution,
                  maxLines: 1,
                  style: _labelStyle(context, size: 10).copyWith(
                    color: accent.withValues(alpha: 0.9),
                    decoration: TextDecoration.underline,
                    decorationColor: accent.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

*/
class _ClockTile extends StatelessWidget {
  const _ClockTile({required this.controller, required this.seconds});

  final AppController controller;
  final bool seconds;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261216): the clock tile now ticks every second through
    // _ClockTicker, so the Seconds option shows live seconds and the minute
    // changes without waiting for a station update. The old static build is
    // kept, commented, for history.
    return _ClockTicker(controller: controller, seconds: seconds);
    /*
    final now = DateTime.now();
    // FB Changed (20261213): old block kept for history. A one-row clock
    // overflowed by 20 pixels.
    // return Column(
    //   crossAxisAlignment: CrossAxisAlignment.start,
    //   mainAxisAlignment: MainAxisAlignment.center,
    //   children: [
    //     Text(clock(now, seconds: seconds), style: _valueStyle(context, 30)),
    //     Text(dayShort(now), style: _labelStyle(context)),
    //     Text(
    //       controller.profile.timezone,
    //       style: _labelStyle(context, size: 12),
    //     ),
    //   ],
    // );
    // FB Changed (20261213): the time is centered and follows the saved
    // 12/24-hour and date style choices.
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              clock(now, seconds: seconds, hour12: controller.profile.hour12),
              textAlign: TextAlign.center,
              style: _valueStyle(context, 30),
            ),
            Text(
              dateLabel(now, controller.profile.dateStyle),
              textAlign: TextAlign.center,
              style: _labelStyle(context),
            ),
            Text(
              controller.profile.timezone,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _labelStyle(context, size: 12),
            ),
          ],
        ),
      ),
    );
    */
  }
}

// FB Changed (20261216): the ticking clock tile body. A one second timer
// rebuilds the time, and dispose cancels it so no timer is left behind.
class _ClockTicker extends StatefulWidget {
  const _ClockTicker({required this.controller, required this.seconds});

  final AppController controller;
  final bool seconds;

  @override
  State<_ClockTicker> createState() => _ClockTickerState();
}

class _ClockTickerState extends State<_ClockTicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _ClockTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    // FB Changed (20261216): when the Seconds option changes, restart the
    // timer for the new interval.
    if (oldWidget.seconds != widget.seconds) {
      _startTimer();
    }
  }

  // FB Changed (20261216): the timer ticks every second only when the Seconds
  // option is on. With Seconds off it wakes once at the next minute boundary,
  // so a minute-only clock does not rebuild sixty times a minute. The old
  // fixed one second timer in initState is kept above in the history notes.
  void _startTimer() {
    _timer?.cancel();
    if (widget.seconds) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else {
      final now = DateTime.now();
      final waitMs = 60000 - (now.second * 1000 + now.millisecond);
      _timer = Timer(Duration(milliseconds: waitMs), () {
        _tick();
        if (mounted) {
          _startTimer();
        }
      });
    }
  }

  void _tick() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final seconds = widget.seconds;
    final now = DateTime.now();
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              clock(now, seconds: seconds, hour12: controller.profile.hour12),
              textAlign: TextAlign.center,
              style: _valueStyle(context, 30),
            ),
            Text(
              dateLabel(now, controller.profile.dateStyle),
              textAlign: TextAlign.center,
              style: _labelStyle(context),
            ),
            Text(
              controller.profile.timezone,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _labelStyle(context, size: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller.health,
      builder: (context, _) {
        final items = controller.health.items;
        return Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final item in items)
              Text(
                '${item.label}: ${item.state.name}'
                '${item.message == null ? '' : ' · ${item.message}'}',
                style: _labelStyle(context, size: 12),
              ),
          ],
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.message, this.icon = Icons.hourglass_empty});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: Colors.white.withValues(alpha: 0.3)),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            // FB Changed (20261214): follow the tile text size.
            style: _labelStyle(context, size: 12).copyWith(
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

// FB Changed (20261215): created this class. A spacer tile shows nothing at
// all. The grid still gives it its width and height, so it holds a gap or
// pushes the next tile to a new row.
class _SpacerTile extends StatelessWidget {
  const _SpacerTile();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand();
  }
}

// FB Changed (20261220): created this tile. It shows the next visible pass of
// the ISS and opens the full pass list when pressed. The passes come from the
// controller, which calculates them on the device.
// FB Changed (20261221): the ISS sightings tile no longer opens the pass list
// when pressed. It only shows the next visible pass. The old comment stays
// above, for history.
// FB Changed (20261221): the ISS tile now has a live countdown, the station
// icon that passes overhead in the top right corner, and a world map with the
// station ground track and the day and night sides. The old tile is kept,
// commented out, for history.
// class _IssTile extends StatelessWidget {
//   const _IssTile({required this.controller});
//
//   final AppController controller;
//
//   @override
//   Widget build(BuildContext context) {
//     return AnimatedBuilder(
//       animation: controller,
//       builder: (context, _) {
//         final message = controller.issMessage;
//         // FB Changed (20261220): old line kept for history. Ended passes are
//         // left out, so the tile never calls a finished pass the next pass.
//         // final passes = controller.issPasses;
//         final next = controller.issNextPass;
//         final hour12 = controller.profile.hour12;
//         final theme = Theme.of(context);
//         Widget body;
//         if (next == null) {
//           body = Center(
//             child: Padding(
//               padding: const EdgeInsets.all(12),
//               child: Text(
//                 message ?? 'No visible ISS passes in the next days',
//                 textAlign: TextAlign.center,
//                 style: _labelStyle(context, size: 12),
//               ),
//             ),
//           );
//         } else {
//           body = Padding(
//             padding: const EdgeInsets.all(12),
//             child: FittedBox(
//               fit: BoxFit.scaleDown,
//               alignment: Alignment.topLeft,
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 mainAxisSize: MainAxisSize.min,
//                 children: <Widget>[
//                   Text(
//                     'Next visible ISS pass',
//                     style: _labelStyle(context, size: 12),
//                   ),
//                   const SizedBox(height: 4),
//                   Text(
//                     issPassStartLabel(next.riseUtc, hour12),
//                     style: _labelStyle(context, size: 14).copyWith(
//                       color: theme.colorScheme.onSurface,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                   const SizedBox(height: 6),
//                   Text(
//                     'Max ${next.maxElevationDeg.round()}°',
//                     style: _valueStyle(context, 34),
//                   ),
//                   const SizedBox(height: 4),
//                   Text(
//                     '${next.appearsDirection} → '
//                     '${next.disappearsDirection} · '
//                     '${issDurationLabel(next.duration)} · peak '
//                     '${clock(next.peakUtc, hour12: hour12)}',
//                     style: _labelStyle(context, size: 12),
//                   ),
//                   if (message != null) ...<Widget>[
//                     const SizedBox(height: 4),
//                     Text(message, style: _labelStyle(context, size: 11)),
//                   ],
//                 ],
//               ),
//             ),
//           );
//         }
//         // FB Changed (20261221): the ISS sightings tile no longer opens the
//         // pass list on a tap. The old InkWell wrapper is kept, commented, for
//         // history.
//         /*
//         return InkWell(
//           borderRadius: BorderRadius.circular(8),
//           onTap: () => showDialog<void>(
//             context: context,
//             builder: (dialogContext) => IssDialog(controller: controller),
//           ),
//           child: body,
//         );
//         */
//         return body;
//       },
//     );
//   }
// }

// FB Changed (20261225): created this class. The Santa tracker tile shows
// Santa at the North Pole before the trip starts, his position, next stop and
// presents delivered during the trip, and the North Pole again after the trip.
// It ticks once a second so the countdown stays current. The map and the text
// follow the same layout rules as the ISS tile: wide tiles put the words left
// and the map right, tall tiles stack the map above the words, and one column
// tiles wrap the words and scroll.
class _SantaTile extends StatefulWidget {
  // FB Changed (20261226): the tile takes its own point. The old constructor
  // line is kept, commented, for history.
  // const _SantaTile({required this.controller, required this.columns});
  const _SantaTile({
    required this.controller,
    required this.columns,
    required this.point,
    required this.tile,
  });

  final AppController controller;
  final double columns;
  // FB Changed (20261226): the tile's own point, or null when it has none.
  final LatLng? point;
  // FB Changed (20261226): the tile spec, used to resolve the point each build.
  final TileSpec tile;

  @override
  State<_SantaTile> createState() => _SantaTileState();
}

class _SantaTileState extends State<_SantaTile> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _tick = null;
    super.dispose();
  }

  // FB Changed (20261225): the Santa map is a globe now, drawn by the shared
  // GlobeMap widget. At the North Pole the view faces the North Pole, so the
  // Arctic shows from above. During the trip the view follows Santa. The old
  // flat equirectangular map is kept, commented, for history.
  /*
  // FB Changed (20261225): the map picture with the trail and the Santa
  // marker on the same day and night Earth as the Sun and ISS tiles.
  Widget _santaMap(
    BuildContext context,
    List<SantaPoint> trail,
    double latitude,
    double longitude,
  ) {
    return DayNightEarth(
      semanticsLabel: 'Santa tracker map. Light is day, dark is night.',
      tooltip: 'Santa tracker · light is day, dark is night',
      maskKey: const ValueKey('santa-map-mask'),
      overlay: CustomPaint(
        key: const ValueKey('santa-map'),
        painter: _SantaMapPainter(
          trail: trail,
          latitude: latitude,
          longitude: longitude,
        ),
      ),
    );
  }
  */
  // FB Changed (20261225): the map takes a zoom now. At the North Pole the
  // globe zooms in on the Arctic. The old signature and body are kept,
  // commented, for history.
  /*
  Widget _santaMap(
    BuildContext context,
    List<SantaPoint> trail,
    double latitude,
    double longitude,
    double centerLatitude,
    double centerLongitude,
    DateTime timeUtc,
  ) {
    return GlobeMap(
      key: const ValueKey('santa-map'),
      centerLatitude: centerLatitude,
      centerLongitude: centerLongitude,
      timeUtc: timeUtc,
      semanticsLabel: 'Santa tracker map. Light is day, dark is night.',
      tooltip: 'Santa tracker · light is day, dark is night',
      overlayBuilder: (projection) => CustomPaint(
        painter: _SantaMapPainter(
          trail: trail,
          latitude: latitude,
          longitude: longitude,
          projection: projection,
        ),
      ),
    );
  }
  */
  Widget _santaMap(
    BuildContext context,
    List<SantaPoint> trail,
    double latitude,
    double longitude,
    double centerLatitude,
    double centerLongitude,
    DateTime timeUtc,
    double zoom,
  ) {
    return GlobeMap(
      key: const ValueKey('santa-map'),
      centerLatitude: centerLatitude,
      centerLongitude: centerLongitude,
      timeUtc: timeUtc,
      zoom: zoom,
      semanticsLabel: 'Santa tracker map. Light is day, dark is night.',
      tooltip: 'Santa tracker · light is day, dark is night',
      overlayBuilder: (projection) => CustomPaint(
        painter: _SantaMapPainter(
          trail: trail,
          latitude: latitude,
          longitude: longitude,
          projection: projection,
        ),
      ),
    );
  }

  // FB Changed (20261225): the map fills its block and the caption sits under
  // it, the same fix as the ISS tile, so the map uses all the room available.
  Widget _santaMapBlock(BuildContext context, Widget map, String caption) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(child: map),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            caption,
            key: const ValueKey('santa-map-caption'),
            maxLines: 1,
            style: _labelStyle(context, size: 10),
          ),
        ),
      ],
    );
  }

  // FB Changed (20261225): the narrow map block is retired. Every narrow tile
  // now uses the map block that fills the room above the words. The old
  // method is kept, commented, for history.
  /*
  // FB Changed (20261225): the narrow map block keeps the 2 to 1 map and puts
  // the caption below it, so the map never takes the full height of the tile.
  // FB Changed (20261225): on a short one column tile the map now fills the
  // tile width and is as tall as it is wide, so it is no longer a thin 2 to 1
  // strip under the words. The old 2 to 1 box is kept, commented, for history.
  Widget _santaMapBlockNarrow(
    BuildContext context,
    Widget map,
    String caption,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // AspectRatio(aspectRatio: 2, child: map),
        LayoutBuilder(
          builder: (context, box) {
            final double side = box.maxWidth.isFinite ? box.maxWidth : 0.0;
            return SizedBox(
              height: side > 0 ? side : null,
              child: map,
            );
          },
        ),
        const SizedBox(height: 3),
        Text(
          caption,
          key: const ValueKey('santa-map-caption'),
          textAlign: TextAlign.center,
          style: _labelStyle(context, size: 11),
        ),
      ],
    );
  }
  */

  // FB Changed (20261225): the words keep their own size, follow the tile Text
  // size, wrap onto more lines and scroll when they are taller than the area.
  // FB Changed (20261225): the area can now take the natural height of the
  // words, so the map fills all the other room in a tall or narrow tile. The
  // old signature is kept, commented, for history.
  // Widget _santaDetailsArea(BuildContext context, Widget info) {
  Widget _santaDetailsArea(
    BuildContext context,
    Widget info, {
    bool fillHeight = true,
  }) {
    // FB Changed (20261225): one scroll view now holds the words in both
    // cases. The old full height box is kept, commented, for history.
    // return LayoutBuilder(
    //   builder: (context, box) {
    //     final double maxHeight = box.maxHeight.isFinite ? box.maxHeight : 0.0;
    //     return SingleChildScrollView(
    //       key: const ValueKey('santa-scroll'),
    //       child: ConstrainedBox(
    //         constraints: BoxConstraints(minHeight: maxHeight),
    //         child: Align(alignment: Alignment.centerLeft, child: info),
    //       ),
    //     );
    //   },
    // );
    return LayoutBuilder(
      builder: (context, box) {
        final double maxHeight =
            fillHeight && box.maxHeight.isFinite ? box.maxHeight : 0.0;
        return SingleChildScrollView(
          key: const ValueKey('santa-scroll'),
          child: fillHeight
              ? ConstrainedBox(
                  constraints: BoxConstraints(minHeight: maxHeight),
                  // FB Changed (20261225): the words keep their natural width
                  // in a wide tile, so the map fills the strip the words do
                  // not need. The old Align line is kept, commented, for
                  // history.
                  // child: Align(alignment: Alignment.centerLeft, child: info),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1.0,
                    child: info,
                  ),
                )
              : info,
        );
      },
    );
  }

  // FB Changed (20261225): the narrow tile area. A short tile puts the words
  // first so the label and countdown show at once; a taller tile puts the map
  // first. The whole area scrolls when it is taller than the tile.
  // FB Changed (20261225): the narrow area now takes the one map widget and
  // its caption, so only one map block is built on each render. The old
  // signatures and bodies are kept, commented, for history.
  // Widget _santaNarrowArea(
  //   BuildContext context, {
  //   required Widget mapBlock,
  //   required Widget info,
  //   required double innerHeight,
  // }) {
  //   final bool short = innerHeight < 140.0;
  //   return SingleChildScrollView(
  //     key: const ValueKey('santa-scroll'),
  //     child: Column(
  //       crossAxisAlignment: CrossAxisAlignment.stretch,
  //       children: <Widget>[
  //         if (short) ...<Widget>[
  //           info,
  //           const SizedBox(height: 6),
  //           mapBlock,
  //         ] else ...<Widget>[
  //           mapBlock,
  //           const SizedBox(height: 6),
  //           info,
  //         ],
  //         const SizedBox(height: 8),
  //       ],
  //     ),
  //   );
  // Widget _santaNarrowArea(
  //   BuildContext context, {
  //   required Widget mapBlock,
  //   required Widget tallMapBlock,
  //   required Widget info,
  //   required double innerHeight,
  // }) {
  //   final bool short = innerHeight < 140.0;
  //   if (short) {
  //     return SingleChildScrollView(
  //       key: const ValueKey('santa-scroll'),
  //       child: Column(
  //         crossAxisAlignment: CrossAxisAlignment.stretch,
  //         children: <Widget>[
  //           info,
  //           const SizedBox(height: 6),
  //           mapBlock,
  //           const SizedBox(height: 8),
  //         ],
  //       ),
  //     );
  //   }
  //   return Column(
  //     crossAxisAlignment: CrossAxisAlignment.stretch,
  //     children: <Widget>[
  //       Expanded(child: tallMapBlock),
  //       const SizedBox(height: 6),
  //       ConstrainedBox(
  //         constraints: BoxConstraints(
  //           maxHeight: innerHeight > 0 ? innerHeight * 0.45 : 0.0,
  //         ),
  //         child: _santaDetailsArea(context, info, fillHeight: false),
  //       ),
  //     ],
  //   );
  // }
  // FB Changed (20261225): every narrow tile now puts the map first and lets
  // it fill the room above the words, including a short one column tile, so
  // the map is never pushed below the fold. The old short tile layout is kept,
  // commented, for history.
  Widget _santaNarrowArea(
    BuildContext context, {
    required Widget map,
    required String caption,
    required Widget info,
    required double innerHeight,
  }) {
    /*
    final bool short = innerHeight < 140.0;
    if (short) {
      // FB Changed (20261225): the short narrow tile keeps the scroll column
      // with the words first and the map below.
      return SingleChildScrollView(
        key: const ValueKey('santa-scroll'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            info,
            const SizedBox(height: 6),
            _santaMapBlockNarrow(context, map, caption),
            const SizedBox(height: 8),
          ],
        ),
      );
    }
    */
    // FB Changed (20261225): the map fills the room above the words, and the
    // words keep their natural height up to a little under half the tile.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(child: _santaMapBlock(context, map, caption)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: innerHeight > 0 ? innerHeight * 0.45 : 0.0,
          ),
          child: _santaDetailsArea(context, info, fillHeight: false),
        ),
      ],
    );
  }

  // FB Changed (20261225): the words of the tile. The big value is a countdown
  // before and during the trip and the presents total after the trip. The
  // presents block sits under the countdown during the trip. All big values
  // use the tile Text size.
  Widget _santaInfo(
    BuildContext context, {
    required String label,
    required String headline,
    required Key headlineKey,
    required String headlineCaption,
    // FB Changed (20261225): the arrival line at the saved location is new.
    String? arrival,
    String? detail,
    String? presents,
    String? note,
  }) {
    final Color strong = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          key: const ValueKey('santa-label'),
          style: _labelStyle(context, size: 13).copyWith(
            color: strong,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          headline,
          key: headlineKey,
          style: _issValueStyle(context, 30),
        ),
        Text(
          headlineCaption,
          style: _labelStyle(context, size: 11),
        ),
        // FB Changed (20261225): show the time until Santa reaches the saved
        // latitude and longitude, or that he is at that place now.
        if (arrival != null && arrival.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            arrival,
            key: const ValueKey('santa-arrival'),
            style: _labelStyle(
              context,
              size: 12,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
        ],
        if (detail != null && detail.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            detail,
            key: const ValueKey('santa-detail'),
            style: _labelStyle(context, size: 12),
          ),
        ],
        if (presents != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            'Presents delivered',
            style: _labelStyle(context, size: 12),
          ),
          Text(
            presents,
            key: const ValueKey('santa-presents'),
            style: _issValueStyle(context, 22),
          ),
        ],
        // FB Changed (20261225): a short note tells the owner when the tile
        // uses the saved route or the built-in route and not the live feed.
        if (note != null && note.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            note,
            key: const ValueKey('santa-note'),
            style: _labelStyle(context, size: 10),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        // FB Changed (20261226): the Santa tile needs a point only to show the
        // time until Santa reaches that place. With no point it asks for a
        // location on the tile, like the other location tiles.
        final point =
            controller.locationPointForTile(widget.tile) ?? widget.point;
        if (point == null) {
          return const Center(child: Text('Set a location on this tile'));
        }
        // FB Changed (20261225): the tile reads the controller clock, so a test
        // can set the time and check the before, during and after trip views.
        final nowUtc = controller.nowUtc;
        final year = nowUtc.year;
        final hour12 = controller.profile.hour12;
        final phase = santaPhaseAt(nowUtc);
        final stops = controller.santaStopsForYear(year);
        final fix = santaFixAt(stops: stops, nowUtc: nowUtc);
        // FB Changed (20261225): before the trip and after it the map shows
        // the North Pole. During the trip the map shows the stop or the point
        // between stops, with the trail behind Santa.
        final double markerLat = phase == SantaPhase.northPole
            ? santaHomeLatitude
            : (fix?.latitude ?? santaHomeLatitude);
        final double markerLon = phase == SantaPhase.northPole
            ? santaHomeLongitude
            : (fix?.longitude ?? santaHomeLongitude);
        final List<SantaPoint> trail =
            phase == SantaPhase.tracking && fix != null
            ? santaTrailPoints(stops, fix)
            : const <SantaPoint>[];
        final presentsTotal = fix?.presentsDelivered ?? 0.0;
        final String label;
        final String headline;
        final Key headlineKey;
        final String headlineCaption;
        final String? detail;
        final String? presents;
        final String mapCaption;
        if (phase == SantaPhase.northPole) {
          final start = santaStartUtc(year);
          label = 'Santa is at the North Pole';
          headline = issCountdownLabel(start.difference(nowUtc));
          headlineKey = const ValueKey('santa-countdown');
          headlineCaption = 'until takeoff';
          detail =
              'Takes off ${dateLabel(start, 'dayMonth')} at '
              '${clock(start, hour12: hour12)}';
          presents = santaPresentsLabel(0);
          mapCaption = 'North Pole';
        } else if (phase == SantaPhase.tracking && fix != null) {
          final city = fix.atStop ? fix.stop : fix.target;
          if (fix.atStop) {
            label = city == null
                ? 'Santa is at the North Pole'
                : 'Santa is in ${city.city}';
            headlineCaption = 'until he leaves';
            // FB Changed (20261225): the location line now gives the clock
            // time he leaves the city, beside the next city. The old line is
            // kept, commented, for history.
            // detail = fix.target == null
            //     ? null
            //     : 'Next: ${fix.target!.city}';
            // FB Changed (20261225): the next city now gives its arrival time
            // too. The old lines are kept, commented, for history.
            // detail = city == null
            //     ? (fix.target == null
            //           ? null
            //           : 'Next: ${fix.target!.city}')
            //     : 'Leaves ${clock(city.departureUtc, hour12: hour12)}'
            //           '${fix.target == null ? '' : ' · Next: ${fix.target!.city}'}';
            detail = city == null
                ? (fix.target == null
                      ? null
                      : 'Next: ${fix.target!.city} at '
                            '${clock(fix.target!.arrivalUtc, hour12: hour12)}')
                : 'Leaves ${clock(city.departureUtc, hour12: hour12)}'
                      '${fix.target == null ? '' : ' · Next: ${fix.target!.city} at ${clock(fix.target!.arrivalUtc, hour12: hour12)}'}';
            mapCaption = city == null ? 'North Pole' : 'In ${city.city}';
          } else {
            final target = fix.target;
            label = target == null
                ? 'Santa is on the way'
                : 'Santa is on the way to ${target.city}';
            headlineCaption = 'until he arrives';
            // FB Changed (20261225): the location line now gives the clock
            // time he arrives at the next city. The old line is kept,
            // commented, for history.
            // detail = target == null || target.region.isEmpty
            //     ? null
            //     : target.region;
            detail = target == null
                ? null
                : 'Arrives ${clock(target.arrivalUtc, hour12: hour12)}'
                      '${target.region.isEmpty ? '' : ' · ${target.region}'}';
            mapCaption = target == null
                ? 'On the way'
                : 'On the way to ${target.city}';
          }
          headline = issCountdownLabel(fix.untilNext);
          headlineKey = const ValueKey('santa-countdown');
          presents = santaPresentsLabel(presentsTotal);
        } else {
          final nextStart = santaNextStartUtc(nowUtc);
          label = 'Santa is back at the North Pole';
          headline = santaPresentsLabel(presentsTotal);
          headlineKey = const ValueKey('santa-presents');
          headlineCaption = 'presents delivered';
          // FB Changed (20261225): the next trip line now gives the takeoff
          // time too. The old line is kept, commented, for history.
          // detail = 'Next trip: ${dateLabel(nextStart, 'dayMonth')}';
          detail = 'Next trip: ${dateLabel(nextStart, 'dayMonth')} at '
              '${clock(nextStart, hour12: hour12)}';
          presents = null;
          mapCaption = 'North Pole';
        }
        // FB Changed (20261225): the tile says when Santa reaches the latitude
        // and longitude in use. After the trip, or after the last pass of this
        // trip, it uses the next year's route.
        // FB Changed (20261226): old line kept, commented, for history.
        // final point = controller.stationPoint;
        // FB Changed (20261226): resolve the tile point on each rebuild, so a
        // changed default location is read without a parent rebuild. The
        // point is read at the top of this build now, after the no-point
        // check. The old lines are kept, commented, for history.
        // final point =
        //     controller.locationPointForTile(widget.tile) ?? widget.point;
        String? arrivalText;
        // FB Changed (20261226): the build returns early when there is no
        // point, so this check is always true. The old line is kept,
        // commented, for history.
        // if (point != null) {
        {
          final place =
              '${point.latitude.toStringAsFixed(2)}, '
              '${point.longitude.toStringAsFixed(2)}';
          var arrivalStops = phase == SantaPhase.delivered
              ? controller.santaStopsForYear(santaNextStartUtc(nowUtc).year)
              : stops;
          var lead = phase == SantaPhase.delivered
              ? 'Next trip: reaches'
              : 'Santa reaches';
          var arrival = santaArrivalAt(
            stops: arrivalStops,
            nowUtc: nowUtc,
            latitude: point.latitude,
            longitude: point.longitude,
          );
          if (arrival == null && phase == SantaPhase.tracking) {
            arrivalStops = controller.santaStopsForYear(
              santaNextStartUtc(nowUtc).year,
            );
            lead = 'Next trip: reaches';
            arrival = santaArrivalAt(
              stops: arrivalStops,
              nowUtc: nowUtc,
              latitude: point.latitude,
              longitude: point.longitude,
            );
          }
          if (arrival != null) {
            arrivalText = arrival.hereNow
                ? 'Santa is at $place now'
                : '$lead $place in ${issCountdownLabel(arrival.until)}';
          }
        }
        final info = _santaInfo(
          context,
          label: label,
          headline: headline,
          headlineKey: headlineKey,
          headlineCaption: headlineCaption,
          arrival: arrivalText,
          detail: detail,
          presents: presents,
          note: controller.santaMessage,
        );
        return LayoutBuilder(
          builder: (context, box) {
            final double maxWidth = box.maxWidth.isFinite
                ? box.maxWidth
                : 320.0;
            final double maxHeight = box.maxHeight.isFinite
                ? box.maxHeight
                : 200.0;
            // FB Changed (20261225): a two column tile also uses the stacked
            // layout, so the map fills the tile width instead of about half
            // of it. The old one column limit is kept, commented, for history.
            // final bool narrow =
            //     maxWidth < 300 &&
            //     (widget.columns < 1.5 || maxWidth < 146.0);
            final bool narrow =
                maxWidth < 300 &&
                (widget.columns < 2.5 || maxWidth < 146.0);
            // FB Changed (20261225): at the North Pole before and after the
            // trip the globe faces the North Pole from above. During the trip
            // the globe is centered on Santa. The old flat map call is kept,
            // commented, for history.
            // final map = _santaMap(
            //   context,
            //   trail,
            //   markerLat,
            //   markerLon,
            // );
            final bool atNorthPole = phase != SantaPhase.tracking;
            final double globeCenterLat = atNorthPole ? 90.0 : markerLat;
            final double globeCenterLon = atNorthPole ? 0.0 : markerLon;
            // FB Changed (20261225): at the North Pole the globe zooms to the
            // Arctic cap, so the view shows just the area around the pole
            // instead of the whole northern half of the Earth. The old call is
            // kept, commented, for history.
            // final map = _santaMap(
            //   context,
            //   trail,
            //   markerLat,
            //   markerLon,
            //   globeCenterLat,
            //   globeCenterLon,
            //   nowUtc,
            // );
            final map = _santaMap(
              context,
              trail,
              markerLat,
              markerLon,
              globeCenterLat,
              globeCenterLon,
              nowUtc,
              atNorthPole ? _santaNorthPoleZoom : 1.0,
            );
            if (narrow) {
              // FB Changed (20261225): the narrow area takes the one map
              // widget and builds the block it needs. The old call is kept,
              // commented, for history.
              // return _santaNarrowArea(
              //   context,
              //   mapBlock: _santaMapBlockNarrow(context, map, mapCaption),
              //   tallMapBlock: _santaMapBlock(context, map, mapCaption),
              //   info: info,
              //   innerHeight: maxHeight - 8.0,
              // );
              return _santaNarrowArea(
                context,
                map: map,
                caption: mapCaption,
                info: info,
                innerHeight: maxHeight - 8.0,
              );
            }
            if (maxHeight > maxWidth * 1.05) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: _santaMapBlock(context, map, mapCaption),
                  ),
                  const SizedBox(height: 6),
                  // FB Changed (20261225): the words take their natural height
                  // up to a little under half the tile, so the map fills all
                  // the other room, at least half the tile. The old equal
                  // split is kept, commented, for history.
                  // Expanded(child: _santaDetailsArea(context, info)),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeight * 0.45),
                    child: _santaDetailsArea(
                      context,
                      info,
                      fillHeight: false,
                    ),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // FB Changed (20261225): the words keep their natural width up
                // to a little under half the tile, so the map fills all the
                // rest of the tile width. The old fixed 5 to 4 split is kept,
                // commented, for history.
                // Expanded(
                //   flex: 5,
                //   child: _santaDetailsArea(context, info),
                // ),
                ConstrainedBox(
                  // FB Changed (20261225): the words take at most 42 percent
                  // of a wide tile, so the map fills the rest. The old 48
                  // percent limit is kept, commented, for history.
                  // constraints: BoxConstraints(maxWidth: maxWidth * 0.48),
                  constraints: BoxConstraints(maxWidth: maxWidth * 0.42),
                  child: _santaDetailsArea(context, info),
                ),
                const SizedBox(width: 8),
                // FB Changed (20261225): the map block now takes every pixel
                // the words do not need. The old fixed share is kept,
                // commented, for history.
                // Expanded(
                //   flex: 4,
                //   child: _santaMapBlock(context, map, mapCaption),
                // ),
                Expanded(
                  child: _santaMapBlock(context, map, mapCaption),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// FB Changed (20261225): draws Santa's trail and the Santa marker on the globe
/// from the shared globe projection. Places on the far side are hidden. The old
/// equirectangular drawing note is kept, commented, for history.
///
/// FB Changed (20261225): draws Santa's trail and the Santa marker on the
/// equirectangular Earth picture. Longitude -180 is the left edge and +180 the
/// right edge. Latitude 90 is the top edge and -90 the bottom edge, the same
/// layout as the Earth picture and the day and night mask. A segment that
/// jumps across the edge of the map is not drawn.
class _SantaMapPainter extends CustomPainter {
  // FB Changed (20261225): the painter now takes the shared globe projection.
  // The old constructor and fields are kept, commented, for history.
  /*
  _SantaMapPainter({
    required this.trail,
    required this.latitude,
    required this.longitude,
  });

  final List<SantaPoint> trail;
  final double latitude;
  final double longitude;
  */
  _SantaMapPainter({
    required this.trail,
    required this.latitude,
    required this.longitude,
    required this.projection,
  });

  final List<SantaPoint> trail;
  final double latitude;
  final double longitude;
  final GlobeProjection projection;

  Offset? _project(double lat, double lon, Size size) {
    // FB Changed (20261225): the old flat projection is kept, commented, for
    // history. The globe projection returns null on the far side.
    // if (!lat.isFinite || !lon.isFinite) {
    //   return null;
    // }
    // final clampedLat = lat.clamp(-90.0, 90.0).toDouble();
    // final clampedLon = lon.clamp(-180.0, 180.0).toDouble();
    // return Offset(
    //   (clampedLon + 180.0) / 360.0 * size.width,
    //   (90.0 - clampedLat) / 180.0 * size.height,
    // );
    return projection.project(lat, lon);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    if (trail.length >= 2) {
      final Paint line = Paint()
        ..color = const Color(0xFFFFC857).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      Offset? previous;
      for (final point in trail) {
        final offset = _project(point.latitude, point.longitude, size);
        if (offset == null) {
          previous = null;
          continue;
        }
        // FB Changed (20261225): the globe projection has no map edge jump,
        // so the old edge check is kept, commented, for history.
        // if (previous != null &&
        //     (offset.dx - previous.dx).abs() <= size.width / 2) {
        if (previous != null) {
          canvas.drawLine(previous, offset, line);
        }
        previous = offset;
      }
    }
    final at = _project(latitude, longitude, size);
    if (at == null) {
      return;
    }
    canvas.drawCircle(
      at,
      10,
      Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.35),
    );
    canvas.drawCircle(at, 5, Paint()..color = const Color(0xFFE53935));
    canvas.drawCircle(
      at,
      5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // A small white hat tip, so the red marker reads as Santa.
    final Offset tip = at + const Offset(4.0, -9.0);
    canvas.drawLine(
      at + const Offset(0.0, -4.5),
      tip,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(tip, 2.0, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_SantaMapPainter oldDelegate) {
    if (oldDelegate.latitude != latitude ||
        oldDelegate.longitude != longitude) {
      return true;
    }
    // FB Changed (20261225): repaint when the globe centre or size changes.
    if (oldDelegate.projection.center != projection.center ||
        oldDelegate.projection.radius != projection.radius ||
        oldDelegate.projection.centerLatitude != projection.centerLatitude ||
        oldDelegate.projection.centerLongitude != projection.centerLongitude) {
      return true;
    }
    if (oldDelegate.trail.length != trail.length) {
      return true;
    }
    if (trail.isNotEmpty) {
      final SantaPoint a = oldDelegate.trail.last;
      final SantaPoint b = trail.last;
      if (a.latitude != b.latitude || a.longitude != b.longitude) {
        return true;
      }
    }
    return false;
  }
}

// FB Changed (20261221): created this class. It ticks once a second so the
// countdown, the time since a pass started, and the station marker stay
// current. It reads the pass list and the orbit record from the controller.
class _IssTile extends StatefulWidget {
  // FB Changed (20261224): the tile takes its width in grid columns, so it
  // knows when it is one column wide. The old line is kept, commented, for
  // history.
  // const _IssTile({required this.controller});
  // FB Changed (20261226): the tile takes its own tile spec, location runtime,
  // point, days limit and list view choice. The old constructor line is kept,
  // commented, for history.
  // const _IssTile({required this.controller, required this.columns});
  const _IssTile({
    required this.controller,
    required this.columns,
    required this.tile,
    required this.location,
    required this.point,
    required this.days,
    required this.listView,
  });

  final AppController controller;
  // FB Changed (20261224): the tile width in grid columns.
  final double columns;
  // FB Changed (20261226): the tile's own location runtime and point.
  final TileSpec tile;
  final LocationRuntime location;
  final LatLng? point;
  final int days;
  final bool listView;

  @override
  State<_IssTile> createState() => _IssTileState();
}

class _IssTileState extends State<_IssTile> {
  Timer? _tick;
  // FB Changed (20261224): the tile view switch. Null follows the default view
  // from the ISS settings; true shows the pass list and false shows the next
  // pass details. The globe map stays on the tile in both views.
  bool? _listOverride;
  // FB Changed (20261224): the narrow tile scroll controller and the flag
  // that say more content sits below the visible area. The flag shows the
  // scroll hint strip.
  final ScrollController _issScroll = ScrollController();
  bool _issMoreBelow = false;

  // FB Changed (20261224): switches the tile text to the pass list.
  void _showPassList() {
    if (_listOverride == true) {
      return;
    }
    setState(() => _listOverride = true);
  }

  // FB Changed (20261224): switches the tile text back to the next pass.
  void _showNextPass() {
    if (_listOverride == false) {
      return;
    }
    setState(() => _listOverride = false);
  }

  @override
  void initState() {
    super.initState();
    // FB Changed (20261221): one second is enough for the countdown and for
    // the station marker. The orbit maths is small and stays on this thread.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
    // FB Changed (20261224): watch the narrow scroll controller and check it
    // after the first layout, so the scroll hint shows on the first frame
    // when the tile content does not fit.
    _issScroll.addListener(_checkIssScroll);
    _scheduleIssScrollCheck();
  }

  // FB Changed (20261224): the narrow scroll hint shows while the scroll view
  // can move down further. A failed position read keeps the hint hidden, and
  // a value that did not change does not rebuild the tile.
  void _checkIssScroll() {
    if (!mounted) {
      return;
    }
    var more = false;
    try {
      if (_issScroll.hasClients) {
        final position = _issScroll.position;
        more =
            position.maxScrollExtent > 0.5 &&
            position.pixels < position.maxScrollExtent - 0.5;
      }
    } catch (_) {
      more = false;
    }
    if (more != _issMoreBelow && mounted) {
      setState(() => _issMoreBelow = more);
    }
  }

  // FB Changed (20261224): check the narrow scroll after the next frame, when
  // the new content is laid out.
  void _scheduleIssScrollCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkIssScroll());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _tick = null;
    // FB Changed (20261224): the narrow scroll controller is released with
    // the tile state.
    _issScroll.removeListener(_checkIssScroll);
    _issScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final nowUtc = DateTime.now().toUtc();
        // FB Changed (20261221): the pass in view, the next pass and the 10
        // minute path highlight now come from one pure helper, so the tests
        // use the same rule as the tile. The old inline block is kept,
        // commented, for history.
        /*
        final passes = controller.issPasses;
        IssPass? inProgress;
        IssPass? next;
        for (final pass in passes) {
          if (inProgress == null &&
              !nowUtc.isBefore(pass.riseUtc) &&
              nowUtc.isBefore(pass.setUtc)) {
            inProgress = pass;
          } else if (next == null && pass.riseUtc.isAfter(nowUtc)) {
            next = pass;
          }
        }
        // FB Changed (20261221): the yellow path shows during the 10 minutes
        // before a pass and while the pass is in view. At other times the map
        // shows only where the station is now and its ground track.
        IssPass? highlightPass;
        if (inProgress != null) {
          highlightPass = inProgress;
        } else if (next != null &&
            next.riseUtc.difference(nowUtc) <= const Duration(minutes: 10)) {
          highlightPass = next;
        }
        */
        // FB Changed (20261226): the passes come from the tile's location
        // runtime and days limit. The old line is kept, commented, for history.
        // final spotting = issSpottingState(
        //   passes: controller.issPasses,
        //   nowUtc: nowUtc,
        // );
        final tilePasses = controller.issPassesForTile(widget.tile);
        final spotting = issSpottingState(
          passes: tilePasses,
          nowUtc: nowUtc,
        );
        final inProgress = spotting.inProgress;
        final next = spotting.next;
        final highlightPass = spotting.highlight;
        // FB Changed (20261224): the caption under the globe map says what the
        // map shows now: the current station position, or the spotting pass
        // when it is near or in view.
        final String mapCaption;
        if (inProgress != null) {
          mapCaption = 'Spotting now';
        } else if (highlightPass != null) {
          mapCaption = 'Upcoming spotting';
        } else {
          mapCaption = 'Current ISS position';
        }
        // FB Changed (20261224): the upcoming passes in time order feed the
        // tile list and the "x many upcoming" count. More than one pass lets
        // the tile switch between the next pass and the list.
        // FB Changed (20261226): old lines kept, commented, for history.
        // final upcoming = controller.issUpcomingPasses.toList()
        //   ..sort((a, b) => a.riseUtc.compareTo(b.riseUtc));
        final upcoming = tilePasses.toList()
          ..sort((a, b) => a.riseUtc.compareTo(b.riseUtc));
        // FB Changed (20261224): the count label now reads "x upcoming", with
        // no "many".
        final hasList = upcoming.length > 1;
        // FB Changed (20261226): the tile option wins now. The old line is
        // kept, commented, for history.
        // final showList =
        //     hasList && (_listOverride ?? controller.profile.issListView);
        final showList = hasList && (_listOverride ?? widget.listView);
        return LayoutBuilder(
          builder: (context, box) {
            final widthOk = box.maxWidth.isFinite;
            final heightOk = box.maxHeight.isFinite;
            final maxWidth = widthOk ? box.maxWidth : 320.0;
            final maxHeight = heightOk ? box.maxHeight : 140.0;
            final compact = maxWidth < 300;
            // FB Changed (20261224): a one column tile, or a very narrow
            // tile, uses the narrow layout. It keeps the map caption and the
            // text at a readable size, wraps the text, and scrolls when the
            // text is taller than the tile.
            final narrow =
                maxWidth < 300 && (widget.columns < 1.5 || maxWidth < 146.0);
            // FB Changed (20261224): the tile text now shows the pass list
            // when the list view is selected, or the next pass details with a
            // count button when more than one pass is ahead. The old call is
            // kept, commented, for history.
            // final info = _issInfo(
            //   context,
            //   controller,
            //   nowUtc,
            //   inProgress,
            //   next,
            //   compact,
            // );
            // FB Changed (20261224): the count button now sits in a fixed
            // control row outside the scaled text, so _issInfo no longer takes
            // the count or callback. The old call is kept, commented, for
            // history.
            // final info = showList
            //     ? _issPassList(context, controller, upcoming)
            //     : _issInfo(
            //         context,
            //         controller,
            //         nowUtc,
            //         inProgress,
            //         next,
            //         compact,
            //         upcomingCount: upcoming.length,
            //         onShowList: _showPassList,
            //       );
            // FB Changed (20261224): the narrow layout uses the wrapped text
            // builders. The old lines are kept, commented, for history.
            // final info = showList
            //     ? _issPassList(context, controller, upcoming)
            //     : _issInfo(
            //         context,
            //         controller,
            //         nowUtc,
            //         inProgress,
            //         next,
            //         compact,
            //       );
            final info = showList
                ? (narrow
                      ? _issPassListNarrow(context, controller, upcoming)
                      : _issPassList(context, controller, upcoming))
                : _issInfo(
                    context,
                    controller,
                    nowUtc,
                    inProgress,
                    next,
                    compact,
                    narrow: narrow,
                    // FB Changed (20261224): a short narrow tile uses the
                    // short labels, so the start time and the countdown fit
                    // above the map on a two row tile. The old closing line
                    // is kept, commented, for history.
                    // );
                    short: narrow && (maxHeight - 8.0) < 140.0,
                    // FB Changed (20261226): the tile shows its own location
                    // message. A tile with no point and no passes asks for a
                    // location on the tile.
                    // FB Changed (20261226): a tile with no point always asks
                    // for a location on the tile, even when the default
                    // runtime holds passes. The old lines are kept,
                    // commented, for history.
                    // messageText:
                    //     widget.point == null && tilePasses.isEmpty
                    //     ? 'Set a location on this tile'
                    //     : widget.location.issMessage,
                    messageText: widget.point == null
                        ? 'Set a location on this tile'
                        : widget.location.issMessage,
                  );
            final map = IssGlobe(
              key: const ValueKey('iss-globe'),
              nowUtc: nowUtc,
              tle: controller.issTle,
              // FB Changed (20261226): old line kept, commented, for history.
              // observer: controller.issLocationPoint,
              observer: widget.point,
              highlightPass: highlightPass,
            );
            // FB Changed (20261224): the station icon is smaller on a narrow
            // tile, so it does not cover most of the map. The old line is
            // kept, commented, for history.
            // final iconWidth = compact ? 54.0 : 66.0;
            final iconWidth = narrow ? 36.0 : (compact ? 54.0 : 66.0);
            // FB Changed (20261224): the icon is no longer placed over the
            // whole tile here. On a narrow tile the map block puts it at the
            // top right corner of the map, so it never covers the words when
            // the words come first. The old block is kept, commented, for
            // history.
            // final icon = Positioned(
            //   top: 0,
            //   right: 0,
            //   child: IgnorePointer(
            //     child: IssPassingIcon(
            //       key: const ValueKey('iss-icon'),
            //       width: iconWidth,
            //       height: iconWidth * 0.46,
            //     ),
            //   ),
            // );
            final icon = IgnorePointer(
              child: IssPassingIcon(
                key: const ValueKey('iss-icon'),
                width: iconWidth,
                height: iconWidth * 0.46,
              ),
            );
            // Wide tiles put the words on the left and the map on the right,
            // like the Sun tile. Tall tiles stack the map above the words.
            Widget content;
            // FB Changed (20261224): a narrow tile stacks the map above the
            // wrapped words and scrolls when needed. The old if line is kept,
            // commented, for history.
            // if (maxHeight > maxWidth * 1.05) {
            if (narrow) {
              content = _issNarrowArea(
                context,
                // FB Changed (20261224): the narrow map block now holds the
                // station icon. The old line is kept, commented, for history.
                // mapBlock: _issMapBlockNarrow(context, map, mapCaption),
                mapBlock: _issMapBlockNarrow(
                  context,
                  map,
                  mapCaption,
                  icon,
                ),
                info: info,
                showList: showList,
                upcomingCount: upcoming.length,
                innerHeight: maxHeight - 8.0,
              );
            } else if (maxHeight > maxWidth * 1.05) {
              content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // FB Changed (20261224): the map now sits above its caption.
                  // The old map block is kept, commented, for history.
                  // Expanded(
                  //   flex: 4,
                  //   child: Center(
                  //     child: AspectRatio(aspectRatio: 2, child: map),
                  //   ),
                  // ),
                  Expanded(
                    flex: 4,
                    child: _issMapBlock(context, map, mapCaption),
                  ),
                  const SizedBox(height: 4),
                  // FB Changed (20261224): the pass list fills the space so
                  // it can scroll; details stay in the fitted box. The old
                  // block is kept, commented, for history.
                  // Expanded(
                  //   flex: 5,
                  //   child: Align(
                  //     alignment: Alignment.centerLeft,
                  //     child: FittedBox(
                  //       fit: BoxFit.scaleDown,
                  //       alignment: Alignment.centerLeft,
                  //       child: info,
                  //     ),
                  //   ),
                  // ),
                  // FB Changed (20261224): the info area helper keeps the
                  // count button outside the scaled details. The old block is
                  // kept, commented, for history.
                  // Expanded(
                  //   flex: 5,
                  //   child: showList
                  //       ? info
                  //       : Align(
                  //           alignment: Alignment.centerLeft,
                  //           child: FittedBox(
                  //             fit: BoxFit.scaleDown,
                  //             alignment: Alignment.centerLeft,
                  //             child: info,
                  //           ),
                  //         ),
                  // ),
                  Expanded(
                    flex: 5,
                    child: _issInfoArea(
                      context,
                      info: info,
                      showList: showList,
                      upcomingCount: upcoming.length,
                    ),
                  ),
                ],
              );
            } else {
              content = Row(
                children: [
                  // FB Changed (20261224): the pass list fills the space so
                  // it can scroll; details stay in the fitted box. The old
                  // block is kept, commented, for history.
                  // Expanded(
                  //   flex: compact ? 6 : 5,
                  //   child: Align(
                  //     alignment: Alignment.centerLeft,
                  //     child: FittedBox(
                  //       fit: BoxFit.scaleDown,
                  //       alignment: Alignment.centerLeft,
                  //       child: info,
                  //     ),
                  //   ),
                  // ),
                  // FB Changed (20261224): the info area helper keeps the
                  // count button outside the scaled details. The old block is
                  // kept, commented, for history.
                  // Expanded(
                  //   flex: compact ? 6 : 5,
                  //   child: showList
                  //       ? info
                  //       : Align(
                  //           alignment: Alignment.centerLeft,
                  //           child: FittedBox(
                  //             fit: BoxFit.scaleDown,
                  //             alignment: Alignment.centerLeft,
                  //             child: info,
                  //           ),
                  //         ),
                  // ),
                  // FB Changed (20261224): the compact info column now gets a
                  // little more width, so the pass list rows and the details
                  // need less scaling on a small tile. The old block is kept,
                  // commented, for history.
                  // Expanded(
                  //   flex: compact ? 6 : 5,
                  //   child: _issInfoArea(
                  //     context,
                  //     info: info,
                  //     showList: showList,
                  //     upcomingCount: upcoming.length,
                  //   ),
                  // ),
                  Expanded(
                    flex: compact ? 7 : 5,
                    child: _issInfoArea(
                      context,
                      info: info,
                      showList: showList,
                      upcomingCount: upcoming.length,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // FB Changed (20261224): the map now sits above its caption.
                  // The old map block is kept, commented, for history.
                  // Expanded(
                  //   flex: 5,
                  //   child: Center(
                  //     child: AspectRatio(aspectRatio: 2, child: map),
                  //   ),
                  // ),
                  Expanded(
                    flex: 5,
                    child: _issMapBlock(context, map, mapCaption),
                  ),
                ],
              );
            }
            return Padding(
              // FB Changed (20261224): a narrow tile keeps 4 px of inner
              // padding, so the map and the words get more of the tile
              // width. The old line is kept, commented, for history.
              // padding: const EdgeInsets.all(8),
              padding: EdgeInsets.all(narrow ? 4 : 8),
              // FB Changed (20261224): a narrow tile puts the icon in its map
              // block. The old child list is kept, commented, for history.
              // child: Stack(
              //   fit: StackFit.expand,
              //   children: [content, icon],
              // ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  content,
                  if (!narrow) Positioned(top: 0, right: 0, child: icon),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // FB Changed (20261224): the globe map block with a caption under the map.
  // The caption says what the map shows: the current station position, or the
  // spotting pass that is near or in view. The map is flexible, so it shrinks
  // a little to keep the caption on the tile.
  // FB Changed (20261225): the map now fills the whole room above the caption,
  // so it no longer sits small in a larger tile with empty space around it.
  // The old fixed 2 to 1 box is kept, commented, for history.
  // Widget _issMapBlock(BuildContext context, Widget map, String caption) {
  //   return Center(
  //     child: Column(
  //       mainAxisSize: MainAxisSize.min,
  //       children: <Widget>[
  //         Flexible(
  //           child: AspectRatio(aspectRatio: 2, child: map),
  //         ),
  //         const SizedBox(height: 3),
  //         FittedBox(
  //           fit: BoxFit.scaleDown,
  //           child: Text(
  //             caption,
  //             key: const ValueKey('iss-map-caption'),
  //             maxLines: 1,
  //             style: _labelStyle(context, size: 10),
  //           ),
  //         ),
  //       ],
  //     ),
  //   );
  // }
  Widget _issMapBlock(BuildContext context, Widget map, String caption) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: map,
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            caption,
            key: const ValueKey('iss-map-caption'),
            maxLines: 1,
            style: _labelStyle(context, size: 10),
          ),
        ),
      ],
    );
  }

  /// FB Changed (20261221): the words of the tile. The next pass shows a
  /// countdown. A pass in view counts up from its start time. The map always
  /// shows the station and the day and night sides, even with no pass.
  // FB Changed (20261224): the count button moved to _issInfoArea outside the
  // scaled text, so the method has its original signature again. The earlier
  // optional parameter version is kept, commented, for history.
  // Widget _issInfo(
  //   BuildContext context,
  //   AppController controller,
  //   DateTime nowUtc,
  //   IssPass? inProgress,
  //   IssPass? next,
  //   bool compact, {
  //   int upcomingCount = 0,
  //   VoidCallback? onShowList,
  // }) {
  // FB Changed (20261224): the narrow layout calls _issInfo with narrow true,
  // so its text wraps at a readable size. The old signature is kept,
  // commented, for history.
  // Widget _issInfo(
  //   BuildContext context,
  //   AppController controller,
  //   DateTime nowUtc,
  //   IssPass? inProgress,
  //   IssPass? next,
  //   bool compact,
  // ) {
  Widget _issInfo(
    BuildContext context,
    AppController controller,
    DateTime nowUtc,
    IssPass? inProgress,
    IssPass? next,
    bool compact, {
    bool narrow = false,
    // FB Changed (20261224): the short flag gives a short narrow tile its
    // short labels. The old signature is kept, commented, for history.
    // }) {
    bool short = false,
    // FB Changed (20261226): the tile's own message text.
    String? messageText,
  }) {
    final hour12 = controller.profile.hour12;
    // FB Changed (20261224): the start line helper now reads the theme, so
    // this line is no longer used here. The old line is kept, commented, for
    // history.
    // final theme = Theme.of(context);
    // FB Changed (20261226): old line kept, commented, for history.
    // final message = controller.issMessage;
    final message = messageText ?? controller.issMessage;
    final children = <Widget>[];
    if (inProgress != null) {
      final since = nowUtc.difference(inProgress.riseUtc);
      // FB Changed (20261224): a short narrow tile uses a one line label, so
      // the countdown fits above the map on a two row tile. The old line is
      // kept, commented, for history.
      // children.add(
      //   Text('ISS visible now', style: _labelStyle(context, size: 12)),
      // );
      // FB Changed (20261224): on a short narrow tile the one line label stays
      // on one line and scales down if it is wider than the tile. The old line
      // is kept, commented, for history.
      // children.add(
      //   Text(
      //     narrow && short ? 'Visible now' : 'ISS visible now',
      //     style: _labelStyle(context, size: 12),
      //   ),
      // );
      children.add(
        _issFitLine(
          narrow && short,
          Text(
            narrow && short ? 'Visible now' : 'ISS visible now',
            maxLines: 1,
            softWrap: false,
            style: _labelStyle(context, size: 12),
          ),
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): the narrow layout uses the split start line
      // helper. The old block is kept, commented, for history.
      // children.add(
      //   Text(
      //     'Since ${clock(inProgress.riseUtc, hour12: hour12)}',
      //     style: _labelStyle(context, size: 14).copyWith(
      //       color: theme.colorScheme.onSurface,
      //       fontWeight: FontWeight.w600,
      //     ),
      //   ),
      // );
      children.add(
        _issStartLine(
          context,
          'Since ${clock(inProgress.riseUtc, hour12: hour12)}',
          narrow,
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): on a narrow tile the countdown stays on one
      // line and scales to the tile width. The old block is kept, commented,
      // for history.
      // children.add(
      //   Text(
      //     issSinceLabel(since),
      //     key: const ValueKey('iss-countdown'),
      //     style: _valueStyle(context, 30, color: issGlobeVisibleTrackColour),
      //   ),
      // );
      // FB Changed (20261225): the countdown uses the countdown helper, so it
      // follows the Text size on a narrow tile too. The old block is kept,
      // commented, for history.
      // children.add(
      //   _issFitLine(
      //     narrow,
      //     Text(
      //       issSinceLabel(since),
      //       key: const ValueKey('iss-countdown'),
      //       // FB Changed (20261225): the ISS countdown follows the Text size,
      //       // because the ISS tile has no Value size control. The old line
      //       // read the Value size and never changed. The old line is kept,
      //       // commented, for history.
      //       // style: _valueStyle(context, 30, color: issGlobeVisibleTrackColour),
      //       style: _issValueStyle(
      //         context,
      //         30,
      //         color: issGlobeVisibleTrackColour,
      //       ),
      //     ),
      //   ),
      // );
      children.add(
        _issCountdownLine(
          context,
          narrow,
          issSinceLabel(since),
          color: issGlobeVisibleTrackColour,
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): label the maximum height. The old block is kept,
      // commented, for history.
      // children.add(
      //   Text(
      //     'Max ${inProgress.maxElevationDeg.round()}°',
      //     style: _valueStyle(context, 22),
      //   ),
      // );
      // FB Changed (20261224): on a narrow tile the max height stays on one
      // line and scales to the tile width. The old block is kept, commented,
      // for history.
      // children.add(
      //   Text(
      //     'Max height ${inProgress.maxElevationDeg.round()}°',
      //     style: _valueStyle(context, 22),
      //   ),
      // );
      // FB Changed (20261224): the max height line now uses the helper, so on
      // a short narrow tile the label and the value sit on their own lines at
      // a readable size instead of shrinking to a smudge on the smallest
      // window. The old block is kept, commented, for history.
      // children.add(
      //   _issFitLine(
      //     narrow,
      //     Text(
      //       'Max height ${inProgress.maxElevationDeg.round()}°',
      //       style: _valueStyle(context, 22),
      //     ),
      //   ),
      // );
      children.add(
        _issMaxHeightLine(
          context,
          '${inProgress.maxElevationDeg.round()}°',
          narrow,
          short,
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): label the visible time and show the height
      // above the horizon where the pass appears and disappears. The old
      // block is kept, commented, for history.
      // children.add(
      //   Text(
      //     '${inProgress.appearsDirection} → '
      //     '${inProgress.disappearsDirection} · '
      //     '${issDurationLabel(inProgress.duration)} · '
      //     '${compact ? 'sets' : 'peak'} '
      //     '${clock(compact ? inProgress.setUtc : inProgress.peakUtc, hour12: hour12)}',
      //     style: _labelStyle(context, size: 12),
      //   ),
      // );
      // FB Changed (20261224): on a narrow tile the visible part starts on a
      // new line, so the text breaks at a word and not in the middle of a
      // height. The old block is kept, commented, for history.
      // children.add(
      //   Text(
      //     '${inProgress.appearsDirection} '
      //     '${inProgress.riseElevationDeg.round()}° → '
      //     '${inProgress.disappearsDirection} '
      //     '${inProgress.setElevationDeg.round()}° · '
      //     'visible ${issDurationLabel(inProgress.duration)} · '
      //     '${compact ? 'sets' : 'peak'} '
      //     '${clock(compact ? inProgress.setUtc : inProgress.peakUtc, hour12: hour12)}',
      //     style: _labelStyle(context, size: 12),
      //   ),
      // );
      final String inProgressLine =
          '${inProgress.appearsDirection} '
          '${inProgress.riseElevationDeg.round()}° → '
          '${inProgress.disappearsDirection} '
          '${inProgress.setElevationDeg.round()}° · '
          'visible ${issDurationLabel(inProgress.duration)} · '
          '${compact ? 'sets' : 'peak'} '
          '${clock(compact ? inProgress.setUtc : inProgress.peakUtc, hour12: hour12)}';
      // FB Changed (20261224): on a narrow tile each value is its own unit:
      // the direction, the visible time and the set or peak time wrap only
      // between values and never in the middle of a value. The old single
      // wrapped Text is kept, commented, for history.
      // children.add(
      //   Text(
      //     narrow ? inProgressLine.replaceFirst(' · ', '\n') : inProgressLine,
      //     // FB Changed (20261224): the narrow tile uses an 11 px line, so the
      //     // direction and the visible time each stay on their own line.
      //     style: _labelStyle(context, size: narrow ? 11 : 12),
      //   ),
      // );
      // FB Changed (20261224): on a narrow tile the direction line uses the
      // direction helper, so the direction splits at the arrow on the smallest
      // window instead of shrinking to a smudge. The old line is kept,
      // commented, for history.
      // if (narrow) {
      //   children.add(
      //     _issUnitLine(context, 11, <String>[
      //       '${inProgress.appearsDirection} '
      //           '${inProgress.riseElevationDeg.round()}° → '
      //           '${inProgress.disappearsDirection} '
      //           '${inProgress.setElevationDeg.round()}°',
      //       'visible ${issDurationLabel(inProgress.duration)}',
      //       '${compact ? 'sets' : 'peak'} '
      //           '${clock(compact ? inProgress.setUtc : inProgress.peakUtc, hour12: hour12)}',
      //     ]),
      //   );
      // } else {
      if (narrow) {
        children.add(
          _issDirectionUnitLine(
            context,
            11,
            '${inProgress.appearsDirection} '
                '${inProgress.riseElevationDeg.round()}°',
            '${inProgress.disappearsDirection} '
                '${inProgress.setElevationDeg.round()}°',
            <String>[
              'visible ${issDurationLabel(inProgress.duration)}',
              '${compact ? 'sets' : 'peak'} '
                  '${clock(compact ? inProgress.setUtc : inProgress.peakUtc, hour12: hour12)}',
            ],
          ),
        );
      } else {
        children.add(
          Text(inProgressLine, style: _labelStyle(context, size: 12)),
        );
      }
      // FB Changed (20261224): show the calculated visual magnitude at the
      // highest visible point.
      children.add(const SizedBox(height: 2));
      children.add(
        Text(
          issMagnitudeLabel(inProgress.visualMagnitude),
          style: _labelStyle(context, size: 12),
        ),
      );
    } else if (next != null) {
      final remaining = next.riseUtc.difference(nowUtc);
      final soon = remaining <= const Duration(minutes: 10);
      // FB Changed (20261224): a short narrow tile uses a one line label, so
      // the start time and the countdown fit above the map on a two row tile.
      // The old line is kept, commented, for history.
      // children.add(
      //   Text('Next visible ISS pass', style: _labelStyle(context, size: 12)),
      // );
      // FB Changed (20261224): on a short narrow tile the one line label stays
      // on one line and scales down if it is wider than the tile. The old line
      // is kept, commented, for history.
      // children.add(
      //   Text(
      //     narrow && short ? 'Next pass' : 'Next visible ISS pass',
      //     style: _labelStyle(context, size: 12),
      //   ),
      // );
      children.add(
        _issFitLine(
          narrow && short,
          Text(
            narrow && short ? 'Next pass' : 'Next visible ISS pass',
            // FB Changed (20261225): the label wraps on a tile with a larger
            // Text size, so it is not clipped at the side of the details
            // area. Only the short narrow tile keeps one line. The old lines
            // are kept, commented, for history.
            // maxLines: 1,
            // softWrap: false,
            maxLines: narrow && short ? 1 : null,
            softWrap: narrow && short ? false : true,
            style: _labelStyle(context, size: 12),
          ),
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): the narrow layout uses the split start line
      // helper. The old block is kept, commented, for history.
      // children.add(
      //   Text(
      //     issPassStartLabel(next.riseUtc, hour12),
      //     style: _labelStyle(context, size: 14).copyWith(
      //       color: theme.colorScheme.onSurface,
      //       fontWeight: FontWeight.w600,
      //     ),
      //   ),
      // );
      children.add(
        _issStartLine(context, issPassStartLabel(next.riseUtc, hour12), narrow),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): on a narrow tile the countdown stays on one
      // line and scales to the tile width. The old block is kept, commented,
      // for history.
      // children.add(
      //   Text(
      //     issCountdownLabel(remaining),
      //     key: const ValueKey('iss-countdown'),
      //     style: _valueStyle(
      //       context,
      //       30,
      //       color: soon ? issGlobeVisibleTrackColour : null,
      //     ),
      //   ),
      // );
      // FB Changed (20261225): the countdown uses the countdown helper, so it
      // follows the Text size on a narrow tile too. The old block is kept,
      // commented, for history.
      // children.add(
      //   _issFitLine(
      //     narrow,
      //     Text(
      //       issCountdownLabel(remaining),
      //       key: const ValueKey('iss-countdown'),
      //       // FB Changed (20261225): the ISS countdown follows the Text size,
      //       // because the ISS tile has no Value size control. The old style
      //       // read the Value size and never changed. The old lines are kept,
      //       // commented, for history.
      //       // style: _valueStyle(
      //       //   context,
      //       //   30,
      //       //   color: soon ? issGlobeVisibleTrackColour : null,
      //       // ),
      //       style: _issValueStyle(
      //         context,
      //         30,
      //         color: soon ? issGlobeVisibleTrackColour : null,
      //       ),
      //     ),
      //   ),
      // );
      children.add(
        _issCountdownLine(
          context,
          narrow,
          issCountdownLabel(remaining),
          color: soon ? issGlobeVisibleTrackColour : null,
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): label the maximum height. The old block is kept,
      // commented, for history.
      // children.add(
      //   Text(
      //     'Max ${next.maxElevationDeg.round()}°',
      //     style: _valueStyle(context, 22),
      //   ),
      // );
      // FB Changed (20261224): on a narrow tile the max height stays on one
      // line and scales to the tile width. The old block is kept, commented,
      // for history.
      // children.add(
      //   Text(
      //     'Max height ${next.maxElevationDeg.round()}°',
      //     style: _valueStyle(context, 22),
      //   ),
      // );
      // FB Changed (20261224): the max height line now uses the helper, so on
      // a short narrow tile the label and the value sit on their own lines at
      // a readable size instead of shrinking to a smudge on the smallest
      // window. The old block is kept, commented, for history.
      // children.add(
      //   _issFitLine(
      //     narrow,
      //     Text(
      //       'Max height ${next.maxElevationDeg.round()}°',
      //       style: _valueStyle(context, 22),
      //     ),
      //   ),
      // );
      children.add(
        _issMaxHeightLine(
          context,
          '${next.maxElevationDeg.round()}°',
          narrow,
          short,
        ),
      );
      children.add(const SizedBox(height: 2));
      // FB Changed (20261224): label the visible time and show the height
      // above the horizon where the pass appears and disappears. The old
      // block is kept, commented, for history.
      // children.add(
      //   Text(
      //     '${next.appearsDirection} → '
      //     '${next.disappearsDirection} · '
      //     '${issDurationLabel(next.duration)}'
      //     '${compact ? '' : ' · peak ${clock(next.peakUtc, hour12: hour12)}'}',
      //     style: _labelStyle(context, size: 12),
      //   ),
      // );
      // FB Changed (20261224): on a narrow tile the visible part starts on a
      // new line, so the text breaks at a word and not in the middle of a
      // height. The old block is kept, commented, for history.
      // children.add(
      //   Text(
      //     '${next.appearsDirection} '
      //     '${next.riseElevationDeg.round()}° → '
      //     '${next.disappearsDirection} '
      //     '${next.setElevationDeg.round()}° · '
      //     'visible ${issDurationLabel(next.duration)}'
      //     '${compact ? '' : ' · peak ${clock(next.peakUtc, hour12: hour12)}'}',
      //     style: _labelStyle(context, size: 12),
      //   ),
      // );
      final String nextLine =
          '${next.appearsDirection} '
          '${next.riseElevationDeg.round()}° → '
          '${next.disappearsDirection} '
          '${next.setElevationDeg.round()}° · '
          'visible ${issDurationLabel(next.duration)}'
          '${compact ? '' : ' · peak ${clock(next.peakUtc, hour12: hour12)}'}';
      // FB Changed (20261224): on a narrow tile each value is its own unit:
      // the direction and the visible time wrap only between values and
      // never in the middle of a value. The old single wrapped Text is kept,
      // commented, for history.
      // children.add(
      //   Text(
      //     narrow ? nextLine.replaceFirst(' · ', '\n') : nextLine,
      //     // FB Changed (20261224): the narrow tile uses an 11 px line, so the
      //     // direction and the visible time each stay on their own line.
      //     style: _labelStyle(context, size: narrow ? 11 : 12),
      //   ),
      // );
      // FB Changed (20261224): on a narrow tile the direction line uses the
      // direction helper, so the direction splits at the arrow on the smallest
      // window instead of shrinking to a smudge. The old line is kept,
      // commented, for history.
      // if (narrow) {
      //   children.add(
      //     _issUnitLine(context, 11, <String>[
      //       '${next.appearsDirection} '
      //           '${next.riseElevationDeg.round()}° → '
      //           '${next.disappearsDirection} '
      //           '${next.setElevationDeg.round()}°',
      //       'visible ${issDurationLabel(next.duration)}',
      //       if (!compact) 'peak ${clock(next.peakUtc, hour12: hour12)}',
      //     ]),
      //   );
      // } else {
      if (narrow) {
        children.add(
          _issDirectionUnitLine(
            context,
            11,
            '${next.appearsDirection} '
                '${next.riseElevationDeg.round()}°',
            '${next.disappearsDirection} '
                '${next.setElevationDeg.round()}°',
            <String>[
              'visible ${issDurationLabel(next.duration)}',
              if (!compact) 'peak ${clock(next.peakUtc, hour12: hour12)}',
            ],
          ),
        );
      } else {
        children.add(
          Text(nextLine, style: _labelStyle(context, size: 12)),
        );
      }
      // FB Changed (20261224): show the calculated visual magnitude at the
      // highest visible point.
      children.add(const SizedBox(height: 2));
      children.add(
        Text(
          issMagnitudeLabel(next.visualMagnitude),
          style: _labelStyle(context, size: 12),
        ),
      );
    } else {
      children.add(
        Text(
          message ?? 'No visible ISS passes in the next days',
          style: _labelStyle(context, size: 12),
        ),
      );
    }
    if (message != null && (inProgress != null || next != null)) {
      children.add(const SizedBox(height: 2));
      children.add(Text(message, style: _labelStyle(context, size: 11)));
    }
    // FB Changed (20261224): the count button moved to _issInfoArea so it
    // stays outside the scaled details and keeps a full touch target. The old
    // block is kept, commented, for history.
    /*
    // FB Changed (20261224): when more than one pass is ahead, show the count
    // button. A tap switches the tile text to the pass list; the globe map
    // stays in place. With one pass the tile shows its details only.
    if (upcomingCount > 1 && onShowList != null) {
      children.add(const SizedBox(height: 4));
      children.add(
        TextButton(
          key: const ValueKey('iss-view-toggle'),
          onPressed: onShowList,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            minimumSize: const Size(0, 26),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          child: Text('$upcomingCount many upcoming'),
        ),
      );
    }
    */
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  // FB Changed (20261224): the pass start line. On a narrow tile it is 12 px
  // bold and puts the day and the time on two lines, so it stays readable in
  // a one column tile. The other tiles keep the 14 px single line.
  // FB Changed (20261224): the text size is a parameter, so the pass list row
  // uses the same one-line parts at 11 px. The old signature is kept,
  // commented, for history.
  // Widget _issStartLine(BuildContext context, String label, bool narrow) {
  Widget _issStartLine(
    BuildContext context,
    String label,
    bool narrow, {
    double size = 12,
  }) {
    final theme = Theme.of(context);
    // FB Changed (20261224): on a narrow tile each part of the start line sits
    // in a scale-down box with one line, so a part such as "Fri 25 Dec" or
    // "06:39" never splits in the middle on the smallest window. Each part
    // keeps its own line. The old single Text is kept, commented, for history.
    // if (narrow) {
    //   return Text(
    //     label.replaceAll(' · ', '\n'),
    //     style: _labelStyle(context, size: 12).copyWith(
    //       color: theme.colorScheme.onSurface,
    //       fontWeight: FontWeight.w600,
    //     ),
    //   );
    // }
    if (narrow) {
      final parts = label.split(' · ');
      final style = _labelStyle(context, size: size).copyWith(
        color: theme.colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final part in parts)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                part,
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
            ),
        ],
      );
    }
    return Text(
      label,
      style: _labelStyle(context, size: 14).copyWith(
        color: theme.colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  // FB Changed (20261225): the countdown line follows the tile Text size on
  // every layout. On a narrow tile at the normal Text size and below it stays
  // on one line and scales to the tile width. With a larger Text size it
  // wraps between whole values, so the countdown shows bigger instead of
  // scaling back to the same fitted line.
  Widget _issCountdownLine(
    BuildContext context,
    bool narrow,
    String label, {
    Color? color,
  }) {
    if (!narrow || _TileTextScale.of(context) <= 1.0) {
      return _issFitLine(
        narrow,
        Text(
          label,
          key: const ValueKey('iss-countdown'),
          style: _issValueStyle(context, 30, color: color),
        ),
      );
    }
    return Wrap(
      key: const ValueKey('iss-countdown'),
      spacing: 8,
      children: <Widget>[
        for (final unit in label.split(' '))
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              unit,
              maxLines: 1,
              softWrap: false,
              style: _issValueStyle(context, 30, color: color),
            ),
          ),
      ],
    );
  }

  // FB Changed (20261224): on a narrow tile a big value line stays on one
  // line and scales down to the tile width. On the other tiles the line is
  // returned as it is, because the whole text block scales there.
  Widget _issFitLine(bool narrow, Widget line) {
    if (!narrow) {
      return line;
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: line,
    );
  }

  // FB Changed (20261224): the max height line. On a short narrow tile the
  // label and the value sit on their own lines: the label scales down to the
  // tile width and the value stays at a readable size, so neither shrinks to
  // a smudge on the smallest window. The other layouts keep the single
  // fitted line, which stays readable at their width.
  Widget _issMaxHeightLine(
    BuildContext context,
    String height,
    bool narrow,
    bool short,
  ) {
    if (narrow && short) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Max height',
              maxLines: 1,
              softWrap: false,
              style: _labelStyle(context, size: 13),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              height,
              maxLines: 1,
              softWrap: false,
              // FB Changed (20261225): the max height value follows the Text
              // size, because the ISS tile has no Value size control. The old
              // line read the Value size and never changed. The old line is
              // kept, commented, for history.
              // style: _valueStyle(context, 18),
              style: _issValueStyle(context, 18),
            ),
          ),
        ],
      );
    }
    return _issFitLine(
      narrow,
      Text(
        'Max height $height',
        // FB Changed (20261225): the max height value follows the Text size,
        // because the ISS tile has no Value size control. The old line read
        // the Value size and never changed. The old line is kept, commented,
        // for history.
        // style: _valueStyle(context, 22),
        style: _issValueStyle(context, 22),
      ),
    );
  }

  // FB Changed (20261224): a narrow row line made of whole values. Each value
  // is its own text, so a line break only comes between values and never in
  // the middle of a value. The dot stays at the end of the value before the
  // break, so a wrapped line reads as a list that continues below.
  // FB Changed (20261224): each value now sits in a scale-down box with one
  // line, so a value never splits, even on the smallest window or with a
  // larger tile text size. A value that is too wide scales down as one piece.
  // The old plain Text units are kept, commented, for history.
  // Widget _issUnitLine(BuildContext context, double size, List<String> values) {
  //   final units = <Widget>[];
  //   for (var i = 0; i < values.length; i++) {
  //     final unit = i + 1 < values.length ? '${values[i]} · ' : values[i];
  //     units.add(Text(unit, style: _labelStyle(context, size: size)));
  //   }
  //   return Wrap(children: units);
  // }
  Widget _issUnitLine(BuildContext context, double size, List<String> values) {
    final units = <Widget>[];
    for (var i = 0; i < values.length; i++) {
      final unit = i + 1 < values.length ? '${values[i]} · ' : values[i];
      units.add(
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            unit,
            maxLines: 1,
            softWrap: false,
            style: _labelStyle(context, size: size),
          ),
        ),
      );
    }
    return Wrap(children: units);
  }

  // FB Changed (20261224): a narrow line made of single words, each in a
  // scale-down box with one line, so a word such as "upcoming", "Current" or
  // "position" never splits in the middle on the smallest window. The space
  // between the words comes from the wrap spacing, so a line break only comes
  // between words. The map caption centers its words.
  Widget _issWrapUnits(
    BuildContext context,
    double size,
    List<String> words, {
    Key? key,
    WrapAlignment alignment = WrapAlignment.start,
  }) {
    return Wrap(
      key: key,
      alignment: alignment,
      spacing: 3.0,
      children: <Widget>[
        for (final word in words)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              word,
              maxLines: 1,
              softWrap: false,
              style: _labelStyle(context, size: size),
            ),
          ),
      ],
    );
  }

  // FB Changed (20261224): the narrow direction line. The direction, for
  // example "NNW 8° → E 5°", is one unit when the tile is wide enough. On the
  // smallest window it splits at the arrow into "NNW 8°" and "→ E 5°", so
  // each part stays readable instead of scaling to a smudge. The other values
  // follow as their own units.
  Widget _issDirectionUnitLine(
    BuildContext context,
    double size,
    String from,
    String to,
    List<String> rest,
  ) {
    return LayoutBuilder(
      builder: (context, box) {
        // FB Changed (20261224): below about 6.0 times the resolved text size
        // the whole direction would shrink below about 80 percent, so it
        // splits at the arrow. A 97 px one column tile keeps the whole
        // direction; the smallest window splits it. The resolved size includes
        // the tile text size step and the system text size, so a larger text
        // setting also moves the split point. The factor is a tunable
        // threshold, not a hard rule. The old unscaled size line is kept,
        // commented, for history.
        // final bool split = box.maxWidth < size * 6.0;
        final double labelSize =
            _labelStyle(context, size: size).fontSize ?? size;
        final double resolved =
            MediaQuery.textScalerOf(context).scale(labelSize);
        final bool split = box.maxWidth < resolved * 6.0;
        final values = split
            ? <String>[from, '→ $to', ...rest]
            : <String>['$from → $to', ...rest];
        return _issUnitLine(context, size, values);
      },
    );
  }

  // FB Changed (20261224): the narrow map block. The map spans the tile width
  // and the caption wraps under it at 11 px, so the caption stays readable at
  // one column. The old fixed block stays for the other tiles.
  // FB Changed (20261224): the station icon now sits at the top right corner
  // of the narrow map, so it stays with the map and never covers the words
  // when the words come first. The old signature is kept, commented, for
  // history.
  // Widget _issMapBlockNarrow(
  //   BuildContext context,
  //   Widget map,
  //   String caption,
  // ) {
  Widget _issMapBlockNarrow(
    BuildContext context,
    Widget map,
    String caption,
    Widget icon,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // FB Changed (20261224): the map and the icon share one stack. The old
        // line is kept, commented, for history.
        // AspectRatio(aspectRatio: 2, child: map),
        Stack(
          children: <Widget>[
            AspectRatio(aspectRatio: 2, child: map),
            Positioned(top: 0, right: 0, child: icon),
          ],
        ),
        const SizedBox(height: 3),
        // FB Changed (20261224): the caption wraps by words instead of
        // splitting a word in the middle on the smallest window. The old Text
        // is kept, commented, for history.
        // Text(
        //   caption,
        //   key: const ValueKey('iss-map-caption'),
        //   textAlign: TextAlign.center,
        //   style: _labelStyle(context, size: 11),
        // ),
        _issWrapUnits(
          context,
          11,
          caption.split(' '),
          key: const ValueKey('iss-map-caption'),
          alignment: WrapAlignment.center,
        ),
      ],
    );
  }

  // FB Changed (20261224): the narrow layout for a one column tile. The map
  // and its caption sit above the words. The words keep a readable size and
  // wrap, and the area scrolls when it is taller than the tile. The view
  // button stays at the bottom of the tile when there is room, so it keeps a
  // full touch target.
  Widget _issNarrowArea(
    BuildContext context, {
    required Widget mapBlock,
    required Widget info,
    required bool showList,
    required int upcomingCount,
    required double innerHeight,
  }) {
    final bool hasButton = showList || upcomingCount > 1;
    final bool fixedButton = innerHeight >= 74.0;
    final Widget button = SizedBox(
      height: 32,
      width: double.infinity,
      child: TextButton(
        key: const ValueKey('iss-view-toggle'),
        onPressed: showList ? _showNextPass : _showPassList,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(showList ? 'Next pass' : '$upcomingCount upcoming'),
        ),
      ),
    );
    // FB Changed (20261224): a short narrow tile (two rows high, the default
    // ISS size) puts the words first, so the next pass and its countdown show
    // at once. The map and the rest of the words follow in the scroll. The
    // old order is kept, commented, for history.
    // final Widget body = Column(
    //   crossAxisAlignment: CrossAxisAlignment.stretch,
    //   children: <Widget>[
    //     mapBlock,
    //     const SizedBox(height: 6),
    //     info,
    //     const SizedBox(height: 24),
    //     if (hasButton && !fixedButton) ...<Widget>[
    //       const SizedBox(height: 6),
    //       button,
    //     ],
    //   ],
    // );
    final bool short = innerHeight < 140.0;
    final Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (short) ...<Widget>[
          info,
          const SizedBox(height: 6),
          mapBlock,
        ] else ...<Widget>[
          mapBlock,
          const SizedBox(height: 6),
          info,
        ],
        // FB Changed (20261224): a small bottom padding clears the 4 px fade
        // and lets the caption and the map fit in view at the end of the
        // scroll. The old 24 px padding is kept, commented, for history.
        // const SizedBox(height: 24);
        const SizedBox(height: 4),
        if (hasButton && !fixedButton) ...<Widget>[
          const SizedBox(height: 6),
          button,
        ],
      ],
    );
    // FB Changed (20261224): the narrow scroll view uses the tile scroll
    // controller, so the scroll hint strip knows when more content sits below
    // and hides at the end. The old scroll views are kept, commented, for
    // history.
    // final Widget scrollView = showList
    //     ? SingleChildScrollView(
    //         key: const ValueKey('iss-pass-list'),
    //         child: body,
    //       )
    //     : SingleChildScrollView(child: body);
    final Widget scrollView = SingleChildScrollView(
      key: showList ? const ValueKey('iss-pass-list') : null,
      controller: _issScroll,
      child: body,
    );
    // FB Changed (20261224): check the scroll after this layout, so the hint
    // appears at once when the content does not fit.
    _scheduleIssScrollCheck();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          // FB Changed (20261224): the bottom edge of the scroll area fades
          // out, so a partly visible line looks like a scroll hint and not a
          // cut line.
          child: ShaderMask(
            // FB Changed (20261224): the fade is a short fixed strip at the
            // bottom edge, so it marks the cut line and never dims a full
            // line above it. The old percentage gradient is kept, commented,
            // for history.
            // shaderCallback: (Rect rect) {
            //   return const LinearGradient(
            //     begin: Alignment.topCenter,
            //     end: Alignment.bottomCenter,
            //     colors: <Color>[
            //       Colors.white,
            //       Colors.white,
            //       Colors.transparent,
            //     ],
            //     stops: <double>[0, 0.90, 1],
            //   ).createShader(rect);
            // },
            shaderCallback: (Rect rect) {
              // FB Changed (20261224): the fade is 4 px high, so it softens a
              // cut line and leaves the full line above it crisp. The old
              // 8 px value is kept, commented, for history.
              // final double fade = rect.height <= 16.0
              //     ? 0.4
              //     : 8.0 / rect.height;
              final double fade = rect.height <= 12.0
                  ? 0.4
                  : 4.0 / rect.height;
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const <Color>[
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: <double>[0, 1.0 - fade, 1],
              ).createShader(rect);
            },
            blendMode: BlendMode.dstIn,
            child: scrollView,
          ),
        ),
        // FB Changed (20261224): on a short narrow tile the map sits below
        // the words, so a small strip under the scroll area says that the map
        // is below while there is more to scroll. A one row tile is too small
        // for the strip, so it only gets the bottom fade. The old note about
        // the strip height is kept, commented, for history.
        // FB Changed (20261224): the strip now collapses when there is no more
        // content below, so at the end of the scroll the map and caption take
        // the strip space and fit in view. The intermediate scale-down strip
        // added and replaced in this same change was never shipped, so it is
        // removed instead of kept as history; the old plain strip below stays
        // for history.
        // FB Changed (20261224): the strip keeps its height when the hint is
        // off, so the layout does not jump.
        // FB Changed (20261224): the hint text now sits in a scale-down box,
        // so it never wraps or clips on a very narrow tile or with a larger
        // tile text size. The old plain Text is kept, commented, for history.
        // if (short && innerHeight >= 74.0) ...<Widget>[
        //   SizedBox(
        //     height: 13,
        //     child: Center(
        //       child: _issMoreBelow
        //           ? Text(
        //               'Map below ↓',
        //               key: const ValueKey('iss-scroll-hint'),
        //               style: _labelStyle(context, size: 9.5).copyWith(
        //                 fontWeight: FontWeight.w600,
        //               ),
        //             )
        //           : const SizedBox.shrink(),
        //     ),
        //   ),
        // ],
        if (short && innerHeight >= 74.0 && _issMoreBelow) ...<Widget>[
          SizedBox(
            height: 13,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Map below ↓',
                  key: const ValueKey('iss-scroll-hint'),
                  maxLines: 1,
                  softWrap: false,
                  style: _labelStyle(context, size: 9.5).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
        if (hasButton && fixedButton) ...<Widget>[
          const SizedBox(height: 2),
          button,
        ],
      ],
    );
  }

  // FB Changed (20261224): the pass list on a narrow tile. The count label
  // and the rows keep their normal text size and wrap, so the list stays
  // readable at one column. The caller puts this list in the tile scroll.
  Widget _issPassListNarrow(
    BuildContext context,
    AppController controller,
    List<IssPass> passes,
  ) {
    final hour12 = controller.profile.hour12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // FB Changed (20261224): the count label wraps by words instead of
        // splitting "upcoming" in the middle on the smallest window. The old
        // Text is kept, commented, for history.
        // Text(
        //   '${passes.length} upcoming',
        //   key: const ValueKey('iss-upcoming-count'),
        //   style: _labelStyle(context, size: 11),
        // ),
        _issWrapUnits(
          context,
          11,
          <String>['${passes.length}', 'upcoming'],
          key: const ValueKey('iss-upcoming-count'),
        ),
        const SizedBox(height: 2),
        for (var i = 0; i < passes.length; i++)
          KeyedSubtree(
            key: ValueKey('iss-pass-row-$i'),
            child: _issPassRowNarrow(context, passes[i], hour12),
          ),
      ],
    );
  }

  // FB Changed (20261224): one pass row for a narrow tile. Each line wraps at
  // its normal size instead of scaling down to fit.
  Widget _issPassRowNarrow(
    BuildContext context,
    IssPass pass,
    bool hour12,
  ) {
    // FB Changed (20261224): the row header now uses the start line helper,
    // which reads the theme itself, so this local is no longer used. The old
    // line is kept, commented, for history.
    // final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // FB Changed (20261224): the date and the time sit on their own
          // lines, and each part sits in a scale-down box, so the dot never
          // dangles at the end of a wrapped line and a part never splits in
          // the middle on the smallest window. The old single Text is kept,
          // commented, for history.
          // Text(
          //   issPassStartLabel(pass.riseUtc, hour12),
          //   style: _labelStyle(context, size: 11).copyWith(
          //     color: theme.colorScheme.onSurface,
          //     fontWeight: FontWeight.w600,
          //   ),
          // ),
          _issStartLine(
            context,
            issPassStartLabel(pass.riseUtc, hour12),
            true,
            size: 11,
          ),
          // FB Changed (20261224): each value is its own unit, so the row
          // wraps only between values and never in the middle of a value
          // like "7 min" or "-3.4". The old single Text lines are kept,
          // commented, for history.
          // Text(
          //   'Max ${pass.maxElevationDeg.round()}° · '
          //   '${issDurationLabel(pass.duration)} · '
          //   '${issMagnitudeLabel(pass.visualMagnitude)}',
          //   style: _labelStyle(context, size: 10),
          // ),
          // Text(
          //   '${pass.appearsDirection} ${pass.riseElevationDeg.round()}° → '
          //   '${pass.disappearsDirection} ${pass.setElevationDeg.round()}° · '
          //   'peak ${clock(pass.peakUtc, hour12: hour12)}',
          //   style: _labelStyle(context, size: 10),
          // ),
          _issUnitLine(context, 10, <String>[
            'Max ${pass.maxElevationDeg.round()}°',
            issDurationLabel(pass.duration),
            issMagnitudeLabel(pass.visualMagnitude),
          ]),
          // FB Changed (20261224): the direction line uses the direction
          // helper, so the direction splits at the arrow on the smallest window
          // instead of shrinking to a smudge. The old line is kept, commented,
          // for history.
          // _issUnitLine(context, 10, <String>[
          //   '${pass.appearsDirection} '
          //       '${pass.riseElevationDeg.round()}° → '
          //       '${pass.disappearsDirection} '
          //       '${pass.setElevationDeg.round()}°',
          //   'peak ${clock(pass.peakUtc, hour12: hour12)}',
          // ]),
          _issDirectionUnitLine(
            context,
            10,
            '${pass.appearsDirection} '
                '${pass.riseElevationDeg.round()}°',
            '${pass.disappearsDirection} '
                '${pass.setElevationDeg.round()}°',
            <String>['peak ${clock(pass.peakUtc, hour12: hour12)}'],
          ),
        ],
      ),
    );
  }

  /// FB Changed (20261224): the tile info area. The pass list fills the space
  /// and scrolls. Details scale to fit, and the count button sits in a fixed
  /// control row outside the scale, so it keeps a usable touch target.
  // FB Changed (20261225): the next pass details in the wide and tall tiles
  // follow the tile Text size. At the normal Text size and below, the details
  // keep the fitted box, shrunk by the Text size, so all the details stay in
  // view as before. Above the normal Text size, the details keep their own
  // size and scroll when they are taller than the area, because the fitted
  // box shrank the whole block back to fit and cancelled the Text size
  // change. The old fixed fitted box is kept in _issInfoArea, commented, for
  // history.
  Widget _issDetailsArea(BuildContext context, Widget info) {
    final double textScale = _TileTextScale.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        if (textScale <= 1.0 &&
            box.maxWidth.isFinite &&
            box.maxHeight.isFinite) {
          // The fitted box gets a box the size of the area times the Text
          // size, so the fitted details render at the Text size and still
          // leave no line wider than the area when the Text size is smaller.
          return Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: box.maxWidth * textScale,
              height: box.maxHeight * textScale,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: info,
              ),
            ),
          );
        }
        final double maxHeight = box.maxHeight.isFinite ? box.maxHeight : 0.0;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: maxHeight),
            child: Align(alignment: Alignment.centerLeft, child: info),
          ),
        );
      },
    );
  }

  Widget _issInfoArea(
    BuildContext context, {
    required Widget info,
    required bool showList,
    required int upcomingCount,
  }) {
    if (showList) {
      return info;
    }
    if (upcomingCount <= 1) {
      // FB Changed (20261225): the details now use the scroll area helper, so
      // the Text size changes the next pass details. The old scaled box is
      // kept, commented, for history.
      // return Align(
      //   alignment: Alignment.centerLeft,
      //   child: FittedBox(
      //     fit: BoxFit.scaleDown,
      //     alignment: Alignment.centerLeft,
      //     child: info,
      //   ),
      // );
      return _issDetailsArea(context, info);
    }
    // FB Changed (20261224): the button fills the column width and its label
    // scales down, so a compact tile keeps a 32 px touch target without an
    // overflow. The old column is kept, commented, for history.
    // return Column(
    //   crossAxisAlignment: CrossAxisAlignment.start,
    //   children: <Widget>[
    //     Expanded(
    //       child: Align(
    //         alignment: Alignment.centerLeft,
    //         child: FittedBox(
    //           fit: BoxFit.scaleDown,
    //           alignment: Alignment.centerLeft,
    //           child: info,
    //         ),
    //       ),
    //     ),
    //     const SizedBox(height: 2),
    //     SizedBox(
    //       height: 32,
    //       child: TextButton(
    //         key: const ValueKey('iss-view-toggle'),
    //         onPressed: _showPassList,
    //         style: TextButton.styleFrom(
    //           padding: const EdgeInsets.symmetric(horizontal: 6),
    //           minimumSize: const Size(0, 32),
    //           tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    //           visualDensity: VisualDensity.compact,
    //         ),
    //         child: Text('$upcomingCount many upcoming'),
    //       ),
    //     ),
    //   ],
    // );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // FB Changed (20261225): the details now use the scroll area helper,
        // so the Text size changes the next pass details. The old scaled box
        // is kept, commented, for history.
        // Expanded(
        //   child: Align(
        //     alignment: Alignment.centerLeft,
        //     child: FittedBox(
        //       fit: BoxFit.scaleDown,
        //       alignment: Alignment.centerLeft,
        //       child: info,
        //     ),
        //   ),
        // ),
        Expanded(
          child: _issDetailsArea(context, info),
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 32,
          width: double.infinity,
          child: TextButton(
            key: const ValueKey('iss-view-toggle'),
            onPressed: _showPassList,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                // FB Changed (20261224): the count no longer says "many". The
                // old line is kept, commented, for history.
                // '$upcomingCount many upcoming',
                '$upcomingCount upcoming',
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// FB Changed (20261224): the pass list on the tile. Each row gives the
  /// start time, the maximum height, the visible time and the magnitude. The
  /// list scrolls inside the text area, and the globe map stays beside it.
  Widget _issPassList(
    BuildContext context,
    AppController controller,
    List<IssPass> passes,
  ) {
    final hour12 = controller.profile.hour12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // FB Changed (20261224): the Next pass button stays outside the scale
        // so it keeps a full touch target; only the count text scales down on
        // narrow tiles. The old scaled row is kept, commented, for history.
        // SizedBox(
        //   height: 28,
        //   child: FittedBox(
        //     fit: BoxFit.scaleDown,
        //     alignment: Alignment.centerLeft,
        //     child: Row(
        //       mainAxisSize: MainAxisSize.min,
        //       children: <Widget>[
        //         Text(
        //           '${passes.length} many upcoming',
        //           key: const ValueKey('iss-upcoming-count'),
        //           style: _labelStyle(context, size: 11),
        //         ),
        //         const SizedBox(width: 6),
        //         TextButton(
        //           key: const ValueKey('iss-view-toggle'),
        //           onPressed: _showNextPass,
        //           style: TextButton.styleFrom(
        //             padding: const EdgeInsets.symmetric(
        //               horizontal: 4,
        //               vertical: 2,
        //             ),
        //             minimumSize: const Size(0, 26),
        //             tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        //             visualDensity: VisualDensity.compact,
        //           ),
        //           child: const Text('Next pass'),
        //         ),
        //       ],
        //     ),
        //   ),
        // ),
        // FB Changed (20261224): the count text, the list and the Next pass
        // button are stacked. Both buttons fill the width, so a compact tile
        // keeps a 32 px touch target without an overflow. The old header row
        // is kept, commented, for history.
        /*
        SizedBox(
          height: 32,
          child: Row(
            children: <Widget>[
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${passes.length} many upcoming',
                    key: const ValueKey('iss-upcoming-count'),
                    style: _labelStyle(context, size: 11),
                  ),
                ),
              ),
              SizedBox(
                height: 32,
                child: TextButton(
                  key: const ValueKey('iss-view-toggle'),
                  onPressed: _showNextPass,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Next pass'),
                ),
              ),
            ],
          ),
        ),
        */
        SizedBox(
          height: 20,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              // FB Changed (20261224): the count no longer says "many". The old
              // line is kept, commented, for history.
              // '${passes.length} many upcoming',
              '${passes.length} upcoming',
              key: const ValueKey('iss-upcoming-count'),
              style: _labelStyle(context, size: 11),
            ),
          ),
        ),
        const SizedBox(height: 2),
        // FB Changed (20261224): the bottom edge of the pass list now fades
        // out, so a partly visible next pass looks like a scroll hint and not
        // a cut line. The list also gets a small bottom padding, so the last
        // pass can scroll clear of the fade. The old ListView is kept,
        // commented, for history.
        // Expanded(
        //   child: ListView.builder(
        //     key: const ValueKey('iss-pass-list'),
        //     padding: EdgeInsets.zero,
        //     itemCount: passes.length,
        //     itemBuilder: (context, index) {
        //       return KeyedSubtree(
        //         key: ValueKey('iss-pass-row-$index'),
        //         child: _issPassRow(context, passes[index], hour12),
        //       );
        //     },
        //   ),
        // ),
        Expanded(
          child: ShaderMask(
            shaderCallback: (rect) {
              return const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: <double>[0, 0.78, 1],
              ).createShader(rect);
            },
            blendMode: BlendMode.dstIn,
            child: ListView.builder(
              key: const ValueKey('iss-pass-list'),
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: passes.length,
              itemBuilder: (context, index) {
                return KeyedSubtree(
                  key: ValueKey('iss-pass-row-$index'),
                  child: _issPassRow(context, passes[index], hour12),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 32,
          width: double.infinity,
          child: TextButton(
            key: const ValueKey('iss-view-toggle'),
            onPressed: _showNextPass,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Next pass'),
            ),
          ),
        ),
      ],
    );
  }

  // FB Changed (20261224): one compact pass row for the tile list.
  Widget _issPassRow(BuildContext context, IssPass pass, bool hour12) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // FB Changed (20261224): each row line now scales down to fit the
          // tile width, so a small or wide tile shows the complete start
          // time, height, brightness and peak time with no ellipsis. The old
          // Text widgets are kept, commented, for history.
          // Text(
          //   issPassStartLabel(pass.riseUtc, hour12),
          //   maxLines: 1,
          //   overflow: TextOverflow.ellipsis,
          //   style: _labelStyle(context, size: 11).copyWith(
          //     color: theme.colorScheme.onSurface,
          //     fontWeight: FontWeight.w600,
          //   ),
          // ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              issPassStartLabel(pass.riseUtc, hour12),
              maxLines: 1,
              style: _labelStyle(context, size: 11).copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          // Text(
          //   'Max ${pass.maxElevationDeg.round()}° · '
          //   '${issDurationLabel(pass.duration)} · '
          //   '${issMagnitudeLabel(pass.visualMagnitude)}',
          //   maxLines: 1,
          //   overflow: TextOverflow.ellipsis,
          //   style: _labelStyle(context, size: 10),
          // ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Max ${pass.maxElevationDeg.round()}° · '
              '${issDurationLabel(pass.duration)} · '
              '${issMagnitudeLabel(pass.visualMagnitude)}',
              maxLines: 1,
              style: _labelStyle(context, size: 10),
            ),
          ),
          // FB Changed (20261224): the tile row also gives where the pass
          // appears and disappears and the peak time, like the full list.
          // Text(
          //   '${pass.appearsDirection} ${pass.riseElevationDeg.round()}° → '
          //   '${pass.disappearsDirection} ${pass.setElevationDeg.round()}° · '
          //   'peak ${clock(pass.peakUtc, hour12: hour12)}',
          //   maxLines: 1,
          //   overflow: TextOverflow.ellipsis,
          //   style: _labelStyle(context, size: 10),
          // ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${pass.appearsDirection} ${pass.riseElevationDeg.round()}° → '
              '${pass.disappearsDirection} ${pass.setElevationDeg.round()}° · '
              'peak ${clock(pass.peakUtc, hour12: hour12)}',
              maxLines: 1,
              style: _labelStyle(context, size: 10),
            ),
          ),
        ],
      ),
    );
  }
}
