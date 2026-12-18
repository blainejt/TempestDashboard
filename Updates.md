---
layout: default
title: Updates
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Updates

The app checks GitHub Releases when it starts, at most once every 24 hours, and when you press **Check for updates** in Settings. It uses only the public GitHub releases address and needs no login.

## Find an update

When a newer release exists, a small orange dot shows next to the version in the top bar. Click the version, or press **View update** in Settings, to open the update dialog. The dialog shows the new version and its release notes.

![Update dialog](images/update-dialog.png)

The dialog has these buttons:

- **Install update** downloads the release file for this platform, checks its SHA-256 value against the value from GitHub, and installs it.
- **Later** closes the dialog.
- **Open release page** opens the release in your browser.

## Install on Windows, Linux and Raspberry Pi

1. Press **Install update**.
2. The dialog shows the download progress. Press **Cancel** to stop.
3. The app checks the SHA-256 value of the file.
4. The app unpacks the update into a waiting folder and writes a small helper script in the app data folder.
5. The app closes and starts the helper.
6. The helper waits for the app to close, backs up the old app files, copies the new files into the same folder, and starts the new version.
7. If the copy fails, the helper puts the old files back and writes an error note. The next start shows that note in Settings.
8. The new version removes the waiting and backup folders when it starts.

Your settings, layouts and themes stay in the app data folder and are not changed.

## Install on Android

1. Press **Install update**.
2. The app downloads the APK and checks its SHA-256 value.
3. The app opens the Android system installer.
4. If Android asks, allow Tempest Dashboard to install apps, then press **Install update** again.
5. Tap **Install** on the system screen.

Your settings stay.

Android can install an update over an older app only when both APKs use the same signing key. Release APKs use one fixed project signing key when the release workflow has the Android signing secrets. Without those secrets, the APK uses the Android debug key. The 0.0.3 APK used a per-build debug key, so remove 0.0.3 once and install 0.0.4 fresh. Later updates install over the app.

## When an install fails

If the download or check fails, the dialog shows the reason with **Try again** and **Open release page**. The app never installs a file that fails the SHA-256 check.

If the app folder cannot be changed, or the release has no SHA-256 value, the dialog asks you to use the release page. Follow the steps in [Install](Install.html).

If a check fails (no internet, or GitHub cannot be reached), no banner shows. The **Updates** section in Settings shows the reason under the status line.

## Settings status

The **Updates** section in Settings shows:

- The current version and the build commit id.
- The last check result, or the newer version when one is ready.
- **Check for updates**, **View update** and **Install update**.
- The last install error or the Android installer message.
