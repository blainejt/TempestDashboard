#!/bin/bash
# FB Changed (20261218): created this in-image step. It installs Tempest
# FB Changed (20261220): the image installs Tempest Dashboard 0.0.5 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image installs Tempest Dashboard 0.5.0 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image installs Tempest Dashboard 0.5.1 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image installs Tempest Dashboard 0.6.0 now. The
# old line is kept, commented, for history.
# FB Changed (20261222): the image installs Tempest Dashboard 0.6.1 now. The
# old line is kept, commented, for history.
# FB Changed (20261223): the image installs Tempest Dashboard 0.6.2 now. The
# old line is kept, commented, for history.
# FB Changed (20261223): the image installs Tempest Dashboard 0.6.3 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.4 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.5 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.6 now. The
# old line is kept, commented, for history.
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.7 now. The
# old line is kept, commented, for history.
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.0 now. The
# old line is kept, commented, for history.
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.1 now. The
# old line is kept, commented, for history.
# Dashboard 0.0.4 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.0.5 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.5.0 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.5.1 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.6.0 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.6.1 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.6.2 and WeatherFlow PiConsole with the official PiConsole
# Dashboard 0.6.3 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.4 now. The
# old line is kept, commented, for history.
# Dashboard 0.6.4 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.5 now. The
# old line is kept, commented, for history.
# Dashboard 0.6.5 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.6 now. The
# old line is kept, commented, for history.
# Dashboard 0.6.6 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261224): the image installs Tempest Dashboard 0.6.7 now. The
# old line is kept, commented, for history.
# Dashboard 0.6.7 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.0 now. The
# old line is kept, commented, for history.
# Dashboard 0.7.0 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.1 now. The
# old line is kept, commented, for history.
# Dashboard 0.7.1 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.2 now. The
# old line is kept, commented, for history.
# Dashboard 0.7.2 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.3 now. The
# old line is kept, commented, for history.
# Dashboard 0.7.3 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261225): the image installs Tempest Dashboard 0.7.4 now. The
# old line is kept, commented, for history.
# Dashboard 0.7.4 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261227): the image installs Tempest Dashboard 0.8.1 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.1 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261227): the image installs Tempest Dashboard 0.8.2 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.2 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261228): the image installs Tempest Dashboard 0.8.3 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.3 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261229): the image installs Tempest Dashboard 0.8.4 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.4 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261229): the image installs Tempest Dashboard 0.8.5 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.5 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261230): the image installs Tempest Dashboard 0.8.6 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.6 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261230): the image installs Tempest Dashboard 0.8.7 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.7 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261231): the image installs Tempest Dashboard 0.8.8 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.8 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20261231): the image installs Tempest Dashboard 0.8.9 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.9 and WeatherFlow PiConsole with the official PiConsole
# FB Changed (20270101): the image installs Tempest Dashboard 0.8.10 now. The
# old line is kept, commented, for history.
# Dashboard 0.8.10 and WeatherFlow PiConsole with the official PiConsole
# installer, adds desktop icons and a first-boot guide, and adds the helper
# that keeps /home/pi valid after the Pi OS wizard renames the first user.
#
# pi-gen runs this script inside the image root file system. There is no
# running systemd there. The PiConsole installer needs a normal user, sudo and
# a few dialog tools, so this script adds temporary stand-ins for those tools
# and removes them again before it exits.

set -e

SETUP=/opt/sd-image-setup
IMGUSER="$(getent passwd 1000 | cut -d: -f1)"
if [ "${IMGUSER}" != "pi" ]; then
	echo "The first user is '${IMGUSER}', not 'pi'. Stop." >&2
	exit 1
fi
IMGHOME="/home/${IMGUSER}"

echo "== 1. System packages for both consoles =="
# FB Changed (20261218): Trixie renamed libgtk-3-0 to libgtk-3-0t64. Use the
# name that this release has. lxterminal and mousepad make the desktop icons
# and the START-HERE.txt guide open on every image.
GTK_PKG="libgtk-3-0"
if apt-cache show libgtk-3-0t64 >/dev/null 2>&1; then
	GTK_PKG="libgtk-3-0t64"
fi
apt-get install -y --no-install-recommends \
	"${GTK_PKG}" libblkid1 liblzma5 lxterminal mousepad

# FB Changed (20261220): the release folder is 0.0.5 now. The old lines are
# kept, commented, for history.
# FB Changed (20261222): the release folder is 0.5.0 now. The old lines are
# kept, commented, for history.
# FB Changed (20261222): the release folder is 0.5.1 now. The old lines are
# kept, commented, for history.
# FB Changed (20261222): the release folder is 0.6.0 now. The old lines are
# kept, commented, for history.
# FB Changed (20261222): the release folder is 0.6.1 now. The old lines are
# kept, commented, for history.
# FB Changed (20261223): the release folder is 0.6.2 now. The old lines are
# kept, commented, for history.
# FB Changed (20261223): the release folder is 0.6.3 now. The old lines are
# kept, commented, for history.
# FB Changed (20261224): the release folder is 0.6.4 now. The old lines are
# kept, commented, for history.
# FB Changed (20261224): the release folder is 0.6.5 now. The old lines are
# kept, commented, for history.
# FB Changed (20261224): the release folder is 0.6.6 now. The old lines are
# kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.0.4 =="
# echo "== 2. Tempest Dashboard 0.0.5 =="
# echo "== 2. Tempest Dashboard 0.5.0 =="
# echo "== 2. Tempest Dashboard 0.5.1 =="
# echo "== 2. Tempest Dashboard 0.6.0 =="
# echo "== 2. Tempest Dashboard 0.6.1 =="
# FB Changed (20261223): the release folder is 0.6.3 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.6.2 =="
# FB Changed (20261224): the release folder is 0.6.4 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.6.3 =="
# FB Changed (20261224): the release folder is 0.6.5 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.6.4 =="
# FB Changed (20261224): the release folder is 0.6.6 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.6.5 =="
# FB Changed (20261224): the release folder is 0.6.7 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.6.6 =="
# FB Changed (20261225): the release folder is 0.7.1 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.7.0 =="
# FB Changed (20261225): the release folder is 0.7.2 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.7.1 =="
# FB Changed (20261225): the release folder is 0.7.3 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.7.2 =="
# FB Changed (20261225): the release folder is 0.7.4 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.7.3 =="
# FB Changed (20261227): the release folder is 0.8.1 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.7.4 =="
# FB Changed (20261227): the release folder is 0.8.2 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.1 =="
# FB Changed (20261228): the release folder is 0.8.3 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.2 =="
# FB Changed (20261229): the release folder is 0.8.4 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.3 =="
# FB Changed (20261229): the release folder is 0.8.5 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.4 =="
# FB Changed (20261230): the release folder is 0.8.6 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.5 =="
# FB Changed (20261230): the release folder is 0.8.7 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.6 =="
# FB Changed (20261231): the release folder is 0.8.8 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.7 =="
# FB Changed (20261231): the release folder is 0.8.9 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.8 =="
# FB Changed (20270101): the release folder is 0.8.10 now. The old line is kept, commented, for history.
# echo "== 2. Tempest Dashboard 0.8.9 =="
echo "== 2. Tempest Dashboard 0.8.10 =="
tar -xzf "${SETUP}/tempest-dashboard.tar.gz" -C "${IMGHOME}"
rm -rf "${IMGHOME}/tempest-dashboard"
# mv "${IMGHOME}/tempest-dashboard-0.0.4-linux-arm64" "${IMGHOME}/tempest-dashboard"
# mv "${IMGHOME}/tempest-dashboard-0.0.5-linux-arm64" "${IMGHOME}/tempest-dashboard"
# mv "${IMGHOME}/tempest-dashboard-0.5.0-linux-arm64" "${IMGHOME}/tempest-dashboard"
# mv "${IMGHOME}/tempest-dashboard-0.5.1-linux-arm64" "${IMGHOME}/tempest-dashboard"
# mv "${IMGHOME}/tempest-dashboard-0.6.0-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261223): the release folder is 0.6.2 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.6.1-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261223): the release folder is 0.6.3 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.6.2-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261224): the release folder is 0.6.4 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.6.3-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261224): the release folder is 0.6.5 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.6.4-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261224): the release folder is 0.6.6 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.6.5-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261224): the release folder is 0.6.7 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.6.6-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261225): the release folder is 0.7.1 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.7.0-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261225): the release folder is 0.7.2 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.7.1-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261225): the release folder is 0.7.3 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.7.2-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261225): the release folder is 0.7.4 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.7.3-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261227): the release folder is 0.8.1 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.7.4-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261227): the release folder is 0.8.2 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.1-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261228): the release folder is 0.8.3 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.2-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261229): the release folder is 0.8.4 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.3-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261229): the release folder is 0.8.5 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.4-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261230): the release folder is 0.8.6 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.5-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261230): the release folder is 0.8.7 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.6-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261231): the release folder is 0.8.8 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.7-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20261231): the release folder is 0.8.9 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.8-linux-arm64" "${IMGHOME}/tempest-dashboard"
# FB Changed (20270101): the release folder is 0.8.10 now. The old line is kept, commented, for history.
# mv "${IMGHOME}/tempest-dashboard-0.8.9-linux-arm64" "${IMGHOME}/tempest-dashboard"
mv "${IMGHOME}/tempest-dashboard-0.8.10-linux-arm64" "${IMGHOME}/tempest-dashboard"
chown -R "${IMGUSER}:${IMGUSER}" "${IMGHOME}/tempest-dashboard"
chmod 755 "${IMGHOME}/tempest-dashboard/tempest_dashboard"

echo "== 3. WeatherFlow PiConsole with the official installer =="
# Keep the locked password value of the build user, then give the user a
# random temporary password for the build only. The old value goes back below.
SHADOW_BACKUP="$(mktemp)"
getent shadow "${IMGUSER}" | cut -d: -f2 > "${SHADOW_BACKUP}"
chmod 600 "${SHADOW_BACKUP}"

cleanup_build_helpers() {
	rm -f /usr/local/bin/whiptail \
		/usr/local/bin/debconf-apt-progress \
		/usr/local/bin/systemctl \
		/etc/sudoers.d/099-sd-image-build \
		/tmp/wfpiconsole-install.sh
	if [ -n "${SHADOW_BACKUP:-}" ] && [ -f "${SHADOW_BACKUP}" ]; then
		usermod -p "$(cat "${SHADOW_BACKUP}")" "${IMGUSER}"
		rm -f "${SHADOW_BACKUP}"
	fi
}
trap cleanup_build_helpers EXIT

install -d -m 755 /usr/local/bin

# Dialog stand-in: the installer shows one whiptail message box at the start.
cat > /usr/local/bin/whiptail <<'EOF'
#!/bin/sh
# Build-only stand-in. Skip interactive dialog boxes.
exit 0
EOF

# Progress stand-in: run the apt-get command after the "--" separator.
cat > /usr/local/bin/debconf-apt-progress <<'EOF'
#!/bin/sh
# Build-only stand-in. Run apt-get without the debconf progress dialog.
while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
	shift
done
[ "$#" -gt 0 ] && shift
exec "$@"
EOF

# systemd stand-in: the chroot has no running systemd. The installer only
# calls "systemctl daemon-reload" during install; all calls succeed here.
cat > /usr/local/bin/systemctl <<'EOF'
#!/bin/sh
# Build-only stand-in. Accept service calls while the image is in the chroot.
case "$1" in
	daemon-reload|start|stop|restart|reload|enable|disable|is-active|is-enabled)
		exit 0
		;;
esac
exec /usr/bin/systemctl "$@"
EOF
chmod 755 /usr/local/bin/whiptail /usr/local/bin/debconf-apt-progress /usr/local/bin/systemctl

# Temporary sudo right for the build user. It is removed by the EXIT trap.
# Keep DEBIAN_FRONTEND so apt inside sudo never opens a question dialog.
{
	echo 'Defaults env_keep += "DEBIAN_FRONTEND"'
	echo "${IMGUSER} ALL=(ALL) NOPASSWD: ALL"
} > /etc/sudoers.d/099-sd-image-build
chmod 440 /etc/sudoers.d/099-sd-image-build
visudo -cf /etc/sudoers.d/099-sd-image-build >/dev/null

TEMP_PW="$(head -c 48 /dev/urandom | base64 | tr -d '/+=' | cut -c1-32)"
echo "${IMGUSER}:${TEMP_PW}" | chpasswd
unset TEMP_PW

install -o "${IMGUSER}" -g "${IMGUSER}" -m 755 -d "${IMGHOME}"

# Run the official installer as the normal user. The installer checks that it
# is not root and calls sudo for package and service steps.
# FB Changed (20261218): use the installer script from the pinned release tag
# v26.4.2 instead of the moving main branch. The script still installs the
# latest stable PiConsole tag and the image records the installed version.
set +e
su - "${IMGUSER}" -s /bin/bash -c "cd '${IMGHOME}' && TERM=xterm DEBIAN_FRONTEND=noninteractive bash -c 'curl -fsSL --retry 3 https://raw.githubusercontent.com/peted-davis/WeatherFlow_PiConsole/v26.4.2/wfpiconsole.sh -o /tmp/wfpiconsole-install.sh && bash /tmp/wfpiconsole-install.sh install'"
PICONSOLE_RC=$?
set -e

# Remove the stand-ins and put the locked password value back now, before any
# check can fail. The EXIT trap repeats this safely if a later step stops.
cleanup_build_helpers
trap - EXIT
rm -f "${IMGHOME}/error_log" "${IMGHOME}/module_list" "${IMGHOME}/python_command"

if [ "${PICONSOLE_RC}" -ne 0 ]; then
	echo "WeatherFlow PiConsole install failed with exit code ${PICONSOLE_RC}." >&2
	exit "${PICONSOLE_RC}"
fi

echo "== 4. PiConsole service and image details =="
# FB Changed (20261218): the Pi OS wizard renames the pi account and moves its
# home folder. The service must not depend on the name "pi". User 1000 is the
# first user before and after the rename. /home/pi/wfpiconsole stays valid
# through the link that pi-home-link.service adds at boot.
sed -i 's/^User=.*$/User=1000/' /etc/systemd/system/wfpiconsole.service
grep -q '^User=1000$' /etc/systemd/system/wfpiconsole.service
grep -q '^WorkingDirectory=/home/pi/wfpiconsole$' /etc/systemd/system/wfpiconsole.service

# FB Changed (20261218): the repo belongs to user pi, but this script runs as
# root. Mark the repo as safe for this one git call so git does not refuse it
# with a "dubious ownership" error.
PICONSOLE_VERSION="$(git -c safe.directory="${IMGHOME}/wfpiconsole" -C "${IMGHOME}/wfpiconsole" describe --tags --always 2>/dev/null || echo unknown)"
. /etc/os-release
{
	# FB Changed (20261220): record the 0.0.5 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261222): record the 0.5.0 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261222): record the 0.5.1 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261222): record the 0.6.0 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261222): record the 0.6.1 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261223): record the 0.6.2 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261223): record the 0.6.3 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261224): record the 0.6.4 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261224): record the 0.6.5 version in the image file. The
	# old line is kept, commented, for history.
	# FB Changed (20261224): record the 0.6.6 version in the image file. The
	# old line is kept, commented, for history.
	# echo "tempest_dashboard=0.0.4"
	# echo "tempest_dashboard=0.0.5"
	# echo "tempest_dashboard=0.5.0"
	# echo "tempest_dashboard=0.5.1"
	# echo "tempest_dashboard=0.6.0"
	# echo "tempest_dashboard=0.6.1"
	# FB Changed (20261223): record the 0.6.3 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.6.2"
	# FB Changed (20261224): record the 0.6.4 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.6.3"
	# FB Changed (20261224): record the 0.6.5 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.6.4"
	# FB Changed (20261224): record the 0.6.6 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.6.5"
	# FB Changed (20261224): record the 0.6.7 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.6.6"
	# FB Changed (20261225): record the 0.7.1 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.7.0"
	# FB Changed (20261225): record the 0.7.2 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.7.1"
	# FB Changed (20261225): record the 0.7.3 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.7.2"
	# FB Changed (20261225): record the 0.7.4 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.7.3"
	# FB Changed (20261227): record the 0.8.1 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.7.4"
	# FB Changed (20261227): record the 0.8.2 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.1"
	# FB Changed (20261228): record the 0.8.3 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.2"
	# FB Changed (20261229): record the 0.8.4 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.3"
	# FB Changed (20261229): record the 0.8.5 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.4"
	# FB Changed (20261230): record the 0.8.6 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.5"
	# FB Changed (20261230): record the 0.8.7 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.6"
	# FB Changed (20261231): record the 0.8.8 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.7"
	# FB Changed (20261231): record the 0.8.9 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.8"
	# FB Changed (20270101): record the 0.8.10 version now. The old line is kept, commented, for history.
	# echo "tempest_dashboard=0.8.9"
	echo "tempest_dashboard=0.8.10"
	echo "wfpiconsole=${PICONSOLE_VERSION}"
	echo "base=${VERSION_CODENAME}"
} > /etc/tempest-console-image
chmod 644 /etc/tempest-console-image

echo "== 5. Desktop icons, guide, and autostart helper =="
install -m 644 "${SETUP}/tempest-dashboard.desktop" /usr/share/applications/tempest-dashboard.desktop
install -m 644 "${SETUP}/wfpiconsole.desktop" /usr/share/applications/wfpiconsole.desktop
install -m 755 "${SETUP}/tempest-dashboard-autostart" /usr/local/bin/tempest-dashboard-autostart

install -d -o "${IMGUSER}" -g "${IMGUSER}" -m 755 "${IMGHOME}/Desktop"
install -o "${IMGUSER}" -g "${IMGUSER}" -m 755 "${SETUP}/tempest-dashboard.desktop" "${IMGHOME}/Desktop/Tempest Dashboard.desktop"
install -o "${IMGUSER}" -g "${IMGUSER}" -m 755 "${SETUP}/wfpiconsole.desktop" "${IMGHOME}/Desktop/WeatherFlow PiConsole.desktop"
install -o "${IMGUSER}" -g "${IMGUSER}" -m 644 "${SETUP}/START-HERE.txt" "${IMGHOME}/Desktop/START-HERE.txt"

# FB Changed (20261220): add two desktop icons that turn Tempest Dashboard
# autostart on or off. They call the helper with --wait so the terminal window
# stays open and shows the result.
install -o "${IMGUSER}" -g "${IMGUSER}" -m 755 "${SETUP}/tempest-autostart-on.desktop" "${IMGHOME}/Desktop/Tempest Autostart On.desktop"
install -o "${IMGUSER}" -g "${IMGUSER}" -m 755 "${SETUP}/tempest-autostart-off.desktop" "${IMGHOME}/Desktop/Tempest Autostart Off.desktop"

echo "== 5b. Turn off the execute prompt for desktop icons =="
# FB Changed (20261220): libfm asks "Do you want to execute it?" when
# quick_exec is off. This applies to desktop shortcuts and executable files.
# Turn quick_exec on in the first user's config, so the preinstalled icons and
# Tempest Dashboard start with one double-click. Leave the packaged
# /etc/xdg/libfm/libfm.conf unchanged. The setting is in libfm since version
# 1.2.0. Keep this function the same as set_libfm_quick_exec in
# image/install-pi-apps.sh.
set_libfm_quick_exec() {
	local src="$1"
	local dst="$2"
	awk '
		BEGIN { done = 0; in_config = 0 }
		/^\[/ {
			if (in_config && !done) {
				print "quick_exec=1"
				done = 1
			}
			in_config = ($0 == "[config]")
		}
		in_config && /^[[:space:]]*quick_exec[[:space:]]*=/ {
			if (!done) {
				print "quick_exec=1"
				done = 1
			}
			next
		}
		{ print }
		END {
			if (!done) {
				if (!in_config) {
					print "[config]"
				}
				print "quick_exec=1"
			}
		}
	' "$src" > "$dst"
}

LIBFM_TMP="$(mktemp -d)"
# FB Changed (20261220): the first user's config lives in /home/pi now and
# moves with the home folder when the first-boot wizard renames the user.
install -d -o "${IMGUSER}" -g "${IMGUSER}" -m 755 \
	"${IMGHOME}/.config" "${IMGHOME}/.config/libfm"
if [ -f "${IMGHOME}/.config/libfm/libfm.conf" ]; then
	cp "${IMGHOME}/.config/libfm/libfm.conf" "${LIBFM_TMP}/user.src"
else
	: > "${LIBFM_TMP}/user.src"
fi
set_libfm_quick_exec "${LIBFM_TMP}/user.src" "${LIBFM_TMP}/user.conf"
install -o "${IMGUSER}" -g "${IMGUSER}" -m 644 \
	"${LIBFM_TMP}/user.conf" "${IMGHOME}/.config/libfm/libfm.conf"

grep -qx 'quick_exec=1' "${IMGHOME}/.config/libfm/libfm.conf"
rm -rf "${LIBFM_TMP}"

echo "== 6. First-boot home link helper =="
install -m 755 "${SETUP}/pi-home-link.sh" /usr/local/sbin/pi-home-link.sh
install -m 644 "${SETUP}/pi-home-link.service" /etc/systemd/system/pi-home-link.service
systemctl enable pi-home-link.service
# FB Changed (20261220): install and enable the new path unit. The first-boot
# wizard can open the desktop without a reboot after it renames the user, so
# the helper must also run when /home or /etc/passwd changes. Without this,
# /home/pi is missing in the first desktop session and the desktop entries
# point to a program that the system cannot find.
install -m 644 "${SETUP}/pi-home-link.path" /etc/systemd/system/pi-home-link.path
systemctl enable pi-home-link.path

echo "== 7. Clean up build files =="
rm -rf "${SETUP}"
apt-get clean
