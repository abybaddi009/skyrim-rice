-- Tab bar choices. install.sh writes the machine-local tabbar.lua that names
-- one separator, one style and one placement; wezterm.lua reads both files.
--
-- separators  the glyph that closes each tab, drawn in the tab's fill on the
--             next tab's fill so the blocks stay joined. "line" draws it in
--             the rule colour instead.
-- styles      shade  how much of the foreground is mixed into every other
--                    inactive tab's fill (0 = flat row)
--             active "block" (default) or "underline"
--
-- Keep one entry per line: install.sh reads desc/glyph/shade positionally.
return {
	separators = {
		powerline = { desc = "Powerline classic — sharp wedges", glyph = "\u{e0b0}" },
		rounded = { desc = "Rounded pills — soft half circles", glyph = "\u{e0b4}" },
		slant = { desc = "Forward slant — leaning edge", glyph = "\u{e0bc}" },
		backslant = { desc = "Back slant — reverse lean", glyph = "\u{e0b8}" },
		flames = { desc = "Flames — ragged edges", glyph = "\u{e0c0}" },
		pixel = { desc = "Pixelated — 8-bit steps", glyph = "\u{e0c6}" },
		wave = { desc = "Waveform — fluid edges", glyph = "\u{e0c8}" },
		rule = { desc = "Minimal — thin vertical rule", glyph = "\u{2502}", line = true },
		none = { desc = "No separator — blocks abut" },
	},
	styles = {
		subtle = { desc = "Alternating fills, subtle", shade = 0.07 },
		strong = { desc = "Alternating fills, strong", shade = 0.16 },
		flat = { desc = "Flat row, no alternation", shade = 0 },
		underline = { desc = "Flat row, active tab underlined", shade = 0, active = "underline" },
	},
	-- WezTerm's built-in tab bar only supports the top and bottom edges
	-- (config.tab_bar_at_bottom); there is no left/right tab bar.
	placements = {
		top = { desc = "Above the panes" },
		bottom = { desc = "Below the panes" },
	},
	-- Single-name selections written by older installers keep their look.
	legacy = {
		classic = { separator = "powerline", style = "subtle" },
		chevron = { separator = "powerline", style = "subtle" },
		contrast = { separator = "powerline", style = "strong" },
		rounded = { separator = "rounded", style = "subtle" },
		rules = { separator = "rule", style = "flat" },
		blocks = { separator = "none", style = "strong" },
		underline = { separator = "rule", style = "underline" },
	},
}
