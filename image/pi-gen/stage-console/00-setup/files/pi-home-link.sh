#!/bin/bash
# FB Changed (20261218): created this script. The Raspberry Pi OS first-boot
# wizard renames the "pi" account and moves its home folder. PiConsole's
# environment, its service and the desktop launchers use /home/pi. After the
# rename this script adds a link from /home/pi to the real home folder of the
# first user (user id 1000), so every stored path keeps working. It runs at
# each boot and does nothing when /home/pi already exists.
set -u

entry="$(getent passwd 1000)" || exit 0
home="$(printf '%s\n' "${entry}" | cut -d: -f6)"

if [ -z "${home}" ] || [ "${home}" = "/home/pi" ]; then
	exit 0
fi

# Only link a normal home folder below /home.
case "${home}" in
	/home/*) ;;
	*) exit 0 ;;
esac

if [ -d "${home}" ] && [ ! -e /home/pi ] && [ ! -L /home/pi ]; then
	if ! ln -s "${home}" /home/pi; then
		echo "pi-home-link: could not link /home/pi to ${home}" >&2
		exit 1
	fi
fi
exit 0
