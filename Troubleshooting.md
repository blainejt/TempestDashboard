---
layout: default
title: Troubleshooting
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Troubleshooting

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

## Where to find the log

Open Settings and look at **Config folder**. The log is in the `logs` folder inside it: `logs/tempest_dashboard.log`. The app never writes your WeatherFlow token or OpenAQ key to the log.

## Check data sources

Open Settings and look at **Source health**. Each source shows its state and a short message. The strip at the bottom of the dashboard also shows the state of every data source.

## Start over

Close the app. Open the config folder and rename `profile.json` to `profile.json.bak`. Start the app again. The app opens with the first-run banner and you can add your station again. Your layouts, themes and source files stay in place.
