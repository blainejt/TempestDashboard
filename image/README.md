# Raspberry Pi images and installer for Tempest Dashboard and WeatherFlow PiConsole

This guide covers two ways to put two weather consoles on a 64-bit Raspberry
Pi:

<!-- FB Changed (20261220): the image guide is for Tempest Dashboard 0.0.5 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image guide is for Tempest Dashboard 0.5.0 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image guide is for Tempest Dashboard 0.5.1 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image guide is for Tempest Dashboard 0.6.0 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image guide is for Tempest Dashboard 0.6.1 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261223): the image guide is for Tempest Dashboard 0.6.2 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.0.4** - the Flutter dashboard from this project. -->
<!-- - **Tempest Dashboard 0.0.5** - the Flutter dashboard from this project. -->
<!-- - **Tempest Dashboard 0.5.0** - the Flutter dashboard from this project. -->
<!-- - **Tempest Dashboard 0.5.1** - the Flutter dashboard from this project. -->
<!-- - **Tempest Dashboard 0.6.0** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261223): the image guide is for Tempest Dashboard 0.6.2 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.1** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261223): the image guide is for Tempest Dashboard 0.6.3 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.2** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261224): the image guide is for Tempest Dashboard 0.6.4 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.3** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261224): the image guide is for Tempest Dashboard 0.6.5 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.4** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261224): the image guide is for Tempest Dashboard 0.6.6 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.5** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261224): the image guide is for Tempest Dashboard 0.6.7 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.6** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261225): the image guide is for Tempest Dashboard 0.7.0 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.6.7** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261225): the image guide is for Tempest Dashboard 0.7.1 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.7.0** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261225): the image guide is for Tempest Dashboard 0.7.2 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.7.1** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261225): the image guide is for Tempest Dashboard 0.7.3 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.7.2** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261225): the image guide is for Tempest Dashboard 0.7.4 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.7.3** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261227): the image guide is for Tempest Dashboard 0.8.1 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.7.4** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261227): the image guide is for Tempest Dashboard 0.8.2 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.1** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261228): the image guide is for Tempest Dashboard 0.8.3 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.2** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261229): the image guide is for Tempest Dashboard 0.8.4 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.3** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261229): the image guide is for Tempest Dashboard 0.8.5 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.4** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261230): the image guide is for Tempest Dashboard 0.8.6 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.5** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261230): the image guide is for Tempest Dashboard 0.8.7 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.6** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261231): the image guide is for Tempest Dashboard 0.8.8 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.7** - the Flutter dashboard from this project. -->
<!-- FB Changed (20261231): the image guide is for Tempest Dashboard 0.8.9 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.8** - the Flutter dashboard from this project. -->
<!-- FB Changed (20270101): the image guide is for Tempest Dashboard 0.8.10 now. The old line is kept, commented, for history. -->
<!-- - **Tempest Dashboard 0.8.9** - the Flutter dashboard from this project. -->
- **Tempest Dashboard 0.8.10** - the Flutter dashboard from this project.
- **WeatherFlow PiConsole** - the Python console from
  [peted-davis/WeatherFlow_PiConsole](https://github.com/peted-davis/WeatherFlow_PiConsole).

Pick one way:

- **Ready-made disk image:** Raspberry Pi OS 64-bit Desktop with both apps
  preinstalled. Write it to an SD card, a USB drive, an SSD or the eMMC of a
  Compute Module. No install commands are needed.
- **Installer script:** add both apps to an existing 64-bit Raspberry Pi OS
  Desktop system (Bookworm or Trixie). It keeps your files and works on any
  boot storage, including eMMC.

**64-bit only:** Tempest Dashboard needs a 64-bit system. Flutter, the toolkit
that builds the app, supports Linux desktop only on 64-bit ARM and 64-bit
x86 computers. See the
[Flutter supported platforms list](https://docs.flutter.dev/reference/supported-platforms).
A 32-bit Raspberry Pi OS system cannot run Tempest Dashboard. On the Pi, run
`uname -m`: `aarch64` means 64-bit; `armv7l` means 32-bit. See
[If your Pi is 32-bit](#if-your-pi-is-32-bit) for the next steps.

The ready-made images are on the
[Releases page](https://github.com/blainejt/TempestDashboard/releases). Look for
the release whose tag starts with `pi-image-release-`. It is marked as a
pre-release, so the Tempest Dashboard update check does not offer it.

## If your Pi is 32-bit

Run `uname -m` on the Pi. `aarch64` means 64-bit. `armv7l` means 32-bit.
Tempest Dashboard cannot run on a 32-bit system. There is no 32-bit build,
because Flutter supports Linux desktop only on 64-bit ARM and 64-bit x86
computers.

<!-- FB Changed (20261219): Added a pointer to the new "Check the Pi model before flashing" section. A 32-bit OS does not show the board model, so the hardware may still run 64-bit. -->
To find the board model, see
[Check the Pi model before flashing](#check-the-pi-model-before-flashing).

- **The hardware can run 64-bit:** Raspberry Pi 3, 4, 5, CM3, CM3+, CM4,
  CM4S and CM5 have 64-bit processors. Install 64-bit Raspberry Pi OS on the
  storage, then use the installer script or write the disk image. The disk
  image needs 16 GB or more of storage. This erases the current system and
  files. On eMMC, use
  [Write the image without an SD card](#write-the-image-without-an-sd-card).
- **The hardware is 32-bit only:** Pi 1, Pi Zero, Pi Zero W and CM1 cannot run
  Tempest Dashboard. Use the Android, Windows or Linux PC app instead.
- **WeatherFlow PiConsole alone:** the official PiConsole README lists 32-bit
  Bookworm and 64-bit Bookworm or Trixie. It does not list Bullseye or 32-bit
  Trixie. It has its own installer:
  [peted-davis/WeatherFlow_PiConsole](https://github.com/peted-davis/WeatherFlow_PiConsole).

## Files

Each release has two compressed images and a `SHA256SUMS.txt` file:

| File | Base system | Use it when |
| --- | --- | --- |
| `tempest-console-trixie-arm64.img.xz` | Raspberry Pi OS 64-bit Trixie Desktop (current) | First choice for a 64-bit Pi. Gets security updates. |
| `tempest-console-bookworm-arm64.img.xz` | Raspberry Pi OS 64-bit Bookworm Desktop (Legacy) | Trixie has a problem with your Pi or your hardware. |

<!-- FB Changed (20261226): split runs with -d -a 2, so the part names are
.part-00, .part-01 and so on. The old lines are kept, commented, for history.
If an image file is over 2 GB, the release holds it in parts named
`.part-aa`, `.part-ab` and so on. Join the parts first:
-->
If an image file is over 2 GB, the release holds it in parts named
`.part-00`, `.part-01` and so on. Join the parts first:

```sh
cat tempest-console-trixie-arm64.img.xz.part-* > tempest-console-trixie-arm64.img.xz
```

Then check the file against `SHA256SUMS.txt`:

```sh
sha256sum -c SHA256SUMS.txt
```

On Windows, run the `cat` command in Git Bash or WSL. 7-Zip can unpack the
finished `.img.xz` file if you want a plain `.img` file for another tool.

<!-- FB Changed (20261219): Added a Windows PowerShell command to check the SHA-256 value of the downloaded image, so the checksum step also works without Git Bash or WSL. The command is from the Microsoft Learn Get-FileHash documentation. -->
On Windows without Git Bash or WSL, get the SHA-256 value in PowerShell:

```powershell
Get-FileHash .\tempest-console-trixie-arm64.img.xz -Algorithm SHA256
```

Compare the `Hash` value with the value for that file in `SHA256SUMS.txt`.

## Install on your current Pi (no SD card, no reflash)

Use the installer script when your Pi already runs Raspberry Pi OS 64-bit
Desktop (Bookworm or Trixie) and you want to keep your system and files. It
works on any boot storage: SD card, eMMC, SSD or USB drive.

1. Open a terminal on the Pi.
2. Download the script and run it:
   ```sh
   curl -fsSL -o install-pi-apps.sh https://raw.githubusercontent.com/blainejt/TempestDashboard/main/image/install-pi-apps.sh
   bash install-pi-apps.sh
   ```
<!-- FB Changed (20261220): the installer downloads Tempest Dashboard 0.0.5 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the installer downloads Tempest Dashboard 0.5.0 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the installer downloads Tempest Dashboard 0.5.1 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the installer downloads Tempest Dashboard 0.6.0 now. The old line is kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.0.4 and checks its SHA-256 value. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.0.5 and checks its SHA-256 value. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.5.0 and checks its SHA-256 value. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.5.1 and checks its SHA-256 value. -->
<!-- FB Changed (20261222): the installer guide is for Tempest Dashboard 0.6.1 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.0 and checks its SHA-256 value. -->
<!-- FB Changed (20261223): the installer guide is for Tempest Dashboard 0.6.2 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.1 and checks its SHA-256 value. -->
<!-- FB Changed (20261223): the installer guide is for Tempest Dashboard 0.6.3 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.2 and checks its SHA-256 value. -->
<!-- FB Changed (20261224): the installer guide is for Tempest Dashboard 0.6.4 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.3 and checks its SHA-256 value. -->
<!-- FB Changed (20261224): the installer guide is for Tempest Dashboard 0.6.5 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.4 and checks its SHA-256 value. -->
<!-- FB Changed (20261224): the installer guide is for Tempest Dashboard 0.6.6 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.5 and checks its SHA-256 value. -->
<!-- FB Changed (20261224): the installer guide is for Tempest Dashboard 0.6.7 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.6 and checks its SHA-256 value. -->
<!-- FB Changed (20261225): the installer guide is for Tempest Dashboard 0.7.0 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.6.7 and checks its SHA-256 value. -->
<!-- FB Changed (20261225): the installer guide is for Tempest Dashboard 0.7.1 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.7.0 and checks its SHA-256 value. -->
<!-- FB Changed (20261225): the installer guide is for Tempest Dashboard 0.7.2 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.7.1 and checks its SHA-256 value. -->
<!-- FB Changed (20261225): the installer guide is for Tempest Dashboard 0.7.3 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.7.2 and checks its SHA-256 value. -->
<!-- FB Changed (20261225): the installer guide is for Tempest Dashboard 0.7.4 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.7.3 and checks its SHA-256 value. -->
<!-- FB Changed (20261227): the installer guide is for Tempest Dashboard 0.8.1 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.7.4 and checks its SHA-256 value. -->
<!-- FB Changed (20261227): the installer guide is for Tempest Dashboard 0.8.2 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.1 and checks its SHA-256 value. -->
<!-- FB Changed (20261228): the installer guide is for Tempest Dashboard 0.8.3 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.2 and checks its SHA-256 value. -->
<!-- FB Changed (20261229): the installer guide is for Tempest Dashboard 0.8.4 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.3 and checks its SHA-256 value. -->
<!-- FB Changed (20261229): the installer guide is for Tempest Dashboard 0.8.5 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.4 and checks its SHA-256 value. -->
<!-- FB Changed (20261230): the installer guide is for Tempest Dashboard 0.8.6 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.5 and checks its SHA-256 value. -->
<!-- FB Changed (20261230): the installer guide is for Tempest Dashboard 0.8.7 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.6 and checks its SHA-256 value. -->
<!-- FB Changed (20261231): the installer guide is for Tempest Dashboard 0.8.8 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.7 and checks its SHA-256 value. -->
<!-- FB Changed (20261231): the installer guide is for Tempest Dashboard 0.8.9 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.8 and checks its SHA-256 value. -->
<!-- FB Changed (20270101): the installer guide is for Tempest Dashboard 0.8.10 now. The old lines are kept, commented, for history. -->
<!-- 3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.9 and checks its SHA-256 value. -->
3. Enter your sudo password when the script asks. It installs system packages,
   downloads Tempest Dashboard 0.8.10 and checks its SHA-256 value.
4. Answer the questions from the official WeatherFlow PiConsole installer in
   the terminal. The script downloads the installer from its v26.4.2 tag and
   runs it as your normal user.
<!-- FB Changed (20261220): the installer now also adds two Tempest autostart desktop icons. The old line is kept, commented, for history. -->
<!-- 5. Desktop icons and menu entries for both apps are added. Autostart stays off. -->
5. Desktop icons and menu entries for both apps are added. Two more desktop
   icons, **Tempest Autostart On** and **Tempest Autostart Off**, turn Tempest
   Dashboard autostart on or off. Autostart stays off.

The script stops before it changes anything when the system is 32-bit or is
not Raspberry Pi OS Bookworm or Trixie. If one app is already installed, the
script keeps it and finishes the rest.

## Write the image without an SD card

The image files are normal disk images. Write one to any storage that the Pi
can boot from. Writing erases all data on that storage.

<!-- FB Changed (20261219): Added the Raspberry Pi Imager link to this section. The section mentions Imager but did not link to its download page. -->
Install [Raspberry Pi Imager](https://www.raspberrypi.com/software/) on the
computer that writes the storage.

- **USB drive or SSD:** connect the drive to your computer, start Raspberry Pi
  Imager, press **Choose OS**, then **Use custom**, pick the `.img.xz` file.
  Press **Choose storage**, pick the drive, then **Write**. Raspberry Pi 4 and
  Raspberry Pi 5 can boot from USB. A Pi 3 may need USB boot turned on first;
  see the official
  [USB mass storage boot guide](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#usb-mass-storage-boot).
- **Built-in eMMC of a Compute Module:** write the image from another computer
  over USB. These steps come from the official
  [Compute Module flashing guide](https://www.raspberrypi.com/documentation/computers/compute-module.html#flash-compute-module-emmc).
  1. Connect the Compute Module to its IO board.
  2. Put the IO board in USB boot mode:
     - Compute Module 4 IO Board and Compute Module 5 IO Board: fit the
       `nRPI_BOOT` jumper on J2 (disable eMMC boot), then connect the USB slave
       port (J11) to the other computer with a micro USB cable (CM4IO) or a
       USB-C cable (CM5IO).
     - Compute Module IO Board (versions 1 and 3): set J4 (USB slave boot
       enable) to 1-2, then connect the micro USB slave port (J15) to the
       other computer.
  3. On the other computer, install Raspberry Pi Imager. Open **Debug
     Options** (Ctrl+Alt+S on Windows or Linux, Cmd+Option+S on macOS). Under
     **Advanced Features**, turn on **Enable Rpiboot/Fastboot Support**, then
     press **Apply**.
  4. Start Imager. Press **Choose OS**, then **Use custom**, pick the
     `.img.xz` file. Press **Choose storage** and pick the Compute Module.
     Press **Write**.
  5. Turn off the IO board. On CM4IO and CM5IO, remove the `nRPI_BOOT`
     jumper from J2. On the older Compute Module IO Board, set J4 to 2-3 (USB
     boot disabled). Disconnect the USB slave cable, then power the IO board
     from its normal supply. The Compute Module boots from the new eMMC image.

The 64-bit image runs on 64-bit Compute Module hardware (CM3+, CM4, CM4S or
CM5). Use eMMC of 16 GB or more. CM1 has a 32-bit processor and a 4 GB eMMC,
so it does not work. These Compute Module steps are not tested with these
images. WeatherFlow PiConsole shows an "unsupported Raspberry Pi detected"
warning on a Compute Module when it installs.

## What the image holds

- Raspberry Pi OS 64-bit Desktop, built with the official Raspberry Pi
  [pi-gen](https://github.com/RPi-Distro/pi-gen) tool.
<!-- FB Changed (20261220): the image holds Tempest Dashboard 0.0.5 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image holds Tempest Dashboard 0.5.0 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image holds Tempest Dashboard 0.5.1 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image holds Tempest Dashboard 0.6.0 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261222): the image holds Tempest Dashboard 0.6.1 now. The old line is kept, commented, for history. -->
<!-- FB Changed (20261223): the image holds Tempest Dashboard 0.6.2 now. The old line is kept, commented, for history. -->
<!-- - Tempest Dashboard 0.0.4, arm64 release, installed in -->
<!-- - Tempest Dashboard 0.0.5, arm64 release, installed in -->
<!-- - Tempest Dashboard 0.5.0, arm64 release, installed in -->
<!-- - Tempest Dashboard 0.5.1, arm64 release, installed in -->
<!-- - Tempest Dashboard 0.6.0, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261223): the image holds Tempest Dashboard 0.6.2 now. The old line is kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.1, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261223): the image holds Tempest Dashboard 0.6.3 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.2, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261224): the image holds Tempest Dashboard 0.6.4 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.3, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261224): the image holds Tempest Dashboard 0.6.5 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.4, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261224): the image holds Tempest Dashboard 0.6.6 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.5, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261224): the image holds Tempest Dashboard 0.6.7 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.6, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261225): the image holds Tempest Dashboard 0.7.0 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.6.7, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261225): the image holds Tempest Dashboard 0.7.1 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.7.0, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261225): the image holds Tempest Dashboard 0.7.2 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.7.1, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261225): the image holds Tempest Dashboard 0.7.3 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.7.2, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261225): the image holds Tempest Dashboard 0.7.4 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.7.3, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261227): the image holds Tempest Dashboard 0.8.1 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.7.4, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261227): the image holds Tempest Dashboard 0.8.2 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.1, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261228): the image holds Tempest Dashboard 0.8.3 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.2, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261229): the image holds Tempest Dashboard 0.8.4 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.3, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261229): the image holds Tempest Dashboard 0.8.5 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.4, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261230): the image holds Tempest Dashboard 0.8.6 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.5, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261230): the image holds Tempest Dashboard 0.8.7 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.6, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261231): the image holds Tempest Dashboard 0.8.8 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.7, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20261231): the image holds Tempest Dashboard 0.8.9 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.8, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
<!-- FB Changed (20270101): the image holds Tempest Dashboard 0.8.10 now. The old lines are kept, commented, for history. -->
<!-- - Tempest Dashboard 0.8.9, arm64 release, installed in
  `/home/pi/tempest-dashboard`. -->
- Tempest Dashboard 0.8.10, arm64 release, installed in
  `/home/pi/tempest-dashboard`.
- WeatherFlow PiConsole, installed with its official installer in
  `/home/pi/wfpiconsole`.
- Desktop icons for both apps, a text file `START-HERE.txt` on the desktop, and
  the commands `wfpiconsole` and `tempest-dashboard-autostart`.
- Both apps are set to not start at login. You can turn on autostart for one
  of them.
<!-- FB Changed (20261220): Tempest Dashboard now starts in a normal window by default and has a full screen button in the top bar. The old lines are kept, commented, for history. -->
<!-- FB Changed (20261220): the desktop icons start the apps without an execute confirmation, and Tempest Dashboard starts full screen. -->
<!-- - The desktop icons start both apps without an "execute file" prompt. Tempest
  Dashboard starts full screen and covers the desktop panel. -->
- The desktop icons start both apps without an "execute file" prompt. Tempest
  Dashboard starts in a normal window and has a full screen button in the top
  bar. The **Start full screen** switch in Settings > Look and layout saves the
  start mode.
<!-- FB Changed (20261220): list the two Tempest autostart desktop icons. -->
- Two more desktop icons, **Tempest Autostart On** and **Tempest Autostart
  Off**, set or clear Tempest Dashboard autostart with a double-click.

The image holds no WeatherFlow tokens, CheckWX keys, station IDs or Wi-Fi
passwords. You enter your own data on the Pi.

## Requirements

- A 64-bit Raspberry Pi: **Pi 3 Model B, Pi 3 Model B+, Pi 4 or Pi 5**.
  Pi 4 or Pi 5 gives the best graphics. Pi 3 works, but the screen can be slow.
  Pi Zero, Pi Zero W, Pi 2, CM1 and 32-bit systems do not work with the disk
  image. Tempest Dashboard cannot run on 32-bit Raspberry Pi OS at all.
  PiConsole does not support Pi Zero or Pi Zero W. The current PiConsole
  release supports 32-bit Bookworm and 64-bit Bookworm or Trixie; it does not
  list Bullseye or 32-bit Trixie.
- **Compute Modules:** 64-bit Compute Modules (CM3+, CM4, CM4S or CM5) can
  run these builds, but they are not tested. WeatherFlow PiConsole's official
  support list covers Pi 3, Pi 4 and Pi 5 only. Its installer shows an
  "unsupported Raspberry Pi detected" warning on a Compute Module, then
  continues.
- For the disk image: storage of **16 GB or more** (microSD card, USB drive,
  SSD or Compute Module eMMC). Writing the image erases that storage.
- For the installer script: an existing 64-bit Raspberry Pi OS Bookworm or
  Trixie Desktop system and sudo rights.
- A screen: the official Raspberry Pi 7-inch touchscreen or an HDMI screen.
  PiConsole does not work with SPI screens that attach only to the GPIO pins.
- Internet access on the Pi, for the weather data and app setup.
- A WeatherFlow Tempest station and a WeatherFlow personal access token. A
  free CheckWX API key is also needed for PiConsole. A free OpenAQ key is
  optional for the Tempest Dashboard air quality tile.

Keep your working system. Use the installer script on it, or write the disk
image to different storage.

<!-- FB Changed (20261219): Added the "Check the Pi model before flashing" section. A 32-bit OS does not prove the hardware cannot run the 64-bit image. The model command is from the official Raspberry Pi hardware documentation. The section points to Requirements for the supported model list. -->
## Check the Pi model before flashing

A 32-bit Raspberry Pi OS does not prove that the Pi cannot run the 64-bit
image. A Pi 3, 4 or 5 can run a 32-bit OS now and still boot the 64-bit image.

Before you flash, find the Pi model. Open a terminal on the Pi and run:

```sh
cat /sys/firmware/devicetree/base/model
```

The output shows the model name, for example
`Raspberry Pi 4 Model B Rev 1.5`. Compare it with the supported models in
[Requirements](#requirements). Pi 1, Pi 2, Pi Zero, Pi Zero W and CM1 are
not supported by this image. This command is from the official Raspberry Pi
documentation:
[Check Raspberry Pi model and CPU across distributions](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#check-raspberry-pi-model-and-cpu-across-distributions).

## Flash the image

<!-- FB Changed (20261219): Added a start paragraph before the flash steps. It tells the reader to download the image from the Releases page and says that writing erases the storage. -->
Download the `.img.xz` file from the
[Releases page](https://github.com/blainejt/TempestDashboard/releases) first
(see [Files](#files)). Writing erases all data on the storage.

1. Install [Raspberry Pi Imager](https://www.raspberrypi.com/software/).
2. Press **Choose OS**, scroll down and pick **Use custom**. Pick the
   `.img.xz` file. Imager can write `.img.xz` files directly.
3. Press **Choose storage** and pick the spare SD card, USB drive or SSD. For
   a Compute Module eMMC, read
   [Write the image without an SD card](#write-the-image-without-an-sd-card)
   first.
4. Press **Write** and wait for the check to finish.

Raspberry Pi Imager 2.x does not offer its customisation page for local
custom images. That is normal. The Raspberry Pi OS first-boot wizard sets up
the user, the network and the locale on the Pi screen instead.

## First boot

1. Put the storage in the Pi (or use the eMMC), connect the screen, and power
   on.
2. Follow the setup wizard. It asks for your country, language, time zone,
   user name, password and Wi-Fi network. Pick any user name you like and set
   your own password.
<!-- FB Changed (20261220): list the two Tempest autostart desktop icons too. The old line is kept, commented, for history. -->
<!-- 3. The desktop opens with two icons: **Tempest Dashboard** and
   **WeatherFlow PiConsole**, and the file **START-HERE.txt**. -->
3. The desktop opens with four icons: **Tempest Dashboard**,
   **WeatherFlow PiConsole**, **Tempest Autostart On** and **Tempest Autostart
   Off**, and the file **START-HERE.txt**.

The wizard renames the `pi` account and moves its home folder. A small helper
service runs at every boot and keeps `/home/pi` linked to your real home
folder, so the preinstalled apps keep working with any user name. Do not
delete the `/home/pi` link.

## Set up Tempest Dashboard

<!-- FB Changed (20261220): Tempest Dashboard now opens in a normal window by default; use the top bar button for full screen. The old block is kept, commented, for history. -->
<!-- FB Changed (20261220): Tempest Dashboard starts full screen and the desktop icons do not ask for confirmation. The old line is kept, commented, for history. -->
<!-- 1. Double-click **Tempest Dashboard**. -->
<!-- 1. Double-click **Tempest Dashboard**. It opens full screen. The desktop does
   not ask for confirmation. -->
<!-- FB Changed (20261230): Exit at the bottom of the top bar menu closes the app, and a normal Pi window can be resized and maximized. The old lines are kept, commented, for history.
1. Double-click **Tempest Dashboard**. It opens in a normal window. The desktop
   does not ask for confirmation. Press the full screen button in the top bar
   to fill the screen, or press it again to return to a window.
-->
<!-- FB Changed (20261230): the menu Maximize window item maximizes a normal Pi window, and Exit closes the app. The old lines are kept, commented, for history.
1. Double-click **Tempest Dashboard**. It opens in a normal window. The desktop
   does not ask for confirmation. Press the full screen button in the top bar
   to fill the screen, or press it again to return to a window. To close the
   app, press the menu button with three lines, then press **Exit**.
-->
<!-- FB Changed (20261231): a normal Pi window can be resized, and its window options are in a Window size submenu. The old lines are kept, commented, for history.
1. Double-click **Tempest Dashboard**. It opens in a normal window. The desktop
   does not ask for confirmation. Press the full screen button in the top bar
   to fill the screen, or press it again to return to a window. A normal
   window can be resized and maximized from the window controls or the
   **Maximize window** menu item. To close the app, press the menu button with
   three lines, then press **Exit**.
-->
1. Double-click **Tempest Dashboard**. It opens in a normal window. The desktop
   does not ask for confirmation. Press the full screen button in the top bar
   to fill the screen, or press it again to return to a window. A normal
   window can be resized. To maximize, minimize or restore it, use the window
   controls or the **Window size** submenu in the menu. To close the app, press
   the menu button with three lines, then press **Exit**.
2. Make a WeatherFlow token at
   [tempestwx.com/settings/tokens](https://tempestwx.com/settings/tokens).
<!-- FB Changed (20261227): the top bar menu button now shows a hamburger menu icon with three lines. The old lines are kept, commented, for history.
3. Press the gear icon in the app. Enter your station number and the token.
   Press **Save and close**.
-->
3. Press the menu button with three lines at the top of the app, then press
   **Settings**. Enter your station number and the token. Press **Save and close**.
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

<!-- FB Changed (20261220): Tempest Dashboard can now run in a window as well as full screen. The old lines are kept, commented, for history. -->
<!-- Both consoles want the full screen. Open one at a time, and close one before
you open the other. -->
Both consoles look best with the full screen. Open one at a time, and close one
before you open the other.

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

<!-- FB Changed (20261220): document the two Tempest autostart desktop icons and how their terminal window closes. -->
For Tempest Dashboard, you can also double-click **Tempest Autostart On** or
**Tempest Autostart Off** on the desktop. The icon opens a terminal window,
sets or clears autostart, and waits for you to press Enter so you can read the
result.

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
| Tempest Dashboard settings and logs | The `userdata` folder next to the app file (shown in Settings as **Config folder**) |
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
