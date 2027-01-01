---
layout: default
title: Troubleshooting
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Troubleshooting

<!-- FB Changed (20261223): the troubleshooting table now covers the location setup, Need a Tempest station, the app folder, saved error reports and the alert ticker. The old table is kept, commented, for history.
| What you see | What to do |
| --- | --- |
| Banner: "Add your station number and WeatherFlow token in Settings." | Add the station number and token in Settings, then press **Save and close**. |
| "The station number must be digits only." | Remove letters, spaces and symbols from the station number. |
| "Station ... is not on this token. Check the number." | Check the station number. The token must belong to the account that owns the station. |
| "WeatherFlow rejected the token. Add a current token in Settings." | Make a new token at tempestwx.com (**Settings**, **Data Authorizations**) and paste it in Settings. |
| The Air quality tile asks for a key. | Add a free OpenAQ key in Settings. |
| A radar or satellite tile is empty. | The source may not cover your area. Check **Settings**, **Source health**, and pick another source under **Loops and image sources**. |
| The Alerts tile is empty. | Alert data covers the US (NWS) and Canada (ECCC) only. Check **Settings**, **Source health**. |
| The update dialog says the app folder cannot be changed. | Move the app folder to a place your user can write to, or download the new version from the release page. |
| The update dialog says the file did not pass the security check. | Press **Open release page** and download the file again. Do not install a file that fails the check. |
| Android says the app was not installed. | Remove the old app once and install the new APK fresh. Later updates install over the app. |
| Another problem. | Open `logs/tempest_dashboard.log` in the config folder. Tokens are not written there. |
-->
<!-- FB Changed (20261226): weather station accounts replace the typed station number, the setup banner text changed, and tiles can ask for a station or a tile location. The old rows are kept, commented, for history.
FB Changed (20261224): added the footer config error row.
| What you see | What to do |
| --- | --- |
| Banner: "Add your station number and WeatherFlow token, or your latitude and longitude, in Settings." | Add the station number and token in Settings, or add a Latitude and Longitude in **Location**, then press **Save and close**. |
| A Sun or ISS tile says "Set latitude and longitude in Settings" or "Add your latitude and longitude in Settings". | Add your Latitude and Longitude in **Location** in Settings, then press **Save and close**. |
| "The station number must be digits only." | Remove letters, spaces and symbols from the station number. |
| "Station ... is not on this token. Check the number." | Check the station number. The token must belong to the account that owns the station. |
| "WeatherFlow rejected the token. Add a current token in Settings." | Make a new token at tempestwx.com (**Settings**, **Data Authorizations**) and paste it in Settings. |
| A temperature, wind, rain, pressure, lightning or forecast tile says "Needs a Tempest station". | Add a Tempest station in **Station and credentials**, or remove the tile in the layout editor. Those tiles need a station; the location tiles can use Latitude and Longitude instead. |
| The Air quality tile asks for a key. | Add a free OpenAQ key in Settings. |
| A radar or satellite tile is empty. | The source may not cover your area. Check **Settings**, **Source health**, and pick another source under **Loops and image sources**. |
| The Alerts tile or alert ticker is empty. | Alert data covers the US (NWS) and Canada (ECCC) only, and the ticker only shows while alerts are active. Check **Settings**, **Source health**. |
| A red bar at the bottom says a config file is wrong. | Fix or remove the JSON file named in the bar in the config folder. The app reads the files again within five seconds and the bar goes away. Press the gear button on the bar to open Settings for **Source health** and **Config folder**. |
| "The app folder is not writable. Move the app to a folder where you can save files." | Move the whole app folder to a folder where you can save files, such as your Documents folder. |
| The update dialog says the app folder cannot be changed. | Move the app folder to a place your user can write to, or download the new version from the release page. |
| The update dialog says the file did not pass the security check. | Press **Open release page** and download the file again. Do not install a file that fails the check. |
| Android says the app was not installed. | Remove the old app once and install the new APK fresh. Later updates install over the app. |
| A saved error report shows at the top of Settings. | Press **Open report** to read or edit it and post it as a bug, or **Delete** to remove it. Nothing is sent until you press **Open GitHub issue** and submit the issue on GitHub. See [Report a problem or idea](Report-a-problem.html). |
| Another problem. | Open `logs/tempest_dashboard.log` in the config folder. Tokens are not written there. |
-->

<!-- FB Changed (20261230): added a blank line and this note after the old troubleshooting table comment and before the active table. Without a blank line after the HTML comment, kramdown does not parse the table, so Jekyll showed the table as plain text. This block is new. -->

<!-- FB Changed (20261231): MeteoAlarm alerts now cover Europe, so the alerts row names all three official alert regions. The old table is kept, commented, for history.
| What you see | What to do |
| --- | --- |
| Banner: "Add a weather station in Settings, or set a location on each tile." | Add a weather station account in **Weather stations**, or set the location on the tiles that need one, then press **Save and close**. |
| An account in **Weather stations** shows "WeatherFlow rejected the token". | Make a new token at tempestwx.com (**Settings**, **Data Authorizations**), press **Edit** on that account and paste it. The other accounts keep working. |
| A tile says "Set a location on this tile". | Set Latitude and Longitude on the tile in the layout editor, or save a default location in **Default location** in Settings. |
| A Tempest tile says "Needs a Tempest station". | Add a weather station account in **Weather stations** and pick the station on the tile in the layout editor, or remove the tile. |
| A tempest tile is bound to an account that was removed. | Open the layout editor and pick a station from a saved account for that tile. |
| The Air quality tile asks for a key. | Add a free OpenAQ key in Settings. |
| A radar or satellite tile is empty. | The source may not cover the point. Check **Settings**, **Source health**, and pick another source under **Loops and image sources**. |
| The Alerts tile or alert ticker is empty. | Alert data covers the US (NWS) and Canada (ECCC) only. The ticker shows only alerts from Alerts tiles in the current layout, and only while alerts are active. Check **Settings**, **Source health**. |
| A red bar at the bottom says a config file is wrong. | Fix or remove the JSON file named in the bar in the config folder. The app reads the files again within five seconds and the bar goes away. Press the gear button on the bar to open Settings for **Source health** and **Config folder**. |
| "The app folder is not writable. Move the app to a folder where you can save files." | Move the whole app folder to a folder where you can save files, such as your Documents folder. |
| The update dialog says the app folder cannot be changed. | Move the app folder to a place your user can write to, or download the new version from the release page. |
| The update dialog says the file did not pass the security check. | Press **Open release page** and download the file again. Do not install a file that fails the check. |
| Android says the app was not installed. | Remove the old app once and install the new APK fresh. Later updates install over the app. |
| A saved error report shows at the top of Settings. | Press **Open report** to read or edit it and post it as a bug, or **Delete** to remove it. Nothing is sent until you press **Open GitHub issue** and submit the issue on GitHub. See [Report a problem or idea](Report-a-problem.html). |
| Another problem. | Open `logs/tempest_dashboard.log` in the config folder. Tokens are not written there. |
-->

| What you see | What to do |
| --- | --- |
| Banner: "Add a weather station in Settings, or set a location on each tile." | Add a weather station account in **Weather stations**, or set the location on the tiles that need one, then press **Save and close**. |
| An account in **Weather stations** shows "WeatherFlow rejected the token". | Make a new token at tempestwx.com (**Settings**, **Data Authorizations**), press **Edit** on that account and paste it. The other accounts keep working. |
| A tile says "Set a location on this tile". | Set Latitude and Longitude on the tile in the layout editor, or save a default location in **Default location** in Settings. |
| A Tempest tile says "Needs a Tempest station". | Add a weather station account in **Weather stations** and pick the station on the tile in the layout editor, or remove the tile. |
| A tempest tile is bound to an account that was removed. | Open the layout editor and pick a station from a saved account for that tile. |
| The Air quality tile asks for a key. | Add a free OpenAQ key in Settings. |
| A radar or satellite tile is empty. | The source may not cover the point. Check **Settings**, **Source health**, and pick another source under **Loops and image sources**. |
| The Alerts tile or alert ticker is empty. | Alert data covers the US (NWS), Canada (ECCC) and Europe (MeteoAlarm) only. The ticker shows only alerts from Alerts tiles in the current layout, and only while alerts are active. Check **Settings**, **Source health**. |
| A red bar at the bottom says a config file is wrong. | Fix or remove the JSON file named in the bar in the config folder. The app reads the files again within five seconds and the bar goes away. Press the gear button on the bar to open Settings for **Source health** and **Config folder**. |
| "The app folder is not writable. Move the app to a folder where you can save files." | Move the whole app folder to a folder where you can save files, such as your Documents folder. |
| The update dialog says the app folder cannot be changed. | Move the app folder to a place your user can write to, or download the new version from the release page. |
| The update dialog says the file did not pass the security check. | Press **Open release page** and download the file again. Do not install a file that fails the check. |
| Android says the app was not installed. | Remove the old app once and install the new APK fresh. Later updates install over the app. |
| A saved error report shows at the top of Settings. | Press **Open report** to read or edit it and post it as a bug, or **Delete** to remove it. Nothing is sent until you press **Open GitHub issue** and submit the issue on GitHub. See [Report a problem or idea](Report-a-problem.html). |
| Another problem. | Open `logs/tempest_dashboard.log` in the config folder. Tokens are not written there. |

## Where to find the log

Open Settings and look at **Config folder**. The log is in the `logs` folder inside it: `logs/tempest_dashboard.log`. The app never writes your WeatherFlow token or OpenAQ key to the log.

<!-- FB Changed (20261223): added where the config folder sits on each platform. -->
On Windows, Linux and Raspberry Pi the config folder is the `userdata` folder next to the app file. On Android the files stay in the app's own storage.

## Check data sources

Open Settings and look at **Source health**. Each source shows its state and a short message. The strip at the bottom of the dashboard also shows the state of every data source.

<!-- FB Changed (20261223): added the data status icon note for the alert ticker. -->
When the alert ticker is on, a data status icon at the left of the ticker shows green when data is current, amber when data is stale and red when a source, the internet connection or the Tempest station has an error.

<!-- FB Changed (20261230): added the Data status dialog and retry help. -->
Press the data status icon or a source in the footer to open **Data status**. It shows the cause of each error, stale or no data state, with the last good time. **Retry now** retries a failed or paused source, **Reconnect** retries the live station link and **Open Settings** opens Settings for a token or key error. The row shows retry progress, the next retry time and the last retry result. Copy status copies the status and the end of the log with private values masked.

## Start over

<!-- FB Changed (20261223): the start-over steps now mention the userdata folder and adding a latitude and longitude. The old line is kept, commented, for history. -->
<!-- Close the app. Open the config folder and rename `profile.json` to `profile.json.bak`. Start the app again. The app opens with the first-run banner and you can add your station again. Your layouts, themes and source files stay in place. -->
Close the app. Open the config folder (`userdata` on Windows, Linux and Raspberry Pi) and rename `profile.json` to `profile.json.bak`. Start the app again. The app opens with the first-run banner and you can add your station and token, or your latitude and longitude, again. Your layouts, themes and source files stay in place.

<!-- FB Changed (20261223): added a link to the report help page. -->
## Report a problem or idea

Use the first block in Settings, **Report a problem or idea**, to report a bug, request a change or suggest a new feature. The app fills in the app facts and masks tokens, keys, the station number, your location and home folder paths. See [Report a problem or idea](Report-a-problem.html).
