#!/bin/sh
# Always start a new display and private XFCE settings.
set -eu
base=$(mktemp -d)
trap 'rm -rf "$base"' EXIT HUP INT TERM
mkdir "$base/config" "$base/cache" "$base/runtime" "$base/data"
chmod 700 "$base/runtime"
env -u SESSION_MANAGER -u DBUS_SESSION_BUS_ADDRESS -u WAYLAND_DISPLAY \
    XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache" \
    XDG_RUNTIME_DIR="$base/runtime" XDG_DATA_HOME="$base/data" \
    LIBGL_ALWAYS_SOFTWARE=1 SDL_VIDEO_DRIVER=x11 SDL_VIDEODRIVER=x11 \
    PXDE_DESKTOP_TEST_WINDOW=1 \
    xvfb-run -a -s '-screen 0 1280x800x24' dbus-run-session -- sh -eu -c '
        xfwm4 --compositor=off >/dev/null 2>&1 &
        wm=$!
        trap "kill $wm 2>/dev/null || :; wait $wm 2>/dev/null || :" EXIT
        i=0
        until xprop -root _NET_SUPPORTING_WM_CHECK | grep -q "window id # 0x"; do
            i=$((i+1)); [ "$i" -lt 100 ] || exit 1
            sleep 0.1
        done
        prove -b t/02-window.t
    '
