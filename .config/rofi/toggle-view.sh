#!/usr/bin/env bash
set -euo pipefail
# Called only by this launcher's Rofi on its view-switch action.
[[ "${ROFI_LAIN_PID:-}" =~ ^[0-9]+$ && "$ROFI_LAIN_PID" -gt 1 ]] || exit 1
[[ -n "${ROFI_LAIN_REQUEST:-}" && -f "$ROFI_LAIN_REQUEST" ]] || exit 1
rofi_lain_executable="$(readlink -- "/proc/$ROFI_LAIN_PID/exe")"
[[ "${rofi_lain_executable##*/}" == rofi ]] || exit 1
rofi_lain_next=icons
[[ "${ROFI_LAIN_VIEW:-tabs}" != icons ]] || rofi_lain_next=tabs
printf '%s\n' "$rofi_lain_next" > "$ROFI_LAIN_REQUEST"
kill -TERM "$ROFI_LAIN_PID"
