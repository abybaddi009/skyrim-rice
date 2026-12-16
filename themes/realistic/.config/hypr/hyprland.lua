-- =====================================================================
--  SKYRIM RICE · REALISTIC · Hyprland (Lua API, Hyprland >= 0.57)
--  Charcoal, cold steel, parchment and ember. Square corners, heavy motion.
--  Docs: https://wiki.hypr.land/
-- =====================================================================

local mainMod    = "SUPER"
local configHome = os.getenv("XDG_CONFIG_HOME")
    or ((os.getenv("HOME") or "") .. "/.config")
local helpers    = configHome .. "/skyrim-rice/scripts"
local terminal   = helpers .. "/terminal.sh"
local fileMgr    = "env QT_QPA_PLATFORMTHEME=kde QT_QPA_PLATFORMTHEME_QT6=kde dolphin"
local hold       = helpers .. "/hold.py"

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
    hl.exec_cmd("quickshell")
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("hypridle")
    hl.exec_cmd(helpers .. "/clipboard.sh watch")
    hl.exec_cmd(hold .. " --reapply")
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "skyrim-realistic")
hl.env("HYPRCURSOR_THEME", "skyrim-realistic")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("GTK_THEME", "Adwaita:dark")
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct")
hl.env("QT_QPA_PLATFORMTHEME_QT6", "qt6ct")
-- Work around NVIDIA explicit-sync semsurf fence errors that hang Wayland
-- EGL clients after suspend/resume (NVIDIA/open-gpu-kernel-modules#1586).
hl.env("__NV_DISABLE_EXPLICIT_SYNC", "1")

-- The screenshot bind uses grim; Hyprland 0.57 denies screencopy by default.
hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")

-- Pin WezTerm to this rice's theme. Without this, a WEZTERM_CONFIG_FILE
-- exported by another dotfiles tree wins over ~/.config/wezterm/wezterm.lua.
hl.env("WEZTERM_CONFIG_FILE", configHome .. "/wezterm/wezterm.lua")

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

-- nvidia_drm.fbdev=0 leaves simpledrm's framebuffer as a phantom output.
hl.monitor({
    output   = "Unknown-1",
    disabled = true,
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

 active_opacity = 1.0,
 inactive_opacity = 1.0,

 shadow = {
 enabled = false,
 },

        blur = {
            enabled  = true,
            size     = 6,
            passes   = 2,
            vibrancy = 0.15,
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
                smooth = true,
                blur = false,
            },
        },
    })
end

-- Motion: heavy, deliberate, no bounce.
hl.curve("nordic", { type = "bezier", points = { {0.22, 0.61}, {0.36, 1} } })

hl.animation({ leaf = "global",     enabled = true, speed = 8, bezier = "nordic" })
hl.animation({ leaf = "windows",    enabled = true, speed = 5, bezier = "nordic" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 5, bezier = "nordic", style = "popin 90%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 4, bezier = "nordic", style = "popin 90%" })
hl.animation({ leaf = "fade",       enabled = true, speed = 6, bezier = "nordic" })
hl.animation({ leaf = "layers",     enabled = true, speed = 5, bezier = "nordic" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "nordic", style = "fade" })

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
        force_default_wallpaper  = 0,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        focus_on_activate        = true,
        -- A killed locker leaves the session lock held; allow a fresh
        -- Quickshell session lock to take over the stale lock
        -- (SUPER+SHIFT+L restarts the Quickshell lock screen).
        allow_session_lock_restore = true,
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
        -- Caps Lock acts as Ctrl; Shift+Caps Lock still toggles Caps Lock.
        kb_options = "caps:ctrl_shifted_capslock",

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
-- Quickshell actions are in-process Hyprland global shortcuts
-- (shell.qml GlobalShortcut, appid "quickshell"): no qs subprocess per key.
local function qs(name)
    return hl.dsp.global("quickshell:" .. name)
end

hl.bind(mainMod .. " + R",      qs("journal-apps"), { description = "OPEN LAUNCHER" })
hl.bind(mainMod .. " + TAB",    qs("journal-windows"), { description = "WINDOW SWITCHER" })
hl.bind(mainMod .. " + SHIFT + W", qs("atlas"), { description = "WALLPAPER ATLAS" })
hl.bind(mainMod .. " + SHIFT + R", qs("journal-shouts"), { description = "SHOUTS" })
hl.bind(mainMod .. " + SHIFT + K", qs("journal-keys"), { description = "KEYS OF FATE" })
hl.bind(mainMod .. " + V",      qs("clipboard"), { description = "CLIPBOARD HISTORY" })
hl.bind(mainMod .. " + SHIFT + C", qs("control-center"), { description = "CONTROL CENTER" })
hl.bind(mainMod .. " + SHIFT + D", qs("calendar"), { description = "CALENDAR" })
hl.bind(mainMod .. " + L",      qs("lock"), { description = "LOCK SCREEN" })
hl.bind(mainMod .. " + C",      qs("toggle-caffeine"), { description = "TOGGLE KEEP AWAKE" })
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd(helpers .. "/recover-lock.sh"), { locked = true, description = "RESTART LOCK SCREEN" })
hl.bind(mainMod .. " + F",      hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "TOGGLE FULLSCREEN" })
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.float({ action = "toggle" }), { description = "TOGGLE FLOATING" })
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

-- Holds I-VIII: keys SUPER + [1-8], move with SHIFT. Each workspace owns
-- one hold; user-visible hold numbering stays Roman.
local holdNumerals = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII" }
for i = 1, 8 do
    local key = i % 10
    local numeral = holdNumerals[i]
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }), { description = "FOCUS HOLD " .. numeral })
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "SEND TO HOLD " .. numeral })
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

-- Media keys: apply the audio/brightness change and send the OSD update to
-- the Quickshell skyrim IPC target. A missing/restarting shell is ignored so
-- the keys keep working.
local volume_osd = [[v=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true); p=$(printf "%s\n" "$v" | cut -d" " -f2); [ -n "$p" ] || exit 0; n=$(awk -v p="$p" "BEGIN{printf \"%.0f\", p*100}"); case "$v" in *MUTED*) k=volume-muted;; *) k=volume;; esac; qs ipc call skyrim showOsd "$k" "$n" >/dev/null 2>&1 || true]]
local mic_osd = [[v=$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true); p=$(printf "%s\n" "$v" | cut -d" " -f2); [ -n "$p" ] || exit 0; n=$(awk -v p="$p" "BEGIN{printf \"%.0f\", p*100}"); case "$v" in *MUTED*) k=microphone-muted;; *) k=microphone;; esac; qs ipc call skyrim showOsd "$k" "$n" >/dev/null 2>&1 || true]]
local brightness_osd = [[p=$(brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d "%"); [ -n "$p" ] || exit 0; qs ipc call skyrim showOsd brightness "$p" >/dev/null 2>&1 || true]]

local function shell(script)
    return "sh -c '" .. script .. "'"
end

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(shell("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ >/dev/null 2>&1 || true; " .. volume_osd)),   { locked = true, repeating = true, description = "RAISE VOLUME" })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(shell("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- >/dev/null 2>&1 || true; " .. volume_osd)), { locked = true, repeating = true, description = "LOWER VOLUME" })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(shell("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle >/dev/null 2>&1 || true; " .. volume_osd)),    { locked = true, repeating = true, description = "MUTE AUDIO" })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(shell("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle >/dev/null 2>&1 || true; " .. mic_osd)),    { locked = true, repeating = true, description = "MUTE MICROPHONE" })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(shell("brightnessctl set 5%+ >/dev/null 2>&1 || true; " .. brightness_osd)),   { locked = true, repeating = true, description = "RAISE BRIGHTNESS" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(shell("brightnessctl set 5%- >/dev/null 2>&1 || true; " .. brightness_osd)), { locked = true, repeating = true, description = "LOWER BRIGHTNESS" })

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
    name  = "float-blueman-manager",
    match = { class = "^(blueman-manager)$" },
    float = true,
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
