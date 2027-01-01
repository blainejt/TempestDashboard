// Tempest Dashboard
// FB Changed (20261225): created this file. It holds the What's new history for
// every released version, newest first. The What's new dialog shows this list,
// and the dialog opens once after the app updates to a new version.

/// FB Changed (20261225): one released version with its release date and its
/// list of changes in plain words.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.date,
    required this.changes,
  });

  /// The version number without the leading "v", for example "0.7.2".
  final String version;

  /// The release date as an ISO date, for example "2026-12-25".
  final String date;

  /// The changes in this version, one short sentence each.
  final List<String> changes;
}

/// FB Changed (20261225): every released version of Tempest Dashboard, in
/// decreasing version order, so the newest changes are at the top of the
/// What's new dialog. Add the new version at the top on each release.
const List<AppRelease> appReleases = <AppRelease>[
  // FB Changed (20270101): added the 0.8.10 release notes. This block is new.
  AppRelease(
    version: '0.8.10',
    date: '2027-01-01',
    changes: <String>[
      'The app now remembers the normal desktop window size and whether '
          'the window was maximized, so Windows, Linux and the Raspberry Pi '
          'open the same way on the next start. A Start full screen choice '
          'still opens full screen.',
      'Alerts now work across Europe through the official MeteoAlarm '
          'country feeds. The Alerts tile matches the station point to '
          'MeteoAlarm warning areas, and each alert opens its details and '
          'its official warning page.',
      // FB Changed (20270101): the MeteoAlarm credit is on the About page, not
      // the help pages. The old lines are kept, commented, for history.
      // 'The help pages now describe the Weather stations accounts, the '
      //     'saved window state, the Europe alerts and the MeteoAlarm credit.',
      'The help pages now describe the Weather stations accounts, the '
          'saved window state and the Europe alerts, and the About page '
          'credits EUMETNET – MeteoAlarm.',
    ],
  ),
  // FB Changed (20261231): added the 0.8.9 release notes. This block is new.
  AppRelease(
    version: '0.8.9',
    date: '2026-12-31',
    changes: <String>[
      'The Tempest forecast tile and the Open-Meteo forecast tile now '
          'show the daily average wind speed and the speed weighted mean '
          'direction, so both tiles use the same wind meaning.',
      'The Tempest forecast tile now fills a missing daily wind '
          'direction and rain total from the hourly forecast, and the last '
          'day keeps its hours on a daylight saving time change day.',
      'The help pages now describe the shared six forecast columns, the '
          'daily average wind and the Open-Meteo credit line.',
    ],
  ),
  // FB Changed (20261231): added the 0.8.8 release notes. This block is new.
  AppRelease(
    version: '0.8.8',
    date: '2026-12-31',
    changes: <String>[
      'The Tempest forecast tile and the Open-Meteo forecast tile now '
          'have the same six columns under icon headings: the day, the sky '
          'icon, the conditions, the precipitation chance with amount and '
          'type, the high and low, and the wind with direction. The Tempest '
          'forecast tile gained wind and conditions, and the Open-Meteo '
          'tile gained the precipitation amount. A dry day shows no '
          'precipitation type.',
      'The top bar menu now ends with Exit, which closes the app even '
          'from full screen. On Linux and the Raspberry Pi, a normal window '
          'has a Window size submenu with Maximize, Minimize and Restore. '
          'Windows keeps these controls in the window caption, so its menu '
          'does not repeat them. On the Raspberry Pi, a normal window shows '
          'minimize, maximize and close buttons in the title bar, and every '
          'desktop window can be resized.',
      'The help pages describe the Window size submenu and the shared '
          'forecast tile columns, and the dashboard help page now covers '
          'the Open-Meteo forecast tile.',
    ],
  ),
  // FB Changed (20261230): added the 0.8.7 release notes for the outline-only
  // local radar alert areas, the alert legend beside the frame and update
  // times that shows with no active alerts, and the Data status retry
  // progress fixes.
  AppRelease(
    version: '0.8.7',
    date: '2026-12-30',
    changes: <String>[
      'Local radar alert areas are outlines only now, with no fill, so the '
          'radar data stays clear. The tapped alert highlight is an outline '
          'too.',
      'The radar alert legend moved to the left rail beside the frame time '
          'and last update, so it never covers the radar. It shows while an '
          'alert layer has loaded, even when no alerts are active.',
      'A narrow radar tile puts the time lines and the legend in a footer '
          'below the map, so the legend stays off the radar.',
      'Data status retry progress now closes when a live station retry has '
          'no socket or poll to start, or when a live socket starts, fails '
          'or recovers.',
      'The help pages now state that alert areas are outlines only, and the '
          'download and troubleshooting tables show again.',
      // FB Changed (20261231): these notes cover changes made after 0.8.7
      // shipped, so they now live in the 0.8.8 release entry above. The old
      // lines are kept, commented, for history.
      /*
      // FB Changed (20261230): added the Exit menu item and the Pi window
      // resize and maximize fix to the 0.8.7 notes. These lines are new.
      // FB Changed (20261230): the menu also has Maximize window and Restore
      // window above Exit. The old lines are kept, commented, for history.
      // 'The top bar menu now ends with Exit, which closes the app even from '
      //     'full screen. A normal window on the Raspberry Pi can now be resized '
      //     'and maximized.',
      // FB Changed (20261231): the Pi title bar now shows minimize, maximize
      // and close buttons. The old lines are kept, commented, for history.
      // 'The top bar menu now ends with Exit, which closes the app even from '
      //     'full screen. In a normal window the menu also has Maximize window, '
      //     'or Restore window when maximized, above Exit. A normal window on '
      //     'the Raspberry Pi can now be resized and maximized.',
      // FB Changed (20261231): the window options are in a Window size submenu
      // on Linux and the Raspberry Pi now, and Windows keeps them in the
      // window caption. The old lines are kept, commented, for history.
      // 'The top bar menu now ends with Exit, which closes the app even from '
      //     'full screen. In a normal window the menu also has Maximize window, '
      //     'or Restore window when maximized, above Exit. On the Raspberry Pi, '
      //     'a normal window shows minimize, maximize and close buttons in the '
      //     'title bar, and can be resized.',
      'The top bar menu now ends with Exit, which closes the app even from '
          'full screen. On Linux and the Raspberry Pi, a normal window has a '
          'Window size submenu with Maximize, Minimize and Restore. Windows '
          'keeps these controls in the window caption, so its menu does not '
          'repeat them. On the Raspberry Pi, a normal window shows minimize, '
          'maximize and close buttons in the title bar, and every desktop '
          'window can be resized.',
      // FB Changed (20261231): the Open-Meteo tile now has a sky icon and the
      // conditions text, with the same row style as the Tempest forecast tile.
      // This line is new.
      'The Open-Meteo forecast tile now shows a sky icon and the conditions '
          'text for each day, with the same row style as the Tempest forecast '
          'tile.',
      // FB Changed (20261231): the Open-Meteo tile now puts each day on one
      // line in columns under icon headings, and a dry day leaves off the None
      // precipitation type. These lines are new.
      // FB Changed (20261231): both forecast tiles now share the same six
      // columns under icon headings, with wind and precipitation amount. The
      // old Open-Meteo only line is kept, commented, for history.
      // 'The Open-Meteo forecast tile now shows each day on one line in '
      //     'columns under icon headings. A day with no precipitation shows '
      //     'only the chance, with no None type.',
      'The Tempest forecast tile and the Open-Meteo forecast tile now have the '
          'same six columns under icon headings: the day, the sky icon, the '
          'conditions, the precipitation chance with amount and type, the high '
          'and low, and the wind with direction. The Tempest forecast tile '
          'gained wind and conditions, and the Open-Meteo tile gained the '
          'precipitation amount. A dry day shows no precipitation type.',
      */
    ],
  ),
  // FB Changed (20261230): added the 0.8.6 release notes for the radar alert
  // scope counts and list actions, the outline patterns, the Data status
  // retry and copy actions, the menu update check, and the quieter socket
  // log.
  AppRelease(
    version: '0.8.6',
    date: '2026-12-30',
    changes: <String>[
      'The local radar alert badge now says how many alerts are in the radar '
          'view and how many are at the set point. The badge also shows in '
          'the large radar view.',
      'The local radar alert list groups alerts by kind, says if each alert '
          'is at the set point or in the radar view, and shows the distance '
          'from the set point for an alert that is away from it. Show on map '
          'closes the list and highlights the alert on the radar; Clear '
          'highlight removes the highlight. Alerts with no map area are '
          'marked at the set point.',
      'Alert outlines now use a pattern as well as a color: solid for '
          'warnings, dashed for watches and short dashes for advisories, '
          // FB Changed (20261230): the 0.8.6 wording is kept as released, and
          // the moved legend wording is now in the 0.8.7 notes above. The newer
          // lines are kept, commented, for history.
          // 'statements and other alerts. A short legend beside the frame time and '
          //     'last update names the colors and line patterns.',
          'statements and other alerts. A short legend on the radar names the '
          'patterns.',
      'The Data status dialog now has Retry now for failed or paused '
          'sources, Reconnect for the live station link and Open Settings for '
          'token and key errors. It shows retry progress, the next retry '
          'time and the last retry result. Copy status copies the status and '
          'the end of the log with private values masked.',
      'The Local radar alerts row in Data status now shows the alert layer '
          'state, failure cause, pause time and retry time.',
      'An error report now includes the masked Data status summary. Repeated '
          'live station socket errors write one log line with a repeat '
          'count, and the last live time updates from rapid wind and lightning '
          'strike frames.',
      'The top bar menu now has Check for updates.',
      'The alert ticker, footer alerts and alert lists drop an alert at its '
          'end time, and an open alert detail stays with an ended note.',
    ],
  ),
  // FB Changed (20261229): added the 0.8.5 release notes for the installer
  // Cancel button, the automatic old dashboard reopen after a failed or
  // cancelled update, the recovery panel with Try again and Exit, and the
  // cancelled update cleanup.
  AppRelease(
    version: '0.8.5',
    date: '2026-12-29',
    changes: <String>[
      'The installer window now has a Cancel button while it downloads, checks '
          'or unpacks the new version. A slow or stalled download stops at once '
          'when you press Cancel. Try again starts the download again without '
          'closing the installer.',
      'Closing the installer window with the X button cancels a running '
          'download too. Once the app files start to change, the installer '
          'stays open until the update ends.',
      'After a failed update, the installer opens the old Tempest Dashboard '
          'again and then closes itself. After a cancelled update, the window '
          'shows a cancelled message with Close and Try again. Close opens the '
          'old dashboard again before the installer closes.',
      'The installer checks that the old dashboard stays running for a short '
          'time after it starts. If the old dashboard cannot start, the '
          'installer keeps its window open with a clear recovery message and '
          'offers Try again or Exit.',
      'A cancelled update cleans up its pending job, error note, start marker '
          'and waiting files. The next startup removes the remaining installer '
          'and download leftovers, so the next start and the next update are '
          'clean.',
    ],
  ),
  // FB Changed (20261229): added the 0.8.4 release notes for the Open-Meteo
  // forecast tile, the local radar alert full details and request queue, the
  // live WebSocket lines in the Data status row, the resumable update
  // downloads, and the still sky icons on clear and dry looks.
  AppRelease(
    version: '0.8.4',
    date: '2026-12-29',
    changes: <String>[
      'New Open-Meteo forecast tile with the daily low and high temperature, '
          'the maximum wind with its direction, and the precipitation chance '
          'and type for up to seven days. It has a Days option from 1 to 7, '
          'can set its own location, and shows a Forecast powered by '
          'Open-Meteo credit line that opens the official page.',
      'Every alert drawn in the local radar box now loads its full NWS alert '
          'record from a map press or the alert badge list. Each alert shows '
          'its severity, warning text and safety steps, with a loading or '
          'failure note while the request runs.',
      'Full alert detail requests stop at four at the same time and the other '
          'alerts wait in order. A new box alert that appears while the badge '
          'list is open loads its details without closing the list.',
      'The footer Data status row now shows the live WebSocket state with the '
          'retry count, the next retry time and the last live time. A socket '
          'error stays until the socket is live again, even when a REST read '
          'succeeds.',
      'Update downloads now continue from the bytes already saved after a '
          'short connection loss and retry a server error up to five times '
          'instead of starting over.',
      'The Rain tile and sky icons now stop their motion on clear and dry '
          'looks, and the sun rays stay fixed.',
    ],
  ),
  // FB Changed (20261228): added the 0.8.3 release notes for the local radar
  // NWS alert overlays and alert count badge, the footer Data status dialog
  // with error causes, and the socket error reporting and recovery fixes.
  AppRelease(
    version: '0.8.3',
    date: '2026-12-28',
    changes: <String>[
      'The local radar tile now draws the official NWS warning and hazard '
          'areas over USA locations. New switches turn the short-fuse '
          'warnings and the watches and advisories on or off, an opacity '
          'slider sets how solid they look, and they refresh every two '
          'minutes.',
      'The radar overlay turns off from its setting, stays in sync on the '
          'tile and large view, and shows a short note when the alert areas '
          'are old, failed to load or paused.',
      'The local radar tile now shows an alert count badge. Press the badge '
          'to open one alert or the alert list. Press an alert area on the '
          'tile or its large view to open that alert.',
      'The footer data status icon and each footer source now open a Data '
          'status dialog with the cause and last good time for error, stale '
          'and no-data states. A config error now opens a dialog with the '
          'error details.',
      'WebSocket failures and rejected tokens now show in station health. '
          'The old single-station socket stops when saved accounts take '
          'over, and socket errors retry with a growing wait.',
      'The layout editor is now in the top bar menu, and About is the last '
          'menu item. Tempest tile titles include the station name, tile '
          'update times follow the live data of each station, and tile '
          'fetch errors name the tile or station in the log.',
      'The ISS pass keeps its motion on Android, and the Help text covers '
          'the new radar alert and footer status controls.',
    ],
  ),
  // FB Changed (20261227): added the 0.8.2 release notes for the hamburger
  // menu icon in the top bar and the updated help text and docs screenshots.
  AppRelease(
    version: '0.8.2',
    date: '2026-12-27',
    changes: <String>[
      'The top bar menu button now shows a three-line hamburger menu '
          'icon in place of the gear. It opens the same Settings, About '
          'and What\'s new menu.',
      'The Help window, README and setup guides now call the top bar '
          'button the menu button and show the hamburger icon in the '
          'screenshots.',
    ],
  ),
  // FB Changed (20261227): added the 0.8.1 release notes for live Air quality
  // readings, the layout editor preview, the station location fill and the
  // editor tile rows that match the preview.
  AppRelease(
    version: '0.8.1',
    date: '2026-12-27',
    changes: <String>[
      'The Air quality tile now shows live PM2.5 and PM10 readings from the '
          'nearest OpenAQ station with PM sensors, with the correct air '
          'quality band. It shows -- and No reading when no recent reading is '
          'available.',
      'The layout editor now shows a no-data preview of the page that follows '
          'the window size, the tile order and page changes.',
      'Layout editor tile rows now match the preview tiles with the same '
          'border color, tinted fill and rounded corners, and the colors '
          'follow the tiles when you move them.',
      // FB Changed (20261227): the old bullet joined the tile order fix and
      // the station location change. The new bullets match each change. The
      // old lines are kept, commented, for history.
      // 'The layout editor tile list keeps the page order from top left to '
      //     'bottom right, and the station field fills the latitude and '
      //     'longitude from a chosen station.',
      'The layout editor tile list now keeps the page order from top left to '
          'bottom right.',
      'The default Latitude and Longitude in Settings can now copy a saved '
          'station point from a drop-down, and a new station account fills an '
          'empty default location.',
    ],
  ),
  // FB Changed (20261226): added the 0.8.0 release notes for multiple Tempest
  // stations, weather station accounts, per-tile stations and locations,
  // saved locations, the Alerts tile ticker and the layout migration.
  AppRelease(
    version: '0.8.0',
    date: '2026-12-26',
    changes: <String>[
      'Show several Tempest stations at the same time, one station per '
          'Tempest tile.',
      'Add several WeatherFlow weather station accounts and pick a station '
          'from the API list in the layout editor.',
      'Give each location tile its own latitude and longitude, or copy a '
          'weather station point.',
      'Save named locations and pick them in tile setup.',
      'The footer alert ticker now follows the Alerts tiles and names the '
          'location when alerts come from more than one place.',
      'Existing layouts move to the new station and location model on the '
          'first start.',
    ],
  ),
  // FB Changed (20261225): added the 0.7.4 release notes for the real Moon
  // picture, the southern hemisphere Moon view and the globe maps.
  AppRelease(
    version: '0.7.4',
    date: '2026-12-25',
    changes: <String>[
      'The Moon tile now shows the real Moon with the NASA Lunar '
          'Reconnaissance Orbiter color map, light grey with dark plains and '
          'craters.',
      'In the southern hemisphere the Moon is turned half a circle, so the '
          'lit side and the dark side match the view from there.',
      'The Sun tile, ISS map and Santa tracker now use a globe with the real '
          'shape of the Earth and light country borders.',
      'The Sun globe is centered on your location, the ISS globe on the '
          'station, and the Santa globe zooms in on the Arctic at the North '
          'Pole.',
    ],
  ),
  AppRelease(
    version: '0.7.3',
    date: '2026-12-25',
    changes: <String>[
      'The dashboard now waits for the separate installer window to show its '
          'first screen before it closes, so the installer window is visible '
          'during the download.',
      'The installer window comes to the front when it opens and writes each '
          'step to the app log.',
      'The installer check step now reads "Checking the SHA-256 value…".',
    ],
  ),
  AppRelease(
    version: '0.7.2',
    date: '2026-12-25',
    changes: <String>[
      "New What's new window shows the changes of every version, newest "
          'first. It opens once after an update and from the gear menu at any '
          'time.',
      'The gear button in the top bar is a menu now: Settings, About and '
          "What's new.",
      'The Santa tracker map fills the tile on every tile shape, including '
          'two column tiles.',
      'The Santa tracker shows the time until Santa reaches the saved '
          'latitude and longitude, says when Santa is there now, and shows the '
          'next trip time after the trip.',
      'Updates on Windows and Linux close the dashboard and hand the download '
          'and install steps to a separate installer window. The installer '
          'shows each step and puts the old files back if the new version does '
          'not start.',
      'The GitHub Pages help site now updates on every change to the main '
          'branch.',
      'The tile and data source tables in the help pages are real tables '
          'again.',
    ],
  ),
  AppRelease(
    version: '0.7.1',
    date: '2026-12-25',
    changes: <String>[
      'The Santa tracker map now fills all the room the words do not need.',
      'The Santa tracker shows the time Santa leaves a city and the time he '
          'arrives at the next city in your clock.',
    ],
  ),
  AppRelease(
    version: '0.7.0',
    date: '2026-12-25',
    changes: <String>[
      'New Santa tracker tile: Santa Claus on a world map, the city he is in '
          'or the next city, a countdown and the presents delivered.',
      'The ISS spotting tile map fills its room, and the tile text handles '
          'larger Text sizes.',
    ],
  ),
  AppRelease(
    version: '0.6.7',
    date: '2026-12-24',
    changes: <String>[
      'The ISS spotting tile shows a pass list with a count button and a '
          'Next pass and Pass list switch.',
      'The ISS map has a caption under it and fills the room above the '
          'caption.',
      'The wind compass grows with the tile, and a one column ISS tile is '
          'easier to read.',
    ],
  ),
  AppRelease(
    version: '0.6.6',
    date: '2026-12-24',
    changes: <String>[
      'The updater puts the old files back when the new version starts but '
          'then stops or does not confirm its first screen.',
    ],
  ),
  AppRelease(
    version: '0.6.5',
    date: '2026-12-24',
    changes: <String>[
      'The night side of the maps is dark again, with land and water still '
          'visible a little.',
      'The updater window stays on screen for at least 3 seconds so it can be '
          'seen on Windows.',
    ],
  ),
  AppRelease(
    version: '0.6.4',
    date: '2026-12-24',
    changes: <String>[
      'ISS passes follow the NASA Spot the Station rule: the pass is in '
          'sunlight and more than 5 degrees above the horizon.',
      'Each ISS pass shows the height and direction, the visible time, the '
          'highest point and the estimated brightness (V mag).',
      'Half-step tile sizes in the layout editor.',
    ],
  ),
  AppRelease(
    version: '0.6.3',
    date: '2026-12-23',
    changes: <String>[
      'The Rain tile measured rain total now comes from the WeatherFlow REST '
          'forecast current conditions, not the WebSocket daily rain value.',
    ],
  ),
  AppRelease(
    version: '0.6.2',
    date: '2026-12-23',
    changes: <String>[
      'Live wind, rain and lightning tiles update with accurate values.',
      'GitHub Pages release automation keeps the version and Pi image links '
          'current.',
    ],
  ),
  AppRelease(
    version: '0.6.1',
    date: '2026-12-22',
    changes: <String>[
      'The Location help explains how to find latitude and longitude with '
          'Google Maps or Bing Maps.',
    ],
  ),
  AppRelease(
    version: '0.6.0',
    date: '2026-12-22',
    changes: <String>[
      'New Latitude and Longitude setting for use without a Tempest station.',
      'The setup banner hides when a location is saved.',
      'Tiles that need a Tempest station show a clear message when no station '
          'is set.',
    ],
  ),
  AppRelease(
    version: '0.5.1',
    date: '2026-12-22',
    changes: <String>[
      'New weather alert ticker in the footer with alert dialogs and safety '
          'steps.',
      'The footer data status icon shows current, stale or error.',
      'Close the ticker with X and turn it back on with the footer alert '
          'button.',
    ],
  ),
  AppRelease(
    version: '0.5.0',
    date: '2026-12-22',
    changes: <String>[
      'New Report a problem or idea window.',
      'New ISS spotting tile with visible passes.',
      'Radar county lines and title clock changes.',
      'The pressure gauge fills its tile.',
    ],
  ),
  AppRelease(
    version: '0.0.10',
    date: '2026-12-21',
    changes: <String>[
      'Built-in layout fingerprints ignore CRLF line ends, so the layout hash '
          'matches on Windows and Linux.',
    ],
  ),
  AppRelease(
    version: '0.0.9',
    date: '2026-12-21',
    changes: <String>[
      'Wide scroll bar fixes in the Help and Update windows.',
      'The ISS tile no longer opens a dialog on a tap.',
    ],
  ),
  AppRelease(
    version: '0.0.8',
    date: '2026-12-21',
    changes: <String>[
      'The wide scroll bar stays visible in Settings.',
    ],
  ),
  AppRelease(
    version: '0.0.7',
    date: '2026-12-21',
    changes: <String>[
      'Updates use a Flutter updater window, with no batch or shell script.',
    ],
  ),
  AppRelease(
    version: '0.0.6',
    date: '2026-12-21',
    changes: <String>[
      'Saved data lives in a portable userdata folder inside the app folder.',
      'New ISS tile, local NEXRAD radar, touch scroll bars and a grouped tile '
          'picker.',
      'Windowed and full screen start, and Raspberry Pi autostart icons.',
    ],
  ),
  AppRelease(
    version: '0.0.5',
    date: '2026-12-20',
    changes: <String>[
      'Raspberry Pi OS SD images (Trixie and Bookworm) and an installer script '
          'for an existing 64-bit Raspberry Pi OS.',
    ],
  ),
  AppRelease(
    version: '0.0.4',
    date: '2026-12-18',
    changes: <String>[
      'In-app update install: download, check and install a new version from '
          'the update window.',
    ],
  ),
  AppRelease(
    version: '0.0.3',
    date: '2026-12-18',
    changes: <String>[
      'The app shows the build commit id and the release version.',
    ],
  ),
  AppRelease(
    version: '0.0.2',
    date: '2026-12-17',
    changes: <String>[
      'In-app update check with an update notice, an update dialog and a '
          'Settings section.',
      'Licenses page in Settings and the GPLv3 license file.',
    ],
  ),
  AppRelease(
    version: '0.0.1',
    date: '2026-12-17',
    changes: <String>[
      'First release: Tempest Dashboard with the weather tiles, radar, '
          'satellite, forecast, alerts and layouts.',
    ],
  ),
];
