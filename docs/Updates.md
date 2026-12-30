---
layout: default
title: Updates
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Updates

<!-- FB Changed (20261223): the app now checks when it starts, every 12 hours while it stays open, and on demand. The old line is kept, commented, for history. -->
<!-- The app checks GitHub Releases when it starts, at most once every 24 hours, and when you press **Check for updates** in Settings. It uses only the public GitHub releases address and needs no login. -->
The app checks GitHub Releases when it starts, every 12 hours while it stays open, and when you press **Check for updates** in Settings. It uses only the public GitHub releases address and needs no login.

<!-- FB Changed (20261230): the top bar menu now also has Check for updates. -->
You can also press **Check for updates** in the top bar menu.

## Find an update

<!-- FB Changed (20261223): the update prompt is now Click to update in the bottom strip; the dialog shows release notes and asks Install it now?. The old lines are kept, commented, for history. -->
<!-- When a newer release exists, a small orange dot shows next to the version in the top bar. Click the version, or press **View update** in Settings, to open the update dialog. The dialog shows the new version and its release notes. -->
When a newer release exists, the strip at the bottom shows **Click to update** at the bottom right, next to the scroll bar button. Press it, or press **View update** in Settings, to open the update dialog. The dialog shows the new version, its release notes and the question **Install it now?**.

![Update dialog](images/update-dialog.png)

The dialog has these buttons:

<!-- FB Changed (20261223): the dialog buttons are now Yes, No and Open release page. The old list is kept, commented, for history.
- **Install update** downloads the release file for this platform, checks its SHA-256 value against the value from GitHub, and installs it.
- **Later** closes the dialog.
- **Open release page** opens the release in your browser.
-->
- **Yes** downloads the release file for this platform, checks its SHA-256 value against the value from GitHub, and installs it now.
- **No** closes the dialog.
- **Open release page** opens the release in your browser.

<!-- FB Changed (20261223): added that the Install update button in Settings starts the download and opens the dialog to show progress. -->
The **Install update** button in Settings starts the download and opens the update dialog to show progress.

<!-- FB Changed (20261223): updates now use the Tempest Dashboard Updater window instead of a helper script, and the steps include the old 0.0.5 and 0.0.6 note. The old steps are kept, commented, for history.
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
-->
## Install on Windows, Linux and Raspberry Pi

<!-- FB Changed (20261225): the app now starts a separate installer process that downloads, checks, unpacks and installs the update in its own window. The old steps are kept, commented, for history.
1. Press **Yes** in the update dialog. The dialog shows the download progress and a **Cancel** button.
2. The app checks the SHA-256 value of the file.
3. The app unpacks the update into a waiting folder inside `userdata`, starts the new version in updater mode, and closes.
4. The new version shows a small **Tempest Dashboard Updater** window. It waits for the old app to close, backs up the old app files without `userdata`, copies the new files into the same folder, and starts the new version. No command window or helper script is used.
-->
<!-- FB Changed (20261225): the dashboard now waits for the installer window to show before it closes, and the checking step names the SHA-256 value. The old step lines are kept, commented, for history.
1. Press **Yes** in the update dialog. The app copies its own app folder, without `userdata`, to `userdata/updates/installer`, writes `userdata/updates/pending_update.json` with the release file address, SHA-256 value, size and name, starts the copied installer and closes. The dialog shows **Preparing the installer…**, then **Starting the installer…**.
2. The installer opens the **Tempest Dashboard Installer** window with the heading **Installing Tempest Dashboard**. It downloads the release file and shows the percent, checks the SHA-256 value, and unpacks the new version. Press **Cancel** in the app dialog before the installer starts to stop the update; the app removes the installer copy.
-->
1. Press **Yes** in the update dialog. The app copies its own app folder, without `userdata`, to `userdata/updates/installer`, writes `userdata/updates/pending_update.json` with the release file address, SHA-256 value, size and name and starts the copied installer. The dialog shows **Preparing the installer…**, then **Starting the installer…**. The app closes only after the installer window shows its first screen.
2. The installer opens the **Tempest Dashboard Installer** window with the heading **Installing Tempest Dashboard**. It shows **Downloading the new version…** with the percent, then **Checking the SHA-256 value…**, then **Unpacking the new version…**. Press **Cancel** in the app dialog before the installer starts to stop the update; the app removes the installer copy.
3. The installer waits for the old app to close, backs up the old app files without `userdata`, copies the new files into the same folder, and starts the new version. No command window or helper script is used.
<!-- FB Changed (20261224): the updater now also puts the old files back when the new version starts but then stops or does not confirm its first screen. The old step is kept, commented, for history. -->
<!-- 5. If the copy or start fails, the updater puts the old files back, shows the reason in its window, and writes an error note. The next start shows that note in Settings. -->
<!-- FB Changed (20261225): the installer process does the download and install steps, and the new version removes the installer and download folders too. The old steps are kept, commented, for history.
5. If the copy or start fails, the updater puts the old files back, shows the reason in its window, and writes an error note. It also puts the old files back when the new version starts but stops before it shows its first screen or stops soon after. The next start shows that note in Settings.
6. The new version removes the waiting and backup folders when it starts.
-->
4. If the copy or start fails, the installer puts the old files back, shows the reason in its window, and writes an error note. It also puts the old files back when the new version starts but stops before it shows its first screen or stops soon after. The next start shows that note in Settings.
5. When the new version starts, it removes the waiting, backup, installer and download folders.

Your `userdata` folder, with your settings, layouts, themes and keys, is not changed.

<!-- FB Changed (20261224): the updater window now stays on screen for a few seconds, even when the copy is fast, so the window can be seen on Windows. -->
<!-- FB Changed (20261225): the window is the installer window now. The old lines are kept, commented, for history.
The updater window stays on screen for a few seconds before it closes, even when the copy is fast, so you can see that the update finished.

Versions 0.0.5 and 0.0.6 on Windows used an older helper that could stay at a command window. If you use one of those versions, install 0.0.10 by hand once from the release page. Updates from 0.0.7 onward use the updater window.
-->
The installer window stays on screen for a few seconds before it closes, even when the update is fast, so you can see that the update finished. On Windows and Linux the installer is a separate process: it is a copy of the old app started with the update job file, so the app that is running does not replace its own files.

Versions 0.0.5 and 0.0.6 on Windows used an older helper that could stay at a command window. If you use one of those versions, install 0.0.10 by hand once from the release page. Updates from 0.0.7 onward use the installer window.

<!-- FB Changed (20261223): the Android update steps now match the current app: press Try again when Android asks for install permission, then Install. The old steps are kept, commented, for history.
## Install on Android

1. Press **Install update**.
2. The app downloads the APK and checks its SHA-256 value.
3. The app opens the Android system installer.
4. If Android asks, allow Tempest Dashboard to install apps, then press **Install update** again.
5. Tap **Install** on the system screen.

Your settings stay.
-->
## Install on Android

1. Press **Yes** in the update dialog. The app downloads the APK and checks its SHA-256 value.
2. The app opens the Android system installer.
3. If Android asks, allow Tempest Dashboard to install apps, then press **Try again**.
4. Tap **Install** on the system screen.

Your settings stay.

<!-- FB Changed (20261223): the signing note now says to install 0.0.4 or newer fresh. The old line is kept, commented, for history. -->
<!-- Android can install an update over an older app only when both APKs use the same signing key. Release APKs use one fixed project signing key when the release workflow has the Android signing secrets. Without those secrets, the APK uses the Android debug key. The 0.0.3 APK used a per-build debug key, so remove 0.0.3 once and install 0.0.4 fresh. Later updates install over the app. -->
Android can install an update over an older app only when both APKs use the same signing key. Release APKs use one fixed project signing key when the release workflow has the Android signing secrets. Without those secrets, the APK uses the Android debug key. The 0.0.3 APK used a per-build debug key, so remove 0.0.3 once and install 0.0.4 or newer fresh. Later updates install over the app.

## When an install fails

<!-- FB Changed (20261225): on Windows, Linux and Raspberry Pi the installer window downloads, checks and installs, so its window shows those errors and writes the next-start note. The old lines are kept, commented, for history.
If the download or check fails, the dialog shows the reason with **Try again** and **Open release page**. The app never installs a file that fails the SHA-256 check.

If the app folder cannot be changed, or the release has no SHA-256 value, the dialog asks you to use the release page. Follow the steps in [Install](Install.html).
-->
On Windows, Linux and Raspberry Pi, the installer does the download, check and unpack steps. If one of them fails, the **Tempest Dashboard Installer** window shows the reason, keeps the old version, and writes an error note for the next start. The app never installs a file that fails the SHA-256 check. If the app cannot copy the installer, the update dialog shows the reason with **Try again** and **Open release page**. If the release has no SHA-256 value, or the app folder cannot be changed, the installer asks you to use the release page. Follow the steps in [Install](Install.html).

On Android the app still downloads the APK itself, so the update dialog shows the reason with **Try again** and **Open release page**.

<!-- FB Changed (20261223): added the updater failure note. -->
<!-- FB Changed (20261224): the failure note now covers a new version that starts but then stops or does not confirm its first screen. The old line is kept, commented, for history. -->
<!-- If the copy or start fails in the Tempest Dashboard Updater window, the updater puts the old files back and shows the reason. The next start shows the error note in Settings. -->
<!-- FB Changed (20261225): the window name is Tempest Dashboard Installer now. The old line is kept, commented, for history.
If the copy or start fails in the Tempest Dashboard Updater window, the updater puts the old files back and shows the reason. It also puts the old files back when the new version starts but stops before it shows its first screen or stops soon after. The next start shows the error note in Settings.
-->
If the copy or start fails in the Tempest Dashboard Installer window, the installer puts the old files back and shows the reason. It also puts the old files back when the new version starts but stops before it shows its first screen or stops soon after. The next start shows the error note in Settings.

If a check fails (no internet, or GitHub cannot be reached), no banner shows. The **Updates** section in Settings shows the reason under the status line.

## Settings status

The **Updates** section in Settings shows:

<!-- FB Changed (20261223): the Settings status list no longer lists Install update in the section; the update dialog has the Yes button. The old list is kept, commented, for history.
- The current version and the build commit id.
- The last check result, or the newer version when one is ready.
- **Check for updates**, **View update** and **Install update**.
- The last install error or the Android installer message.
-->
<!-- FB Changed (20261223): corrected the Settings status list; the current app still has Install update in Settings. The old line is kept, commented, for history. -->
<!-- - **Check for updates** and **View update**. -->
- **Check for updates**, **View update** and **Install update**.
- The last install error or the Android installer message.
