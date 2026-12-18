# Raspberry Pi SD images for Tempest Dashboard and WeatherFlow PiConsole

These ready-to-flash SD card images hold Raspberry Pi OS 64-bit Desktop with
two weather consoles preinstalled:

- **Tempest Dashboard 0.0.4** - the Flutter dashboard from this project.
- **WeatherFlow PiConsole** - the Python console from
  [peted-davis/WeatherFlow_PiConsole](https://github.com/peted-davis/WeatherFlow_PiConsole).

The images are on the
[Releases page](https://github.com/blainejt/TempestDashboard/releases). Look for
the release whose tag starts with `pi-image-release-`. It is marked as a
pre-release, so the Tempest Dashboard update check does not offer it.

## Files

Each release has two compressed images and a `SHA256SUMS.txt` file:

| File | Base system | Use it when |
| --- | --- | --- |
| `tempest-console-trixie-arm64.img.xz` | Raspberry Pi OS 64-bit Trixie Desktop (current) | First choice for a 64-bit Pi. Gets security updates. |
| `tempest-console-bookworm-arm64.img.xz` | Raspberry Pi OS 64-bit Bookworm Desktop (Legacy) | Trixie has a problem with your Pi or your hardware. |

If an image file is over 2 GB, the release holds it in parts named
`.part-aa`, `.part-ab` and so on. Join the parts first:

```sh
cat tempest-console-trixie-arm64.img.xz.part-* > tempest-console-trixie-arm64.img.xz
```

Then check the file against `SHA256SUMS.txt`:

```sh
sha256sum -c SHA256SUMS.txt
```

On Windows, run the `cat` command in Git Bash or WSL. 7-Zip can unpack the
finished `.img.xz` file if you want a plain `.img` file for another tool.

## What the image holds

- Raspberry Pi OS 64-bit Desktop, built with the official Raspberry Pi
  [pi-gen](https://github.com/RPi-Distro/pi-gen) tool.
- Tempest Dashboard 0.0.4, arm64 release, installed in
  `/home/pi/tempest-dashboard`.
- WeatherFlow PiConsole, installed with its official installer in
  `/home/pi/wfpiconsole`.
- Desktop icons for both apps, a text file `START-HERE.txt` on the desktop, and
  the commands `wfpiconsole` and `tempest-dashboard-autostart`.
- Both apps are set to not start at login. You can turn on autostart for one
  of them.

The image holds no WeatherFlow tokens, CheckWX keys, station IDs or Wi-Fi
passwords. You enter your own data on the Pi.

## Requirements

- A 64-bit Raspberry Pi: **Pi 3 Model B, Pi 3 Model B+, Pi 4 or Pi 5**.
  Pi 4 or Pi 5 gives the best graphics. Pi 3 works, but the screen can be slow.
  Pi Zero, Pi Zero W, Pi 2 and 32-bit-only systems do not work with these
  images. PiConsole does not support Pi Zero or Pi Zero W.
- A spare microSD card of **16 GB or more**. Flashing erases the card.
- A screen: the official Raspberry Pi 7-inch touchscreen or an HDMI screen.
  PiConsole does not work with SPI screens that attach only to the GPIO pins.
- Internet access on the Pi, for the weather data and app setup.
- A WeatherFlow Tempest station and a WeatherFlow personal access token. A
  free CheckWX API key is also needed for PiConsole. A free OpenAQ key is
  optional for the Tempest Dashboard air quality tile.

Keep your working PiConsole SD card. Flash this image to a different card.

## Flash the image

1. Install [Raspberry Pi Imager](https://www.raspberrypi.com/software/).
2. Press **Choose OS**, scroll down and pick **Use custom**. Pick the
   `.img.xz` file. Imager can write `.img.xz` files directly.
3. Press **Choose storage** and pick the spare SD card.
4. Press **Write** and wait for the check to finish.

Raspberry Pi Imager 2.x does not offer its customisation page for local
custom images. That is normal. The Raspberry Pi OS first-boot wizard sets up
the user, the network and the locale on the Pi screen instead.

## First boot

1. Put the SD card in the Pi, connect the screen, and power on.
2. Follow the setup wizard. It asks for your country, language, time zone,
   user name, password and Wi-Fi network. Pick any user name you like and set
   your own password.
3. The desktop opens with two icons: **Tempest Dashboard** and
   **WeatherFlow PiConsole**, and the file **START-HERE.txt**.

The wizard renames the `pi` account and moves its home folder. A small helper
service runs at every boot and keeps `/home/pi` linked to your real home
folder, so the preinstalled apps keep working with any user name. Do not
delete the `/home/pi` link.

## Set up Tempest Dashboard

1. Double-click **Tempest Dashboard**.
2. Make a WeatherFlow token at
   [tempestwx.com/settings/tokens](https://tempestwx.com/settings/tokens).
3. Press the gear icon in the app. Enter your station number and the token.
   Press **Save and close**.
4. Optional: enter a free OpenAQ key for the Air quality tile.

More help: [the user guide](https://tempestdashboard.thenerdgroup.net/) and the
project [README](../README.md).

## Set up WeatherFlow PiConsole

1. Double-click **WeatherFlow PiConsole**. A terminal opens and starts the
   console. The first start runs the setup questions.
2. Have these ready:
   - WeatherFlow personal access token:
     [tempestwx.com/settings/tokens](https://tempestwx.com/settings/tokens)
   - CheckWX API key (free account):
     [checkwxapi.com/auth/signup](https://www.checkwxapi.com/auth/signup)
   - Station ID and device IDs: in the Tempest app, open **Settings**,
     **Stations**, your station, then **Status**.
3. Answer the questions. The console starts in full screen. Later starts do
   not ask again.

More help: the
[PiConsole README](https://github.com/peted-davis/WeatherFlow_PiConsole).

Both consoles want the full screen. Open one at a time, and close one before
you open the other.

## Autostart (optional)

Autostart is off for both apps. To start one app when the desktop logs in,
open a terminal and run one of these commands:

```sh
wfpiconsole autostart-enable        # WeatherFlow PiConsole
tempest-dashboard-autostart on      # Tempest Dashboard
```

To turn autostart off again:

```sh
wfpiconsole autostart-disable
tempest-dashboard-autostart off
```

Do not turn on autostart for both apps at once. For PiConsole, you can stop a
running console with `wfpiconsole stop`.

## Updates

- **Tempest Dashboard:** open **Settings**, **Updates**, then **Check for
  updates**. The app downloads, checks and installs the arm64 release itself.
- **WeatherFlow PiConsole:** run `wfpiconsole stop`, then
  `wfpiconsole update`, then start it again.
- **Raspberry Pi OS:** run `sudo apt update && sudo apt full-upgrade`.

## Where things are

| Item | Path |
| --- | --- |
| Tempest Dashboard program | `/home/pi/tempest-dashboard/tempest_dashboard` |
| Tempest Dashboard settings and logs | Its config folder under `~/.local/share/` (shown in Settings as **Config folder**) |
| PiConsole program and settings | `/home/pi/wfpiconsole` (`wfpiconsole.ini` holds the settings) |
| PiConsole log | `/home/pi/wfpiconsole/wfpiconsole.log` (after a start) |
| First-boot guide on the desktop | `/home/pi/Desktop/START-HERE.txt` |

## Other commands

- Change your password: `passwd`
- Enable SSH or change display options: `sudo raspi-config`
- Switch between Wayland and X11 if an app has a display problem:
  `sudo raspi-config` then **6 Advanced Options**, **A7 Wayland**. Pick **W1
  X11** to try X11, then reboot.

## Build and release

The build files are in [pi-gen/](pi-gen). The GitHub Actions workflow
[.github/workflows/sd-image.yml](../.github/workflows/sd-image.yml) builds both
images on a free arm64 GitHub runner with `pi-gen` pinned to the official tags
`2026-12-18-raspios-trixie-arm64` and `2026-12-18-raspios-bookworm-arm64`. It
unpacks each built image, mounts its root file system and checks it with
[verify-rootfs.sh](verify-rootfs.sh) before it publishes a release.

- A tag that starts with `pi-image-test-` builds and checks both images and
  keeps them as workflow files only.
- A tag that starts with `pi-image-release-` also publishes both images, their
  checksums and release notes on a new pre-release.

The stage [pi-gen/stage-console](pi-gen/stage-console) installs the apps. It
runs the official PiConsole installer as the build user `pi` with temporary
stand-ins for the dialog tools and for `systemctl`, because the installer runs
in a chroot with no running systemd. The stand-ins are removed before the
image is finished.

## Licences

- Tempest Dashboard: GNU GPL v3.0. Source:
  [blainejt/TempestDashboard](https://github.com/blainejt/TempestDashboard).
- WeatherFlow PiConsole: GNU GPL v3.0. Source:
  [peted-davis/WeatherFlow_PiConsole](https://github.com/peted-davis/WeatherFlow_PiConsole).
  Its graphical elements credit Weather34 (CC BY-NC-ND 4.0). This image is for
  non-commercial use.
- Raspberry Pi OS and its components keep their own licences. See the
  Raspberry Pi OS documentation and the files in `/usr/share/doc` on the Pi.
