// Tempest Dashboard
// FB Changed (20261221): created this file. It builds the official US Census
// TIGERweb county line overlay for one map box. The service returns a
// transparent PNG with thin county outlines and no fill, so the lines line up
// with the local radar image. Layer 82 is "Counties" in the current vintage
// map service; it is visible from 1:12,000,000 to 1:100, which covers the
// local radar map scale. Source: US Census Bureau TIGERweb, public domain, no
// key.

import 'registry.dart';

const String censusCountiesExportUrl =
    'https://tigerweb.geo.census.gov/arcgis/rest/services/TIGERweb/'
    'tigerWMS_Current/MapServer/export';

/// The county line overlay for a box. It is a static image: county lines do
/// not move, so one fetch a day is enough. A failed fetch only costs the
/// county lines.
SourceSpec censusCountiesSourceFor(LatLngBounds bounds) {
  return SourceSpec(
    id: 'census_county_lines',
    // A map kind gets its own cache budget and cannot evict radar frames.
    kind: 'map',
    name: 'US Census county lines',
    adapter: 'wms',
    enabled: true,
    bounds: bounds,
    urlTemplate:
        '$censusCountiesExportUrl?bbox={bbox}&bboxSR=4326&imageSR=4326'
        '&size={width},{height}&format=png32&transparent=true'
        '&layers=show:82&f=image',
    attribution: 'U.S. Census Bureau TIGERweb',
    licence: 'Public domain',
    licenceUrl: 'https://www.census.gov/about/policies/open-gov.html',
    refreshSeconds: 86400,
    frames: 1,
  );
}
