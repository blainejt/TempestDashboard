# Tempest Dashboard

Tempest Dashboard is a weather dashboard for your own WeatherFlow Tempest
weather station. It shows live and recent station data, the forecast, radar,
satellite pictures, weather alerts, tropical storms and air quality on one
screen. It is a desktop app built with Flutter.

The current version is **0.0.1**. The top bar shows it as `v0.0.1 Alpha`.

The project description names Windows, Linux, Raspberry Pi and Android as
targets. This README covers the Windows desktop app, which is the build that
was checked. The project has runner folders for Linux and Android too; see
[Other platforms](#other-platforms).

## What the app shows

The top bar holds the app icon, the station name, buttons for each page, a
clock with seconds, the version, an **Edit layout** button and a **Settings**
button. Until a station is saved, the top bar shows the app name. The strip at
the bottom of the screen shows the state of every data source.

### Tiles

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

### Pages, layouts and themes

- The built-in layout **Console** has three pages: **Main**, **Storms** and
  **Sky**. The built-in layout **Minimal** has one page.
- The built-in themes are **Cockpit** (the default), **Broadcast** and
  **Minimal**.
- The **Edit layout** button opens the layout editor. It edits a copy of the
  current layout. When you save, the copy becomes your own layout. The
  built-in layouts stay unchanged.
- In the layout editor you can add, remove and move tiles, change tile types,
  titles, sizes and options, and add or remove pages.

### Settings

Press the gear icon to open Settings. Most changes take effect after you press
**Save and close**. If you try to close with unsaved changes, the app asks
first. The sections are:

- **Station and credentials**: station number, WeatherFlow token, optional
  OpenAQ key.
- **Units**: default temperature, wind, rain and pressure units.
- **Rain**: measured station rain or the WeatherFlow nearcast.
- **Time and date**: clock format and date style.
- **Look and layout**: theme, layout and the **Open layout editor** button.
- **Loops and image sources**: loop speed, radar source and satellite source.
  **Automatic** picks the source nearest your station.
- **Theme share**: copy or import a theme as a WX1 code or a JSON file (up to
  64 KB). An imported theme is saved at once; pick it in the Theme list, then
  press **Save and close**.
- **Source health**: the state of each data source after its last fetch.
- **Config folder**: the full path of the app data folder.

Press the **i** button near any setting, or in the layout editor next to any
tile, for built-in help on that part.

## Data sources

The app reads public weather services. It has no user account or cloud service
of its own. It needs an internet connection.

| Data | Source |
| --- | --- |
| Station data, forecast, station statistics | WeatherFlow Tempest API (REST and WebSocket). Needs your WeatherFlow token. |
| Air quality | OpenAQ nearest station. Needs a free OpenAQ key. |
| Radar | NWS (US) and local radar loops, DWD (Germany), ECCC (Canada), MET Norway (Nordic). More sources are in the radar source file; some are off by default. |
| Satellite | EUMETSAT MTG (Europe, Africa, Indian Ocean), NASA GIBS GOES-East and GOES-West, Himawari (NASA GIBS). |
| Alerts | NWS (US) and ECCC (Canada). The MeteoAlarm entry in the alert source file is off and has no feed yet. |
| Tropical storms | GDACS and NHC. |

Radar, satellite, alert, storm and air quality sources are data-only JSON
files in the `sources` folder of the app data folder. Edit one and save it.
The app reads it again within five seconds.

## First-time setup

### What you need

- A Windows PC with internet access.
- A WeatherFlow Tempest station linked to your Tempest account at
  [tempestwx.com](https://tempestwx.com/).
- The app, built from this project (see
  [Build and run from source](#build-and-run-from-source-windows)).
- A WeatherFlow personal access token.
- Optional: a free OpenAQ API key for the Air quality tile.

The official Tempest API guide, including how to make a token, is at
[weatherflow.github.io/Tempest/api](https://weatherflow.github.io/Tempest/api/).

### Step 1: Start the app

Run `tempest_dashboard.exe`. In a Release build the file is at
`build\windows\x64\runner\Release\tempest_dashboard.exe`.

Keep the whole `Release` folder together: the `.exe`, the `.dll` files and the
`data` folder. Copy the whole folder if you move the app to another PC.

On the first run, the app copies the built-in layouts, themes and source files
to its data folder. The app opens with a banner:
**Add your station number and WeatherFlow token in Settings.**

### Step 2: Make a WeatherFlow token

1. Sign in at [tempestwx.com](https://tempestwx.com/).
2. Open **Settings**, then **Data Authorizations**.
3. Press **Create Token** and copy the token.

Keep the token private. It gives access to your Tempest account data.

### Step 3: Find your station number

Your station number is the numeric ID of your Tempest station. Find your
station in your Tempest account at tempestwx.com (**Settings**, **Stations**,
your station). The station's web page address also includes the number, for
example `tempestwx.com/station/12345`. Use digits only.

### Step 4: Enter your station and token

1. Press the gear icon (**Settings**) at the top right of the app.
2. In **Station and credentials**, type your station number in **Station
   number**.
3. Paste the token in **WeatherFlow token**. The eye button shows or hides
   the token. The copy button copies it. **Forget saved token** deletes the
   token from this PC.
4. Press **Save and close**.

The app looks up your station with the token. When it finds the station, the
top bar shows the station name, and the weather tiles start to fill.

If the station number or token is wrong, a banner shows the reason. The status
strip at the bottom and **Settings**, **Source health** show the state of each
data source.

### Step 5: Optional settings

- Pick your units, clock, date style, theme and layout, then press **Save and
  close**.
- Press **Open layout editor** in Settings, or the layout icon in the top bar,
  to change pages and tiles.

### Optional: Air quality key

The Air quality tile needs a free OpenAQ API key. Every other tile works
without it.

1. In Settings, press **Get an OpenAQ key**. It opens
   [explore.openaq.org/register](https://explore.openaq.org/register) in your
   browser.
2. Sign up free and verify your email.
3. Log in and copy your key from
   [explore.openaq.org/account](https://explore.openaq.org/account).
4. Paste the key in **OpenAQ key** in Settings and press **Save and close**.
   **Forget saved OpenAQ key** deletes it from this PC.

### Where the app keeps its files

The app keeps its files in its own data folder. The full path is shown at the
bottom of Settings, in **Config folder**. On Windows this folder sits under
your user `AppData` folder.

| Item | Contents |
| --- | --- |
| `profile.json` | Saved settings: station number, units, time format, theme, layout and more. |
| `layouts/` | Layout files. |
| `themes/` | Theme files. |
| `sources/` | Radar, satellite, alert, tropical storm and air quality source files. |
| `secrets/` | `weatherflow.token` and `openaq.key`. |
| `logs/` | `tempest_dashboard.log`. |

The token and the OpenAQ key stay on this PC. The app never writes them to the
log. On Linux and Raspberry Pi the app limits the `secrets` folder and its
files to the owner. On Windows and Android the app uses the normal user
profile protection. Do not share the `secrets` folder.

### Troubleshooting

| What you see | What to do |
| --- | --- |
| Banner: "Add your station number and WeatherFlow token in Settings." | Add the station number and token in Settings, then press **Save and close**. |
| "The station number must be digits only." | Remove letters, spaces and symbols from the station number. |
| "Station ... is not on this token. Check the number." | Check the station number. The token must belong to the account that owns the station. |
| "WeatherFlow rejected the token. Add a current token in Settings." | Make a new token at tempestwx.com (**Settings**, **Data Authorizations**) and paste it in Settings. |
| The Air quality tile asks for a key. | Add a free OpenAQ key in Settings. |
| A radar or satellite tile is empty. | The source may not cover your area. Check **Settings**, **Source health**, and pick another source under **Loops and image sources**. |
| The Alerts tile is empty. | Alert data covers the US (NWS) and Canada (ECCC) only. Check **Settings**, **Source health**. |
| Another problem. | Open `logs/tempest_dashboard.log` in the config folder. Tokens are not written there. |

## Build and run from source (Windows)

### Requirements

- Windows PC with internet access and Git.
- Flutter SDK on the stable channel. The project needs Dart 3.14.0 or newer
  (below 4.0.0). It was built and checked with Flutter 3.50.3 and Dart 3.14.3.
  Install Flutter with the official guide:
  [docs.flutter.dev/install](https://docs.flutter.dev/install).
- Visual Studio with the **Desktop development with C++** workload. Flutter
  uses it to compile the Windows runner. Official guide:
  [docs.flutter.dev/platform-integration/windows/setup](https://docs.flutter.dev/platform-integration/windows/setup).

Run `flutter doctor` once after setup. Fix any problem it reports for Windows
before you build.

### Get the code and run

```sh
git clone https://github.com/blainejt/TempestDashboard.git
cd TempestDashboard
flutter pub get
flutter run -d windows
```

`flutter run` starts a debug build with hot reload.

### Make a Release build

```sh
flutter build windows --release
```

The app is written to
`build\windows\x64\runner\Release\tempest_dashboard.exe`. To run it on another
PC, copy the whole `Release` folder. That PC may also need the Microsoft Visual
C++ Redistributable; see the official notes at
[docs.flutter.dev/platform-integration/windows/building](https://docs.flutter.dev/platform-integration/windows/building).

### Checks

```sh
flutter analyze
flutter test
```

- `flutter analyze` checks the Dart code for errors and style problems.
- `flutter test` runs the unit and widget tests in `test/`.
- Optional network check: `dart run tool/smoke.dart`. It calls real data
  endpoints (GDACS, NHC, NASA GIBS, DWD, EUMETSAT) and prints the result for
  each one. It needs internet access and is not part of the app.

### Other platforms

The project also has `linux/` and `android/` runner folders. They are not
checked by this README. For those targets, set up the platform tools with the
official Flutter guides:

- Linux (desktop, and Raspberry Pi):
  [docs.flutter.dev/platform-integration/linux/setup](https://docs.flutter.dev/platform-integration/linux/setup)
- Android:
  [docs.flutter.dev/platform-integration/android/setup](https://docs.flutter.dev/platform-integration/android/setup)

## Project layout

| Path | Contents |
| --- | --- |
| `lib/main.dart` | App start, window setup and error guards. |
| `lib/app/` | Root app widget and dialog scopes. |
| `lib/core/` | Version info, profile, paths, validation, units, secrets, astronomy helpers and logging. |
| `lib/data/` | WeatherFlow REST and WebSocket clients, radar/satellite/alert/storm/air sources and map outlines. |
| `lib/state/` | App controller and providers. |
| `lib/ui/` | Dashboard, settings, layout editor, help topics, themes and tiles. |
| `config/` | Built-in layouts, themes and data sources. |
| `assets/` | App icon, Earth map and map outline files. |
| `test/` | Unit and widget tests. |
| `tool/smoke.dart` | Optional network smoke check. |
| `windows/`, `linux/`, `android/` | Runner folders for the Flutter build. |

## Version and release stage

The app version is kept in `lib/core/app_info.dart` and `pubspec.yaml`. A test
checks that the two values match. The fallback version in
`windows/runner/Runner.rc` should match too.

The top bar shows the version with a release stage:

| Version | Top bar shows |
| --- | --- |
| Below 0.5.0 | `v<version> Alpha` (version 0.0.1 shows `v0.0.1 Alpha`) |
| 0.5.0 up to below 1.0.0 | `v<version> Beta` |
| 1.0.0 and up | `v<version>` with no stage |

The window caption shows only the app name: `Tempest Dashboard`.
