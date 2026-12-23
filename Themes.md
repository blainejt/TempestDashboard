---
layout: default
title: Themes
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Themes

The app has three built-in themes:

- **Cockpit** (the default)
- **Broadcast**
- **Minimal**

Pick a theme in Settings under **Look and layout**, then press **Save and close**.

![Theme list in Settings](images/settings-themes.png)

## Share a theme

Use **Theme share** in Settings to copy a theme as a WX1 code or a JSON file. Send the code or file to another Tempest Dashboard user.

## Import a theme

1. Open Settings and find **Theme share**.
2. Paste a WX1 code, or import a theme JSON file (up to 64 KB).
3. The imported theme is saved at once.
4. Pick it in the Theme list, then press **Save and close**.

<!-- FB Changed (20261223): added the WX1/JSON theme share details from the current app help. -->
- **Copy WX1 code** copies the active theme as a WX1 text code. Send the code to another person; they paste it and press **Import theme**.
- **Import JSON file** opens a theme JSON file from your computer and adds it to the theme list. The file must hold one JSON object with `"schema": "tempest.theme/1"`, an `"id"`, a `"name"` and a `"tokens"` object. Colors are written as `#RRGGBB`. The file must not be larger than 64 KB.
- An imported theme is saved under a new id if the id is already in the list, and its name gets "(imported)" or "(copy)". After the import, pick it in the Theme list and press **Save and close**.

A theme that cannot be read shows a short message and does not change your current theme.
