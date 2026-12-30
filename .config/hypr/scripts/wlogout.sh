#!/bin/sh
# HyDE layout_1: six buttons, with spacing scaled to the focused monitor.
set -eu
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/wlogout-$(id -u).lock"
flock -n 9 || exit 0
confDir="$HOME/.config/wlogout"
monitor=$(hyprctl -j monitors 2>/dev/null | jq -r 'first(.[] | select(.focused)) | "\(.width) \(.height) \(.scale)"' 2>/dev/null) || monitor="1920 1080 1"
read -r width height scale <<MONITOR
$monitor
MONITOR
case "$width:$height:$scale" in
    *[!0-9.:]*|:|*:|:*) width=1920; height=1080; scale=1 ;;
esac
mgn=$(awk -v height="$height" -v scale="$scale" 'BEGIN {if(scale<=0)scale=1; printf "%d", height * .28 / scale}')
hvr=$(awk -v height="$height" -v scale="$scale" 'BEGIN {if(scale<=0)scale=1; printf "%d", height * .23 / scale}')
horizontal=$(awk -v width="$width" -v scale="$scale" 'BEGIN {if(scale<=0)scale=1; printf "%d", width * .117 / scale}')
side_mgn=0
fntSize=$(awk -v height="$height" -v scale="$scale" 'BEGIN {if(scale<=0)scale=1; printf "%d", height * .0185 / scale}')
BtnCol=white
active_rad=50
button_rad=80
export side_mgn mgn hvr fntSize BtnCol active_rad button_rad
# Render the HyDE template into the default CSS so direct launches also work.
envsubst '${HOME} ${side_mgn} ${mgn} ${hvr} ${fntSize} ${BtnCol} ${active_rad} ${button_rad}' \
    < "$confDir/style_1.css" > "$confDir/style.css"
export GDK_BACKEND=wayland
# Use a stronger blur only while the menu is visible, then restore it.
old_passes=$(hyprctl -j getoption decoration:blur:passes 2>/dev/null | jq -r '.int' 2>/dev/null) || old_passes=""
menu_pid=""
cleanup() {
    if [ -n "$menu_pid" ] && kill -0 "$menu_pid" 2>/dev/null; then
        kill "$menu_pid" 2>/dev/null || true
        wait "$menu_pid" 2>/dev/null || true
    fi
    case "$old_passes" in
        ''|*[!0-9]*) ;;
        *) hyprctl eval "hl.config({ decoration = { blur = { passes = $old_passes } } })" >/dev/null 2>&1 || true ;;
    esac
}
trap cleanup 0
trap 'exit 0' HUP INT TERM
case "$old_passes" in
    ''|*[!0-9]*) ;;
    *) hyprctl eval 'hl.config({ decoration = { blur = { passes = 3 } } })' >/dev/null 2>&1 || true ;;
esac
"$HOME/.local/bin/wlogout" --protocol layer-shell -b 6 -c 0 -r 0 -m 0 -L "$horizontal" -R "$horizontal" \
    --layout "$confDir/layout_1" --css "$confDir/style.css" &
menu_pid=$!
wait "$menu_pid"
