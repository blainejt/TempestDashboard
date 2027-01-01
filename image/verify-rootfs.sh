#!/bin/bash
# FB Changed (20261218): created this script. It checks the final root file
# system of a built SD card image before the image is published. It runs on
# the arm64 build runner as root, mounts the needed file systems in the root
# file system, and runs the in-image checks in a chroot. Any failed check
# stops the workflow, so a broken image is not released.

set -euo pipefail

if [ "$#" -ne 2 ]; then
	echo "Usage: sudo $0 <rootfs dir> <trixie|bookworm>" >&2
	exit 2
fi

ROOTFS="$(realpath "$1")"
EXPECTED="$2"
case "${EXPECTED}" in
	trixie|bookworm) ;;
	*) echo "Unknown release: ${EXPECTED}" >&2; exit 2 ;;
esac

if [ "$(id -u)" -ne 0 ]; then
	echo "Run this script as root (sudo)." >&2
	exit 1
fi
if [ ! -d "${ROOTFS}/etc" ] || [ ! -d "${ROOTFS}/usr" ]; then
	echo "No root file system at ${ROOTFS}." >&2
	exit 1
fi

mounted=()
cleanup() {
	for ((i = ${#mounted[@]} - 1; i >= 0; i--)); do
		umount "${mounted[$i]}" 2>/dev/null || umount -l "${mounted[$i]}" 2>/dev/null || true
	done
}
trap cleanup EXIT

mount --bind /dev "${ROOTFS}/dev"
mounted+=("${ROOTFS}/dev")
mount --bind /sys "${ROOTFS}/sys"
mounted+=("${ROOTFS}/sys")
mount -t proc proc "${ROOTFS}/proc"
mounted+=("${ROOTFS}/proc")
mount -t tmpfs tmpfs "${ROOTFS}/run"
mounted+=("${ROOTFS}/run")

echo "== Host checks on ${ROOTFS} =="
CODENAME="$(sed -n 's/^VERSION_CODENAME=//p' "${ROOTFS}/etc/os-release" | tr -d '"')"
if [ "${CODENAME}" != "${EXPECTED}" ]; then
	echo "The image release is '${CODENAME}', expected '${EXPECTED}'." >&2
	exit 1
fi
echo "release: ${CODENAME}"

METAFILE="${ROOTFS}/etc/tempest-console-image"
if [ ! -f "${METAFILE}" ]; then
	echo "Missing ${METAFILE}." >&2
	exit 1
fi
cat "${METAFILE}"
# FB Changed (20261220): the image must hold Tempest Dashboard 0.0.5 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image must hold Tempest Dashboard 0.5.0 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image must hold Tempest Dashboard 0.5.1 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image must hold Tempest Dashboard 0.6.0 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image must hold Tempest Dashboard 0.6.1 now. The
# old line is kept, commented, for history.
# FB Changed (20261223): the image must hold Tempest Dashboard 0.6.2 now. The
# old line is kept, commented, for history.
# FB Changed (20261223): the image must hold Tempest Dashboard 0.6.3 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.4 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.5 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.6 now. The
# old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.0\.4$' "${METAFILE}"
# grep -q '^tempest_dashboard=0\.0\.5$' "${METAFILE}"
# grep -q '^tempest_dashboard=0\.5\.0$' "${METAFILE}"
# grep -q '^tempest_dashboard=0\.5\.1$' "${METAFILE}"
# grep -q '^tempest_dashboard=0\.6\.0$' "${METAFILE}"
# grep -q '^tempest_dashboard=0\.6\.1$' "${METAFILE}"
# FB Changed (20261223): the image must hold Tempest Dashboard 0.6.3 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.6\.2$' "${METAFILE}"
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.4 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.6\.3$' "${METAFILE}"
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.5 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.6\.4$' "${METAFILE}"
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.6 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.6\.5$' "${METAFILE}"
# FB Changed (20261224): the image must hold Tempest Dashboard 0.6.7 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.6\.6$' "${METAFILE}"
# FB Changed (20261225): the image must hold Tempest Dashboard 0.7.1 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.7\.0$' "${METAFILE}"
# FB Changed (20261225): the image must hold Tempest Dashboard 0.7.2 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.7\.1$' "${METAFILE}"
# FB Changed (20261225): the image must hold Tempest Dashboard 0.7.3 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.7\.2$' "${METAFILE}"
# FB Changed (20261225): the image must hold Tempest Dashboard 0.7.4 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.7\.3$' "${METAFILE}"
# FB Changed (20261227): the image must hold Tempest Dashboard 0.8.1 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.7\.4$' "${METAFILE}"
# FB Changed (20261227): the image must hold Tempest Dashboard 0.8.2 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.1$' "${METAFILE}"
# FB Changed (20261228): the image must hold Tempest Dashboard 0.8.3 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.2$' "${METAFILE}"
# FB Changed (20261229): the image must hold Tempest Dashboard 0.8.4 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.3$' "${METAFILE}"
# FB Changed (20261229): the image must hold Tempest Dashboard 0.8.5 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.4$' "${METAFILE}"
# FB Changed (20261230): the image must hold Tempest Dashboard 0.8.6 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.5$' "${METAFILE}"
# FB Changed (20261230): the image must hold Tempest Dashboard 0.8.7 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.6$' "${METAFILE}"
# FB Changed (20261231): the image must hold Tempest Dashboard 0.8.8 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.7$' "${METAFILE}"
# FB Changed (20261231): the image must hold Tempest Dashboard 0.8.9 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.8$' "${METAFILE}"
# FB Changed (20270101): the image must hold Tempest Dashboard 0.8.10 now. The old line is kept, commented, for history.
# grep -q '^tempest_dashboard=0\.8\.9$' "${METAFILE}"
grep -q '^tempest_dashboard=0\.8\.10$' "${METAFILE}"
grep -q '^wfpiconsole=v' "${METAFILE}"

BIN="${ROOTFS}/home/pi/tempest-dashboard/tempest_dashboard"
if [ ! -x "${BIN}" ]; then
	echo "Missing Tempest Dashboard binary at ${BIN}." >&2
	exit 1
fi
BIN_TYPE="$(file -b "${BIN}")"
echo "tempest_dashboard: ${BIN_TYPE}"
case "${BIN_TYPE}" in
	*aarch64*) ;;
	*) echo "Tempest Dashboard binary is not a 64-bit ARM program." >&2; exit 1 ;;
esac

if ! ls "${ROOTFS}/boot/firmware/" | grep -q '^kernel'; then
	echo "No kernel found in /boot/firmware." >&2
	exit 1
fi

# The first-boot rename is armed by export-image/01-user-rename.
if [ ! -L "${ROOTFS}/etc/systemd/system/multi-user.target.wants/userconfig.service" ]; then
	echo "The first-boot user setup unit (userconfig.service) is not enabled." >&2
	exit 1
fi
if [ ! -f "${ROOTFS}/etc/ssh/sshd_config.d/rename_user.conf" ]; then
	echo "The first-boot user rename is not armed." >&2
	exit 1
fi

echo "== Checks inside the image root file system =="
chroot "${ROOTFS}" /usr/bin/env \
	EXPECTED="${EXPECTED}" \
	HOME=/root \
	KIVY_HOME=/tmp/kivy-verify \
	KIVY_NO_ARGS=1 \
	KIVY_NO_CONSOLELOG=1 \
	/bin/bash -s <<'CHROOT'
set -euo pipefail

. /etc/os-release
[ "${VERSION_CODENAME}" = "${EXPECTED}" ]

echo "-- first user stays locked until the wizard runs"
[ "$(id -u pi)" = "1000" ]
PW_STATE="$(passwd -S pi | awk '{print $2}')"
if [ "${PW_STATE}" != "L" ]; then
	echo "The pi account is not locked (state ${PW_STATE})." >&2
	exit 1
fi

echo "-- Tempest Dashboard"
TBIN=/home/pi/tempest-dashboard/tempest_dashboard
[ -x "${TBIN}" ]
MISSING="$(ldd "${TBIN}" 2>&1 | grep 'not found' || true)"
if [ -n "${MISSING}" ]; then
	echo "Tempest Dashboard has missing libraries:" >&2
	echo "${MISSING}" >&2
	exit 1
fi
if ! dpkg-query -W -f='${Status}' libgtk-3-0t64 2>/dev/null | grep -q 'install ok installed'; then
	dpkg-query -W -f='${Status}' libgtk-3-0 2>/dev/null | grep -q 'install ok installed'
fi
for rel in lib/libflutter_linux_gtk.so lib/libapp.so \
	data/flutter_assets/assets/icon/weather-station-icon-72.png \
	data/flutter_assets/version.json; do
	[ -e "/home/pi/tempest-dashboard/${rel}" ]
done

echo "-- WeatherFlow PiConsole"
[ -x /home/pi/wfpiconsole/wfpiconsole.sh ]
[ -x /home/pi/wfpiconsole/venv/bin/python3 ]
grep -q '^User=1000$' /etc/systemd/system/wfpiconsole.service
grep -q '^WorkingDirectory=/home/pi/wfpiconsole$' /etc/systemd/system/wfpiconsole.service
grep -q '^ExecStart=/home/pi/wfpiconsole/venv/bin/python3 -u main\.py$' /etc/systemd/system/wfpiconsole.service
/home/pi/wfpiconsole/venv/bin/python3 -c 'import kivy, websockets, numpy, pytz, ephem, cryptography, OpenSSL, certifi'
[ -L /usr/local/bin/wfpiconsole ]
[ "$(readlink /usr/local/bin/wfpiconsole)" = "/home/pi/wfpiconsole/wfpiconsole.sh" ]

echo "-- Desktop icons, menu entries and helpers"
[ -x "/home/pi/Desktop/Tempest Dashboard.desktop" ]
[ -x "/home/pi/Desktop/WeatherFlow PiConsole.desktop" ]
[ -f /home/pi/Desktop/START-HERE.txt ]
[ "$(stat -c %u '/home/pi/Desktop/Tempest Dashboard.desktop')" = "1000" ]
[ "$(stat -c %u '/home/pi/Desktop/WeatherFlow PiConsole.desktop')" = "1000" ]
# FB Changed (20261220): check the two Tempest autostart desktop icons. They
# must call the autostart helper with --wait, open a terminal for the result,
# belong to the first user, and be executable.
[ -x "/home/pi/Desktop/Tempest Autostart On.desktop" ]
[ -x "/home/pi/Desktop/Tempest Autostart Off.desktop" ]
[ "$(stat -c %u '/home/pi/Desktop/Tempest Autostart On.desktop')" = "1000" ]
[ "$(stat -c %u '/home/pi/Desktop/Tempest Autostart Off.desktop')" = "1000" ]
grep -qx 'Exec=/usr/local/bin/tempest-dashboard-autostart on --wait' "/home/pi/Desktop/Tempest Autostart On.desktop"
grep -qx 'Exec=/usr/local/bin/tempest-dashboard-autostart off --wait' "/home/pi/Desktop/Tempest Autostart Off.desktop"
grep -qx 'Terminal=true' "/home/pi/Desktop/Tempest Autostart On.desktop"
grep -qx 'Terminal=true' "/home/pi/Desktop/Tempest Autostart Off.desktop"
[ -f /usr/share/applications/tempest-dashboard.desktop ]
[ -f /usr/share/applications/wfpiconsole.desktop ]
grep -qx 'Exec=/home/pi/tempest-dashboard/tempest_dashboard' /usr/share/applications/tempest-dashboard.desktop
grep -qx 'Exec=/home/pi/wfpiconsole/wfpiconsole.sh start' /usr/share/applications/wfpiconsole.desktop
# FB Changed (20261220): check that libfm will start the desktop shortcuts and
# executable files without the "execute file" prompt. The first user's config
# must turn on quick_exec. The config must belong to the first user and move
# with the home folder in the rename test.
grep -Fqx '[config]' /home/pi/.config/libfm/libfm.conf
grep -qx 'quick_exec=1' /home/pi/.config/libfm/libfm.conf
[ "$(stat -c %u /home/pi/.config/libfm/libfm.conf)" = "1000" ]
[ -x /usr/local/bin/tempest-dashboard-autostart ]
[ -x /usr/local/sbin/pi-home-link.sh ]
[ -f /etc/systemd/system/pi-home-link.service ]
[ -L /etc/systemd/system/multi-user.target.wants/pi-home-link.service ]
# FB Changed (20261220): check the new path unit and that the link helper can
# run again after its boot run. This covers a first desktop session that opens
# directly after the wizard renames the user, without a reboot.
[ -f /etc/systemd/system/pi-home-link.path ]
[ -L /etc/systemd/system/multi-user.target.wants/pi-home-link.path ]
grep -qx 'PathChanged=/home' /etc/systemd/system/pi-home-link.path
grep -qx 'PathChanged=/etc/passwd' /etc/systemd/system/pi-home-link.path
grep -qx 'RemainAfterExit=no' /etc/systemd/system/pi-home-link.service
command -v lxterminal >/dev/null
command -v mousepad >/dev/null
[ -x /usr/bin/piwiz ]

# FB Changed (20261218): run the helper checks with a clean HOME and clear
# error messages. Unset XDG_CONFIG_HOME so the test uses the test home.
echo "-- autostart helper works in a test home"
TESTHOME="$(TMPDIR=/tmp mktemp -d)" || { echo "mktemp failed" >&2; exit 1; }
STATUS_OUT="$(env -u XDG_CONFIG_HOME HOME="${TESTHOME}" /usr/local/bin/tempest-dashboard-autostart status)" \
	|| { echo "autostart status command failed" >&2; exit 1; }
case "${STATUS_OUT}" in
	*"is off"*) ;;
	*) echo "Unexpected autostart status: ${STATUS_OUT}" >&2; exit 1 ;;
esac
ON_OUT="$(env -u XDG_CONFIG_HOME HOME="${TESTHOME}" /usr/local/bin/tempest-dashboard-autostart on)" \
	|| { echo "autostart on command failed" >&2; exit 1; }
case "${ON_OUT}" in
	*"will start"*) ;;
	*) echo "Unexpected autostart on message: ${ON_OUT}" >&2; exit 1 ;;
esac
if [ ! -f "${TESTHOME}/.config/autostart/tempest-dashboard.desktop" ]; then
	echo "The autostart launcher file was not created in ${TESTHOME}." >&2
	exit 1
fi
# FB Changed (20261220): the desktop icons pass --wait. Check that the helper
# accepts it, waits for Enter, and still turns autostart on. Also check that an
# unknown second argument is refused.
WAIT_OUT="$(printf '\n' | env -u XDG_CONFIG_HOME HOME="${TESTHOME}" /usr/local/bin/tempest-dashboard-autostart on --wait)" \
	|| { echo "autostart --wait command failed" >&2; exit 1; }
case "${WAIT_OUT}" in
	*"Press Enter to close this window."*) ;;
	*) echo "Unexpected autostart --wait message: ${WAIT_OUT}" >&2; exit 1 ;;
esac
if env -u XDG_CONFIG_HOME HOME="${TESTHOME}" /usr/local/bin/tempest-dashboard-autostart on --bad >/dev/null 2>&1; then
	echo "The autostart helper accepted an unknown second argument." >&2
	exit 1
fi
# FB Changed (20261220): a failed action with --wait must also wait for Enter
# so the desktop icon shows the error. Use a file as HOME so the autostart
# folder cannot be created.
BADHOME="$(TMPDIR=/tmp mktemp)" || { echo "mktemp for bad home failed" >&2; exit 1; }
BAD_RC=0
BAD_OUT="$(printf '\n' | env -u XDG_CONFIG_HOME HOME="${BADHOME}" /usr/local/bin/tempest-dashboard-autostart on --wait 2>&1)" || BAD_RC=$?
if [ "${BAD_RC}" -eq 0 ]; then
	echo "The autostart helper did not fail with a bad home folder." >&2
	exit 1
fi
case "${BAD_OUT}" in
	*"Cannot create"*"Press Enter to close this window."*) ;;
	*) echo "Unexpected failed autostart --wait message: ${BAD_OUT}" >&2; exit 1 ;;
esac
rm -f "${BADHOME}"
OFF_OUT="$(env -u XDG_CONFIG_HOME HOME="${TESTHOME}" /usr/local/bin/tempest-dashboard-autostart off)" \
	|| { echo "autostart off command failed" >&2; exit 1; }
case "${OFF_OUT}" in
	*"is off"*) ;;
	*) echo "Unexpected autostart off message: ${OFF_OUT}" >&2; exit 1 ;;
esac
if [ -e "${TESTHOME}/.config/autostart/tempest-dashboard.desktop" ]; then
	echo "The autostart launcher file was not removed." >&2
	exit 1
fi
rm -rf "${TESTHOME}"

echo "-- no autostart is enabled for the two consoles"
[ ! -e /etc/systemd/system/multi-user.target.wants/wfpiconsole.service ]
[ ! -e /etc/xdg/autostart/tempest-dashboard.desktop ]
[ ! -e /etc/xdg/autostart/wfpiconsole.desktop ]

echo "-- build leftovers are gone"
for f in /opt/sd-image-setup /usr/local/bin/whiptail \
	/usr/local/bin/debconf-apt-progress /usr/local/bin/systemctl \
	/etc/sudoers.d/099-sd-image-build; do
	if [ -e "${f}" ]; then
		echo "Build leftover found: ${f}" >&2
		exit 1
	fi
done

# FB Changed (20261218): simulate the first-boot user rename and the home
# link. This runs on the work copy of the root file system after the image
# file is already built, so the image itself is not changed.
echo "-- first-boot rename simulation"
usermod -l tempuser pi
usermod -m -d /home/tempuser tempuser
[ "$(id -u tempuser)" = "1000" ]
[ ! -e /home/pi ] && [ ! -L /home/pi ]
/usr/local/sbin/pi-home-link.sh
[ -L /home/pi ]
[ "$(readlink /home/pi)" = "/home/tempuser" ]
[ -d /home/pi/wfpiconsole ]
[ -x /home/pi/tempest-dashboard/tempest_dashboard ]
[ "$(stat -c %u /home/pi/wfpiconsole)" = "1000" ]
# Run the PiConsole Python environment as the renamed user through /home/pi.
su - tempuser -s /bin/bash -c "KIVY_HOME=/tmp/kivy-tempuser KIVY_NO_ARGS=1 KIVY_NO_CONSOLELOG=1 /home/pi/wfpiconsole/venv/bin/python3 -c 'import kivy, websockets'"
# A second rename leaves the old link broken. The helper must repair it.
usermod -l tempuser2 tempuser
usermod -m -d /home/tempuser2 tempuser2
[ -L /home/pi ] && [ ! -e /home/pi ]
/usr/local/sbin/pi-home-link.sh
[ "$(readlink /home/pi)" = "/home/tempuser2" ]
[ -d /home/pi/wfpiconsole ]
# FB Changed (20261220): the user's libfm config must move with the home folder
# and keep quick_exec=1 after the first-boot rename.
grep -qx 'quick_exec=1' /home/tempuser2/.config/libfm/libfm.conf

# FB Changed (20261220): the autostart desktop icons must move with the home
# folder when the first-boot wizard renames the user.
[ -x "/home/tempuser2/Desktop/Tempest Autostart On.desktop" ]
[ -x "/home/tempuser2/Desktop/Tempest Autostart Off.desktop" ]

# FB Changed (20261218): the autostart helper must work for the renamed user.
su - tempuser2 -s /bin/bash -c "env -u XDG_CONFIG_HOME HOME=/home/tempuser2 /usr/local/bin/tempest-dashboard-autostart on | grep -q 'will start' && [ -f /home/tempuser2/.config/autostart/tempest-dashboard.desktop ] && env -u XDG_CONFIG_HOME HOME=/home/tempuser2 /usr/local/bin/tempest-dashboard-autostart off | grep -q 'is off'"

echo "All checks passed."
CHROOT
