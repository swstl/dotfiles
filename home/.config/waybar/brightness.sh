#!/bin/sh
# Per-monitor brightness for waybar over DDC/CI (ddcci backlight devices, see system/99-ddcci.rules).
#   brightness.sh          print JSON for the bar's own monitor ($WAYBAR_OUTPUT_NAME, set by waybar);
#                          empty output hides the module (monitor without a ddcci device)
#   brightness.sh 7%+|7%-  change the focused monitor (follow_mouse = the one under the cursor).
#                          Waybar does not tell scroll commands which bar was scrolled.

map=${XDG_RUNTIME_DIR:-/tmp}/waybar-ddcci-map # "<connector> <i2c bus>" lines; runtime dir resets each boot

# ddcutil detect takes ~3 s: run it once per boot, and only one bar at a time
exec 9>"$map.lock"
flock 9
[ -s "$map" ] || ddcutil detect --terse 2>/dev/null | awk '
    /I2C bus:/       { sub(/.*i2c-/, ""); bus = $0 }
    /DRM connector:/ { sub(/.*card[0-9]+-/, ""); print $0, bus }' >"$map"
flock -u 9

dev_for() {
    bus=$(awk -v o="$1" '$1 == o { print $2 }' "$map")
    [ -n "$bus" ] && [ -d "/sys/class/backlight/ddcci$bus" ] && echo "ddcci$bus"
}

if [ -z "$1" ]; then
    dev=$(dev_for "$WAYBAR_OUTPUT_NAME") || { echo; exit; }
    # `brightness` is the cached value; `actual_brightness` would query the monitor over DDC
    b=$(cat "/sys/class/backlight/$dev/brightness")
    p=$((b * 100 / $(cat "/sys/class/backlight/$dev/max_brightness")))
    printf '{"text": "%s", "percentage": %s, "tooltip": "%s"}\n' "$p" "$p" "$WAYBAR_OUTPUT_NAME"
else
    dev=$(dev_for "$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')") || exit
    # already at the limit: send nothing to the monitor
    b=$(cat "/sys/class/backlight/$dev/brightness")
    case $1 in
    *+) [ "$b" -ge "$(cat "/sys/class/backlight/$dev/max_brightness")" ] && exit ;;
    *-) [ "$b" -le 0 ] && exit ;;
    esac
    # a DDC write takes ~65 ms; drop presses that arrive meanwhile (held key/fast scroll) instead of queueing them
    flock -n "$map.$dev.lock" brightnessctl -q -d "$dev" set "$1" || exit
    pkill -RTMIN+8 -x waybar # signal 8 = custom/brightness: redraw
fi
