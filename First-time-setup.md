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
- A WeatherFlow Tempest station linked to your Tempest account at [tempestwx.com](https://tempestwx.com/).
- A WeatherFlow personal access token.
- Optional: a free OpenAQ API key for the Air quality tile.

The official Tempest API guide, including how to make a token, is at [weatherflow.github.io/Tempest/api](https://weatherflow.github.io/Tempest/api/).

## Step 1: Start the app

Start the app as shown in [Install](Install.html): `tempest_dashboard.exe` on Windows, `./tempest_dashboard` on Linux and Raspberry Pi, or the **Tempest Dashboard** icon on Android.

On the first run, the app copies the built-in layouts, themes and source files to its data folder. The app opens with a banner:

**Add your station number and WeatherFlow token in Settings.**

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

## Step 4: Enter your station and token

1. Press the gear icon (**Settings**) at the top right of the app.
2. In **Station and credentials**, type your station number in **Station number**.
3. Paste the token in **WeatherFlow token**. The eye button shows or hides the token. The copy button copies it. **Forget saved token** deletes the token from this PC.
4. Press **Save and close**.

The app looks up your station with the token. When it finds the station, the top bar shows the station name, and the weather tiles start to fill.

If the station number or token is wrong, a banner shows the reason. The status strip at the bottom and **Settings**, **Source health** show the state of each data source.

## Step 5: Optional settings

- Pick your units, clock, date style, theme and layout, then press **Save and close**.
- Press **Open layout editor** in Settings, or the layout icon in the top bar, to change pages and tiles.

## Optional: Air quality key

The Air quality tile needs a free OpenAQ API key. Every other tile works without it.

1. In Settings, press **Get an OpenAQ key**. It opens [explore.openaq.org/register](https://explore.openaq.org/register) in your browser.
2. Sign up free and verify your email.
3. Log in and copy your key from [explore.openaq.org/account](https://explore.openaq.org/account).
4. Paste the key in **OpenAQ key** in Settings and press **Save and close**. **Forget saved OpenAQ key** deletes it from this PC.

## Where the app keeps its files

The app keeps its files in its own data folder. The full path is shown at the bottom of Settings, in **Config folder**. On Windows this folder sits under your user `AppData` folder. On Android the files stay in the app's own storage.

| Item | Contents |
| --- | --- |
| `profile.json` | Saved settings: station number, units, time format, theme, layout and more. |
| `layouts/` | Layout files. |
| `themes/` | Theme files. |
| `sources/` | Radar, satellite, alert, tropical storm and air quality source files. |
| `secrets/` | `weatherflow.token` and `openaq.key`. |
| `logs/` | `tempest_dashboard.log`. |

The token and the OpenAQ key stay on this PC. The app never writes them to the log. On Linux and Raspberry Pi the app limits the `secrets` folder and its files to the owner. On Windows and Android the app uses the normal user profile protection. Do not share the `secrets` folder.
