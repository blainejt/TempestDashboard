#!/bin/bash
# FB Changed (20261219): created this installer. It adds Tempest Dashboard
# 0.0.4 and WeatherFlow PiConsole to an existing 64-bit Raspberry Pi OS
# (Bookworm or Trixie) Desktop system. It does not write to the boot medium,
# so it works on a Pi that boots from eMMC, an SSD, a USB drive or an SD card.
# It stops before any change on a 32-bit system, because Tempest Dashboard
# needs 64-bit ARM and Flutter supports Linux desktop only on x64 and arm64
# (https://docs.flutter.dev/reference/supported-platforms).
#
# Run it as your normal desktop user, not with sudo:
#   curl -fsSL -o install-pi-apps.sh \
#     https://raw.githubusercontent.com/blainejt/TempestDashboard/main/image/install-pi-apps.sh
#   bash install-pi-apps.sh
set -euo pipefail

TEMPEST_VERSION="0.0.4"
TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4/tempest-dashboard-0.0.4-linux-arm64.tar.gz"
TEMPEST_SHA256="5b4156611318ac3f05a6a32e13d6144ece8a97fc88a15db0f659136fee9207cd"
PICONSOLE_INSTALLER_URL="https://raw.githubusercontent.com/peted-davis/WeatherFlow_PiConsole/v26.4.2/wfpiconsole.sh"
PICONSOLE_INSTALLER_TAG="v26.4.2"

say() {
	printf '%s\n' "$*"
}

fail() {
	printf '\nERROR: %s\n' "$*" >&2
	exit 1
}

WORK_DIR=""
cleanup() {
	if [ -n "${WORK_DIR}" ] && [ "${WORK_DIR}" != "/" ] && [ -d "${WORK_DIR}" ]; then
		rm -rf -- "${WORK_DIR}" || printf 'Warning: could not remove %s\n' "${WORK_DIR}" >&2
	fi
}
trap cleanup EXIT

# FB Changed (20261219): check the system before any change. The script is
# meant for a normal desktop user with sudo rights on 64-bit Raspberry Pi OS.
if [ "$(id -u)" -eq 0 ]; then
	fail "Run this script as your normal desktop user, not with sudo. It asks for sudo when it needs it."
fi

if [ ! -t 0 ] || [ ! -t 1 ]; then
	fail "Run this script from a terminal on the Pi, not through a pipe. Download it first, then run: bash install-pi-apps.sh"
fi

PI_USER="${USER:-}"
if [ -z "${PI_USER}" ]; then
	PI_USER="$(id -un)" || fail "Could not find your user name."
fi
export USER="${PI_USER}"

if [ "${HOME}" != "/home/${PI_USER}" ]; then
	fail "The official WeatherFlow PiConsole installer expects your home folder at /home/${PI_USER}, but HOME is '${HOME}'."
fi

ARCH="$(uname -m)" || fail "Could not find the CPU type."
if [ "${ARCH}" != "aarch64" ]; then
	case "${ARCH}" in
		armv7l|armv6l)
			fail "This Pi is running 32-bit code (${ARCH}). Tempest Dashboard needs 64-bit Raspberry Pi OS (aarch64). Flutter, the app toolkit, supports Linux desktop only on x64 and arm64. To run Tempest Dashboard, use a 64-bit Pi with 64-bit Raspberry Pi OS, or use the Android, Windows or Linux PC app. WeatherFlow PiConsole alone can run on 32-bit Raspberry Pi OS Bookworm with its own installer: https://github.com/peted-davis/WeatherFlow_PiConsole"
			;;
		*)
			fail "This script is for 64-bit Raspberry Pi OS (aarch64). This computer reports '${ARCH}'."
			;;
	esac
fi

if [ ! -r /etc/os-release ]; then
	fail "Cannot read /etc/os-release. This is not Raspberry Pi OS."
fi
CODENAME="$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-}")" || fail "Could not read the OS release name."
case "${CODENAME}" in
	bookworm|trixie) ;;
	*)
		fail "This script supports Raspberry Pi OS 64-bit Bookworm or Trixie. This system reports '${CODENAME:-unknown}'. Update Raspberry Pi OS first."
		;;
esac

for cmd in curl tar sha256sum sudo apt-get apt-cache install; do
	if ! command -v "${cmd}" >/dev/null 2>&1; then
		fail "The command '${cmd}' is missing. Install it and run this script again."
	fi
done

TEMPEST_DIR="${HOME}/tempest-dashboard"
PICONSOLE_DIR="/home/${PI_USER}/wfpiconsole"

# FB Changed (20261219): skip an app that is already installed, so the script
# can be run again after a failed or partial run. A folder that holds an
# incomplete app stops the script instead of being overwritten.
SKIP_TEMPEST=0
if [ -e "${TEMPEST_DIR}" ]; then
	# FB Changed (20261219): a half-unpacked app must not count as installed.
	# Check the program and its main library and data folder as well.
	if [ -x "${TEMPEST_DIR}/tempest_dashboard" ] \
		&& [ -f "${TEMPEST_DIR}/lib/libflutter_linux_gtk.so" ] \
		&& [ -d "${TEMPEST_DIR}/data/flutter_assets" ]; then
		SKIP_TEMPEST=1
		say "Tempest Dashboard is already in ${TEMPEST_DIR}. It is kept."
	else
		fail "${TEMPEST_DIR} exists, but it looks incomplete. Move or remove ${TEMPEST_DIR}, then run the script again."
	fi
fi
SKIP_PICONSOLE=0
if [ -e "${PICONSOLE_DIR}" ]; then
	if [ -x "${PICONSOLE_DIR}/wfpiconsole.sh" ]; then
		SKIP_PICONSOLE=1
		say "WeatherFlow PiConsole is already in ${PICONSOLE_DIR}. It is kept. Use 'wfpiconsole update' to update it."
	else
		fail "${PICONSOLE_DIR} exists, but ${PICONSOLE_DIR}/wfpiconsole.sh is missing or not runnable. Move or remove ${PICONSOLE_DIR}, then run the script again."
	fi
fi
# FB Changed (20261219): a PiConsole folder without its service file or
# command is a failed install. Do not report it as complete.
if [ "${SKIP_PICONSOLE}" -eq 1 ] \
	&& { [ ! -f /etc/systemd/system/wfpiconsole.service ] || [ ! -e /usr/local/bin/wfpiconsole ]; }; then
	fail "WeatherFlow PiConsole in ${PICONSOLE_DIR} looks incomplete: /etc/systemd/system/wfpiconsole.service or /usr/local/bin/wfpiconsole is missing. Remove or move ${PICONSOLE_DIR}, then run the script again."
fi

say "The script needs sudo for system packages and desktop files. Enter your password if sudo asks."
sudo -v || fail "sudo failed. This script needs a user with sudo rights."

WORK_DIR="$(mktemp -d)" || fail "Could not make a temporary folder."

say ""
say "== 1. System packages =="
sudo env DEBIAN_FRONTEND=noninteractive apt-get update \
	|| fail "apt-get update failed. Check the internet connection, then run the script again."
# FB Changed (20261219): Trixie renamed libgtk-3-0 to libgtk-3-0t64. Use the
# name that this release has.
GTK_PKG="libgtk-3-0"
if apt-cache show libgtk-3-0t64 >/dev/null 2>&1; then
	GTK_PKG="libgtk-3-0t64"
fi
sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
	"${GTK_PKG}" libblkid1 liblzma5 lxterminal whiptail \
	|| fail "Could not install the system packages."

if [ "${SKIP_TEMPEST}" -eq 0 ]; then
	say ""
	say "== 2. Tempest Dashboard ${TEMPEST_VERSION} =="
	TEMPEST_TAR="${WORK_DIR}/tempest-dashboard.tar.gz"
	curl -fsSL --retry 3 -o "${TEMPEST_TAR}" "${TEMPEST_URL}" \
		|| fail "Could not download Tempest Dashboard ${TEMPEST_VERSION}."
	printf '%s  %s\n' "${TEMPEST_SHA256}" "${TEMPEST_TAR}" | sha256sum -c - \
		|| fail "The Tempest Dashboard download failed its SHA-256 check."
	tar -xzf "${TEMPEST_TAR}" -C "${HOME}" \
		|| fail "Could not unpack Tempest Dashboard in ${HOME}."
	EXTRACTED_DIR="${HOME}/tempest-dashboard-${TEMPEST_VERSION}-linux-arm64"
	if [ ! -d "${EXTRACTED_DIR}" ]; then
		fail "The Tempest Dashboard file did not contain ${EXTRACTED_DIR}."
	fi
	if [ -e "${TEMPEST_DIR}" ]; then
		fail "${TEMPEST_DIR} appeared while the script was running. Tempest Dashboard was unpacked to ${EXTRACTED_DIR}. Move or remove it, then run the script again."
	fi
	mv "${EXTRACTED_DIR}" "${TEMPEST_DIR}" \
		|| fail "Could not move Tempest Dashboard to ${TEMPEST_DIR}."
	chmod 755 "${TEMPEST_DIR}/tempest_dashboard" \
		|| fail "Could not make the Tempest Dashboard program runnable."
else
	say ""
	say "== 2. Tempest Dashboard ${TEMPEST_VERSION} (already installed) =="
fi

if [ "${SKIP_PICONSOLE}" -eq 0 ]; then
	say ""
	say "== 3. WeatherFlow PiConsole (official installer, tag ${PICONSOLE_INSTALLER_TAG}) =="
	say "Answer the installer questions in this terminal."
	PICONSOLE_SH="${WORK_DIR}/wfpiconsole.sh"
	curl -fsSL --retry 3 -o "${PICONSOLE_SH}" "${PICONSOLE_INSTALLER_URL}" \
		|| fail "Could not download the WeatherFlow PiConsole installer."
	# FB Changed (20261219): run the official installer from the home folder,
	# as a normal user. It refuses to run as root and calls sudo itself.
	(
		cd "${HOME}" || exit 1
		TERM="${TERM:-xterm}" bash "${PICONSOLE_SH}" install
	) || fail "The WeatherFlow PiConsole installer failed. Read the message above, fix the cause, then run this script again."
	if [ ! -x "${PICONSOLE_DIR}/wfpiconsole.sh" ]; then
		fail "The WeatherFlow PiConsole installer finished, but ${PICONSOLE_DIR}/wfpiconsole.sh is missing."
	fi
	if ! command -v wfpiconsole >/dev/null 2>&1; then
		fail "The 'wfpiconsole' command is missing. The official installer should create /usr/local/bin/wfpiconsole."
	fi
	# FB Changed (20261219): the official installer leaves these files in the
	# folder it runs from. Remove them after a good install.
	for f in "${HOME}/error_log" "${HOME}/module_list" "${HOME}/python_command"; do
		if [ -f "${f}" ]; then
			rm -f -- "${f}" || say "Warning: could not remove ${f}. Delete it yourself."
		fi
	done
else
	say ""
	say "== 3. WeatherFlow PiConsole (already installed) =="
fi

say ""
say "== 4. Desktop icons and autostart helper =="
DESKTOP_DIR="${HOME}/Desktop"
if command -v xdg-user-dir >/dev/null 2>&1; then
	XDG_DESKTOP="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
	if [ -n "${XDG_DESKTOP}" ] && [ "${XDG_DESKTOP}" != "${HOME}" ]; then
		DESKTOP_DIR="${XDG_DESKTOP}"
	fi
fi
install -d -m 755 "${DESKTOP_DIR}" || fail "Could not create ${DESKTOP_DIR}."

TEMPEST_DESKTOP="${WORK_DIR}/tempest-dashboard.desktop"
PICONSOLE_DESKTOP="${WORK_DIR}/wfpiconsole.desktop"
cat > "${TEMPEST_DESKTOP}" <<EOF || fail "Could not write the Tempest Dashboard launcher."
[Desktop Entry]
Type=Application
Name=Tempest Dashboard
Comment=Weather dashboard for WeatherFlow Tempest stations
Exec="${TEMPEST_DIR}/tempest_dashboard"
Path=${TEMPEST_DIR}
Icon=${TEMPEST_DIR}/data/flutter_assets/assets/icon/weather-station-icon-72.png
Terminal=false
Categories=Science;Utility;
StartupNotify=true
EOF
cat > "${PICONSOLE_DESKTOP}" <<EOF || fail "Could not write the WeatherFlow PiConsole launcher."
[Desktop Entry]
Type=Application
Name=WeatherFlow PiConsole
Comment=Weather console for WeatherFlow Tempest stations
Exec="${PICONSOLE_DIR}/wfpiconsole.sh" start
Icon=weather-few-clouds
Terminal=true
Categories=Science;Utility;
StartupNotify=false
EOF

sudo install -m 644 "${TEMPEST_DESKTOP}" /usr/share/applications/tempest-dashboard.desktop \
	|| fail "Could not install the Tempest Dashboard menu entry."
sudo install -m 644 "${PICONSOLE_DESKTOP}" /usr/share/applications/wfpiconsole.desktop \
	|| fail "Could not install the WeatherFlow PiConsole menu entry."
install -m 755 "${TEMPEST_DESKTOP}" "${DESKTOP_DIR}/Tempest Dashboard.desktop" \
	|| fail "Could not install the Tempest Dashboard desktop icon."
install -m 755 "${PICONSOLE_DESKTOP}" "${DESKTOP_DIR}/WeatherFlow PiConsole.desktop" \
	|| fail "Could not install the WeatherFlow PiConsole desktop icon."

# FB Changed (20261219): the helper below is the same file as the helper in the
# image build at image/pi-gen/stage-console/00-setup/files/tempest-dashboard-autostart.
# Keep both copies the same.
HELPER="${WORK_DIR}/tempest-dashboard-autostart"
cat > "${HELPER}" <<'HELPER_END' || fail "Could not write the autostart helper."
#!/bin/bash
# FB Changed (20261218): created this helper. It turns the Tempest Dashboard
# desktop autostart on or off for the current user. Both consoles start off
# by default; the guide in START-HERE.txt uses this command.
set -u

usage() {
	echo "Usage: tempest-dashboard-autostart on|off|status" >&2
}

action="${1:-status}"
autostart_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/autostart"
target="${autostart_dir}/tempest-dashboard.desktop"

case "${action}" in
	on)
		if ! mkdir -p "${autostart_dir}"; then
			echo "Cannot create ${autostart_dir}." >&2
			exit 1
		fi
		if ! cp /usr/share/applications/tempest-dashboard.desktop "${target}"; then
			echo "Cannot copy the Tempest Dashboard launcher." >&2
			exit 1
		fi
		echo "Tempest Dashboard will start when the desktop logs in."
		;;
	off)
		if ! rm -f "${target}"; then
			echo "Cannot remove ${target}." >&2
			exit 1
		fi
		echo "Tempest Dashboard autostart is off."
		;;
	status)
		if [ -f "${target}" ]; then
			echo "Tempest Dashboard autostart is on."
		else
			echo "Tempest Dashboard autostart is off."
		fi
		;;
	*)
		usage
		exit 2
		;;
esac
HELPER_END
sudo install -m 755 "${HELPER}" /usr/local/bin/tempest-dashboard-autostart \
	|| fail "Could not install /usr/local/bin/tempest-dashboard-autostart."

say ""
say "Done. Tempest Dashboard ${TEMPEST_VERSION} and WeatherFlow PiConsole are ready."
say "Open them from the desktop icons or the applications menu."
say ""
say "Autostart is off. To start one app at login, run:"
say "  wfpiconsole autostart-enable          # WeatherFlow PiConsole"
say "  tempest-dashboard-autostart on        # Tempest Dashboard"
say "Do not turn on autostart for both apps at once. They both want the full screen."
say ""
say "Help:"
say "  Tempest Dashboard: https://tempestdashboard.thenerdgroup.net/"
say "  WeatherFlow PiConsole: https://github.com/peted-davis/WeatherFlow_PiConsole"
