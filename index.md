---
layout: default
title: Tempest Dashboard
---
<!-- FB Changed (20261218): renamed from Home.md for the GitHub Pages site; internal links now use .html page names. -->
# Tempest Dashboard

<!-- FB Changed (20261223): noted that the location tiles also work without a Tempest station. The old line is kept, commented, for history. -->
<!-- Tempest Dashboard is a weather dashboard for your own WeatherFlow Tempest weather station. It shows live and recent station data, the forecast, radar, satellite pictures, weather alerts, tropical storms and air quality on one screen. It runs on Windows, Linux, Raspberry Pi and Android. -->
Tempest Dashboard is a weather dashboard for your own WeatherFlow Tempest weather station. It shows live and recent station data, the forecast, radar, satellite pictures, weather alerts, tropical storms and air quality on one screen. It runs on Windows, Linux, Raspberry Pi and Android. You can also use the location tiles without a Tempest station with a latitude and longitude; see [Without a Tempest station](First-time-setup.html#without-a-tempest-station).

![Tempest Dashboard main page](images/dashboard-main.png)

<!-- FB Changed (20261218): moved the Start here page list to the left column on every page; the list is now in _layouts/default.html. -->
<!--
## Start here
- [Install](Install.html) - download the right file for your platform and start the app.
- [First-time setup](First-time-setup.html) - add your station number and WeatherFlow token.
- [Dashboard and tiles](Dashboard-and-tiles.html) - learn what each tile shows.
- [Settings](Settings.html) - units, rain source, time, theme, layout and data sources.
- [Layout editor](Layout-editor.html) - change pages, tiles, sizes and options.
- [Themes](Themes.html) - pick a built-in theme or share your own.
- [Updates](Updates.html) - check for updates and install them in the app.
- [Troubleshooting](Troubleshooting.html) - fix common problems.
- [License](License.html) - GPLv3 and open-source licenses.
-->

## What you need

- A Windows PC, Linux PC, 64-bit Raspberry Pi or Android device that the app runs on.
- Internet access.
<!-- FB Changed (20261223): the Tempest station and token are optional now with a latitude and longitude. The old lines are kept, commented, for history. -->
<!-- - A WeatherFlow Tempest station linked to your Tempest account at [tempestwx.com](https://tempestwx.com/).
- A WeatherFlow personal access token. -->
- Optional: a WeatherFlow Tempest station linked to your Tempest account at [tempestwx.com](https://tempestwx.com/), and a WeatherFlow personal access token.
- Optional: a latitude and longitude, to use the location tiles without a Tempest station. See [Without a Tempest station](First-time-setup.html#without-a-tempest-station).
- Optional: a free OpenAQ API key for the Air quality tile.

The app has no user account or cloud service of its own. It reads public weather services and your WeatherFlow station data.

## Current version

<!-- FB Changed (20261223): the current version is 0.6.1 Beta now, and the update check schedule matches the app. The old line is kept, commented, for history. -->
<!-- The current version is **0.0.4**. The top bar shows it as `v0.0.4 Alpha`. The app checks GitHub Releases for a newer version when it starts and when you press **Check for updates** in Settings. See [Updates](Updates.html). -->
<!-- FB Changed (20261223): the version and stage now come from _data/release.yml, which the release workflow updates on every release. The old line is kept, commented, for history. -->
<!-- The current version is **0.6.1**. The top bar shows it as `v0.6.1 Beta`. The app checks GitHub Releases when it starts, every 12 hours while it stays open, and when you press **Check for updates** in Settings. See [Updates](Updates.html). -->
The current version is **{{ site.data.release.version }}**. The top bar shows it as `{{ site.data.release.version_label }}`. The app checks GitHub Releases when it starts, every 12 hours while it stays open, and when you press **Check for updates** in Settings. See [Updates](Updates.html).
