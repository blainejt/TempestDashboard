---
layout: default
title: Install
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Install

<!-- FB Changed (20261219): Changed the Releases link from /releases/latest to /releases. The latest release page holds only the latest app release; the Raspberry Pi OS images are in a pre-release, and the releases list shows pre-releases too. -->
<!-- Old line, commented out:
The apps are on the [GitHub Releases page](https://github.com/blainejt/TempestDashboard/releases/latest). Each release has one file for each platform. **No installer is required.**
-->
The apps are on the [GitHub Releases page](https://github.com/blainejt/TempestDashboard/releases). Each app release has one file for each platform. **No installer is required.**

<!-- FB Changed (20261219): Added a block that points to the ready-made Raspberry Pi OS images. The images are in a pre-release, so they are not on the /releases/latest page. This block links the filtered Releases list, the current image release, the Raspberry Pi Imager page and the Raspberry Pi image guide so the images are easy to find from this page. -->
**Raspberry Pi OS images with both apps preinstalled:** see the [Raspberry Pi OS 64-bit SD images](https://github.com/blainejt/TempestDashboard/releases?q=pi-image-release) on the Releases page (current release: [2026-12-18](https://github.com/blainejt/TempestDashboard/releases/tag/pi-image-release-2026-12-18)).
The images hold Tempest Dashboard and WeatherFlow PiConsole for a 64-bit Raspberry Pi.
Write an image to an SD card, USB drive, SSD or Compute Module eMMC with [Raspberry Pi Imager](https://www.raspberrypi.com/software/).
Full steps, supported models and the installer script for an existing system: [Raspberry Pi image guide](https://github.com/blainejt/TempestDashboard/blob/main/image/README.md).

| Platform | File | Runs on |
| --- | --- | --- |
| Windows | `tempest-dashboard-0.0.4-windows-x64.zip` | Windows 10 or 11, 64-bit |
| Linux PC | `tempest-dashboard-0.0.4-linux-x64.tar.gz` | Ubuntu 22.04 LTS to 24.04 LTS or Debian 12 to 13, 64-bit |
| Raspberry Pi | `tempest-dashboard-0.0.4-linux-arm64.tar.gz` | 64-bit Raspberry Pi OS Bookworm or newer (arm64) |
| Android | `tempest-dashboard-0.0.4-android.apk` | Android 7.0 (API level 24) or newer |

The release file names hold the version number. A newer release has its own version in the file names.

## Windows

1. Download `tempest-dashboard-0.0.4-windows-x64.zip`.
2. Unpack the zip. Keep the whole folder together. It holds `tempest_dashboard.exe`, the `.dll` files and the `data` folder.
3. Run `tempest_dashboard.exe`.
4. Windows may show a "Windows protected your PC" warning because the app has no publisher signature. Press **More info**, then **Run anyway**.

The zip already holds the Microsoft Visual C++ runtime DLLs next to the app, so it also runs on a PC without the Visual C++ Redistributable.

## Linux PC

1. Download `tempest-dashboard-0.0.4-linux-x64.tar.gz`.
2. Install the system libraries (Ubuntu and Debian):

   ```sh
   sudo apt-get install libgtk-3-0 libblkid1 liblzma5
   ```

3. Unpack the file and start the app:

   ```sh
   tar -xzf tempest-dashboard-0.0.4-linux-x64.tar.gz
   cd tempest-dashboard-0.0.4-linux-x64
   ./tempest_dashboard
   ```

4. Keep the whole folder together. The `lib` and `data` folders must stay next to `tempest_dashboard`.

## Raspberry Pi

<!-- FB Changed (20261219): Added a pointer to the ready-made image and installer script at the start of the Raspberry Pi section. The steps below stay for the standalone Tempest Dashboard file. -->
To install both apps at once, use the ready-made image or the installer script (see the [Raspberry Pi image guide](https://github.com/blainejt/TempestDashboard/blob/main/image/README.md)). The steps below install Tempest Dashboard alone.

Use 64-bit Raspberry Pi OS Bookworm or newer (arm64). Older releases, such as Bullseye, and the 32-bit Raspberry Pi OS cannot run this app.

1. Download `tempest-dashboard-0.0.4-linux-arm64.tar.gz`.
2. Install the system libraries and start the app the same way as on Linux:

   ```sh
   sudo apt-get install libgtk-3-0 libblkid1 liblzma5
   tar -xzf tempest-dashboard-0.0.4-linux-arm64.tar.gz
   cd tempest-dashboard-0.0.4-linux-arm64
   ./tempest_dashboard
   ```

## Android

1. Download `tempest-dashboard-0.0.4-android.apk` on the phone, or copy the file to the phone.
2. Open the file. If Android asks, allow this app or browser to install apps.
3. Open **Tempest Dashboard**.

The APK is for direct install. It is not on Google Play. Release APKs use one fixed project signing key when the release workflow has the Android signing secrets. Without those secrets, the APK uses the Android debug key. Android can install an update over an older app only when both APKs use the same key. The 0.0.3 APK used a per-build debug key, so remove 0.0.3 once and install 0.0.4 fresh. Later updates install over the app.

After the app starts, continue with [First-time setup](First-time-setup.html). The app needs internet access on every platform.
