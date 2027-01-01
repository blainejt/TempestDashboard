// Tempest Dashboard
// FB Changed (20261221): created this file. It holds the full list of data
// credits shown in the About dialog. Each entry names the provider, the data
// the app gets from it, the licence shown by the provider and the official
// page that opens from the dialog. The values match the built-in source files
// and the app's map and image assets.

/// FB Changed (20261221): one data credit in the About dialog.
class DataCredit {
  const DataCredit({
    required this.name,
    required this.provides,
    required this.licence,
    required this.url,
  });

  /// FB Changed (20261221): the provider name.
  final String name;

  /// FB Changed (20261221): the data the app gets from this provider.
  final String provides;

  /// FB Changed (20261221): the licence or terms from the provider.
  final String licence;

  /// FB Changed (20261221): the official https page for the provider or terms.
  final String url;
}

// FB Changed (20261221): the full list of data sources used by the app. The
// order follows the tile picker: Tempest station data first, then 3rd party
// weather, outer space, and the maps and images.
const List<DataCredit> dataCredits = <DataCredit>[
  DataCredit(
    name: 'WeatherFlow Tempest API',
    provides:
        'Station observations, forecast, nearcast rain and station details. '
        'The app uses the REST and WebSocket API with your WeatherFlow token.',
    licence: 'WeatherFlow API terms',
    url: 'https://weatherflow.github.io/Tempest/api/',
  ),
  DataCredit(
    name: 'OpenAQ',
    provides:
        'Nearest air quality station with PM2.5 and PM10 values. Needs a '
        'free OpenAQ API key.',
    licence: 'Depends on the station; shown on the tile',
    url: 'https://docs.openaq.org/about/terms',
  ),
  // FB Changed (20261228): Open-Meteo supplies the separate forecast tile.
  // The tile shows the credit line next to its data. This credit is new.
  DataCredit(
    name: 'Open-Meteo',
    // FB Changed (20261231): the tile now also shows a sky icon and the
    // conditions text. The old lines are kept, commented, for history.
    // provides:
    //     'Daily weather forecast for the Open-Meteo forecast tile: low and '
    //     'high temperature, wind, precipitation chance and precipitation '
    //     'type. No API key is needed.',
    provides:
        'Daily weather forecast for the Open-Meteo forecast tile: sky icon, '
        'conditions, low and high temperature, wind, precipitation chance and '
        'precipitation type. No API key is needed.',
    licence: 'CC BY 4.0',
    url: 'https://open-meteo.com/en/licence',
  ),
  DataCredit(
    name: 'NOAA National Weather Service (NWS)',
    provides:
        'US weather alerts, national and local radar loops, radar station '
        'list, and the NOAA NODD NEXRAD Level 2 radar files hosted by NSF '
        'Unidata.',
    licence: 'Public domain',
    url: 'https://www.weather.gov/disclaimer',
  ),
  DataCredit(
    name: 'NOAA National Hurricane Center (NHC)',
    provides: 'Active tropical storms and tracks in the Atlantic and Pacific.',
    licence: 'Public domain',
    url: 'https://www.nhc.noaa.gov/',
  ),
  DataCredit(
    name: 'Environment and Climate Change Canada (ECCC)',
    provides: 'Weather alerts and radar images for Canada.',
    licence: 'Open Government Licence – Canada',
    url: 'https://eccc-msc.github.io/open-data/licence/readme_en/',
  ),
  // FB Changed (20261231): MeteoAlarm supplies the Europe weather alerts.
  // This credit is new.
  DataCredit(
    name: 'EUMETNET – MeteoAlarm',
    provides:
        'Weather alerts for Europe from the official MeteoAlarm country feeds '
        'and their EMMA_ID warning areas.',
    licence: 'CC BY 4.0',
    url: 'https://meteoalarm.org/en/live/page/redistribution-hub',
  ),
  DataCredit(
    name: 'Deutscher Wetterdienst (DWD)',
    provides: 'Radar images for Germany.',
    licence: 'CC BY 4.0',
    url: 'https://www.dwd.de/DE/leistungen/opendata/opendata.html',
  ),
  DataCredit(
    name: 'MET Norway',
    provides: 'Radar images for the Nordic area.',
    licence: 'NLOD and CC BY 4.0',
    url: 'https://www.met.no/en/About-us/terms-of-use',
  ),
  DataCredit(
    name: 'EUMETSAT',
    provides:
        'MTG satellite imagery for Europe, Africa and the Indian Ocean.',
    licence: 'EUMETSAT data policy',
    url: 'https://www.eumetsat.int/eumetsat-data-licensing',
  ),
  DataCredit(
    name: 'NASA GIBS / ESDIS',
    provides:
        'GOES-East, GOES-West and Himawari satellite imagery. GOES data '
        'comes from NOAA/NESDIS/STAR; Himawari data comes from JMA.',
    licence: 'NASA open data',
    url: 'https://www.earthdata.nasa.gov/engage/open-data-services-software-policies',
  ),
  DataCredit(
    name: 'GDACS',
    provides: 'Active tropical storms worldwide.',
    licence: 'CC BY 4.0',
    url: 'https://www.gdacs.org/Documents/GDACS_Terms_of_use.pdf',
  ),
  DataCredit(
    name: 'CelesTrak',
    provides:
        'ISS orbit record (NORAD element set, catalog 25544) for the ISS '
        'spotting tile.',
    licence: 'CelesTrak usage policy',
    url: 'https://celestrak.org/usage-policy.php',
  ),
  DataCredit(
    name: 'Natural Earth',
    provides:
        'Land, coastline, country and state boundary outlines used on the '
        'maps.',
    licence: 'Public domain',
    url: 'https://www.naturalearthdata.com/about/terms-of-use/',
  ),
  DataCredit(
    name: 'U.S. Census Bureau TIGERweb',
    // FB Changed (20261221): the local radar now also draws county lines.
    // The old line is kept, commented, for history.
    // provides: 'Major road overlay for the local radar map.',
    provides: 'Major road and county line overlays for the local radar map.',
    licence: 'Public domain',
    url: 'https://www.census.gov/about/policies/open-gov.html',
  ),
  // FB Changed (20261221): the city labels were removed on request, so this
  // city data credit is no longer needed. The old credit is kept, commented,
  // for history.
  /*
  DataCredit(
    name: 'U.S. Census Bureau city data',
    provides:
        'City and town population totals (Vintage 2025) and place '
        'coordinates (2025 Gazetteer) for the major city labels on the local '
        'radar map.',
    licence: 'Public domain',
    url: 'https://www.census.gov/about/policies/open-gov.html',
  ),
  */
  DataCredit(
    name: 'NASA Blue Marble',
    provides: 'Earth day image (earth_day.jpg) used by the Sun tile.',
    licence: 'Public domain (NASA open data)',
    url: 'https://visibleearth.nasa.gov/',
  ),
];

// FB Changed (20261221): the on-device calculation note shown under the
// credits. It stays beside the credit list so all credit text has one owner.
const String dataCreditsNote =
    'Sun and Moon positions, moon phases, daylight and ISS passes are '
    'calculated on this device. The Sun and Moon calculations use NOAA solar '
    'equations and the Meeus lunar formulas. ISS passes use the CelesTrak '
    'orbit record listed above.';
