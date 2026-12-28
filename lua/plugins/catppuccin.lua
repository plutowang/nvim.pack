-- Catppuccin colorscheme

local palette = require('core.palette')

local themes = {
  latte = { flavour = 'latte', background = 'light' },
  nge = {
    flavour = 'mocha',
    background = 'dark',
    color_overrides = {
      mocha = palette.nge,
    },
  },
}

local function get_active_theme_name()
  return vim.g.current_color_theme or 'latte'
end

local function set_active_theme(theme_name)
  vim.g.current_color_theme = theme_name
  vim.schedule(function()
    if vim.v.this_session ~= '' then
      vim.cmd('mksession!')
    end
  end)
end

local theme_colors = {
  get_active_theme = function()
    return get_active_theme_name()
  end,

  get_theme_based_value = function(nge_value, latte_value)
    return get_active_theme_name() == 'nge' and nge_value or latte_value
  end,

  get_badge_colors = function(component)
    local is_nge = get_active_theme_name() == 'nge'
    if component == 'theme' then
      return is_nge and { fg = palette.nge.base, bg = palette.nge.lavender, bold = true }
                    or { fg = '#4c4f69', bg = '#f5c2e7', bold = true }
    else
      return is_nge and { fg = palette.nge.base, bg = palette.nge.green, bold = true }
                    or { fg = '#eff1f5', bg = '#8839ef', bold = true }
    end
  end,
}

_G.theme_colors = theme_colors

local lsp_styles = {
  inlay_hints = { background = false },
}

--- Single source of truth for catppuccin options. Used at startup and on toggle.
--- @param theme_config table
local function apply_theme(theme_config)
  require('catppuccin').setup {
    flavour = theme_config.flavour,
    term_colors = false,
    lsp_styles = lsp_styles,
    dim_inactive = {
      enabled = true,
      shade = theme_config.background == 'light' and 'light' or 'dark',
      percentage = 0.12,
    },
    color_overrides = theme_config.color_overrides,
    styles = {
      comments = { 'italic' },
      conditionals = { 'italic' },
      functions = { 'bold' },
      keywords = { 'bold' },
      types = { 'italic' },
    },
    auto_integrations = false,
    integrations = {
      cmp = true,
      gitsigns = true,
      treesitter = true,
      treesitter_context = true,
      notify = true,
      mason = true,
      snacks = true,
      which_key = true,
      flash = true,
      lsp_trouble = true,
      indent_blankline = { enabled = true, scope_color = 'lavender' },
      dap = { enabled = true, enable_ui = true },
      render_markdown = true,
      blink_cmp = true,
      blink_pairs = true,
      diffview = true,
      grug_far = true,
      nvim_surround = true,
      neotest = true,
    },
    custom_highlights = function(colors)
      return {
        WinSeparator = { fg = colors.surface2, bg = colors.base },
        Folded = { style = { 'italic', 'bold' } },
        LineNr = { fg = colors.overlay0 },
        CursorLineNr = { fg = colors.mauve, style = { 'bold' } },
        Visual = { bg = colors.surface1, style = {} },
        MatchParen = { fg = colors.peach, bg = colors.none, style = { 'bold', 'underline' } },
        LspInlayHint = { fg = colors.overlay0, style = { 'italic' } },
        GitSignsUntracked = { fg = colors.overlay1 },
        BlinkCmpGhostText = { fg = colors.overlay0, style = { 'italic' } },
        BlinkPairsRed = { fg = colors.red },
        BlinkPairsPeach = { fg = colors.peach },
        BlinkPairsYellow = { fg = colors.yellow },
        BlinkPairsGreen = { fg = colors.green },
        BlinkPairsSky = { fg = colors.sky },
        BlinkPairsBlue = { fg = colors.blue },
        BlinkPairsMauve = { fg = colors.mauve },
        BlinkPairsUnmatched = { fg = colors.red, style = { 'bold' } },
        BlinkPairsMatchParen = { fg = colors.peach, style = { 'bold' } },
        TabLine = { bg = colors.mantle, fg = colors.overlay0 },
        TabLineFill = { bg = colors.mantle },
        TabLineSel = { bg = colors.surface1, fg = colors.text, style = { 'bold' } },
        WinBar = { bg = colors.mantle, fg = colors.text },
        WinBarNC = { bg = colors.mantle, fg = colors.overlay0 },
        StatusLine = { bg = colors.mantle },
        StatusLineNC = { bg = colors.mantle },
        DiagnosticHint = { fg = colors.teal },
        IblIndent = { fg = colors.surface0 },
        IblScope = { fg = colors.surface2 },
        LspReferenceText = { bg = colors.surface1, style = { 'bold' } },
        LspReferenceRead = { bg = colors.surface1, style = { 'bold' } },
        LspReferenceWrite = { bg = colors.peach, fg = colors.base, style = { 'bold' } },
        WhichKey = { fg = colors.lavender, style = { 'bold' } },
        WhichKeyGroup = { fg = colors.lavender },
        WhichKeyDesc = { fg = colors.lavender },
        WhichKeySeparator = { fg = colors.overlay1 },
        MasonNormal = { bg = colors.mantle, fg = colors.text, blend = 10 },
        MasonHeader = { bg = colors.blue, fg = colors.mantle, style = { 'bold' } },
        MasonHeaderSecondary = { bg = colors.lavender, fg = colors.mantle, style = { 'bold' } },
        MasonHighlight = { fg = colors.blue },
        MasonHighlightBlock = { bg = colors.blue, fg = colors.mantle },
        MasonHighlightBlockBold = { bg = colors.blue, fg = colors.mantle, style = { 'bold' } },
        MasonHighlightSecondary = { fg = colors.lavender },
        MasonHighlightBlockSecondary = { bg = colors.lavender, fg = colors.mantle },
        MasonHighlightBlockBoldSecondary = { bg = colors.lavender, fg = colors.mantle, style = { 'bold' } },
        MasonMuted = { fg = colors.overlay1 },
        MasonMutedBlock = { bg = colors.overlay1, fg = colors.mantle },
        MasonMutedBlockBold = { bg = colors.overlay1, fg = colors.mantle, style = { 'bold' } },
        ['@variable.angular'] = { fg = colors.mauve, style = { 'italic' } },
        NeotestPassed = { fg = colors.green, style = { 'bold' } },
        NeotestFailed = { fg = colors.red, style = { 'bold' } },
        NeotestRunning = { fg = colors.yellow, style = { 'bold' } },
        NeotestSkipped = { fg = colors.blue, style = { 'bold' } },
      }
    end,
  }
end

local function set_terminal_colors(theme_name)
  local colors = palette.terminal[theme_name]
  for i = 0, 15 do
    vim.g['terminal_color_' .. i] = colors[i]
  end
end

local function toggle_between_themes()
  local current = get_active_theme_name()
  local new_theme = current == 'latte' and 'nge' or 'latte'
  set_active_theme(new_theme)

  local theme_config = themes[new_theme]
  vim.opt.background = theme_config.background
  apply_theme(theme_config)

  vim.cmd('colorscheme catppuccin')

  -- Reapply terminal colors (Catppuccin term_colors reset them)
  set_terminal_colors(new_theme)

  if package.loaded['heirline'] then
    require('heirline').reset_highlights()
    vim.cmd('redrawstatus')
  end
end

_G.toggle_color_theme = toggle_between_themes

vim.api.nvim_create_user_command('NGE', toggle_between_themes, {
  desc = 'Toggle Latte / NGE theme',
})

-- UI tweaks
vim.opt.shortmess:append 'q'

local current_theme = get_active_theme_name()
local theme_config = themes[current_theme]

vim.opt.background = theme_config.background

apply_theme(theme_config)

-- Derive float surfaces from the palette we just configured. Registration only:
-- the `colorscheme` command below fires the first (and only) derivation.
require('core.surfaces').attach()

vim.cmd.colorscheme 'catppuccin'

-- Terminal color palette follows the active theme.
set_terminal_colors(current_theme)
