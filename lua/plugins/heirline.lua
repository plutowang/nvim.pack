-- Heirline statusline and winbar configuration
-- Design: Flat + Accent — mode-colored pill, one subtle surface0 island, flat colored FG elsewhere
local heirline = require("heirline")
local conditions = require("heirline.conditions")
local utils = require("heirline.utils")
local devicons = require("nvim-web-devicons")
local StatusWidget = require('plugins.statusline').get()

-- ---------------------------------------------------------------------------
-- Colors
-- ---------------------------------------------------------------------------
local function setup_colors()
	local c = require("catppuccin.palettes").get_palette()
	return {
		base = c.base,
		mantle = c.mantle,
		crust = c.crust,
		surface0 = c.surface0,
		surface1 = c.surface1,
		surface2 = c.surface2,
		overlay0 = c.overlay0,
		overlay1 = c.overlay1,
		text = c.text,
		subtext0 = c.subtext0,
		subtext1 = c.subtext1,
		lavender = c.lavender,
		green = c.green,
		yellow = c.yellow,
		red = c.red,
		peach = c.peach,
		blue = c.blue,
		mauve = c.mauve,
		teal = c.teal,
		sky = c.sky,
		diag_error = c.red,
		diag_warn = c.yellow,
		diag_info = c.teal,
		diag_hint = c.green,
	}
end

heirline.load_colors(setup_colors)

vim.api.nvim_create_augroup("Heirline", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", {
	callback = function()
		utils.on_colorscheme(setup_colors)
	end,
	group = "Heirline",
})

-- ---------------------------------------------------------------------------
-- Async ahead/behind fetcher (debounced + cached)
-- Debounce: don't fetch more than once per 5 seconds per buffer
-- Cache: store results with timestamp, TTL 30s
-- ---------------------------------------------------------------------------
local GIT_CACHE_TTL = 30 -- seconds
local _git_cache = {} -- { [bufnr] = { ahead, behind, ts } }

local function fetch_ahead_behind(bufnr)
	bufnr = bufnr or vim.api.nvim_get_current_buf()
	local cwd = vim.fn.expand("#" .. bufnr .. ":p:h")
	if cwd == "" or vim.fn.isdirectory(cwd) == 0 then
		return
	end

	-- Check cache
	local cached = _git_cache[bufnr]
	if cached and (vim.fn.localtime() - cached.ts) < GIT_CACHE_TTL then
		vim.b[bufnr].git_ahead = cached.ahead
		vim.b[bufnr].git_behind = cached.behind
		return
	end

	vim.system(
		{ "git", "rev-list", "--left-right", "--count", "HEAD...@{upstream}" },
		{ cwd = cwd, text = true },
		function(result)
			if result.code ~= 0 or not result.stdout then
				return
			end
			local ahead, behind = result.stdout:match("(%d+)%s+(%d+)")
			if ahead and behind then
				ahead, behind = tonumber(ahead), tonumber(behind)
				vim.schedule(function()
					if vim.api.nvim_buf_is_valid(bufnr) then
						vim.b[bufnr].git_ahead = ahead
						vim.b[bufnr].git_behind = behind
						_git_cache[bufnr] = { ahead = ahead, behind = behind, ts = vim.fn.localtime() }
						vim.cmd("redrawstatus")
					end
				end)
			end
		end
	)
end

-- Debounce helper: track pending buffers
local _fetch_timers = {}
local function schedule_fetch(buf)
	if _fetch_timers[buf] then
		_fetch_timers[buf]:stop()
		_fetch_timers[buf]:close()
	end
	_fetch_timers[buf] = vim.uv.new_timer()
	_fetch_timers[buf]:start(
		5000,
		0,
		vim.schedule_wrap(function()
			if _fetch_timers[buf] then
				_fetch_timers[buf]:stop()
				_fetch_timers[buf]:close()
				_fetch_timers[buf] = nil
			end
			fetch_ahead_behind(buf)
		end)
	)
end

vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained" }, {
	group = "Heirline",
	callback = function(ev)
		schedule_fetch(ev.buf)
	end,
})
vim.api.nvim_create_autocmd("User", {
	group = "Heirline",
	pattern = "GitSignsUpdate",
	callback = function(ev)
		schedule_fetch(ev.buf)
	end,
})
vim.api.nvim_create_autocmd("BufDelete", {
	group = "Heirline",
	callback = function(ev)
		_git_cache[ev.buf] = nil
		local timer = _fetch_timers[ev.buf]
		if timer then
			timer:stop()
			timer:close()
			_fetch_timers[ev.buf] = nil
		end
	end,
})

-- ---------------------------------------------------------------------------
-- Primitives
-- ---------------------------------------------------------------------------
local Space = { provider = " " }
local Align = { provider = "%=" }

-- ---------------------------------------------------------------------------
-- Mode
-- ---------------------------------------------------------------------------
local Mode = {
	init = function(self)
		self.mode = vim.fn.mode(1)
	end,
	static = {
		mode_names = {
			n = "NORMAL",
			no = "O-PENDING",
			nov = "O-PENDING",
			noV = "O-PENDING",
			["no\22"] = "O-PENDING",
			niI = "NORMAL",
			niR = "NORMAL",
			niV = "NORMAL",
			nt = "NORMAL",
			v = "VISUAL",
			vs = "VISUAL",
			V = "V-LINE",
			Vs = "V-LINE",
			["\22"] = "V-BLOCK",
			["\22s"] = "V-BLOCK",
			s = "SELECT",
			S = "S-LINE",
			["\19"] = "S-BLOCK",
			i = "INSERT",
			ic = "INSERT",
			ix = "INSERT",
			R = "REPLACE",
			Rc = "REPLACE",
			Rx = "REPLACE",
			Rv = "V-REPLACE",
			Rvc = "V-REPLACE",
			Rvx = "V-REPLACE",
			c = "COMMAND",
			cv = "EX",
			ce = "EX",
			r = "REPLACE",
			rm = "MORE",
			["r?"] = "CONFIRM",
			["!"] = "SHELL",
			t = "TERMINAL",
		},
		mode_short = {
			n = "N",
			i = "I",
			v = "V",
			V = "V",
			["\22"] = "V",
			c = "C",
			R = "R",
			t = "T",
		},
		mode_icons = {
			n = "\u{f0da0}",
			i = "\u{f09de}",
			v = "\u{f00fd}",
			V = "\u{f00fd}",
			["\22"] = "\u{f00fd}",
			c = "\u{f0633}",
			R = "\u{f06d4}",
			t = "\u{f018d}",
		},
	},
	flexible = 1,
	{
		provider = function(self)
			local icon = self.mode_icons[self.mode:sub(1, 1)] or self.mode_icons.n
			return " " .. icon .. " " .. (self.mode_names[self.mode] or self.mode:upper()) .. " "
		end,
	},
	{
		provider = function(self)
			local m = self.mode:sub(1, 1)
			local icon = self.mode_icons[m] or self.mode_icons.n
			return " " .. icon .. " " .. (self.mode_short[self.mode] or m:upper()) .. " "
		end,
	},
	hl = function(self)
		return { bg = self:mode_color(), fg = "mantle", bold = true }
	end,
	update = {
		"ModeChanged",
		pattern = "*:*",
		callback = vim.schedule_wrap(function()
			vim.cmd("redrawstatus")
		end),
	},
}

Mode = utils.surround({ "\u{e0b6}", "\u{e0b4}" }, function(self)
	return self:mode_color()
end, Mode)

-- ---------------------------------------------------------------------------
-- File icon (nvim-web-devicons)
-- ---------------------------------------------------------------------------
local FileIcon = {
	restrict = { hl = true },
	init = function(self)
		local filename = self.filename
		local extension = vim.fn.fnamemodify(filename, ":e")
		self.icon, self.icon_color = devicons.get_icon_color(filename, extension, { default = true })
	end,
	provider = function(self)
		return self.icon and (self.icon .. " ") or ""
	end,
	hl = function(self)
		return { fg = self.icon_color }
	end,
}

-- ---------------------------------------------------------------------------
-- File flags
-- ---------------------------------------------------------------------------
local FileFlags = {
	{
		condition = function()
			return vim.bo.modified
		end,
		provider = " \u{f03eb}",
		hl = { fg = "yellow" },
	},
	{
		condition = function()
			return not vim.bo.modifiable or vim.bo.readonly
		end,
		provider = " \u{f033e}",
		hl = { fg = "red" },
	},
}

-- ---------------------------------------------------------------------------
-- Filename only
-- ---------------------------------------------------------------------------
local FileName = {
	restrict = { hl = true },
	provider = function(self)
		local filename = vim.fn.fnamemodify(self.filename, ":t")
		return filename == "" and "[No Name]" or filename
	end,
	hl = { bold = true },
}

-- ---------------------------------------------------------------------------
-- Git branch  (  branch-name ↑2 ↓1)
-- Icon: nf-pl-branch ()  Ahead: ↑  Behind: ↓
-- Color: mauve for branch, sky for ahead, peach for behind
-- ---------------------------------------------------------------------------
local GitBranch = {
	condition = conditions.is_git_repo,
	init = function(self)
		self.status_dict = vim.b.gitsigns_status_dict
		self.ahead = vim.b.git_ahead or 0
		self.behind = vim.b.git_behind or 0

		local branch = self.status_dict.head or ""
		local ahead_str = self.ahead > 0 and (" \u{2191}" .. self.ahead) or ""
		local behind_str = self.behind > 0 and (" \u{2193}" .. self.behind) or ""
		local suffix = ahead_str .. behind_str .. " "

		self.full_str = " \u{e0a0} " .. branch .. suffix

		local trunc_branch = branch
		if #trunc_branch > 50 then
			trunc_branch = trunc_branch:sub(1, 47) .. "\u{2026}"
		end
		self.trunc_str = " \u{e0a0} " .. trunc_branch .. suffix

		self.icon_str = " \u{e0a0}" .. suffix
	end,
	flexible = 1,
	-- Full: icon + full branch name + ahead/behind
	{
		provider = function(self)
			return self.full_str
		end,
	},
	-- Truncated: up to 20 chars + ahead/behind
	{
		provider = function(self)
			return self.trunc_str
		end,
	},
	-- Icon only + ahead/behind
	{
		provider = function(self)
			return self.icon_str
		end,
	},
	-- Nothing when no space
	{ provider = "" },
	hl = { fg = "mauve", italic = true },
	update = { "BufEnter", "FocusGained", "User", pattern = "GitSignsUpdate" },
}

-- ---------------------------------------------------------------------------
-- Git diff  (+3 ~2 -1)
-- Icons: nf-md-plus-circle (), nf-md-tilde (), nf-md-minus-circle ()
-- Colors: green / yellow / red
-- ---------------------------------------------------------------------------
local GitDiff = {
	condition = conditions.is_git_repo,
	init = function(self)
		self.status_dict = vim.b.gitsigns_status_dict
	end,
	update = { "User", pattern = "GitSignsUpdate" },
	{
		provider = function(self)
			local count = self.status_dict.added or 0
			return count > 0 and ("+" .. count .. " ") or ""
		end,
		hl = { fg = "green" },
	},
	{
		provider = function(self)
			local count = self.status_dict.changed or 0
			return count > 0 and ("~" .. count .. " ") or ""
		end,
		hl = { fg = "yellow" },
	},
	{
		provider = function(self)
			local count = self.status_dict.removed or 0
			return count > 0 and ("-" .. count .. " ") or ""
		end,
		hl = { fg = "red" },
	},
}

-- ---------------------------------------------------------------------------
-- Macro recording
-- ---------------------------------------------------------------------------
local MacroRec = {
	condition = function()
		return vim.fn.reg_recording() ~= ""
	end,
	update = {
		"RecordingEnter",
		"RecordingLeave",
		callback = vim.schedule_wrap(function()
			vim.cmd("redrawstatus")
		end),
	},
	{
		provider = " \u{f044b} ",
		hl = { fg = "red", bold = true },
	},
	utils.surround({ "[", "]" }, "", {
		provider = function()
			return vim.fn.reg_recording()
		end,
		hl = { fg = "red", bold = true },
	}),
}

-- ---------------------------------------------------------------------------
-- Spell indicator
-- ---------------------------------------------------------------------------
local Spell = {
	condition = function()
		return vim.wo.spell
	end,
	provider = " \u{2714}",
	hl = { fg = "peach", bold = true },
}

-- ---------------------------------------------------------------------------
-- Diagnostics
-- ---------------------------------------------------------------------------
local Diagnostics = {
	condition = conditions.has_diagnostics,
	static = {
		error_icon = "\u{f0166} ",
		warn_icon = "\u{f002a} ",
		info_icon = "\u{f02fd} ",
		hint_icon = "\u{f0336} ",
	},
	init = function(self)
		self.errors = #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })
		self.warnings = #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.WARN })
		self.info = #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.INFO })
		self.hints = #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.HINT })
	end,
	update = "DiagnosticChanged",
	{
		provider = function(self)
			return self.errors > 0 and (" " .. self.error_icon .. self.errors) or ""
		end,
		hl = { fg = "diag_error" },
	},
	{
		provider = function(self)
			return self.warnings > 0 and (" " .. self.warn_icon .. self.warnings) or ""
		end,
		hl = { fg = "diag_warn" },
	},
	{
		provider = function(self)
			return self.info > 0 and (" " .. self.info_icon .. self.info) or ""
		end,
		hl = { fg = "diag_info" },
	},
	{
		provider = function(self)
			return self.hints > 0 and (" " .. self.hint_icon .. self.hints) or ""
		end,
		hl = { fg = "diag_hint" },
	},
}

-- ---------------------------------------------------------------------------
-- LSP status cache (event-driven; O(1) provider)
-- ---------------------------------------------------------------------------
local _lsp_active = {} ---@type table<integer, table<string|integer, { title?: string, message?: string, percentage?: integer }>>
local _lsp_clients = {} ---@type integer[]
local _lsp_status = ''
local _lsp_names = ''
local _lsp_attached = false
local _lsp_redraw_pending = false
local lsp_status_group = vim.api.nvim_create_augroup('HeirlineLspStatus', { clear = true })

local function lsp_truncate(text)
	if vim.fn.strdisplaywidth(text) <= 40 then
		return text
	end
	return vim.fn.strcharpart(text, 0, 37) .. '…'
end

local function lsp_schedule_redraw()
	if _lsp_redraw_pending then
		return
	end
	_lsp_redraw_pending = true
	vim.schedule(function()
		_lsp_redraw_pending = false
		pcall(vim.cmd, 'redrawstatus')
	end)
end

local function lsp_refresh_status()
	local messages = {}
	local max_percent = nil
	for _, client_id in ipairs(_lsp_clients) do
		local tokens = _lsp_active[client_id]
		if tokens then
			for _, token in pairs(tokens) do
				local message = token.message and ((token.title or '') .. ': ' .. token.message) or token.title
				if message then
					messages[#messages + 1] = message
				end
				if token.percentage then
					max_percent = math.max(max_percent or 0, token.percentage)
				end
			end
		end
	end
	local message = table.concat(messages, ', ')
	local new_status
	if max_percent then
		new_status = message ~= '' and string.format('%3d%%: %s', max_percent, message) or string.format('%3d%%', max_percent)
	else
		new_status = message
	end
	new_status = lsp_truncate(new_status):gsub('%%', '%%%%')
	if new_status == _lsp_status then
		return false
	end
	_lsp_status = new_status
	return true
end

local function lsp_refresh_clients()
	local ids = {}
	local names = {}
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
		ids[#ids + 1] = client.id
		names[#names + 1] = client.name
	end
	local new_names = lsp_truncate(table.concat(names, '∙')):gsub('%%', '%%%%')
	local new_attached = #ids > 0
	local changed = new_names ~= _lsp_names or new_attached ~= _lsp_attached
	_lsp_clients = ids
	_lsp_names = new_names
	_lsp_attached = new_attached
	return changed
end

local function lsp_refresh_all()
	local clients_changed = lsp_refresh_clients()
	local status_changed = lsp_refresh_status()
	return clients_changed or status_changed
end

vim.api.nvim_create_autocmd({ 'LspAttach', 'LspDetach', 'BufEnter', 'WinEnter' }, {
	group = lsp_status_group,
	callback = function(ev)
		if ev.event == 'LspDetach' then
			local client = vim.lsp.get_client_by_id(ev.data.client_id)
			if not client or client:is_stopped() then
				_lsp_active[ev.data.client_id] = nil
			end
		end
		if lsp_refresh_all() then
			lsp_schedule_redraw()
		end
	end,
})

vim.api.nvim_create_autocmd('LspProgress', {
	group = lsp_status_group,
	callback = function(ev)
		local data = ev.data
		local value = data.params.value
		local client_id = data.client_id
		local token_id = data.params.token
		if token_id == nil then
			return
		end
		local tokens = _lsp_active[client_id]
		if not tokens then
			tokens = {}
			_lsp_active[client_id] = tokens
		end

		if value.kind == 'end' then
			tokens[token_id] = nil
			if next(tokens) == nil then
				_lsp_active[client_id] = nil
			end
		else
			local percentage = value.percentage
			if type(percentage) == 'number' then
				percentage = math.max(0, math.min(100, percentage))
			else
				percentage = nil
			end
			local token = tokens[token_id]
			if token then
				token.title = value.title
				token.message = value.message
				token.percentage = percentage
			else
				tokens[token_id] = {
					title = value.title,
					message = value.message,
					percentage = percentage,
				}
			end
		end

		if lsp_refresh_status() then
			lsp_schedule_redraw()
		end
	end,
})

lsp_refresh_all()

local LSPStatus = {
	condition = function()
		return _lsp_attached
	end,
	provider = function()
		if _lsp_status ~= '' then
			return ' \u{f04cb} ' .. _lsp_status
		end
		if _lsp_names ~= '' then
			return ' \u{f04cb} ' .. _lsp_names
		end
		return ''
	end,
	hl = function(self)
		return { fg = self:mode_color(), italic = true }
	end,
}

-- ---------------------------------------------------------------------------
-- Badges (flat: colored FG, no bg)
-- ---------------------------------------------------------------------------
local Badges = {
	{
		condition = function()
			return (vim.g.current_color_theme or "latte") == "nge"
		end,
		provider = "\u{f1bf4} ",
		hl = function()
			if _G.theme_colors then
				local badge = _G.theme_colors.get_badge_colors("theme")
				return { fg = badge.bg, bold = true }
			end
			return { fg = "mauve", bold = true }
		end,
	},
	{
		condition = function()
			return vim.g.experimental_enabled
		end,
		provider = "\u{f0668} ",
		hl = { fg = "peach", bold = true },
	},
}

-- ---------------------------------------------------------------------------
-- File info (hide defaults: utf-8, unix)
-- ---------------------------------------------------------------------------
local FileEncoding = {
	provider = function()
		local enc = (vim.bo.fenc ~= "" and vim.bo.fenc) or vim.o.enc
		if enc == "utf-8" then
			return ""
		end
		return enc:upper() .. " "
	end,
	hl = { fg = "subtext1", italic = true },
}

local FileFormat = {
	provider = function()
		local fmt = vim.bo.fileformat
		if fmt == "unix" then
			return ""
		end
		local symbols = { dos = "\u{f0d72}", mac = "\u{f0035}" }
		return (symbols[fmt] or fmt) .. " "
	end,
	hl = { fg = "subtext1" },
}

local FileType = {
	provider = function()
		local ft = vim.bo.filetype
		return ft ~= "" and ft or "no ft"
	end,
	hl = { fg = "text", bold = true },
}

-- ---------------------------------------------------------------------------
-- Location
-- ---------------------------------------------------------------------------
local Location = {
	provider = "%l/%L:%c",
	hl = { fg = "subtext1" },
}

-- ---------------------------------------------------------------------------
-- Statusline tail widget (ScrollBar or File DNA barcode).
-- The active widget is selected in lua/plugins/statusline/init.lua.
-- ScrollBar implementation: lua/plugins/statusline/widgets/scrollbar.lua
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- Right info island (surface0 accent surround)
-- ---------------------------------------------------------------------------
local InfoSeparator = {
	provider = " \u{2502} ",
	hl = { fg = "overlay0" },
}

local function info_separator(condition)
	return {
		condition = condition,
		provider = InfoSeparator.provider,
		hl = InfoSeparator.hl,
	}
end

local RightInfoIsland = utils.surround({ "\u{e0b6}", "\u{e0b4}" }, "surface0", {
	hl = { bg = "surface0", fg = "text" },
	Badges,
	FileEncoding,
	FileFormat,
	Diagnostics,
	info_separator(function()
		return conditions.has_diagnostics() and _lsp_attached
	end),
	LSPStatus,
	info_separator(function()
		return conditions.has_diagnostics() or _lsp_attached
	end),
	FileType,
	InfoSeparator,
	Location,
})

-- ===========================================================================
-- StatusLine variants
-- ===========================================================================

local egg_registry_ok, egg_registry = pcall(require, 'plugins.easter_eggs')
if not egg_registry_ok or type(egg_registry) ~= 'table' then egg_registry = nil end

local function egg_status_module()
	if not egg_registry or type(egg_registry.statusline) ~= 'function' then return nil end
	local ok, mod, text = pcall(egg_registry.statusline)
	if ok and mod and text then return mod, text end
	return nil
end

local function egg_mode()
	if not egg_registry or type(egg_registry.mode) ~= 'function' then return nil end
	local ok, spec = pcall(egg_registry.mode)
	if ok and type(spec) == 'table' and type(spec.provider) == 'string' then return spec end
	return nil
end

local EggStatus = {
	condition = function() return egg_status_module() ~= nil end,
	provider = function()
		local _, text = egg_status_module()
		return text or ''
	end,
	hl = function()
		local mod = egg_status_module()
		if mod and type(mod.statusline_hl) == 'function' then
			local ok, hl = pcall(mod.statusline_hl)
			if ok and type(hl) == 'table' then return hl end
		end
		return { fg = 'lavender' }
	end,
}

local ModeSlot = {
	fallthrough = false,
	{
		condition = function() return egg_mode() ~= nil end,
		provider = function()
			local spec = egg_mode()
			return spec and spec.provider or ''
		end,
		hl = function()
			local spec = egg_mode()
			return spec and spec.hl or { fg = 'lavender' }
		end,
	},
	{
		condition = function() return egg_mode() == nil end,
		Mode,
	},
}

-- Default statusline for normal buffers
local DefaultStatusline = {
	ModeSlot,
	Space,
	GitBranch,
	GitDiff,
	EggStatus,
	MacroRec,
	Align,
	Space,
	Spell,
	RightInfoIsland,
	Space,
	StatusWidget,
}

-- Special statusline for help, quickfix, man, etc.
local SpecialStatusline = {
	condition = function()
		return conditions.buffer_matches({
			buftype = { "help", "quickfix", "nofile" },
			filetype = { "fugitive", "gitcommit" },
		})
	end,
	Mode,
	Space,
	{
		provider = function()
			local ft = vim.bo.filetype
			return ft ~= "" and ft:upper() or vim.bo.buftype:upper()
		end,
		hl = { fg = "subtext0", bold = true },
	},
	Space,
	{
		-- Show helpfile name or quickfix title
		provider = function()
			if vim.bo.buftype == "help" then
				return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
			end
			if vim.bo.buftype == "quickfix" then
				return vim.w.quickfix_title or ""
			end
			return ""
		end,
		hl = { fg = "text", bold = true },
	},
	Align,
	Location,
}

-- Terminal statusline
local TerminalStatusline = {
	condition = function()
		return conditions.buffer_matches({ buftype = { "terminal" } })
	end,
	Mode,
	Space,
	{
		provider = function()
			local tname = vim.api.nvim_buf_get_name(0):gsub(".*:", "")
			return "\u{f018d} " .. tname
		end,
		hl = { fg = "subtext0", bold = true },
	},
	Align,
}

-- Inactive statusline (dimmed, minimal with git context)
local InactiveStatusline = {
	condition = conditions.is_not_active,
	{
		provider = function()
			return " " .. vim.fn.mode(1):upper() .. " "
		end,
		hl = { fg = "overlay0" },
	},
	{
		init = function(self)
			self.filename = vim.api.nvim_buf_get_name(0)
		end,
		FileIcon,
		FileName,
		hl = { fg = "overlay0", force = true },
	},
	{
		-- Git branch context (dimmed, no ahead/behind to save space)
		condition = conditions.is_git_repo,
		init = function(self)
			self.status_dict = vim.b.gitsigns_status_dict
		end,
		provider = function(self)
			local branch = self.status_dict.head or ""
			if branch == "" then
				return ""
			end
			return " \u{e0a0} " .. branch
		end,
		hl = { fg = "overlay1", italic = true },
	},
	Align,
	{
		provider = "%l:%c",
		hl = { fg = "overlay0" },
	},
}

-- ===========================================================================
-- StatusLines (root: fallthrough = false, carries mode_color static)
-- ===========================================================================
local StatusLines = {
	hl = { bg = "mantle" },
	static = {
		mode_colors = {
			n = "lavender",
			i = "green",
			v = "mauve",
			V = "mauve",
			["\22"] = "mauve",
			c = "peach",
			R = "red",
			t = "lavender",
		},
		mode_color = function(self)
			local mode = vim.fn.mode():sub(1, 1)
			return self.mode_colors[mode] or "lavender"
		end,
	},
	fallthrough = false,
	SpecialStatusline,
	TerminalStatusline,
	InactiveStatusline,
	DefaultStatusline,
}

-- ===========================================================================
-- WinBar
-- ===========================================================================
local WinBarFileIcon = {
	init = function(self)
		local filename = self.filename
		local extension = vim.fn.fnamemodify(filename, ":e")
		self.icon, self.icon_color = devicons.get_icon_color(filename, extension, { default = true })
	end,
	provider = function(self)
		return self.icon and (self.icon .. " ") or ""
	end,
	hl = function(self)
		return { fg = conditions.is_active() and self.icon_color or "overlay0" }
	end,
}

local PATH_SEP = package.config:sub(1, 1)

local function drop_leading(path, n)
	local pos = 1
	for _ = 1, n do
		pos = path:find(PATH_SEP, pos, true)
		if not pos then
			return nil
		end
		pos = pos + 1
	end
	return "\u{2026}" .. PATH_SEP .. path:sub(pos)
end

local WinBarDir = {
	flexible = 1,
	init = function(self)
		self.relpath = vim.fn.fnamemodify(self.filename, ":.")
		local dir = vim.fn.fnamemodify(self.relpath, ":h")
		self.dir = (dir == "." or dir == "") and "" or dir
	end,
	{
		provider = function(self)
			return self.dir ~= "" and (self.dir .. " \u{203a} ") or ""
		end,
	},
	{
		provider = function(self)
			local d = drop_leading(self.dir, 1)
			return d and (d .. " \u{203a} ") or ""
		end,
	},
	{
		provider = function(self)
			local d = drop_leading(self.dir, 2)
			return d and (d .. " \u{203a} ") or ""
		end,
	},
	{
		provider = function(self)
			local d = drop_leading(self.dir, 3)
			return d and (d .. " \u{203a} ") or ""
		end,
	},
	{
		provider = function(self)
			local d = drop_leading(self.dir, 4)
			return d and (d .. " \u{203a} ") or ""
		end,
	},
	{
		provider = function(self)
			local d = drop_leading(self.dir, 5)
			return d and (d .. " \u{203a} ") or ""
		end,
	},
	{ provider = "" },
	hl = { fg = "overlay0" },
}

local WinBarBase = {
	init = function(self)
		self.basename = vim.fn.fnamemodify(self.filename, ":t")
		if self.basename == "" then
			self.basename = "[No Name]"
		end
	end,
	provider = function(self)
		return self.basename
	end,
	hl = function(self)
		return {
			fg = conditions.is_active() and "text" or "overlay0",
			bold = conditions.is_active(),
		}
	end,
}

local WinBarFlags = {
	{
		condition = function()
			return vim.bo.modified
		end,
		provider = " \u{f03eb}",
		hl = { fg = "yellow" },
	},
	{
		condition = function()
			return not vim.bo.modifiable or vim.bo.readonly
		end,
		provider = " \u{f033e}",
		hl = { fg = "red" },
	},
}

local WinBar = {
	init = function(self)
		self.filename = vim.api.nvim_buf_get_name(0)
	end,
	hl = function()
		if not conditions.is_active() then
			return { fg = "overlay0", force = true }
		end
	end,
	WinBarFileIcon,
	WinBarDir,
	WinBarBase,
	WinBarFlags,
}

-- ===========================================================================
-- TabLine (Bufferline)
-- ===========================================================================

local function listed_file_buffers()
	return vim.tbl_filter(function(buf)
		return vim.api.nvim_get_option_value("buflisted", { buf = buf })
			and vim.api.nvim_get_option_value("buftype", { buf = buf }) == ""
			and vim.api.nvim_buf_get_name(buf) ~= ""
	end, vim.api.nvim_list_bufs())
end

-- Buffer number label (position index in buflist, not internal bufnr)
local TablineBufnr = {
	provider = function(self)
		local idx = self._buf_indices and self._buf_indices[self.bufnr]
		return idx and (tostring(idx) .. " ") or ""
	end,
	hl = { fg = "overlay0" },
}

-- Buffer filename (tail only)
local TablineFileName = {
	provider = function(self)
		local filename = self.filename
		filename = filename == "" and "[No Name]" or vim.fn.fnamemodify(filename, ":t")
		return filename
	end,
	hl = function(self)
		return { bold = self.is_active, italic = self.is_active }
	end,
}

-- Modified / readonly / terminal flags per-buffer
local TablineFileFlags = {
	{
		condition = function(self)
			return vim.api.nvim_get_option_value("modified", { buf = self.bufnr })
		end,
		provider = " \u{f03eb}",
		hl = { fg = "yellow" },
	},
	{
		condition = function(self)
			return not vim.api.nvim_get_option_value("modifiable", { buf = self.bufnr })
				or vim.api.nvim_get_option_value("readonly", { buf = self.bufnr })
		end,
		provider = function(self)
			if vim.api.nvim_get_option_value("buftype", { buf = self.bufnr }) == "terminal" then
				return " \u{f018d}"
			else
				return " \u{f033e}"
			end
		end,
		hl = { fg = "red" },
	},
}

-- Assemble filename block: icon + name + flags
local TablineFileNameBlock = {
	init = function(self)
		self.filename = vim.api.nvim_buf_get_name(self.bufnr)
	end,
	hl = function(self)
		if self.is_active then
			return "TabLineSel"
		else
			return "TabLine"
		end
	end,
	on_click = {
		callback = function(_, minwid, _, button)
			if button == "m" then -- middle-click closes buffer
				vim.schedule(function()
					vim.api.nvim_buf_delete(minwid, { force = false })
				end)
			else
				vim.api.nvim_win_set_buf(0, minwid)
			end
		end,
		minwid = function(self)
			return self.bufnr
		end,
		name = "heirline_tabline_buffer_callback",
	},
	TablineBufnr,
	FileIcon,
	TablineFileName,
	TablineFileFlags,
}

-- Close button (only for unmodified buffers)
local TablineCloseButton = {
	condition = function(self)
		return not vim.api.nvim_get_option_value("modified", { buf = self.bufnr })
	end,
	{ provider = " " },
	{
		provider = "\u{f00d}",
		hl = { fg = "overlay0" },
		on_click = {
			callback = function(_, minwid)
				vim.schedule(function()
					vim.api.nvim_buf_delete(minwid, { force = false })
					vim.cmd.redrawtabline()
				end)
			end,
			minwid = function(self)
				return self.bufnr
			end,
			name = "heirline_tabline_close_buffer_callback",
		},
	},
}

-- Wrap each buffer block in powerline surrounds matching the statusline style
local TablineBufferBlock = utils.surround({ "\u{e0b6}", "\u{e0b4}" }, function(self)
	if self.is_active then
		return utils.get_highlight("TabLineSel").bg
	else
		return utils.get_highlight("TabLine").bg
	end
end, { TablineFileNameBlock, TablineCloseButton })

-- Build the bufferline using heirline's make_buflist
local BufferLine = utils.make_buflist(
	TablineBufferBlock,
	{ provider = "\u{f104} ", hl = { fg = "overlay0" } },
	{ provider = " \u{f105}", hl = { fg = "overlay0" } },
	listed_file_buffers
)

-- Tab pages (shown only when ≥2 tabs)
local Tabpage = {
	provider = function(self)
		return "%" .. self.tabnr .. "T " .. self.tabnr .. " T"
	end,
	hl = function(self)
		if self.is_active then
			return { fg = "text", bg = "surface1", bold = true }
		else
			return { fg = "overlay0", bg = "mantle" }
		end
	end,
}

local TabPages = {
	condition = function()
		return #vim.api.nvim_list_tabpages() >= 2
	end,
	{ provider = "%=" },
	utils.make_tablist(Tabpage),
}

-- Build bufnr → position index map once per tabline render (O(M) scan, not O(N×M))
local TabLine = {
	init = function(self)
		local bufs = listed_file_buffers()
		self._buf_indices = {}
		for i, b in ipairs(bufs) do
			self._buf_indices[b] = i
		end
	end,
	BufferLine,
	TabPages,
}

local tabline_group = vim.api.nvim_create_augroup("HeirlineTabline", { clear = true })

local function update_showtabline()
	local bufs = listed_file_buffers()
	local tabs = #vim.api.nvim_list_tabpages()
	vim.o.showtabline = (#bufs > 1 or tabs > 1) and 2 or 0
end

vim.api.nvim_create_autocmd(
	{ "BufAdd", "BufDelete", "BufEnter", "TabEnter", "TabNew", "TabClosed" },
	{ group = tabline_group, callback = update_showtabline }
)

update_showtabline()

-- ===========================================================================
-- Setup
-- ===========================================================================
heirline.setup({
	statusline = StatusLines,
	winbar = WinBar,
	tabline = TabLine,
	opts = {
		disable_winbar_cb = function(args)
			return conditions.buffer_matches({
				buftype = { "nofile", "prompt", "help", "quickfix", "terminal" },
				filetype = {
					"^git.*",
					"fugitive",
					"snacks_picker_list",
					"Trouble",
					"lazy",
					"alpha",
					"dashboard",
				},
			}, args.buf)
		end,
	},
})
