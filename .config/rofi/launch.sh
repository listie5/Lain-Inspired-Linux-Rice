#!/usr/bin/env bash
set -euo pipefail
rofi_lain_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
rofi_lain_cache="${XDG_CACHE_HOME:-$HOME/.cache}/rofi-lain"

# Rofi percentages use the area left after panels. In Hyprland, derive
# a compact window: 53.3333% width and 50.8333% height in logical pixels.
# Override with e.g. ROFI_LAIN_WIDTH=1100px ROFI_LAIN_HEIGHT=700px.
if command -v hyprctl >/dev/null && command -v python3 >/dev/null; then
    if rofi_lain_size="$(hyprctl -j monitors 2>/dev/null | python3 -c '
import json, sys
monitors = json.load(sys.stdin)
m = next((m for m in monitors if m.get("focused")), monitors[0])
w, h = m["width"], m["height"]
if m.get("transform", 0) % 2:
    w, h = h, w
scale = m.get("scale", 1)
print(f"{round(w / scale * 8 / 15)}px {round(h / scale * 61 / 120)}px")
' 2>/dev/null)"; then
        read -r rofi_lain_width rofi_lain_height <<< "$rofi_lain_size"
        export ROFI_LAIN_WIDTH="${ROFI_LAIN_WIDTH:-$rofi_lain_width}"
        export ROFI_LAIN_HEIGHT="${ROFI_LAIN_HEIGHT:-$rofi_lain_height}"
    fi
fi
mkdir -p "$rofi_lain_cache"
rofi_lain_view="${ROFI_LAIN_VIEW:-}"
if [[ -z "$rofi_lain_view" && -f "$rofi_lain_cache/view" ]]; then
    read -r rofi_lain_view < "$rofi_lain_cache/view" || true
fi
[[ "$rofi_lain_view" == icons ]] || rofi_lain_view=tabs

# Use a separate request file for each invocation, so the switch button
# only restarts its own launcher. Application launching stays native drun.
rofi_lain_request="$(mktemp "$rofi_lain_cache/.view-request.XXXXXXXX")"
trap 'rm -f -- "$rofi_lain_request"' EXIT
rofi_lain_pid=""
trap '[[ -z "$rofi_lain_pid" ]] || kill -TERM "$rofi_lain_pid" 2>/dev/null || true; exit 143' TERM
trap '[[ -z "$rofi_lain_pid" ]] || kill -TERM "$rofi_lain_pid" 2>/dev/null || true; exit 130' INT

while true; do
    : > "$rofi_lain_request"
    rofi_lain_theme="$rofi_lain_dir/theme.rasi"
    [[ "$rofi_lain_view" != icons ]] || rofi_lain_theme="$rofi_lain_dir/icon-view.rasi"
    (
        export ROFI_LAIN_VIEW="$rofi_lain_view"
        export ROFI_LAIN_REQUEST="$rofi_lain_request"
        export ROFI_LAIN_PID="$BASHPID"
        exec rofi -config "$rofi_lain_dir/config.rasi" -theme "$rofi_lain_theme" \
            -on-mode-changed "$rofi_lain_dir/toggle-view.sh" "$@" -show drun
    ) &
    rofi_lain_pid=$!
    rofi_lain_status=0
    wait "$rofi_lain_pid" || rofi_lain_status=$?
    rofi_lain_pid=""
    if [[ -s "$rofi_lain_request" ]]; then
        read -r rofi_lain_next < "$rofi_lain_request" || true
        case "$rofi_lain_next" in
            tabs|icons)
                rofi_lain_view="$rofi_lain_next"
                printf '%s\n' "$rofi_lain_view" > "$rofi_lain_cache/view"
                continue
                ;;
        esac
    fi
    exit "$rofi_lain_status"
done
