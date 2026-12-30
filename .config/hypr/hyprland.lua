
local colorsPath = os.getenv("HOME") .. "/.config/hypr/matugen-colors.conf"
pcall(package.searchers[2], colorsPath)
local colors = {}
for rawLine in io.lines(colorsPath) do
    local line = rawLine:gsub("#.*$", "")
    local name, value = line:match("^%s*%$([%w_]+)%s*=%s*(.-)%s*$")
    if name then
        colors[name] = value
    elseif line:match("%S") then
        error("Unsupported Matugen color directive: " .. line)
    end
end
local function color(name)
    return assert(colors[name], "Missing Matugen variable: $" .. name)
end
local function gradient(name)
    local entries, angle = {}, nil
    for token in color(name):gmatch("%S+") do
        local degrees = token:match("^([%d%.%-]+)deg$")
        if degrees then
            angle = assert(tonumber(degrees))
        else
            entries[#entries + 1] = token
        end
    end
    return { colors = entries, angle = angle or 0 }
end

-- MONITORS
-- Run `hyprctl monitors all` to see output names and supported modes.
-- Set the two output names here. Workspace rules and Hyprexpo use them too.
-- For one screen, leave secondaryOutput set to an unused connector.
local primaryOutput = "eDP-1"
local secondaryOutput = "HDMI-A-1"
--
-- Adjust mode (width x height @ Hz) and scale for each display. Positions
-- use logical pixels. Here the external screen sits 1080 pixels above the
-- primary. To put it on the right, use 1920x0 (2880 / 1.5 = 1920).
hl.monitor({ output = primaryOutput, mode = "2880x1800@60", position = "0x0", scale = 1.5 })
hl.monitor({ output = secondaryOutput, mode = "1920x1080@60", position = "0x-1080", scale = 1 })

-- Hyprexpo needs numeric workspace IDs. Reserve a separate range for HDMI.
local hdmiWorkspaceBase = 10000
local function hdmiWorkspaceSlot(workspace)
    if workspace.id and workspace.id > hdmiWorkspaceBase then
        return workspace.id - hdmiWorkspaceBase
    end
    return tonumber(workspace.name:match("^HDMI%-(%d+)$"))
end

-- Hyprland moves workspaces off the disconnected output before the layout settles.
local function mergeDisconnectedHdmiWorkspaces()
    if hl.get_monitor(secondaryOutput) or not hl.get_monitor(primaryOutput) then
        return
    end

    local lastNumber = 0
    local migrated = {}
    local active = hl.get_active_workspace(primaryOutput)
    local activeSlot = active and hdmiWorkspaceSlot(active)
    for _, workspace in ipairs(hl.get_workspaces()) do
        local slot = hdmiWorkspaceSlot(workspace)
        if not slot and workspace.id and workspace.id > 0 then
            lastNumber = math.max(lastNumber, workspace.id)
        end
        if slot and workspace.monitor and workspace.monitor.name == primaryOutput then
            local windows = hl.get_workspace_windows(workspace)
            if #windows > 0 then
                migrated[#migrated + 1] = { slot = tonumber(slot), windows = windows }
            end
        end
    end

    table.sort(migrated, function(left, right) return left.slot < right.slot end)
    local focusNumber = math.max(1, lastNumber)
    for index, entry in ipairs(migrated) do
        local target = lastNumber + index
        for _, window in ipairs(entry.windows) do
            hl.dispatch(hl.dsp.window.move({
                window = window,
                workspace = target,
                follow = false,
            }))
        end
        if entry.slot == activeSlot then
            focusNumber = target
        end
    end
    if activeSlot then
        hl.dispatch(hl.dsp.focus({ workspace = focusNumber }))
    end
end

hl.on("monitor.layout_changed", mergeDisconnectedHdmiWorkspaces)
hl.on("config.reloaded", function()
    if not hl.get_monitor(secondaryOutput) then
        mergeDisconnectedHdmiWorkspaces()
        return
    end
    local active = hl.get_active_workspace(secondaryOutput)
    for _, workspace in ipairs(hl.get_workspaces()) do
        local slot = not (workspace.id and workspace.id > 0) and hdmiWorkspaceSlot(workspace)
        if slot then
            local target = hdmiWorkspaceBase + slot
            for _, window in ipairs(hl.get_workspace_windows(workspace)) do
                hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = false }))
            end
        end
    end
    if active and not (active.id and active.id > 0) then
        local slot = hdmiWorkspaceSlot(active)
        if slot then
            hl.dispatch(hl.dsp.focus({ workspace = hdmiWorkspaceBase + slot }))
        end
    end
end)

-- VARIABLES / ENVIRONMENT
local mainMod = "SUPER"
hl.env("QT_QPA_PLATFORMTHEME", "kde")

-- INPUT / GENERAL / DECORATION / MISCELLANEOUS / LAYOUT
hl.config({
    -- Whole-monitor redraws prevent stale/flickering bars on the mirrored output.
    debug = { damage_tracking = 1 },
    -- Keep software cursors enabled after reloads to avoid a stuck mirror cursor.
    cursor = { no_hardware_cursors = 1 },
    input = {
        follow_mouse = 1,
        kb_layout = "us,cz",
        kb_options = "grp:alt_shift_toggle",
        touchpad = {
            natural_scroll = true,
            tap_to_click = true,
            scroll_factor = 0.5,
        },
    },
    general = {
        gaps_in = 7,
        gaps_out = 0,
        border_size = 2,
        col = {
            active_border = gradient("mat_active_border"),
            inactive_border = color("mat_outline"),
        },
        layout = "dwindle",
    },
    decoration = { rounding = 5 },
    animations = { enabled = true },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
    },
    dwindle = { preserve_split = true },
})

-- ANIMATIONS
hl.curve("myBezier", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.05} } })
hl.animation({ leaf = "windows", enabled = true, speed = 7, bezier = "myBezier" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 7, bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "default" })

-- AUTOSTART / LAIN STARTUP
-- hyprland.start is the installed example's equivalent of exec-once.
hl.on("hyprland.start", function()
    -- static wallpaper/hyprpaper
    hl.exec_cmd([[hyprpaper -c ~/.config/hypr/hyprpaper.conf]])
    hl.exec_cmd([[systemctl --user import-environment WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP && systemctl --user restart waybar.service]])
    hl.exec_cmd([[swaync]])
    hl.exec_cmd([[nm-applet --indicator]])
    hl.exec_cmd([[clipse -listen]])
    hl.exec_cmd([[wl-paste --type text --watch cliphist store]])
    hl.exec_cmd([[wl-paste --type image --watch cliphist store]])
    hl.exec_cmd([[systemctl --user start hyprpolkitagent]])
    hl.exec_cmd([[hypridle]])
    hl.exec_cmd([[hyprpm reload -n]])
    
-- LAIN DASBHAORD ON WORKSPACE 01
--    hl.exec_cmd([[kitty --class=lain-dashboard --title=lain-dashboard env LAIN_DASHBOARD=1 fish -C "fastfetch --config ~/.config/fastfetch/lain-dashboard.jsonc"]])
--    hl.exec_cmd([[kitty -o font_size=8 --class=lain-btop --title=lain-btop btop --config ~/.config/btop/lain-dashboard.conf]])
--    hl.exec_cmd([[kitty --class=lain-unimatrix --title=lain-unimatrix unimatrix -c blue -s 95]])
end)

-- APPLICATION BINDINGS
hl.bind("ALT + F4", hl.dsp.exec_cmd([[~/.config/hypr/scripts/wlogout.sh]]))
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd([[kitty]]))
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd([[brave-origin]]))
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exec_cmd([[dolphin]]))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd([[kitty yazi]]))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd([[~/.config/rofi/launch.sh]]))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd([[kitty --title=clipse clipse]]))
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd([[hyprlock]]))
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd([[kitty btop]]))

-- WORKSPACE BINDINGS 1–10 (10 uses the 0 key).
local function workspaceOnMonitor(number, monitor)
    if monitor and monitor.name == secondaryOutput then
        return hdmiWorkspaceBase + number
    end
    return number
end

local function focusWorkspaceUnderPointer(number, monitor)
    if monitor and hl.get_active_monitor().name ~= monitor.name then
        hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
    end
    hl.dispatch(hl.dsp.focus({ workspace = workspaceOnMonitor(number, monitor), on_current_monitor = true }))
end

-- Moving a window also follows it, as with movetoworkspace (not silent).
for i = 1, 10 do
    -- XKB keycodes for the physical number row, from 1 through 0.
    local key = "code:" .. (9 + i)
    hl.workspace_rule({
        workspace = tostring(hdmiWorkspaceBase + i),
        monitor = secondaryOutput,
        default = i == 1,
        default_name = "HDMI-" .. i,
    })
    hl.bind(mainMod .. " + " .. key, function()
        focusWorkspaceUnderPointer(i, hl.get_monitor_at_cursor())
    end)
    hl.bind(mainMod .. " + SHIFT + " .. key, function()
        hl.dispatch(hl.dsp.window.move({ workspace = workspaceOnMonitor(i, hl.get_active_monitor()) }))
    end)
end

-- Scroll through numbered slots, including slots beyond the number keys.
local function stepWorkspace(delta)
    local monitor = hl.get_monitor_at_cursor() or hl.get_active_monitor()
    local workspace = monitor and hl.get_active_workspace(monitor.name)
    if not workspace then
        return
    end
    local number = hdmiWorkspaceSlot(workspace) or workspace.id or 1
    local target = math.max(1, number + delta)
    focusWorkspaceUnderPointer(target, monitor)
end
hl.bind(mainMod .. " + mouse_down", function() stepWorkspace(1) end)
hl.bind(mainMod .. " + mouse_up", function() stepWorkspace(-1) end)

-- FOCUS / MOVE BINDINGS
for _, direction in ipairs({ "left", "right", "up", "down" }) do
    hl.bind(mainMod .. " + " .. direction, hl.dsp.focus({ direction = direction }))
    hl.bind(mainMod .. " + SHIFT + " .. direction, hl.dsp.window.move({ direction = direction }))
end

-- RESIZE BINDINGS (binde repeats; amounts are relative, not absolute).
hl.bind(mainMod .. " + CTRL + right", hl.dsp.window.resize({ x = 50, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + left", hl.dsp.window.resize({ x = -50, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + up", hl.dsp.window.resize({ x = 0, y = -50, relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + down", hl.dsp.window.resize({ x = 0, y = 50, relative = true }), { repeating = true })

-- WINDOW STATE BINDINGS
hl.bind(mainMod .. " + Z", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + M", hl.dsp.window.fullscreen({ mode = "maximized" }))
-- The 0.56.2 legacy dispatcher treats every mode other than "1" (including
-- the original "fullscreen, 2") as fullscreen. Preserve that behavior.
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))

-- VOLUME BINDINGS
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd([[pamixer --decrease 5]]))
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd([[pamixer --increase 5]]))
hl.bind("XF86AudioMute", hl.dsp.exec_cmd([[pamixer --toggle-mute]]))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd([[pactl set-source-mute @DEFAULT_SOURCE@ toggle]]))

-- WORKSPACE GESTURES
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- MEDIA / BRIGHTNESS BINDINGS
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd([[playerctl play-pause]]))
hl.bind("XF86AudioNext", hl.dsp.exec_cmd([[playerctl next]]))
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd([[playerctl previous]]))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd([[brightnessctl set 5%-]]))
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd([[brightnessctl set +5%]]))

-- SCREENSHOT BINDINGS (shell quoting and command substitution unchanged).
hl.bind("Print", hl.dsp.exec_cmd([[grim -g "$(slurp)" - | swappy -f -]]))
hl.bind("CTRL + Print", hl.dsp.exec_cmd([[~/.config/hypr/scripts/screenshot_window.sh]]))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd([[~/.config/hypr/scripts/screenshot_display.sh]]))

-- MOUSE BINDINGS, using the installed example's native drag dispatchers.
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- WINDOW RULES
-- Repeated names update the same rule in both the legacy and Lua APIs.
-- Keep the original sequence and fields so pin/opacity/geometry accumulate.
hl.window_rule({ name = "float-pavucontrol", match = { class = "org.pulseaudio.pavucontrol" }, float = true, pin = true, size = "550 700" })
hl.window_rule({ name = "float-bluetooth", match = { title = "bluetooth" }, float = true, pin = true, size = "800 330" })
hl.window_rule({ name = "float-clipse", match = { title = "clipse" }, float = true, pin = true, size = "743 842" })
hl.window_rule({ name = "float-dolphin", match = { class = "org.kde.dolphin" }, float = true, opacity = "0.85 override 0.85 override" })
hl.window_rule({ name = "float-pavucontrol", match = { class = "org.pulseaudio.pavucontrol" }, float = true, opacity = "0.85 override 0.85 override", size = "550 700", move = "1450 40" })
hl.window_rule({ name = "float-bluetooth", match = { title = "bluetooth" }, float = true, opacity = "0.85 override 0.85 override", size = "800 330", move = "250 70" })
hl.window_rule({ name = "float-clipse", match = { title = "clipse" }, float = true, size = "743 842", move = "780 290" })
hl.window_rule({ name = "float-dolphin", match = { class = "org.kde.dolphin" }, float = true })

-- HYPREXPO OVERVIEW
hl.config({
    plugin = {
        hyprexpo = {
            workspace_method = secondaryOutput .. " first 10001, center current",
            show_workspace_names = 1,
        },
    },
})

hl.bind(mainMod .. " + Tab", function()
    hl.plugin.hyprexpo.expo("toggle")
end)

hl.gesture({
    fingers = 3,
    direction = "up",
    action = function()
        hl.plugin.hyprexpo.expo("on")
    end
})

hl.gesture({
    fingers = 3,
    direction = "down",
    action = function()
        hl.plugin.hyprexpo.expo("cancel")
    end
})

-- LAIN WINDOW RULES
-- The three dashboard windows are stacked for a 1920x1200 logical desktop.
-- On shorter screens, reduce their heights and adjust the Y offsets in move.
-- Keep workspace 1 available even when its last window closes.
hl.workspace_rule({ workspace = "1", monitor = primaryOutput, persistent = true })

hl.window_rule({
    name = "lain-dashboard",
    match = { class = "lain-dashboard" },
    float = true,
    monitor = primaryOutput,
    workspace = "1 silent",
    size = "642 430",
    move = "15 80",
    suppress_event = "maximize fullscreen",
})

hl.window_rule({
    name = "lain-btop",
    match = { class = "lain-btop" },
    float = true,
    monitor = primaryOutput,
    workspace = "1 silent",
    size = "642 364",
    move = "15 530",
    suppress_event = "maximize fullscreen",
})

hl.window_rule({
    name = "lain-unimatrix",
    match = { class = "lain-unimatrix" },
    float = true,
    monitor = primaryOutput,
    workspace = "1 silent",
    size = "642 260",
    move = "15 914",
    suppress_event = "maximize fullscreen",
})

-- Blur the wallpaper behind the full-screen translucent logout menu.
hl.layer_rule({
    name = "wlogout-glass",
    match = { namespace = "^logout_dialog$" },
    blur = true,
    xray = true,
    ignore_alpha = 0.01,
})

-- Frosted notification center and popups; skip their fully transparent areas.
hl.layer_rule({
    name = "swaync-glass",
    match = { namespace = "^swaync-(control-center|notification-window)$" },
    blur = true,
    ignore_alpha = 0.01,
})

-- Frosted Rofi launcher, using the same compositor blur as Kitty.
hl.layer_rule({
    name = "rofi-glass",
    match = { namespace = "^rofi$" },
    blur = true,
    ignore_alpha = 0.01,
})


-- Subtle frosted Waybar; CSS tint controls its visible strength independently.
hl.layer_rule({
    name = "waybar-glass",
    match = { namespace = "^waybar$" },
    blur = true,
    ignore_alpha = 0.01,
})


-- vsc test
--hl.window_rule({
--  name = "vscode-transparency",
--    match = {
--        class = "com[.]microsoft[.]VSCode"
--    },
--    opacity = "0.9 override 0.9 override"
--})

