#!/bin/sh
# Runs a command without access to the desktop, to controllers or to system services.
# Nothing is run if this is not possible.
set -eu

is_isolated() {
	for path in /dev/input/* /dev/hidraw* /dev/uinput /run/dbus/system_bus_socket /tmp/.X11-unix/*; do
		[ ! -e "$path" ] || return 1
	done
}

if [ "${1:-}" != "--inside" ]; then
	if is_isolated; then
		# This is already the case in a container
		root=$(mktemp -d)
		trap 'rm -rf "$root"' EXIT
		HOME=$root "$0" --inside "$@"
		exit
	fi
	if ! command -v bwrap >/dev/null; then
		echo "Tests need bubblewrap to be isolated from your desktop." >&2
		exit 1
	fi
	exec bwrap --unshare-all --die-with-parent --new-session \
		--ro-bind / / --dev /dev --proc /proc --tmpfs /run --tmpfs /tmp --dir /tmp/home \
		--bind "$PWD" "$PWD" --chdir "$PWD" --setenv HOME /tmp/home \
		"$(realpath "$0")" --inside "$@"
fi
shift

if ! is_isolated; then
	echo "Unable to isolate the tests from your desktop." >&2
	exit 1
fi
mkdir -p -m 700 "$HOME/run"
exec env -u DISPLAY -u WAYLAND_DISPLAY -u XDG_DATA_HOME -u XDG_CONFIG_HOME -u XDG_CACHE_HOME \
	-u XDG_STATE_HOME -u XDG_SESSION_ID \
	XDG_RUNTIME_DIR="$HOME/run" OPENXMBUI_TEST=1 \
	DBUS_SESSION_BUS_ADDRESS="unix:path=$HOME/run/none" \
	DBUS_SYSTEM_BUS_ADDRESS="unix:path=$HOME/run/none" "$@"
