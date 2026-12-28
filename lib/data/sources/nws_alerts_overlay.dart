// Tempest Dashboard
// FB Changed (20261228): created this file. It builds the official NWS WWA
// warning and hazard overlay sources for one map box. The NOAA GeoServer
// serves both layers as transparent WMS images, so they line up with the local
// radar image. The layers are public domain and need no key.
// Source: https://opengeo.ncep.noaa.gov/geoserver/www/index.html

import 'registry.dart';

const String nwsAlertWarningsUrl =
    'https://opengeo.ncep.noaa.gov/geoserver/wwa/warnings/ows';
const String nwsAlertHazardsUrl =
    'https://opengeo.ncep.noaa.gov/geoserver/wwa/hazards/ows';

/// FB Changed (20261228): the short-fuse warning layer for a radar map box.
/// It covers tornado, severe thunderstorm, flash flood and special marine
/// warnings. A map kind gets its own cache budget, so it cannot evict radar
/// frames.
SourceSpec nwsAlertWarningsSourceFor(LatLngBounds bounds) {
  return SourceSpec(
    id: 'nws_alert_warnings',
    kind: 'map',
    name: 'NWS short-fuse warnings',
    adapter: 'wms',
    enabled: true,
    bounds: bounds,
    urlTemplate:
        '$nwsAlertWarningsUrl?service=WMS&version=1.1.1'
        '&request=GetMap&layers=wwa:warnings&styles=wwa_warnings'
        '&srs=EPSG:4326&bbox={bbox}&width={width}&height={height}'
        '&format=image/png&transparent=true',
    attribution: 'NOAA/NWS WWA short-fuse warnings',
    licence: 'Public domain',
    licenceUrl: 'https://www.weather.gov/disclaimer',
    // FB Changed (20261228): the cached layer expires after 60 seconds, which
    // is shorter than the 120-second overlay timer, so every timer tick
    // fetches a fresh layer. The old line is kept, commented, for history.
    // refreshSeconds: 120,
    refreshSeconds: 60,
    frames: 1,
  );
}

/// FB Changed (20261228): the hazard layer for a radar map box. It covers
/// watches, warnings and advisories.
SourceSpec nwsAlertHazardsSourceFor(LatLngBounds bounds) {
  return SourceSpec(
    id: 'nws_alert_hazards',
    kind: 'map',
    name: 'NWS watches and advisories',
    adapter: 'wms',
    enabled: true,
    bounds: bounds,
    urlTemplate:
        '$nwsAlertHazardsUrl?service=WMS&version=1.1.1'
        '&request=GetMap&layers=wwa:hazards&styles=wwa_hazards'
        '&srs=EPSG:4326&bbox={bbox}&width={width}&height={height}'
        '&format=image/png&transparent=true',
    attribution: 'NOAA/NWS WWA hazards',
    licence: 'Public domain',
    licenceUrl: 'https://www.weather.gov/disclaimer',
    // FB Changed (20261228): the cached layer expires after 60 seconds, which
    // is shorter than the 120-second overlay timer, so every timer tick
    // fetches a fresh layer. The old line is kept, commented, for history.
    // refreshSeconds: 120,
    refreshSeconds: 60,
    frames: 1,
  );
}
