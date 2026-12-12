-- =====================================================================
--  SKYRIM RICE · PIXEL PASS · WezTerm
--  Silkscreen on a flat 16-colour palette. Opaque cells, 8px padding.
--  Shared palette with .config/hypr/hyprland.lua and waybar/style.css.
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

-- 16-colour palette; the same names and hexes as make_pixel_art.py.
local ink          = "#070b0f"
local night        = "#0a1218"
local deep_water   = "#101c23"
local slate        = "#1a2630"
local slate_light  = "#243640"
local steel_shadow = "#2f3f4a"
local steel        = "#4e626d"
local steel_light  = "#8b99a5"
local bone         = "#c0c7c8"
local parchment    = "#e6dccb"
local bronze       = "#b8975a"
local gold         = "#c9a86a"
local teal         = "#6fd0b8"
local teal_deep    = "#3e8f8a"
local ember        = "#d98e5c"
local rust         = "#8a452a"

local spec = {
    scheme_name = "Skyrim Pixel",
    colors = {
        foreground      = bone,
        background      = night,
        cursor_bg       = teal,
        cursor_fg       = ink,
        cursor_border   = teal,
        selection_fg    = ink,
        selection_bg    = gold,
        scrollbar_thumb = steel_shadow,
        split           = steel_shadow,
        compose_cursor  = ember,
        visual_bell     = teal,
        ansi = { ink, rust, teal_deep, bronze, steel, ember, teal, bone },
        brights = { steel_shadow, ember, teal, gold, steel_light, parchment, teal, parchment },
    },
    typography = {
        -- The same pixel face the HUD uses, with a mono fallback for glyphs.
        fonts = { "Silkscreen", "JetBrains Mono", "JetBrainsMono Nerd Font", "Noto Color Emoji" },
        font_size = 11.0,
        line_height = 1.0,
    },
    window = {
        -- Flat cells, no wash, no transparency. The scene stays outside the pane.
        opacity = 1.0,
        padding = { left = 6, right = 6, top = 6, bottom = 6 },
        decorations = "NONE",
        tab_bar = true,
        fancy_tab_bar = false,
        hide_tab_bar_if_only_one_tab = true,
        tab_max_width = 22,
        tab_bar_at_bottom = false,
        status_bar = false,
        integrated_title_buttons = false,
    },
    cursor = { style = "BlinkingBlock", blink_rate = 500 },
    -- Tabs: hard blocks, gold active cell, no separator, alternating fills.
    tabbar_default = { separator = "none", style = "strong" },
}

local config = engine(wezterm, spec)

-- Tabs: the built-in tab bar keeps the theme's own flat cell colours.
config.colors = config.colors or {}
config.colors.tab_bar = {
    background         = night,
    active_tab         = { bg_color = gold,        fg_color = ink },
    inactive_tab       = { bg_color = deep_water,  fg_color = steel_light },
    inactive_tab_hover = { bg_color = slate,       fg_color = parchment },
    new_tab            = { bg_color = night,       fg_color = steel_light },
    new_tab_hover      = { bg_color = slate_light, fg_color = gold },
}

-- Solid block cursor; hard blink.
config.cursor_blink_ease_in = "Constant"
config.cursor_blink_ease_out = "Constant"

config.inactive_pane_hsb = { saturation = 1.0, brightness = 0.65 }

return config
