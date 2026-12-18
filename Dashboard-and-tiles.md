---
layout: default
title: Dashboard and tiles
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Dashboard and tiles

The top bar holds the app icon, the station name, buttons for each page, a clock with seconds, the version, an **Edit layout** button and a **Settings** button. Until a station is saved, the top bar shows the app name. The strip at the bottom of the screen shows the state of every data source.

![Dashboard main page](images/dashboard-main.png)

## Pages

The built-in layout **Console** has three pages: **Main**, **Storms** and **Sky**. The built-in layout **Minimal** has one page. Press a page name in the top bar to switch pages.

![Storms page](images/dashboard-storms.png)

![Sky page](images/dashboard-sky.png)

## Tiles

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

## Update dot

When a newer release exists, a small orange dot shows next to the version in the top bar. Click the version to open the update dialog. See [Updates](Updates.html).

## Data sources

The app reads public weather services. It has no user account or cloud service of its own. It needs an internet connection.

| Data | Source |
| --- | --- |
| Station data, forecast, station statistics | WeatherFlow Tempest API (REST and WebSocket). Needs your WeatherFlow token. |
| Air quality | OpenAQ nearest station. Needs a free OpenAQ key. |
| Radar | NWS (US) and local radar loops, DWD (Germany), ECCC (Canada), MET Norway (Nordic). More sources are in the radar source file; some are off by default. |
| Satellite | EUMETSAT MTG (Europe, Africa, Indian Ocean), NASA GIBS GOES-East and GOES-West, Himawari (NASA GIBS). |
| Alerts | NWS (US) and ECCC (Canada). The MeteoAlarm entry in the alert source file is off and has no feed yet. |
| Tropical storms | GDACS and NHC. |

Radar, satellite, alert, storm and air quality sources are data-only JSON files in the `sources` folder of the app data folder. Edit one and save it. The app reads it again within five seconds.
