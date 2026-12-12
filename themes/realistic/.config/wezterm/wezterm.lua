-- =====================================================================
--  SKYRIM RICE · REALISTIC · WezTerm
--  Charcoal, steel, parchment, bronze. Serif type, a cold wash gradient,
--  88% opacity. Shared palette with the Hyprland and Waybar configs.
-- =====================================================================

local wezterm = require("wezterm")

-- Shared engine, installed next to this file. Fall back to the standard XDG
-- path because WezTerm may load the legacy ~/.wezterm.lua symlink instead.
local engine
for _, path in ipairs({
    wezterm.config_dir .. "/engine.lua",
    wezterm.home_dir .. "/.config/wezterm/engine.lua",
}) do
    local ok, value = pcall(dofile, path)
    if ok and type(value) == "function" then
        engine = value
        break
    end
end
if not engine then
    error("wezterm engine.lua not found next to " .. wezterm.config_dir)
end

local spec = {
    scheme_name = "Skyrim",
    colors = {
        foreground      = "#e6dccb",
        background      = "#0a1218",
        cursor_bg       = "#6fd0b8",
        cursor_fg       = "#0a1218",
        cursor_border   = "#6fd0b8",
        selection_fg    = "#0a1218",
        selection_bg    = "#c9a86a",
        scrollbar_thumb = "#2f3f4a",
        split           = "#2f3f4a",
        compose_cursor  = "#d98e5c",
        visual_bell     = "#6fd0b8",
        ansi = {
            "#0a1218", -- black / night
            "#8a452a", -- red / rust
            "#3e8f8a", -- green / deep teal
            "#b8975a", -- yellow / bronze
            "#4e626d", -- blue / steel
            "#d98e5c", -- magenta / ember
            "#6fd0b8", -- cyan / rune teal
            "#c0c7c8", -- white / bone
        },
        brights = {
            "#2f3f4a", -- bright black / steel shadow
            "#d98e5c", -- bright red / ember
            "#6fd0b8", -- bright green / rune teal
            "#c9a86a", -- bright yellow / gold
            "#8b99a5", -- bright blue / steel light
            "#e6dccb", -- bright magenta / parchment
            "#6fd0b8", -- bright cyan / rune teal
            "#e6dccb", -- bright white / parchment
        },
    },
    typography = {
        -- Monospace cells with the serif faces kept for chrome and fallback.
        fonts = {
            "JetBrains Mono",
            "JetBrainsMono Nerd Font",
            "DejaVu Sans Mono",
            "Oswald",
            "Cinzel",
            "Noto Color Emoji",
        },
        font_size = 12.0,
        line_height = 1.08,
        title_font = "Cinzel",
        title_size = 10,
    },
    window = {
        opacity = 0.88,
        -- A cold vertical wash, dimmed just enough to keep the scene visible.
        gradient = { colors = { "#0a1218", "#101c23" }, orientation = "Vertical" },
        padding = { left = 20, right = 20, top = 14, bottom = 14 },
        decorations = "RESIZE",
        tab_bar = true,
        fancy_tab_bar = false,
        hide_tab_bar_if_only_one_tab = true,
        tab_max_width = 24,
        tab_bar_at_bottom = false,
        status_bar = true,
        integrated_title_buttons = false,
    },
    cursor = { style = "BlinkingBlock", blink_rate = 600 },
    -- Quiet tabs: a thin bronze rule, flat row.
    tabbar_default = { separator = "rule", style = "flat" },
}

local config = engine(wezterm, spec)

-- Quiet tabs: the built-in tab bar keeps the theme's own cell colours.
config.colors = config.colors or {}
config.colors.tab_bar = {
    background         = "#0a1218",
    active_tab         = { bg_color = "#1a2630", fg_color = "#e6dccb", intensity = "Bold" },
    inactive_tab       = { bg_color = "#0a1218", fg_color = "#5f6f7a" },
    inactive_tab_hover = { bg_color = "#101c23", fg_color = "#c9a86a" },
    new_tab            = { bg_color = "#0a1218", fg_color = "#8b99a5" },
    new_tab_hover      = { bg_color = "#1a2630", fg_color = "#c9a86a" },
}

config.inactive_pane_hsb = { saturation = 0.8, brightness = 0.7 }

return config
