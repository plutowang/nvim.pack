-- =============================================================================
-- Core Options
-- =============================================================================

-- Aggressively disable unused providers
vim.g.loaded_node_provider = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_python_provider = 0

-- Disable unused built-in plugins for startup speed
vim.g.loaded_matchit = 1
vim.g.loaded_matchparen = 1
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.g.loaded_gzip = 1
vim.g.loaded_tar = 1
vim.g.loaded_tarPlugin = 1
vim.g.loaded_zip = 1
vim.g.loaded_zipPlugin = 1
vim.g.loaded_2html_plugin = 1
vim.g.loaded_vimball = 1
vim.g.loaded_vimballPlugin = 1
vim.g.loaded_getscript = 1
vim.g.loaded_getscriptPlugin = 1

-- Nerd Font availability flag (used by plugins)
vim.g.have_nerd_font = true

-- =============================================================================
-- Display
-- =============================================================================
vim.o.number = true
vim.o.relativenumber = true
vim.o.mouse = 'a'
vim.o.showmode = false
vim.o.cursorline = true
vim.o.signcolumn = 'yes'
vim.o.termguicolors = true
vim.o.laststatus = 3
vim.opt.pumblend = 12
vim.opt.winblend = 12
vim.opt.smoothscroll = true
-- 0.12+ features; has() is a floor, so this remains active on 0.13+.
if vim.fn.has('nvim-0.12') == 1 then
  pcall(function() vim.o.winborder = 'rounded' end)
  pcall(function() vim.o.pumborder = 'rounded' end)
end

-- Terminal title: compact repo path for Ghostty tabs. Files show their path
-- relative to the repo root; deep paths keep the last directory and file with
-- '…/' for omitted directories. Native %m keeps the modified flag; titlelen=0
-- lets the terminal truncate if still too long.
vim.o.title = true
vim.o.titlelen = 0

local title_aug = vim.api.nvim_create_augroup('buffer-title', { clear = true })
local title_cache = {} -- [bufnr] = { key = string, template = string }

local function escape_title(text)
  return (text:gsub('%%', '%%%%'):gsub('%c', ' '))
end

local function compact_path(relative)
  local parts = {}
  for part in relative:gmatch('[^/\\]+') do
    parts[#parts + 1] = part
  end
  if #parts <= 2 then
    return relative
  end
  return '…/' .. parts[#parts - 1] .. '/' .. parts[#parts]
end

local function title_for(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local is_file = name ~= '' and vim.bo[buf].buftype == '' and not name:match('^%a[%w+.-]*://')
  local key = is_file and name or vim.fn.getcwd()

  local hit = title_cache[buf]
  if hit and hit.key == key then
    return hit.template
  end

  local root = vim.fs.root(buf, '.git')
  if not root then
    root = is_file and vim.fs.dirname(name) or vim.fn.getcwd()
  end

  local project = vim.fs.basename(root) or ''
  if project == '' then
    project = 'root'
  end

  local template
  if is_file then
    local relative = vim.fs.relpath(root, name) or vim.fs.basename(name) or ''
    if relative ~= '' then
      template = escape_title(project .. '/' .. compact_path(relative)) .. '%m'
    end
  end
  if not template then
    template = escape_title(project) .. '/%t%m'
  end

  title_cache[buf] = { key = key, template = template }
  return template
end

local function update_title()
  local title = title_for(vim.api.nvim_get_current_buf())
  if vim.o.titlestring ~= title then
    vim.o.titlestring = title
  end
end

vim.api.nvim_create_autocmd({ 'BufEnter', 'BufFilePost', 'BufNew', 'DirChanged' }, {
  group = title_aug,
  callback = update_title,
})

vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
  group = title_aug,
  callback = function(args) title_cache[args.buf] = nil end,
})

-- =============================================================================
-- Canvas
-- =============================================================================
-- No end-of-buffer marker, no fold filler dots. Separator glyphs are already
-- Neovim's defaults; listed so the canvas has a single owner.
vim.opt.fillchars = {
  eob = ' ',
  fold = ' ',
  vert = '│',
  horiz = '─',
  foldsep = '│',
}

-- =============================================================================
-- Editing
-- =============================================================================
vim.o.clipboard = 'unnamedplus'
vim.o.breakindent = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.inccommand = 'split'
vim.o.confirm = true
vim.o.scrolloff = 10
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.o.wrap = true
vim.o.sidescrolloff = 8

-- =============================================================================
-- Performance
-- =============================================================================
vim.o.updatetime = 250
vim.o.timeoutlen = 300
vim.opt.ttimeoutlen = 10
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.shortmess:append('c')
vim.opt.synmaxcol = 500
vim.opt.regexpengine = 0 -- auto-select best regex engine

-- =============================================================================
-- Files & History
-- =============================================================================
vim.o.undofile = true
vim.opt.undolevels = 10000
vim.opt.history = 1000
vim.opt.hidden = true
-- Stack-style jumplist; keep Neovim's default "clean" (drop unloaded buffers).
vim.opt.jumpoptions = 'stack,clean'

-- =============================================================================
-- Splits
-- =============================================================================
vim.o.splitright = true
vim.o.splitbelow = true

-- =============================================================================
-- Folding
-- =============================================================================
vim.o.foldmethod = 'expr'
if vim.fn.has('nvim-0.13') == 1 then
  vim.wo.foldexpr = vim.treesitter.foldexpr
else
  vim.wo.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
end
if vim.fn.has('nvim-0.12') == 1 then
  vim.opt.foldtext = ''
end
vim.o.foldlevel = 99
vim.o.foldlevelstart = 99
vim.o.foldenable = true
vim.opt.foldnestmax = 3

-- =============================================================================
-- Diff
-- =============================================================================
if vim.fn.has('nvim-0.12') == 1 then
  vim.opt.diffopt = {
    'internal',
    'filler',
    'closeoff',
    'indent-heuristic',
    'inline:word',
    'algorithm:histogram',
    'linematch:40',
  }
end

-- =============================================================================
-- Completion
-- =============================================================================
vim.opt.pumheight = 15
vim.opt.pumwidth = 30
vim.opt.completeopt = { 'menu', 'menuone', 'noselect' }

-- =============================================================================
-- Filetype detection patches
-- =============================================================================
vim.filetype.add({
  pattern = {
    ['.*/.*%.component%.html'] = 'htmlangular',
    ['%.gitlab%-ci%.ya?ml'] = 'yaml.gitlab',
  },
})

-- Load matchit on demand for HTML/XML so % can match tags without enabling
-- the Vimscript plugin for every filetype.
vim.api.nvim_create_autocmd({ 'BufReadPre', 'BufNewFile' }, {
  group = vim.api.nvim_create_augroup('nvimpack-matchit', { clear = true }),
  pattern = { '*.html', '*.htm', '*.xml' },
  once = true,
  callback = function()
    vim.g.loaded_matchit = nil
    local ok = pcall(vim.cmd, 'packadd matchit')
    if not ok then
      vim.notify('matchit failed to load', vim.log.levels.WARN)
    end
  end,
})

-- =============================================================================
-- Minimal chrome for all floating windows
-- Borders come from 'winborder' or the plugin's explicit border.
-- =============================================================================
local orig_open_win = vim.api.nvim_open_win
vim.api.nvim_open_win = function(buffer, enter, config)
  if config and config.relative and not config.style then
    config.style = 'minimal'
  end
  return orig_open_win(buffer, enter, config)
end

local ui2_active = false
if vim.fn.has('nvim-0.12') == 1 then
  local function enable_ui2()
    local ok = pcall(function() require('vim._core.ui2').enable() end)
    ui2_active = ok and #vim.api.nvim_list_uis() > 0
    return ui2_active
  end

  ui2_active = enable_ui2()
  if not ui2_active then
    vim.api.nvim_create_autocmd('UIEnter', {
      once = true,
      callback = function() enable_ui2() end,
    })
  end
end

-- Keep one command-line row visible; 0.13: tabpage-local (default 1).
vim.o.cmdheight = 1
