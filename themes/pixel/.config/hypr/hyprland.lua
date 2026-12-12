-- =====================================================================
--  SKYRIM RICE · PIXEL PASS · Hyprland (Lua API, Hyprland >= 0.57)
--  16-colour palette, 2px frames, 8px grid. No blur, no rounding.
--  Docs: https://wiki.hypr.land/
-- =====================================================================

local mainMod   = "SUPER"
local configHome = os.getenv("XDG_CONFIG_HOME")
    or ((os.getenv("HOME") or "") .. "/.config")
local helpers   = configHome .. "/skyrim-rice/scripts"
local terminal  = helpers .. "/terminal.sh"
local rofi      = helpers .. "/rofi-x11.sh"
local menu      = rofi .. " -show drun"
local windowMenu = rofi .. " -show windows"
local wallpaperMenu = helpers .. "/wallpicker.sh"
local shouts    = rofi .. " -show shouts"
local fileMgr   = "env QT_QPA_PLATFORMTHEME=kde QT_QPA_PLATFORMTHEME_QT6=kde dolphin"
local hold      = configHome .. "/waybar/scripts/hold.py"
local themeSwitch = configHome .. "/skyrim-rice/switch-theme.sh"
local keys      = rofi .. " -show keys -config " .. configHome .. "/rofi/keys.rasi"

local function is_plugin_loaded(name)
    for _, plugin in pairs(hl.get_loaded_plugins()) do
        if plugin.name == name then
            return true
        end
    end
    return false
end

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd(helpers .. "/load-plugins.sh")
    hl.exec_cmd("waybar")
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("command -v swaync >/dev/null 2>&1 && swaync")
    hl.exec_cmd(helpers .. "/clipboard.sh watch")
    hl.exec_cmd(hold .. " --reapply")
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "skyrim-pixel")
hl.env("HYPRCURSOR_THEME", "skyrim-pixel")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("GTK_THEME", "Adwaita:dark")
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct")
hl.env("QT_QPA_PLATFORMTHEME_QT6", "qt6ct")

-- The screenshot bind uses grim; Hyprland 0.57 denies screencopy by default.
hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")

-- Pin WezTerm to this rice's theme. Without this, a WEZTERM_CONFIG_FILE
-- exported by another dotfiles tree (the usual reason) wins over
-- ~/.config/wezterm/wezterm.lua and the rice never appears.
do
    hl.env("WEZTERM_CONFIG_FILE", configHome .. "/wezterm/wezterm.lua")
end

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
    general = {
        gaps_in  = 0,
        gaps_out = 0,

        border_size = 0,

        col = {
            active_border   = "rgba(00000000)",
            inactive_border = "rgba(00000000)",
        },

        resize_on_border = true,
        allow_tearing    = false,
        layout           = "dwindle",
    },

    decoration = {
        rounding = 0,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        dim_inactive = false,

        shadow = {
            enabled = false,
        },

        blur = {
            enabled = false,
        },
    },

    animations = {
        enabled = true,
    },
})

-- The grand frame is compositor-drawn by imgborders; the built-in border is
-- transparent so the generated 9-slice stone frame is the only window edge.
if is_plugin_loaded("imgborders") then
    hl.config({
        plugin = {
            imgborders = {
                image = configHome .. "/hypr/assets/grand-frame.png",
                sizes = 300,
                insets = 0,
                scale = 0.085,
                smooth = false,
                blur = false,
            },
        },
    })
end

-- Motion: hard linear snaps. Pixel art has no soft easing.
hl.curve("pixel", { type = "bezier", points = { {0, 0}, {1, 1} } })

hl.animation({ leaf = "global",        enabled = true, speed = 10, bezier = "pixel" })
hl.animation({ leaf = "windows",       enabled = true, speed = 10, bezier = "pixel" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 10, bezier = "pixel", style = "popin 100%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 10, bezier = "pixel", style = "popin 100%" })
hl.animation({ leaf = "fade",          enabled = true, speed = 10, bezier = "pixel" })
hl.animation({ leaf = "layers",        enabled = true, speed = 10, bezier = "pixel" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 10, bezier = "pixel", style = "slide" })

hl.config({
    dwindle = {
        preserve_split = true,
    },
})

hl.config({
    master = {
        new_status = "master",
    },
})

----------------
----  MISC  ----
----------------

hl.config({
    misc = {
        force_default_wallpaper    = 0,
        disable_hyprland_logo      = true,
        disable_splash_rendering   = true,
        focus_on_activate          = true,
        -- A killed locker leaves the session lock held; allow a fresh
        -- hyprlock to take over the stale lock (SUPER+SHIFT+L restarts it).
        allow_session_lock_restore = true,
        session_lock_xray          = true,
        session_lock_blur          = false,
    },
})

----------------
---- LAYERS ----
----------------

hl.config({
    layers = {
        allow_new_top_layers_over_existing_fullscreen = true,
    },
})

---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout = "us",

        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll = true,
        },
    },
})

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

---------------------
---- KEYBINDINGS ----
---------------------

hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal), { description = "OPEN TERMINAL" })
hl.bind(mainMod .. " + Q",      hl.dsp.window.close(), { description = "CLOSE WINDOW" })
hl.bind(mainMod .. " + M",      hl.dsp.exit(), { description = "EXIT HYPRLAND" })
hl.bind(mainMod .. " + E",      hl.dsp.exec_cmd(fileMgr), { description = "OPEN FILE MANAGER" })
hl.bind(mainMod .. " + R",      hl.dsp.exec_cmd(menu), { description = "OPEN LAUNCHER" })
hl.bind(mainMod .. " + TAB",    hl.dsp.exec_cmd(windowMenu), { description = "WINDOW SWITCHER" })
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd(wallpaperMenu), { description = "WALLPAPER ATLAS" })
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd(shouts), { description = "SHOUTS" })
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.exec_cmd(keys), { description = "KEYS OF FATE" })
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd(themeSwitch .. " next"), { description = "NEXT THEME" })
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd(helpers .. "/clipboard.sh show"), { description = "CLIPBOARD HISTORY" })
hl.bind(mainMod .. " + L",      hl.dsp.exec_cmd("hyprlock"), { description = "LOCK SCREEN" })
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd(helpers .. "/recover-lock.sh"), { locked = true, description = "RESTART LOCK SCREEN" })
hl.bind(mainMod .. " + F",      hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "TOGGLE FULLSCREEN" })
hl.bind(mainMod .. " + V",      hl.dsp.window.float({ action = "toggle" }), { description = "TOGGLE FLOATING" })
hl.bind(mainMod .. " + P",      hl.dsp.window.pseudo(), { description = "TOGGLE PSEUDO" })
hl.bind(mainMod .. " + J",      hl.dsp.layout("togglesplit"), { description = "TOGGLE SPLIT" })

-- Focus / move windows
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }), { description = "FOCUS LEFT" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "FOCUS RIGHT" })
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }), { description = "FOCUS UP" })
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }), { description = "FOCUS DOWN" })

hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }), { description = "MOVE WINDOW LEFT" })
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }), { description = "MOVE WINDOW RIGHT" })
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }), { description = "MOVE WINDOW UP" })
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }), { description = "MOVE WINDOW DOWN" })

-- Holds: SUPER + [1-8], move with SHIFT. Each workspace owns one hold.
for i = 1, 8 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }), { description = "FOCUS HOLD " .. i })
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "SEND TO HOLD " .. i })
end

-- Scratchpad
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"), { description = "TOGGLE SCRATCHPAD" })
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), { description = "SEND TO SCRATCHPAD" })

-- Scroll through workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "NEXT HOLD" })
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }), { description = "PREVIOUS HOLD" })

-- Drag / resize with the mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "DRAG WINDOW" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "RESIZE WINDOW" })

-- Screenshots: region, full screen, save to Pictures.
hl.bind("PRINT",         hl.dsp.exec_cmd(helpers .. "/screenshot.sh region"), { description = "SCREENSHOT REGION" })
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd(helpers .. "/screenshot.sh full"),   { description = "SCREENSHOT FULL" })
hl.bind(mainMod .. " + PRINT", hl.dsp.exec_cmd(helpers .. "/screenshot.sh save"), { description = "SCREENSHOT SAVE" })

-- Media keys
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(helpers .. "/osd.sh volume-up"),   { locked = true, repeating = true, description = "RAISE VOLUME" })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(helpers .. "/osd.sh volume-down"), { locked = true, repeating = true, description = "LOWER VOLUME" })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(helpers .. "/osd.sh volume-mute"), { locked = true, repeating = true, description = "MUTE AUDIO" })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(helpers .. "/osd.sh mic-mute"),    { locked = true, repeating = true, description = "MUTE MICROPHONE" })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(helpers .. "/osd.sh brightness-up"),   { locked = true, repeating = true, description = "RAISE BRIGHTNESS" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(helpers .. "/osd.sh brightness-down"), { locked = true, repeating = true, description = "LOWER BRIGHTNESS" })

hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true, description = "NEXT TRACK" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "PLAY / PAUSE" })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "PLAY / PAUSE" })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true, description = "PREVIOUS TRACK" })

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

hl.window_rule({
    name  = "float-pavucontrol",
    match = { class = "^(pavucontrol)$" },
    float = true,
})

hl.window_rule({
    name  = "float-nm-connection-editor",
    match = { class = "^(nm-connection-editor)$" },
    float = true,
})

hl.window_rule({
    name = "float-control-center",
    match = { class = "^(org.skyrim.ControlCenter)$" },
    float = true,
    move  = "monitor_w-446 40",
})

hl.window_rule({
    name = "float-calendar",
    match = { class = "^(org.skyrim.Calendar)$" },
    float = true,
    move  = "monitor_w-446 40",
})


hl.window_rule({
    name = "float-workspace-atlas",
    match = { class = "^(org.skyrim.rice.Atlas)$" },
    float = true,
    center = true,
    size = "1600 900",
    dim_around = true,
})

hl.window_rule({
    name  = "float-blueman-manager",
    match = { class = "^(blueman-manager)$" },
    float = true,
})

-- The launcher is a managed XWayland toplevel (rofi -normal-window) so
-- imgborders decorates it with the same stone frame as every window.
hl.window_rule({
    name  = "rofi-journal",
    match = { class = "^Rofi$" },
    float = true,
    center = true,
    size = "700 520",
    dim_around = true,
})

----------------
---- LAYER RULES ----
----------------

-- Layers are opaque. The journal dims the scene around it; nothing blurs.
hl.layer_rule({
    name       = "dim-behind-journal",
    match      = { namespace = "^rofi$" },
    dim_around = true,
})

-- The active hold's name and its scene travel together. The wallpaper is
-- swapped through hyprpaper's IPC; the helper retries until the daemon is up.
hl.on("workspace.active", function(ws)
    if not ws or not ws.id then
        return
    end
    if ws.id >= 1 and ws.id <= 8 then
        hl.exec_cmd(hold .. " " .. tostring(ws.id))
    end
end)
