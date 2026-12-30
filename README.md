# <img src="screenshots/iconcloseupwaybar.png" width="46" alt="Waybar icon"> Lain on Hyprland

My Hyprland inspired by *Serial Experiments Lain*.

![Desktop with Waybar above a blue-toned Lain wallpaper](screenshots/desktop.png)

## Screenshots

| Rofi · Tabs | Rofi · Icons |
| --- | --- |
| ![Rofi app list](screenshots/rofitabs.png) | ![Rofi icon grid](screenshots/rofiicons.png) |
| **Kitty + Fastfetch** | **SwayNC** |
| ![Fastfetch with Lain in ASCII art](screenshots/fastfetch.png) | ![Notification center](screenshots/swaync.png) |
| **SDDM** | **Hyprlock** |
| ![Login screen](screenshots/sddm.png) | ![Lock screen](screenshots/lockscreen.png) |

![Six-button wlogout power menu](screenshots/wlogout.png)

## Setup notes

- Back up your dotfiles, then copy the configs you want from [`.config`](.config) to `~/.config`. Keep [`lain/`](.config/lain) there too. It contains the wallpaper and artwork.
- Run `hyprctl monitors` and update the outputs in [hyprland.lua](.config/hypr/hyprland.lua#L30). My second monitor sits above my laptop.
- The colors are included. To generate a new palette, run `matugen image /path/to/wallpaper.jpg`.
- For the animated power menu, [build my version of wlogout](src/wlogout/README.md). The launcher looks for it at `~/.local/bin/wlogout`.
- The [SDDM theme](sddm/lain) goes in `/usr/share/sddm/themes/lain/` and [10-lain-theme.conf](sddm/10-lain-theme.conf) goes in `/etc/sddm.conf.d/`.

## Keybinds

| Shortcut | Action |
| --- | --- |
| `Super + T` | Open Kitty |
| `Super + R` | Open Rofi |
| `Super + Shift + E` | Open Dolphin |
| `Super + E` | Open Yazi (Legacy file manager) |
| `Super + V` | Clipboard history |
| `Super + Q` | Close window |
| `Super + L` | Lock screen |
| `Alt + F4` | Power menu |

## Credits

- [HyDE](https://github.com/HyDE-Project/HyDE) for the wlogout assets and layout.
- [Kawaiki](https://github.com/lucidtanooki/plasma-login-kawaiki) for the original SDDM theme.

## License

My dotfiles are under the [MIT License](LICENSE). The [SDDM theme](sddm/lain/COPYING), [wlogout](src/wlogout/LICENSE) and third-party assets retain their original licenses.
