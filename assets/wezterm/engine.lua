-- Shared WezTerm engine for the Skyrim rice.
--
-- The theme's wezterm.lua builds a spec (palette, type, window options) and
-- returns engine(wezterm, spec). Everything below is the dot-files config with
-- the palette/typography/window choices pulled out of the spec: tab bar
-- blocks, separators and styles, the status bar, keys/mouse and the title
-- buttons keep their existing behaviour.
--
-- Machine-local files (written by install.sh) are read from the active config
-- directory first, then the standard XDG path, because WezTerm may load the
-- legacy ~/.wezterm.lua symlink instead.
return function(wezterm, spec)
	local act = wezterm.action
	local config = wezterm.config_builder()

	-- Palette --------------------------------------------------------------
	config.color_schemes = { [spec.scheme_name] = spec.colors }
	config.color_scheme = spec.scheme_name

	-- Type -----------------------------------------------------------------
	local selected_font
	for _, path in ipairs({
		wezterm.config_dir .. "/font.lua",
		wezterm.home_dir .. "/.config/wezterm/font.lua",
	}) do
		local ok, value = pcall(dofile, path)
		if ok and type(value) == "string" and value ~= "" then
			selected_font = value
			break
		end
	end

	local typography = spec.typography or {}
	local font_families = {}
	for _, family in ipairs(typography.fonts or {}) do
		font_families[#font_families + 1] = family
	end
	-- A machine-local face wins; drop its existing entry so the fallback chain
	-- lists each family once.
	if selected_font then
		for i, family in ipairs(font_families) do
			if family == selected_font then
				table.remove(font_families, i)
				break
			end
		end
		table.insert(font_families, 1, selected_font)
	end

	local fallback_fonts = {}
	for _, family in ipairs(font_families) do
		if type(family) == "table" then
			fallback_fonts[#fallback_fonts + 1] = family
		else
			fallback_fonts[#fallback_fonts + 1] = { family = family, weight = "Regular" }
		end
	end
	config.font = wezterm.font_with_fallback(fallback_fonts)
	config.font_size = typography.font_size or 12
	config.line_height = typography.line_height or 1.0

	-- Window ---------------------------------------------------------------
	local window = spec.window or {}
	config.window_background_opacity = window.opacity or 1.0
	if window.gradient then
		config.window_background_gradient = window.gradient
	end
	if window.padding then
		config.window_padding = window.padding
	end
	config.window_decorations = window.decorations or "RESIZE"
	config.enable_wayland = true
	config.enable_tab_bar = window.tab_bar ~= false
	config.use_fancy_tab_bar = window.fancy_tab_bar or false
	config.hide_tab_bar_if_only_one_tab = window.hide_tab_bar_if_only_one_tab or false
	config.tab_max_width = window.tab_max_width or 32
	config.tab_bar_at_bottom = window.tab_bar_at_bottom or false

	local function hex(color)
		local r, g, b = color:srgba_u8()
		return string.format("#%02x%02x%02x", r, g, b)
	end

	-- The frame follows the scheme's background/foreground, with a lightly
	-- lifted edge for hover and the bottom border.
	local frame_bg = wezterm.color.parse(spec.colors.background)
	local frame_fg = wezterm.color.parse(spec.colors.foreground)
	local frame_edge = frame_bg:lighten(0.10)
	local window_frame = {
		active_titlebar_bg = hex(frame_bg),
		inactive_titlebar_bg = hex(frame_bg),
		active_titlebar_fg = hex(frame_fg),
		inactive_titlebar_fg = hex(frame_fg),
		active_titlebar_border_bottom = hex(frame_edge),
		inactive_titlebar_border_bottom = hex(frame_edge),
		button_bg = hex(frame_bg),
		button_fg = hex(frame_fg),
		button_hover_bg = hex(frame_edge),
		button_hover_fg = hex(frame_fg),
	}
	if typography.title_font then
		window_frame.font = wezterm.font({ family = typography.title_font, weight = "Regular" })
		window_frame.font_size = typography.title_size or 10.0
	end
	config.window_frame = window_frame

	-- Title buttons: only when the theme asks for drawn chrome. On KDE, KWin
	-- treats WezTerm's border-only hint as a request for full server
	-- decorations, so hiding the title bar also loses the native frame. Keep
	-- the native KDE title bar and its buttons there instead of drawing a
	-- second set. On other platforms the tab bar is the title bar and carries
	-- the buttons.
	if window.integrated_title_buttons then
		if wezterm.target_triple:find("linux") then
			config.window_decorations = "TITLE|RESIZE"
			config.integrated_title_buttons = {}
		else
			config.window_decorations = "INTEGRATED_BUTTONS|RESIZE"
			config.integrated_title_buttons = { "Hide", "Maximize", "Close" }
		end
		config.integrated_title_button_style = "Gnome"
		config.integrated_title_button_alignment = "Right"
		config.integrated_title_button_color = "Auto"

		local function title_button(label, fg, bg)
			return wezterm.format({
				{ Background = { Color = bg } },
				{ Foreground = { Color = fg } },
				{ Text = " " .. label .. " " },
			})
		end

		local button_bg = hex(frame_bg)
		local button_fg = hex(frame_fg)
		local button_hover = hex(frame_edge)
		local close_bg = "#ff5f56"
		local close_fg = "#1f1d45"
		config.tab_bar_style = {
			new_tab = title_button("+", button_fg, button_bg),
			new_tab_hover = title_button("+", button_fg, button_hover),
			window_hide = title_button("−", button_fg, button_bg),
			window_hide_hover = title_button("−", button_fg, button_hover),
			window_maximize = title_button("□", button_fg, button_bg),
			window_maximize_hover = title_button("□", button_fg, button_hover),
			window_close = title_button("×", button_fg, button_bg),
			window_close_hover = title_button("×", close_fg, close_bg),
		}
	end

	-- Cursor ---------------------------------------------------------------
	local cursor = spec.cursor or {}
	config.default_cursor_style = cursor.style or "BlinkingBlock"
	config.cursor_blink_rate = cursor.blink_rate or 600

	config.initial_cols = 120
	config.initial_rows = 28
	config.status_update_interval = 1000
	config.scrollback_lines = 10000
	config.enable_scroll_bar = false
	config.audible_bell = "Disabled"
	config.window_close_confirmation = "NeverPrompt"
	config.check_for_updates = false

	-- Keys -----------------------------------------------------------------
	config.keys = {
		-- Scroll through the scrollback one prompt at a time.
		{ key = "UpArrow", mods = "SHIFT", action = act.ScrollToPrompt(-1) },
		{ key = "DownArrow", mods = "SHIFT", action = act.ScrollToPrompt(1) },
	}

	-- Triple-click selects the shell command (OSC 133 semantic zones).
	config.mouse_bindings = {
		{
			event = { Down = { streak = 3, button = "Left" } },
			action = act.SelectTextAtMouseCursor("SemanticZone"),
		},
	}

	-- Helpers --------------------------------------------------------------
	local function appearance()
		local ok, value = pcall(function()
			return wezterm.gui.get_appearance()
		end)
		if ok and value == "Light" then
			return "Light"
		end
		return "Dark"
	end

	local function basename(path)
		if not path or path == "" then
			return ""
		end
		return (path:gsub("[/\\]+$", ""):match("([^/\\]+)$")) or path
	end

	local function cache()
		return {
			memory_t = 0,
			memory = nil,
			kube_t = 0,
			kube = nil,
			domain_t = 0,
			domain = nil,
		}
	end

	local function command_exists(name)
		local ok = os.execute("command -v " .. name .. " >/dev/null 2>&1")
		return ok == true or ok == 0
	end

	local has_kubectl = command_exists("kubectl")

	local function read_memory()
		local file = io.open("/proc/meminfo", "r")
		if not file then
			return nil
		end
		local total, available
		for line in file:lines() do
			local key, value = line:match("^(%w+):%s+(%d+)")
			if key == "MemTotal" then
				total = tonumber(value)
			elseif key == "MemAvailable" then
				available = tonumber(value)
			end
			if total and available then
				break
			end
		end
		file:close()
		if not total then
			return nil
		end
		available = available or 0
		return string.format("mem %.1f/%.1fG", (total - available) / 1048576, total / 1048576)
	end

	local state = cache()

	local function memory_usage()
		local now = os.time()
		if now - state.memory_t >= 2 then
			state.memory = read_memory()
			state.memory_t = now
		end
		return state.memory
	end

	local function kube_context()
		if not has_kubectl then
			return nil
		end
		local now = os.time()
		if now - state.kube_t >= 5 then
			local ok, stdout = wezterm.run_child_process({ "kubectl", "config", "current-context" })
			state.kube = nil
			if ok and stdout then
				local value = stdout:gsub("%s+$", "")
				if value ~= "" then
					state.kube = value
				end
			end
			state.kube_t = now
		end
		return state.kube
	end

	local function domain()
		if state.domain == nil then
			local host = wezterm.hostname()
			state.domain = host:match("%.(.+)$") or ""
		end
		return state.domain
	end

	local function colors_for(config_)
		local palette = config_ and config_.resolved_palette or wezterm.color.get_default_colors()
		local fg = wezterm.color.parse(palette.foreground)
		local bg = wezterm.color.parse(palette.background)
		local edge = appearance() == "Light" and bg:darken(0.10) or bg:lighten(0.10)
		return fg, bg, edge
	end

	-- Tab bar: one block per tab. Prefer the pane title (apps such as omp set
	-- "π ..."); fall back to cwd + foreground process for plain shells.
	-- The active tab inverts to the scheme's selection colours: it is the one
	-- high-contrast pair the theme already guarantees, so the active tab reads
	-- at a glance. Inactive tabs sit on the background with muted text and
	-- alternate a hair so adjacent tabs still separate.
	--
	-- Choices live in tabbar_themes.lua (installed next to this config); the
	-- machine-local tabbar.lua written by install.sh names one separator glyph
	-- set and one tab style. spec.tabbar_default is the fallback when that file
	-- is absent.
	local tabbar = {}
	for _, path in ipairs({
		wezterm.config_dir .. "/tabbar_themes.lua",
		wezterm.home_dir .. "/.config/wezterm/tabbar_themes.lua",
	}) do
		local ok, value = pcall(dofile, path)
		if ok and type(value) == "table" then
			tabbar = value
			break
		end
	end

	-- tabbar.lua from an older install holds a single theme name; resolve those
	-- through the legacy map so the saved selection keeps its look.
	local function choice(raw)
		local separators = tabbar.separators or {}
		local styles = tabbar.styles or {}
		if type(raw) == "table" then
			return separators[raw.separator], styles[raw.style]
		end
		if type(raw) == "string" and tabbar.legacy and tabbar.legacy[raw] then
			local legacy = tabbar.legacy[raw]
			return separators[legacy.separator], styles[legacy.style]
		end
	end

	local separator, style = choice(spec.tabbar_default)
	local placement
	for _, path in ipairs({
		wezterm.config_dir .. "/tabbar.lua",
		wezterm.home_dir .. "/.config/wezterm/tabbar.lua",
	}) do
		local ok, value = pcall(dofile, path)
		if ok then
			local sep, sty = choice(value)
			if sep and sty then
				separator, style = sep, sty
			end
			if type(value) == "table" and (value.placement == "top" or value.placement == "bottom") then
				placement = value.placement
			end
			if separator and style then
				break
			end
		end
	end
	-- WezTerm's tab bar has only two edges; placement picks which one.
	if placement then
		config.tab_bar_at_bottom = placement == "bottom"
	end
	-- The old default (contrast) when neither the theme nor a file chose.
	separator = separator or { glyph = "\u{e0b0}" }
	style = style or { shade = 0.16 }

	-- WezTerm Color objects stringify to "#rrggbb", which is enough to mix two
	-- colours in sRGB. Mixing beats lighten() for the fills:
	-- lighten() keeps the background's cyan hue and makes the tabs look steel-blue
	-- next to the warm foreground.
	local function rgb(color)
		local r, g, b = tostring(color):match("^#(%x%x)(%x%x)(%x%x)$")
		return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
	end

	local function blend(from, to, amount)
		local fr, fg_, fb = rgb(from)
		local tr, tg, tb = rgb(to)
		if not (fr and tr) then
			return from
		end
		return wezterm.color.parse(string.format(
			"#%02x%02x%02x",
			math.floor(fr + (tr - fr) * amount + 0.5),
			math.floor(fg_ + (tg - fg_) * amount + 0.5),
			math.floor(fb + (tb - fb) * amount + 0.5)
		))
	end

	-- truncate_right counts grapheme clusters, not cells, so a CJK or emoji
	-- title can still overflow its budget and push the separator out of the
	-- tab. Binary search the longest prefix that fits in `limit` cells.
	local function fit_cells(text, limit)
		local function cells(value)
			return wezterm.column_width(value) or #value
		end
		if cells(text) <= limit then
			return text
		end
		local lo, hi = 0, limit
		while lo < hi do
			local mid = math.floor((lo + hi + 1) / 2)
			if cells(wezterm.truncate_right(text, mid)) <= limit then
				lo = mid
			else
				hi = mid - 1
			end
		end
		return wezterm.truncate_right(text, lo)
	end

	local function tab_styles(config_)
		local palette = config_ and config_.resolved_palette or wezterm.color.get_default_colors()
		local fg = wezterm.color.parse(palette.foreground)
		local bg = wezterm.color.parse(palette.background)
		local muted = blend(fg, bg, 0.18)
		local shade = style.shade or 0
		local alt = shade > 0 and blend(bg, fg, shade) or bg
		local accent = wezterm.color.parse(palette.selection_bg or palette.foreground)
		local active
		if style.active == "underline" then
			active = { fg = accent, bg = bg }
		else
			active = { fg = wezterm.color.parse(palette.selection_fg or palette.background), bg = accent }
		end
		return {
			bar = bg,
			active = active,
			inactive = { fg = muted, bg = bg },
			inactive_alt = { fg = muted, bg = alt },
			rule = blend(bg, fg, 0.5),
		}
	end

	-- App icons: the tab bar is text-only, so the closest thing to an app icon
	-- is a single-cell Nerd Font glyph keyed by the pane's foreground process.
	-- These Material Design codepoints belong to the Nerd Font fallbacks; an
	-- unmapped process gets no glyph rather than a generic one that would add
	-- noise to every tab.
	local app_icons = {
		zsh = wezterm.nerdfonts.md_console,
		bash = wezterm.nerdfonts.md_console,
		fish = wezterm.nerdfonts.md_console,
		sh = wezterm.nerdfonts.md_console,
		nvim = wezterm.nerdfonts.dev_vim,
		vim = wezterm.nerdfonts.dev_vim,
		vi = wezterm.nerdfonts.dev_vim,
		hx = wezterm.nerdfonts.md_code_braces,
		helix = wezterm.nerdfonts.md_code_braces,
		ssh = wezterm.nerdfonts.md_ssh,
		mosh = wezterm.nerdfonts.md_ssh,
		git = wezterm.nerdfonts.md_git,
		lazygit = wezterm.nerdfonts.md_git,
		tig = wezterm.nerdfonts.md_git,
		docker = wezterm.nerdfonts.md_docker,
		podman = wezterm.nerdfonts.md_docker,
		kubectl = wezterm.nerdfonts.md_kubernetes,
		k9s = wezterm.nerdfonts.md_kubernetes,
		helm = wezterm.nerdfonts.md_kubernetes,
		python = wezterm.nerdfonts.md_language_python,
		node = wezterm.nerdfonts.md_language_javascript,
		bun = wezterm.nerdfonts.md_language_javascript,
		deno = wezterm.nerdfonts.md_language_javascript,
		go = wezterm.nerdfonts.md_language_go,
		cargo = wezterm.nerdfonts.md_language_rust,
		rustc = wezterm.nerdfonts.md_language_rust,
		lua = wezterm.nerdfonts.md_language_lua,
		luajit = wezterm.nerdfonts.md_language_lua,
		ruby = wezterm.nerdfonts.md_language_ruby,
		php = wezterm.nerdfonts.md_language_php,
		java = wezterm.nerdfonts.md_language_java,
		psql = wezterm.nerdfonts.md_database,
		mysql = wezterm.nerdfonts.md_database,
		sqlite3 = wezterm.nerdfonts.md_database,
		["redis-cli"] = wezterm.nerdfonts.md_database,
	}

	-- Versioned names (python3.12, node18, lua5.4) share their base process name.
	local function app_icon(process)
		return app_icons[process] or app_icons[process:match("^([%a]+)")]
	end

	-- Tab bar: one block per tab. Prefer the pane title (apps such as omp set
	-- "π ..."); fall back to cwd + foreground process for plain shells.
	wezterm.on("format-tab-title", function(tab, tabs, _panes, config_, _hover, _max_width)
		local styles = tab_styles(config_)
		local index = tab.tab_index or 0

		local function style_for(info)
			if info.is_active then
				return styles.active
			end
			return (info.tab_index or 0) % 2 == 0 and styles.inactive or styles.inactive_alt
		end

		local current = style_for(tab)
		local next_tab = tabs and tabs[index + 2]
		local next_bg = next_tab and style_for(next_tab).bg or styles.bar

		local pane = tab.active_pane
		local process = pane and basename(pane.foreground_process_name) or ""
		local title = tab.tab_title
		if not title or title == "" then
			title = pane and pane.title or ""
		end
		title = title:gsub("%s+$", "")

		if title == "" then
			local dir = ""
			if pane then
				local cwd = pane.current_working_dir
				if cwd and cwd.file_path then
					dir = basename(cwd.file_path)
				end
			end
			title = (dir ~= "" and dir .. ": " or "") .. (process ~= "" and process or "shell")
		end

		-- Separator cell for the chosen glyph set; nil means blocks abut. The
		-- cell takes the next tab's fill and the glyph the current tab's fill,
		-- so each tab closes with its own colour; the thin rule uses the rule
		-- colour.
		local glyph = separator.glyph
		local glyph_bg, glyph_fg
		if glyph then
			glyph_bg = next_bg
			glyph_fg = separator.line and styles.rule or current.bg
		end

		-- WezTerm hard-clips the formatted title to the tab width, which eats
		-- the trailing separator first when the title is long. Budget the label
		-- for the padding and the separator so the boundary always survives.
		local max_width = _max_width
		if type(max_width) ~= "number" then
			max_width = (config_ and config_.tab_max_width) or 32
		end
		local sep_width = glyph and wezterm.column_width(glyph) or 0
		local label_width = max_width - sep_width - 2
		local icon = app_icon(process)
		local label = icon and (icon .. " " .. title) or title
		title = label_width > 0 and fit_cells(label, label_width) or ""

		local elements = {
			{ Background = { Color = current.bg } },
			{ Foreground = { Color = current.fg } },
		}
		if tab.is_active then
			elements[#elements + 1] = { Attribute = { Intensity = "Bold" } }
			if style.active == "underline" then
				elements[#elements + 1] = { Attribute = { Underline = "Single" } }
			end
		end
		elements[#elements + 1] = { Text = " " .. title .. " " }
		elements[#elements + 1] = { Attribute = { Intensity = "Normal" } }
		if style.active == "underline" then
			elements[#elements + 1] = { Attribute = { Underline = "None" } }
		end
		if glyph then
			elements[#elements + 1] = { Background = { Color = glyph_bg } }
			elements[#elements + 1] = { Foreground = { Color = glyph_fg } }
			elements[#elements + 1] = { Text = glyph }
		end
		elements[#elements + 1] = { Background = { Color = "none" } }
		elements[#elements + 1] = { Foreground = { Color = "none" } }
		elements[#elements + 1] = { Text = "" }
		return elements
	end)

	-- Status bar: memory, kube context, domain, clock. -----------------------
	if window.status_bar then
		wezterm.on("update-status", function(window_, _pane)
			local config_ = window_:effective_config()
			local fg, bg, edge = colors_for(config_)
			local muted = appearance() == "Light" and fg:darken(0.25) or fg:lighten(0.25)
			local gradient = { edge, bg }

			local segments = {}

			local mem = memory_usage()
			if mem then
				segments[#segments + 1] = mem
			end

			local kube = kube_context()
			if kube then
				segments[#segments + 1] = "kube " .. kube
			end

			local d = domain()
			if d ~= "" then
				segments[#segments + 1] = d
			end

			segments[#segments + 1] = wezterm.strftime("%a %d %b %H:%M")

			local elements = {
				{ Background = { Color = "none" } },
				{ Foreground = { Color = "none" } },
				{ Text = "" },
			}
			for i, text in ipairs(segments) do
				elements[#elements + 1] = { Background = { Color = gradient[i] or bg } }
				elements[#elements + 1] = { Foreground = { Color = i == #segments and fg or muted } }
				elements[#elements + 1] = { Text = " " .. text .. " " }
			end

			window_:set_right_status(wezterm.format(elements))
		end)
	end

	return config
end
