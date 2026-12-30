---
layout: default
title: First-time setup
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# First-time setup

<!-- FB Changed (20261218): added the full steps to get a Tempest API token and the station ID. -->

## What you need

- The app for your platform (see [Install](Install.html)).
- Internet access.
<!-- FB Changed (20261223): the station and token are optional now with a latitude and longitude. The old lines are kept, commented, for history. -->
<!-- - A WeatherFlow Tempest station linked to your Tempest account at [tempestwx.com](https://tempestwx.com/).
- A WeatherFlow personal access token. -->
- Optional: a WeatherFlow Tempest station linked to your Tempest account at [tempestwx.com](https://tempestwx.com/), and a WeatherFlow personal access token.
- Optional: a latitude and longitude, to use the location tiles without a Tempest station. See [Without a Tempest station](#without-a-tempest-station) below.
- Optional: a free OpenAQ API key for the Air quality tile.

<!-- FB Changed (20261223): the station and token are optional now with a latitude and longitude. This note adds the new option and links to the location steps. -->
The station and token are optional. You can use the app without a Tempest station with a latitude and longitude. See [Without a Tempest station](#without-a-tempest-station) below.

The official Tempest API guide, including how to make a token, is at [weatherflow.github.io/Tempest/api](https://weatherflow.github.io/Tempest/api/).

## Step 1: Start the app

Start the app as shown in [Install](Install.html): `tempest_dashboard.exe` on Windows, `./tempest_dashboard` on Linux and Raspberry Pi, or the **Tempest Dashboard** icon on Android.

On the first run, the app copies the built-in layouts, themes and source files to its data folder. The app opens with a banner:

<!-- FB Changed (20261223): the first-run banner now accepts a latitude and longitude too, and this text matches the app. The old line is kept, commented, for history. -->
<!-- **Add your station number and WeatherFlow token in Settings.** -->
<!-- FB Changed (20261226): the setup banner now names weather stations and tile locations. The old line is kept, commented, for history.
**Add your station number and WeatherFlow token, or your latitude and longitude, in Settings.**
-->
**Add a weather station in Settings, or set a location on each tile.**

<!-- FB Changed (20261223): added how the banner goes away. -->
The banner goes away when you save a station and token that work, or a latitude and longitude.

## Step 2: Make a WeatherFlow token

<!-- FB Changed (20261218): kept the old short steps and added the full token steps. -->
<!-- 1. Sign in at [tempestwx.com](https://tempestwx.com/). -->
<!-- 2. Open **Settings**, then **Data Authorizations**. -->
<!-- 3. Press **Create Token** and copy the token. -->
1. Sign in to your Tempest account at [tempestwx.com](https://tempestwx.com/).
2. Go to **Settings** → **Data Authorizations**.
3. Click **Create Token**.
4. Copy the token that the page shows and paste it in **WeatherFlow token** in Tempest Dashboard. See Step 4.

The WeatherFlow token is also called the Tempest API token.

<!-- FB Changed (20261218): added where to see the Station ID while getting the API token. -->
When you get your API token, look at the URL in your browser address bar. The Station ID is at the end of the URL.

Keep the token private. It gives access to your Tempest account data.

## Step 3: Find your station number

<!-- FB Changed (20261218): kept the old station steps and added the Tempest app Share steps and the station detail page steps. -->
<!-- Your station number is the numeric ID of your Tempest station. Find your station in your Tempest account at tempestwx.com (**Settings**, **Stations**, your station). The station's web page address also includes the number, for example `tempestwx.com/station/12345`. Use digits only. -->
Your station number is the numeric ID of your Tempest station. It is also called the Tempest Station ID. The app calls it **Station number**.

<!-- FB Changed (20261218): noted that the Station ID is always five digits. -->
The Station ID is always a five-digit number.

### From the Tempest mobile app (Android or iOS)

1. Open the Tempest Weather app on your phone.
2. Select your station from the list of available stations.
3. Scroll to the bottom of the forecast screen.
4. Tap **Share** (a green bullet icon on some devices).
<!-- FB Changed (20261218): repeated that the Station ID is always five digits. -->
<!-- 5. Look at the share link. The Station ID is the five-digit number in the link, for example `.../station/25167`. This ID is the same on Android and iOS. -->
5. Look at the share link. The Station ID is the five-digit number in the link, for example `.../station/25167`. It is always a five-digit number. This ID is the same on Android and iOS.

### From the web

1. Sign in at [tempestwx.com](https://tempestwx.com/).
2. Open **Settings**, then **Stations**, then your station. You can also open the station detail page on the web map.
<!-- FB Changed (20261218): repeated that the Station ID is always five digits. -->
<!-- 3. Look at the station page address. The Station ID is the number after `/station/`, for example `tempestwx.com/station/25167`. -->
3. Look at the station page address. The Station ID is the five-digit number after `/station/`, for example `tempestwx.com/station/25167`. It is always a five-digit number.

Use digits only.

## Step 4: Add your weather station account

<!-- FB Changed (20261226): weather station accounts replace the typed station number and single token. The old steps are kept, commented, for history.
-->
<!-- FB Changed (20261227): add the comment close above before the old gear comment so the old steps below stay commented and do not show in the page. -->
<!-- FB Changed (20261225): the gear icon now opens a menu with Settings first. The old line is kept, commented, for history.
1. Press the gear icon (**Settings**) at the top right of the app.
-->
<!-- FB Changed (20261226): the old steps are kept, commented, for history.
1. Press the gear icon at the top right of the app, then press **Settings**.
2. In **Station and credentials**, type your station number in **Station number**.
3. Paste the token in **WeatherFlow token**. The eye button shows or hides the token. The copy button copies it. **Forget saved token** deletes the token from this PC.
4. Press **Save and close**.

The app looks up your station with the token. When it finds the station, the top bar shows the station name, and the weather tiles start to fill.

If the station number or token is wrong, a banner shows the reason. The status strip at the bottom and **Settings**, **Source health** show the state of each data source.
-->
<!-- FB Changed (20261227): the menu button now shows a hamburger menu icon with three lines. The old line is kept, commented, for history.
1. Press the gear icon at the top right of the app, then press **Settings**.
-->
1. Press the menu button with three lines at the top right of the app, then press **Settings**.
2. In **Weather stations**, press **Add weather station**.
3. Pick the brand and the model (**Tempest Home** or **Tempest One**). Type a name and paste the WeatherFlow token. Press **Add weather station** to save it.
4. Press **Save and close**. The app reads the station list from the official API of that model and shows the stations in **Weather stations**.
5. Open the layout editor. Each Tempest tile has a **Station** picker that lists the stations from your saved accounts. Pick the station for the tile and press **Save layout**. A new Tempest tile takes the only station automatically.

The weather tiles start to fill with the data of their station. You can add more accounts with different tokens and put two Tempest stations on one page.

If the token is rejected, the account shows the WeatherFlow error: make a new token in your Tempest account, press **Edit** on the account and paste it. The status strip and **Settings**, **Source health** show the state of each data source.

## Step 5: Optional settings

- Pick your units, clock, date style, theme and layout, then press **Save and close**.
- Press **Open layout editor** in Settings, or the layout icon in the top bar, to change pages and tiles.
<!-- FB Changed (20261223): added the new settings switches to the optional settings list. -->
- In **Time and date**, pick the title clock size if the date and time in the title bar need to be larger or smaller.
- In **Look and layout**, turn **Start full screen** on or off, turn **Always show scroll bar** on or off, and turn **Show alert ticker** on or off for active weather alerts in the footer on every page.

<!-- FB Changed (20261223): added the Without a Tempest station section with the latitude and longitude help, including the Google Maps and Bing Maps steps. -->
## Without a Tempest station

You can use the location tiles with only a latitude and longitude.

To get your latitude and longitude:

1. Open [Google Maps](https://www.google.com/maps) or [Bing Maps](https://www.bing.com/maps).
2. Go to the place on the map.
3. Right-click the map at that place.
4. At the top of the menu, click the latitude and longitude numbers. On Google Maps they are the first option. On Bing Maps they are the second option. The numbers are copied to your clipboard. They look like `35.472883, -97.516913`, with latitude first.

Then save them in the app:

<!-- FB Changed (20261225): the gear icon now opens a menu with Settings first. The old line is kept, commented, for history.
1. Press the gear icon (**Settings**) at the top right of the app.
-->
<!-- FB Changed (20261227): the menu button now shows a hamburger menu icon with three lines. The old line is kept, commented, for history.
1. Press the gear icon at the top right of the app, then press **Settings**.
-->
1. Press the menu button with three lines at the top right of the app, then press **Settings**.
2. In **Location**, paste the first number into **Latitude** and the second number into **Longitude**. They are decimal degrees: **Latitude** from -90 to 90 and **Longitude** from -180 to 180. South and west are negative, for example `-33.8688` and `151.2093` for Sydney.
3. Press **Save and close**.

The banner goes away. These tiles work at the saved point:

- Alerts
- Radar and local radar
- Satellite
- Sun and moon
- ISS spotting
- Tropical storms
- Air quality (also needs the free OpenAQ key)

<!-- FB Changed (20261226): each location tile can set its own point in the layout editor, and saved locations can be picked by name. The old paragraph is kept, commented, for history.
The **Tempest station data** tiles (temperature, wind, rain, pressure, lightning and forecast) still need a station, and they say **Needs a Tempest station** when no station is set. Remove the tiles you do not need in the layout editor. If you add a station later and the Location fields are empty, the station lookup fills them in. A location you typed stays. To clear the location, empty both fields and press **Save and close**.
-->
The **Tempest station data** tiles (temperature, wind, rain, pressure, lightning and forecast) still need a station: add a weather station account and pick the station on the tile in the layout editor. Location tiles can use the default location or their own point set on the tile. In the layout editor, a location tile has Latitude and Longitude fields, a saved locations list and **Use station location**. Type a name in **Save as** and press **Save** to keep a point for other tiles. A tile without any point says **Set a location on this tile**.

## Optional: Air quality key

The Air quality tile needs a free OpenAQ API key. Every other tile works without it.

1. In Settings, press **Get an OpenAQ key**. It opens [explore.openaq.org/register](https://explore.openaq.org/register) in your browser.
2. Sign up free and verify your email.
3. Log in and copy your key from [explore.openaq.org/account](https://explore.openaq.org/account).
4. Paste the key in **OpenAQ key** in Settings and press **Save and close**. **Forget saved OpenAQ key** deletes it from this PC.

## Where the app keeps its files

<!-- FB Changed (20261223): the app now keeps its files in a portable userdata folder next to the app on Windows, Linux and Raspberry Pi, with a one-time copy from older shared folders. The old paragraph is kept, commented, for history. -->
<!-- The app keeps its files in its own data folder. The full path is shown at the bottom of Settings, in **Config folder**. On Windows this folder sits under your user `AppData` folder. On Android the files stay in the app's own storage. -->
The app keeps its files in its own `userdata` folder. On Windows, Linux and Raspberry Pi this folder sits next to the app file, inside the folder the app is run from. Every copy of the app in its own folder keeps its own `userdata` folder, so two copies never share settings, layouts or keys. On Android the files stay in the app's own storage. The full path is shown at the bottom of Settings, in **Config folder**.

On Windows and Linux, older versions saved their files in a shared per-user folder (on Windows under `AppData`, on Linux under `~/.local/share`). On the first start of this version, the app copies the saved files from that old folder into `userdata`, so settings, layouts, themes and keys are kept. The old folder stays on disk, and the app does not copy it again. Each copy of the app keeps its own `userdata` folder after that. The app needs permission to save files in its own folder. If the app is in a read-only folder, move the whole app folder to a folder where you can save files.

<!-- FB Changed (20261223): the file table now lists the reports folder. The old table is kept, commented, for history.
| Item | Contents |
| --- | --- |
| `profile.json` | Saved settings: station number, units, time format, theme, layout and more. |
| `layouts/` | Layout files. |
| `themes/` | Theme files. |
| `sources/` | Radar, satellite, alert, tropical storm and air quality source files. |
| `secrets/` | `weatherflow.token` and `openaq.key`. |
| `logs/` | `tempest_dashboard.log`. |
-->

<!-- FB Changed (20261230): added a blank line and this note after the old file table comment and before the active table. Without a blank line after the HTML comment, kramdown does not parse the table, so Jekyll showed the table as plain text. This block is new. -->

| Item | Contents |
| --- | --- |
| `profile.json` | Saved settings: station number, units, time format, theme, layout and more. |
| `layouts/` | Layout files. |
| `themes/` | Theme files. |
| `sources/` | Radar, satellite, alert, tropical storm and air quality source files. |
| `secrets/` | `weatherflow.token` and `openaq.key`. |
| `logs/` | `tempest_dashboard.log`. |
| `reports/` | Saved local error reports for **Report a problem or idea**. |

<!-- FB Changed (20261223): the secrets note now matches the current app protection on all platforms. The old line is kept, commented, for history. -->
<!-- The token and the OpenAQ key stay on this PC. The app never writes them to the log. On Linux and Raspberry Pi the app limits the `secrets` folder and its files to the owner. On Windows and Android the app uses the normal user profile protection. Do not share the `secrets` folder. -->
The token and the OpenAQ key stay on this PC. The app never writes them to the log. On Windows, Linux and Raspberry Pi the app limits the `secrets` folder and its files to your user account and the system administrators (Windows needs an NTFS drive for this). On Android the app's own storage protects them. Do not share the `secrets` folder.
