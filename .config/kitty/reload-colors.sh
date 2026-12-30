#!/bin/sh
# Keep the active applications and their rendered output intact.
exec python3 "$HOME/.config/kitty/reload-colors.py" "$@"
