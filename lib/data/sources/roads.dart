// Tempest Console
// FB Changed (20261213): created this file. It builds the official US Census
// TIGERweb major road overlay for one map box. The transport service returns a
// transparent PNG for the box, so the roads line up with the radar image.
// Layer 0 is the interstate set and layer 2 is the primary road set. The
// service hides a layer when the map scale is outside that layer's range.
// Source: US Census Bureau TIGERweb, public domain, no key.

import 'registry.dart';

const String censusRoadsExportUrl =
    'https://tigerweb.geo.census.gov/arcgis/rest/services/TIGERweb/'
    'Transportation/MapServer/export';

/// The major road overlay for a box. It is a static image: roads do not move,
/// so one fetch a day is enough. A failed fetch only costs the road lines.
SourceSpec censusRoadsSourceFor(LatLngBounds bounds) {
  return SourceSpec(
    id: 'census_major_roads',
    // A map kind gets its own cache budget and cannot evict radar frames.
    kind: 'map',
    name: 'US Census major roads',
    adapter: 'wms',
    enabled: true,
    bounds: bounds,
    urlTemplate:
        '$censusRoadsExportUrl?bbox={bbox}&bboxSR=4326&imageSR=4326'
        '&size={width},{height}&format=png32&transparent=true'
        '&layers=show:0,2&f=image',
    attribution: 'U.S. Census Bureau TIGERweb',
    licence: 'Public domain',
    licenceUrl: 'https://www.census.gov/about/policies/open-gov.html',
    refreshSeconds: 86400,
    frames: 1,
  );
}
