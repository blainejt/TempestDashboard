---
layout: default
title: Settings
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Settings

Press the gear icon to open Settings. Most changes take effect after you press **Save and close**. If you try to close with unsaved changes, the app asks first.

![Settings](images/settings-top.png)

## Sections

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

Press the **i** button near any setting, or in the layout editor next to any tile, for built-in help on that part.

![Settings updates section](images/settings-updates.png)

![Source health and config folder](images/settings-health.png)

## Theme share

The Theme share section copies a theme as a WX1 code or a JSON file. You can send the code or file to another Tempest Dashboard user. They paste the code or import the file in Settings. The imported theme is saved at once. Pick it in the Theme list, then press **Save and close**.

## Help window

Press the **i** button near a setting to open the floating help window. The Settings dialog stays open under it.

![Help window](images/help-window.png)
