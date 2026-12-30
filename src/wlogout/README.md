# Local wlogout build
Source: https://github.com/ArtsyMacaw/wlogout (master, downloaded 2026-10-04).
The original source is preserved as main.upstream.c.
Changes: clear initial button focus; select the first button on initial arrow/Tab input.
Later arrows use normal GTK navigation. Mouse and action shortcuts stay available.
Installed to ~/.local/bin/wlogout; the package binary remains at /usr/bin/wlogout.
Build: gcc -O2 -DLAYERSHELL main.c -o ~/.local/bin/wlogout $(pkg-config --cflags --libs gtk+-3.0 gtk-layer-shell-0)

Animated layout: animated-grid.h holds a fixed-size three-column partition.
Focused/hovered tiles grow 15% in width and 25% in height with smooth easing over 260ms.
Adjacent columns share the width reduction; the same-column sibling gives up height.
The distant column is unchanged for an edge selection. Clearing selection restores equal cells.
Only actual pointer motion takes control away from keyboard navigation.
Tuning: growth_width, growth_height, and animation_seconds in animated-grid.h.

Focus cue: a selected CSS class follows the same keyboard/mouse selection as the layout; its border is brighter with a soft pink glow.
