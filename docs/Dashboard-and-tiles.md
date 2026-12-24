---
layout: default
title: Dashboard and tiles
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Dashboard and tiles

<!-- FB Changed (20261223): the top bar and footer now show the title date, full screen button, data age, scroll bar button and Click to update link; the old paragraph is kept, commented, for history. -->
<!-- The top bar holds the app icon, the station name, buttons for each page, a clock with seconds, the version, an **Edit layout** button and a **Settings** button. Until a station is saved, the top bar shows the app name. The strip at the bottom of the screen shows the state of every data source. -->
The top bar holds the app icon, the station name, buttons for each page, a title line with the date and the clock with seconds, the version, an **Edit layout** button and a **Settings** button. On Windows and Linux it also has a full screen button that switches between a normal window and full screen. Until a station is saved, the top bar shows the app name. The strip at the bottom of the screen starts with the data age on the far left, before the update times of every data source. At the bottom right corner is the scroll bar button, with a large tap target for touch screens. It switches the dashboard page scroll bar between the normal dynamic bar and a wide bar that always stays visible beside the tiles. Next to it, when a newer release exists, is **Click to update**. When alerts are active, the alert ticker can also show in the footer. See [Alert ticker and footer status](#alert-ticker-and-footer-status).

![Dashboard main page](images/dashboard-main.png)

## Pages

The built-in layout **Console** has three pages: **Main**, **Storms** and **Sky**. The built-in layout **Minimal** has one page. Press a page name in the top bar to switch pages.

![Storms page](images/dashboard-storms.png)

![Sky page](images/dashboard-sky.png)

## Tiles

<!-- FB Changed (20261223): the tile table now includes the ISS spotting tile, the updated local radar and Alerts help, and the current descriptions. The old table is kept, commented, for history.
| Tile | What it shows |
| --- | --- |
| Temperature | Outside temperature, feels like, dew point, today's high and low, the 24 hour difference, and the 10 minute and 1 hour trends. An optional 3h rate is off by default. |
| Wind | Wind speed, wind direction, the highest gust today, and a wind compass with one wind sock as its pointer. |
| Pressure | Sea level pressure, the 1 hour and 3 hour trends, and today's high and low. The display is a line graph or a round gauge. Inches of mercury use three decimal places. |
| Rain | A rain gauge and a sky icon, with today's rain total. The default is rain measured by your station. The WeatherFlow nearcast (Rain Check) totals are an option in Settings. |
| Lightning | Lightning strikes near your station today, the distance and time of the last strike, and a count by distance. A bolt flashes when a new strike arrives. |
| Sun | Sunrise, sunset, day length, the UV index and solar radiation, plus an Earth picture with the daylight side bright and the night side dark. |
| Moon | The moon phase, moonrise, moonset and the next moon phases. |
| Sun and moon (combined) | One tile with sun and moon times together. |
| Forecast | The WeatherFlow forecast for the next 1 to 7 days. |
| Alerts | Active weather alerts for your area. Press an alert to open its official page in your browser. |
| Radar | A radar loop for a national or regional view. Press the tile for a large view. |
| Local radar | A radar loop from the nearest NWS radar station, with state lines and major roads on top. Press the tile for a large view. |
| Satellite | A satellite cloud loop. Press the tile for a large view. |
| Tropical storms | Active tropical storms, with position, strength and the time of the last data. |
| Air quality | The nearest OpenAQ station, with PM2.5 and PM10 values and an air quality band. This tile needs a free OpenAQ key. |
| Clock | The local time and date. The seconds on this tile are an option. |
| Source status | The state of every data source. |
| Spacer | Empty space, to end a row or leave a gap. |
-->
<!-- FB Changed (20261223): the active Rain tile row now states that the measured total comes from the REST forecast, not the WebSocket daily rain value. -->
<!-- FB Changed (20261224): the day and night maps now have a much lighter night shade so the land masses can be seen. The old Sun row is kept, commented, for history.
| Sun | Sunrise, sunset, day length, the UV index and solar radiation, plus an Earth picture with the daylight side bright and the night side dark. |
-->
<!-- FB Changed (20261224): the ISS row now explains the NASA Spot the Station pass rule, the V magnitude and the pass labels. The old ISS row is kept, commented, for history.
| ISS spotting | The next visible pass of the International Space Station, with a countdown to the start. Over 24 hours the countdown shows days, hours and minutes; under 24 hours it shows hours, minutes and seconds. While a pass is in view the tile counts up from its start time. A small station icon crosses the top right corner. A world map shows where the station is now, its ground track, your point, and the day and night sides. About 10 minutes before a pass, the visible part of the path is yellow. |
-->
| Tile | What it shows |
| --- | --- |
| Temperature | Outside temperature, feels like, dew point, today's high and low, the 24 hour difference, and the 10 minute and 1 hour trends. An optional 3h rate is off by default. |
<!-- FB Changed (20261224): the Wind row now says the compass fills the tile height. The old Wind row is kept, commented, for history.
| Wind | Wind speed, wind direction, the highest gust today, and a wind compass with one wind sock as its pointer. |
-->
<!-- FB Changed (20261224): "grows with the tile" says it more truly, since a narrow tile caps the compass width. The old line is kept, commented, for history.
| Wind | Wind speed, wind direction, the highest gust today, and a wind compass with one wind sock as its pointer. The compass fills the height of the tile. |
-->
| Wind | Wind speed, wind direction, the highest gust today, and a wind compass with one wind sock as its pointer. The compass grows with the tile. |
| Pressure | Sea level pressure, the 1 hour and 3 hour trends, and today's high and low. The display is a line graph or a round gauge. Inches of mercury use three decimal places. |
| Rain | A rain gauge and a sky icon, with today's rain total from the WeatherFlow REST forecast current data. The WebSocket daily rain value is not used. The WeatherFlow nearcast (Rain Check) totals are an option in Settings. |
| Lightning | Lightning strikes near your station today, the distance and time of the last strike, and a count by distance. A bolt flashes when a new strike arrives. |
<!-- FB Changed (20261224): the lighter night shade was too light to tell day from night. The night side is dark again, with the land and water still visible a little. The old Sun row is kept, commented, for history.
| Sun | Sunrise, sunset, day length, the UV index and solar radiation, plus an Earth picture with the daylight side bright and the night side shaded so the land and water still show. |
-->
| Sun | Sunrise, sunset, day length, the UV index and solar radiation, plus an Earth picture with the daylight side bright and the night side dark. The land and water still show a little at night. |
| Moon | The moon phase, moonrise, moonset and the next moon phases. |
| Sun and moon (combined) | One tile with sun and moon times together. |
<!-- FB Changed (20261224): the ISS row now explains the pass list on the tile, the count button, the view switch and the default view setting. The old ISS row is kept, commented, for history.
| ISS spotting | The next visible pass of the International Space Station, with a countdown to the start. Over 24 hours the countdown shows days, hours and minutes; under 24 hours it shows hours, minutes and seconds. While a pass is in view the tile counts up from its start time. A small station icon crosses the top right corner. A world map shows where the station is now, its ground track, your point, and the day and night sides. About 10 minutes before a pass, the visible part of the path is yellow. Passes follow the NASA Spot the Station rule: the visible part is in sunlight and more than 5° above the horizon. Each pass shows the height and direction where it appears and disappears, the visible time, the highest point and the estimated brightness (V mag). |
-->
<!-- FB Changed (20261224): the ISS row now explains the caption under the map and the shorter count label. The old ISS row is kept, commented, for history.
| ISS spotting | The next visible pass of the International Space Station, with a countdown to the start. Over 24 hours the countdown shows days, hours and minutes; under 24 hours it shows hours, minutes and seconds. While a pass is in view the tile counts up from its start time. A small station icon crosses the top right corner. A world map shows where the station is now, its ground track, your point, and the day and night sides. About 10 minutes before a pass, the visible part of the path is yellow. Passes follow the NASA Spot the Station rule: the visible part is in sunlight and more than 5° above the horizon. When more than one pass is ahead, the tile has a button that shows the number of upcoming passes, for example **3 many upcoming**. Press it to switch the tile text to the pass list, with each pass start time, maximum height, visible time and V mag; the world map stays on the tile. Press **Next pass** to return to the next pass details. With one pass the tile shows its details only. The default view, **Next pass** or **Pass list**, is set in the ISS location and days dialog. |
-->
<!-- FB Changed (20261224): the ISS row now explains the one column tile layout. The old ISS row is kept, commented, for history.
| ISS spotting | The next visible pass of the International Space Station, with a countdown to the start. Over 24 hours the countdown shows days, hours and minutes; under 24 hours it shows hours, minutes and seconds. While a pass is in view the tile counts up from its start time. A small station icon crosses the top right corner. A world map shows where the station is now, its ground track, your point, and the day and night sides. Under the map, a caption says **Current ISS position**. About 10 minutes before a pass, the visible part of the path is yellow, and the caption says **Upcoming spotting**; while the pass is in view it says **Spotting now**. Passes follow the NASA Spot the Station rule: the visible part is in sunlight and more than 5° above the horizon. When more than one pass is ahead, the tile has a button that shows the number of upcoming passes, for example **3 upcoming**. Press it to switch the tile text to the pass list, with each pass start time, maximum height, visible time and V mag; the world map stays on the tile. Press **Next pass** to return to the next pass details. With one pass the tile shows its details only. The default view, **Next pass** or **Pass list**, is set in the ISS location and days dialog. |
-->
| ISS spotting | The next visible pass of the International Space Station, with a countdown to the start. Over 24 hours the countdown shows days, hours and minutes; under 24 hours it shows hours, minutes and seconds. While a pass is in view the tile counts up from its start time. A small station icon crosses the top right corner. A world map shows where the station is now, its ground track, your point, and the day and night sides. Under the map, a caption says **Current ISS position**. About 10 minutes before a pass, the visible part of the path is yellow, and the caption says **Upcoming spotting**; while the pass is in view it says **Spotting now**. Passes follow the NASA Spot the Station rule: the visible part is in sunlight and more than 5° above the horizon. When more than one pass is ahead, the tile has a button that shows the number of upcoming passes, for example **3 upcoming**. Press it to switch the tile text to the pass list, with each pass start time, maximum height, visible time and V mag; the world map stays on the tile. Press **Next pass** to return to the next pass details. With one pass the tile shows its details only. The default view, **Next pass** or **Pass list**, is set in the ISS location and days dialog. In a one column tile the tile title sits above the update time. The map sits above the text. The caption and the text keep a readable size and wrap onto more lines. The tile scrolls when the text is taller than the tile. |
| Forecast | The WeatherFlow forecast for the next 1 to 7 days. |
| Alerts | Active weather alerts for your area. Each alert shows its title, source and issue time on one line. Press an alert to open its details: the covered area, the full warning text and the safety steps. Press the alert in the dialog to open its official page in your browser. |
| Radar | A radar loop for a national or regional view. Press the tile for a large view. |
| Local radar | A radar loop from the nearest NWS radar station, with county lines, state lines and major roads on top. The app downloads the official NOAA/NWS NEXRAD Level 2 file and draws the super-resolution base reflectivity at tilt 1 on this device. Press the tile for a large view. |
| Satellite | A satellite cloud loop. Press the tile for a large view. |
| Tropical storms | Active tropical storms, with position, strength and the time of the last data. |
| Air quality | The nearest OpenAQ station, with PM2.5 and PM10 values and an air quality band. This tile needs a free OpenAQ key. |
| Clock | The local time and date. The seconds on this tile are an option. |
| Source status | The state of every data source. |
| Spacer | Empty space, to end a row or leave a gap. |

<!-- FB Changed (20261223): added which tiles need a station and which use the saved location. -->
The **Tempest station data** tiles (Temperature, Wind, Rain, Pressure, Lightning and Forecast) need a Tempest station. They show **Needs a Tempest station** when no station is set. The location tiles (Alerts, Radar, Local radar, Satellite, Sun, Moon, Sun and moon, ISS spotting, Tropical storms and Air quality) can use a saved Latitude and Longitude without a station. See [Without a Tempest station](First-time-setup.html#without-a-tempest-station). The Air quality tile also needs the free OpenAQ key.

<!-- FB Changed (20261224): the ISS tile default view is in Settings too. -->
The ISS spotting tile default view is also in Settings under **Look and layout** as **Start ISS tile with pass list**.

<!-- FB Changed (20261223): the update prompt moved from the version dot to the Click to update link in the bottom strip. The old heading and paragraph are kept, commented, for history. -->
<!-- ## Update dot

When a newer release exists, a small orange dot shows next to the version in the top bar. Click the version to open the update dialog. See [Updates](Updates.html). -->
## Update link

When a newer release exists, the bottom strip shows **Click to update** at the bottom right, next to the scroll bar button. Press it, or press **View update** in Settings, to open the update dialog. See [Updates](Updates.html).

<!-- FB Changed (20261223): added the alert ticker and footer status help. -->
## Alert ticker and footer status

Settings, **Look and layout**, has **Show alert ticker**. On shows active weather alerts in a scrolling ticker in the footer on every page, even when no Alerts tile is on the page. A small badge shows only the number of alerts. Each alert in the ticker shows its type, name, covered area and issue time. The alerts scroll from newest to oldest. Press the ticker to open the alert dialog and close it with X. With one alert the dialog shows its details; with more alerts it shows the full list. Each alert shows its covered area, full warning text and safety steps. X on the ticker hides it for this session and returns to the normal footer; a small alert button in the footer turns the ticker back on. A data status icon sits at the left of the ticker: green when data is current, amber when data is stale and red when a source, the internet connection or the Tempest station has an error. Close the ticker, or read the normal footer, to see every source time and state. In the normal footer the icon shows at the left of the age when any source is stale or in error. Off hides the ticker and leaves the normal footer with no alert button. The ticker only shows while alerts are active.

<!-- FB Changed (20261224): the Data sources heading moved below the config error section so the data source text stays under its own heading. The old heading is kept, commented, for history. -->
<!-- ## Data sources -->

<!-- FB Changed (20261224): added the Config file error footer help. -->
## Config file error

The footer does not list **Config files** while the local config files load. If a layout, theme or source JSON file is wrong, a red bar shows the file name and the reason across the whole footer instead of the normal footer. Fix or remove the file named in the bar. The app reads the config folder again within five seconds and the bar goes away. **Settings**, **Source health** also lists **Config files**.

<!-- FB Changed (20261224): the error bar has a gear button that opens Settings. -->
Press the gear button on the red bar to open Settings, where **Source health** shows the full message and **Config folder** shows the folder path.

## Data sources

The app reads public weather services. It has no user account or cloud service of its own. It needs an internet connection.

<!-- FB Changed (20261223): the data source table now lists NEXRAD, county lines, ISS passes and map data. The old table is kept, commented, for history.
| Data | Source |
| --- | --- |
| Station data, forecast, station statistics | WeatherFlow Tempest API (REST and WebSocket). Needs your WeatherFlow token. |
| Air quality | OpenAQ nearest station. Needs a free OpenAQ key. |
| Radar | NWS (US) and local radar loops, DWD (Germany), ECCC (Canada), MET Norway (Nordic). More sources are in the radar source file; some are off by default. |
| Satellite | EUMETSAT MTG (Europe, Africa, Indian Ocean), NASA GIBS GOES-East and GOES-West, Himawari (NASA GIBS). |
| Alerts | NWS (US) and ECCC (Canada). The MeteoAlarm entry in the alert source file is off and has no feed yet. |
| Tropical storms | GDACS and NHC. |
-->
| Data | Source |
| --- | --- |
| Station data, forecast, station statistics, nearcast rain | WeatherFlow Tempest API (REST and WebSocket). Needs your WeatherFlow token. |
| Air quality | OpenAQ nearest station. Needs a free OpenAQ key. |
| Radar | NOAA/NWS RIDGE and regional loops, local NOAA/NWS NEXRAD Level 2 radar, DWD (Germany), ECCC (Canada), MET Norway (Nordic). More sources are in the radar source file; some are off by default. |
| Satellite | EUMETSAT MTG (Europe, Africa, Indian Ocean), NASA GIBS GOES-East and GOES-West (NOAA/NESDIS/STAR), Himawari (NASA GIBS, JMA). |
| Alerts | NWS (US) and ECCC (Canada). The MeteoAlarm entry in the alert source file is off and has no feed yet. |
| Tropical storms | GDACS and NHC. |
| ISS passes | CelesTrak orbit record (NORAD 25544), calculated on this device. |
| Map outlines, roads and Earth picture | Natural Earth outlines, U.S. Census Bureau TIGERweb major road and county line overlays, NASA Blue Marble Earth picture. |

<!-- FB Changed (20261223): recorded the rain total source rule in the notes: the measured Rain tile total comes from the REST forecast current conditions, not the WebSocket daily rain field. -->
**Rain total source:** the measured rain total on the Rain tile comes from the WeatherFlow REST forecast current conditions. The WebSocket daily rain field can show nearcast data and is wrong for the measured total, so it is not used.

Radar, satellite, alert, storm and air quality sources are data-only JSON files in the `sources` folder of the app data folder. Edit one and save it. The app reads it again within five seconds.
