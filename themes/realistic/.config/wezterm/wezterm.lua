-- =====================================================================
--  SKYRIM RICE · REALISTIC · WezTerm
--  Charcoal, steel, parchment, bronze. Serif type, a cold wash gradient,
--  88% opacity. Shared palette with the Hyprland and Waybar configs.
-- =====================================================================

local wezterm = require("wezterm")
local config = wezterm.config_builder()

config.color_schemes = {
    ["Skyrim"] = {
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
}

config.color_scheme = "Skyrim"

-- Type: monospace cells with the serif faces kept for chrome and fallback.
config.font = wezterm.font_with_fallback({
    "JetBrains Mono",
    "JetBrainsMono Nerd Font",
    "DejaVu Sans Mono",
    "EB Garamond",
    "Cinzel",
    "Noto Color Emoji",
})
config.font_size = 13.5
config.line_height = 1.12

-- A cold vertical wash, dimmed just enough to keep the scene visible.
config.window_background_opacity = 0.88
config.window_background_gradient = {
    colors = { "#0a1218", "#101c23" },
    orientation = "Vertical",
}
config.window_padding = { left = 24, right = 24, top = 18, bottom = 18 }
config.window_decorations = "RESIZE"
config.enable_wayland = true

-- Quiet tabs: a thin bronze rule, no rounded chrome.
config.enable_tab_bar = true
config.hide_tab_bar_if_only_one_tab = true
config.use_fancy_tab_bar = false
config.tab_max_width = 28
config.tab_bar_at_bottom = false
config.colors = {
    tab_bar = {
        background         = "#0a1218",
        active_tab         = { bg_color = "#1a2630", fg_color = "#e6dccb", intensity = "Bold" },
        inactive_tab       = { bg_color = "#0a1218", fg_color = "#5f6f7a" },
        inactive_tab_hover = { bg_color = "#101c23", fg_color = "#c9a86a" },
        new_tab            = { bg_color = "#0a1218", fg_color = "#8b99a5" },
        new_tab_hover      = { bg_color = "#1a2630", fg_color = "#c9a86a" },
    },
}
config.window_frame = {
    font = wezterm.font({ family = "Cinzel", weight = "Regular" }),
    font_size = 11.0,
    active_titlebar_bg = "#0a1218",
    inactive_titlebar_bg = "#0a1218",
}

config.default_cursor_style = "BlinkingBlock"
config.cursor_blink_rate = 600
config.inactive_pane_hsb = { saturation = 0.8, brightness = 0.7 }
config.scrollback_lines = 10000
config.enable_scroll_bar = false
config.audible_bell = "Disabled"
config.window_close_confirmation = "NeverPrompt"
config.check_for_updates = false

return config
