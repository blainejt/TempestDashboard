---
layout: default
title: Settings
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Settings

<!-- FB Changed (20261225): the gear icon now opens a menu with Settings, About and What's new; What's new opens on the first start of a version. The old line is kept, commented, for history.
Press the gear icon to open Settings. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.
-->
<!-- FB Changed (20261227): the menu button now shows a hamburger menu icon with three lines. The old paragraph is kept, commented, for history.
Press the gear icon to open the menu, then press **Settings**. The menu also has **About** and **What's new**. **What's new** opens a dialog with the changes in every version, newest first, and marks the current version as seen. The same dialog opens by itself on the first start of a new version. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.
-->
<!-- FB Changed (20261230): the menu now lists Layout editor, Check for updates, What's new, About and Exit last. The old line is kept, commented, for history.
Press the menu button with three lines to open the menu, then press **Settings**. The menu also has **About** and **What's new**. **What's new** opens a dialog with the changes in every version, newest first, and marks the current version as seen. The same dialog opens by itself on the first start of a new version. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.
-->
<!-- FB Changed (20261230): a normal desktop window now has Maximize window or Restore window above Exit. The old line is kept, commented, for history.
Press the menu button with three lines to open the menu, then press **Settings**. The menu also has **Layout editor**, **Check for updates**, **What's new**, **About** and **Exit**. **Exit** is last and closes the app. **What's new** opens a dialog with the changes in every version, newest first, and marks the current version as seen. The same dialog opens by itself on the first start of a new version. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.
-->
<!-- FB Changed (20261231): the window options moved into a Window size submenu on Linux and the Raspberry Pi; Windows keeps them in the window caption. The old line is kept, commented, for history.
Press the menu button with three lines to open the menu, then press **Settings**. The menu also has **Layout editor**, **Check for updates**, **What's new**, **About** and **Exit**. **Exit** is last and closes the app. In a normal window on Windows and Linux, the menu also has **Maximize window**, or **Restore window** when the window is maximized, above **Exit**. **What's new** opens a dialog with the changes in every version, newest first, and marks the current version as seen. The same dialog opens by itself on the first start of a new version. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.
-->
<!-- FB Changed (20261231): the app now remembers the normal desktop window size and the maximized state. The old line is kept, commented, for history.
Press the menu button with three lines to open the menu, then press **Settings**. The menu also has **Layout editor**, **Check for updates**, **What's new**, **About** and **Exit**. **Exit** is last and closes the app. In a normal window on Linux and the Raspberry Pi, the menu also has a **Window size** submenu with **Maximize**, **Minimize** and **Restore**. Windows has these controls in the window caption, so its menu does not repeat them. **What's new** opens a dialog with the changes in every version, newest first, and marks the current version as seen. The same dialog opens by itself on the first start of a new version. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.
-->
Press the menu button with three lines to open the menu, then press **Settings**. The menu also has **Layout editor**, **Check for updates**, **What's new**, **About** and **Exit**. **Exit** is last and closes the app. In a normal window on Linux and the Raspberry Pi, the menu also has a **Window size** submenu with **Maximize**, **Minimize** and **Restore**. Windows has these controls in the window caption, so its menu does not repeat them. The app remembers the normal window size and whether the window was maximized, so the next start opens the same way. A **Start full screen** choice still opens full screen. **What's new** opens a dialog with the changes in every version, newest first, and marks the current version as seen. The same dialog opens by itself on the first start of a new version. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.

![Settings](images/settings-top.png)

## Sections

<!-- FB Changed (20261223): the Settings section list now includes Report a problem or idea, Location, the new Time and date and Look and layout controls, and About. The old list is kept, commented, for history.
- **Station and credentials**: station number, WeatherFlow token, optional OpenAQ key.
- **Units**: default temperature, wind, rain and pressure units.
- **Rain**: measured station rain or the WeatherFlow nearcast.
- **Time and date**: clock format and date style.
- **Look and layout**: theme, layout and the **Open layout editor** button.
- **Loops and image sources**: loop speed, radar source and satellite source. **Automatic** picks the source nearest your station.
- **Theme share**: copy or import a theme as a WX1 code or a JSON file (up to 64 KB). An imported theme is saved at once; pick it in the Theme list, then press **Save and close**.
- **Source health**: the state of each data source after its last fetch.
- **Config folder**: the full path of the app data folder.
- **Updates**: the current version, the build commit id, **Check for updates**, **View update** and **Install update** when a newer release is ready. See [Updates](Updates.html).
- **Licenses**: **View open-source licenses** opens the license page for Flutter and the Dart packages used by the app. It also shows the build commit id.
-->
- **Report a problem or idea**: at the top of Settings. Opens one report window for bug reports, change requests and new feature ideas. See [Report a problem or idea](Report-a-problem.html).
<!-- FB Changed (20261226): Weather stations replaces the typed station number, and the Location fields are the default location for tiles without their own point. The old lines are kept, commented, for history.
- **Station and credentials**: station number, WeatherFlow token, optional OpenAQ key.
- **Location**: latitude and longitude for alerts, radar, local radar, satellite, sun, moon, ISS, tropical storms and air quality. These tiles work without a Tempest station. When you add a station and these fields are empty, the station lookup fills them in. See [Without a Tempest station](First-time-setup.html#without-a-tempest-station).
-->
- **Weather stations**: add one or more WeatherFlow accounts (Tempest Home or Tempest One), each with its own token. The app lists the stations from the official API of that model. Refresh, Edit and Remove work on each account; removing an account clears its saved token.
- **Default location**: latitude and longitude used by location tiles that do not set their own point. Each location tile can override it in the layout editor. See [Without a Tempest station](First-time-setup.html#without-a-tempest-station).
- **OpenAQ key**: optional free key for the Air quality tile.
- **Units**: default temperature, wind, rain and pressure units.
- **Rain**: REST forecast measured rain or the WeatherFlow nearcast.
- **Time and date**: clock format, date style and title clock size (Tiny 8 px, Small 10 px, Compact 12 px, Medium 14 px, Normal 16 px, Large 20 px or Extra large 24 px; Normal is the default).
<!-- FB Changed (20261223): the active Rain settings bullet now states that the measured total comes from the REST forecast, not the WebSocket daily rain value. -->
<!-- FB Changed (20261224): the Look and layout bullet now includes the ISS tile default view switch. The old bullet is kept, commented, for history.
- **Look and layout**: theme, layout, **Start full screen**, **Always show scroll bar**, **Show alert ticker** and **Open layout editor**. The full screen switch chooses whether the app opens full screen or in a normal window; the full screen button in the top bar switches the same choice. The scroll bar switch off uses the normal bar that fades in and out; on keeps a wide bar visible for touch screens beside the tiles, not over them. The scroll bar button at the bottom right of the dashboard switches the same choice. The app saves both choices. Show alert ticker shows active weather alerts in the footer on every page; see [Alert ticker and footer status](Dashboard-and-tiles.html#alert-ticker-and-footer-status).
-->
- **Look and layout**: theme, layout, **Start full screen**, **Always show scroll bar**, **Show alert ticker**, **Start ISS tile with pass list** and **Open layout editor**. The full screen switch chooses whether the app opens full screen or in a normal window; the full screen button in the top bar switches the same choice. The scroll bar switch off uses the normal bar that fades in and out; on keeps a wide bar visible for touch screens beside the tiles, not over them. The scroll bar button at the bottom right of the dashboard switches the same choice. The app saves both choices. Show alert ticker shows active weather alerts in the footer on every page; see [Alert ticker and footer status](Dashboard-and-tiles.html#alert-ticker-and-footer-status). Start ISS tile with pass list sets the first view of the ISS tile when more than one pass is ahead: off shows the next pass details, and on shows the pass list. With one pass the tile shows its details.
- **Loops and image sources**: loop speed, radar source and satellite source. **Automatic** picks the source nearest your station.
- **Theme share**: copy or import a theme as a WX1 code or a JSON file (up to 64 KB). An imported theme is saved at once; pick it in the Theme list, then press **Save and close**.
- **Source health**: the state of each data source after its last fetch.
- **Config folder**: the full path of the app data folder (`userdata` next to the app file on Windows, Linux and Raspberry Pi; app storage on Android).
<!-- FB Changed (20261223): corrected the Updates section details; the current app still has Install update in Settings. The old line is kept, commented, for history. -->
<!-- - **Updates**: the current version, the build commit id, **Check for updates** and **View update** when a newer release is ready. See [Updates](Updates.html). -->
- **Updates**: the current version, the build commit id, **Check for updates**, **View update** and **Install update** when a newer release is ready. See [Updates](Updates.html).
- **About**: **About Tempest Dashboard** opens the About dialog with the app name, version, release date and the full list of data sources with their licences. Press a credit to open its official page. The dialog also has an **Open-source licenses** button.
- **Licenses**: **View open-source licenses** opens the license page for Flutter and the Dart packages used by the app. It also shows the build commit id.

Press the **i** button near any setting, or in the layout editor next to any tile, for built-in help on that part.

![Settings updates section](images/settings-updates.png)

![Source health and config folder](images/settings-health.png)

## Theme share

The Theme share section copies a theme as a WX1 code or a JSON file. You can send the code or file to another Tempest Dashboard user. They paste the code or import the file in Settings. The imported theme is saved at once. Pick it in the Theme list, then press **Save and close**.

<!-- FB Changed (20261223): added the Report a problem or idea and Location section help. -->
## Report a problem or idea

The first block in Settings is **Report a problem or idea**. Press it to open one window for a **Bug**, a **Change request** or a **New feature**. **What will be posted** shows the exact text that goes to GitHub. **Copy report** copies it. **Open GitHub issue** opens a new issue on GitHub in your browser; the app never posts by itself. A report includes your title, details and app facts, and masks tokens, keys, station number, location and home folder paths. Saved error reports are shown at the top of Settings with **Open report** and **Delete**. See [Report a problem or idea](Report-a-problem.html).

<!-- FB Changed (20261226): added the Weather stations section and the per-tile location note. The old Location paragraph is kept, commented, for history.
## Location

Latitude and Longitude place the tiles that do not need a Tempest station: alerts, radar, local radar, satellite, sun, moon, ISS, tropical storms and air quality. Type decimal degrees: latitude from -90 to 90 and longitude from -180 to 180. South and west are negative. Leave both fields empty to clear the location. To get the numbers from Google Maps or Bing Maps, see [Without a Tempest station](First-time-setup.html#without-a-tempest-station). When you add a station and these fields are empty, the station lookup fills them in; a location you typed stays. The station tiles say **Needs a Tempest station** when no station is set.
-->
## Weather stations

Press **Add weather station**, pick the brand and the model (**Tempest Home** or **Tempest One**), type a name and paste the API token for that model. The app reads the station list from the official API of that model. You can add several accounts with different tokens. **Refresh** reads the station lists again, **Edit** changes the name or the token, and **Remove** stops the account and deletes its saved token.

Tempest tiles pick their station in the layout editor from the stations of every saved account. If an account token is rejected, that account shows its error and the other accounts keep working.

## Default location

Latitude and Longitude are the default location: they place the location tiles that do not set their own point (alerts, radar, local radar, satellite, sun, moon, ISS, Santa, tropical storms and air quality). Type decimal degrees: latitude from -90 to 90 and longitude from -180 to 180. South and west are negative. Leave both fields empty to clear the point. To get the numbers from Google Maps or Bing Maps, see [Without a Tempest station](First-time-setup.html#without-a-tempest-station). Each location tile can set its own latitude and longitude, pick a saved location or copy a weather station point in the layout editor. See [Layout editor](Layout-editor.html#station-picker-and-location-editor).

## Help window

Press the **i** button near a setting to open the floating help window. The Settings dialog stays open under it.

![Help window](images/help-window.png)
