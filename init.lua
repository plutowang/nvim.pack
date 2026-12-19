-- =============================================================================
-- Neovim 0.13+ configuration using vim.pack + core.pack loading engine
-- =============================================================================

-- Enable the new Lua loader for faster startup
if vim.loader then
  vim.loader.enable()
end

-- Neovim 0.13 removed deprecated vim.tbl_islist; neotest-mocha still calls it
-- in build_spec. Alias vim.islist on 0.13+ until the adapter fixes its call.
if vim.fn.has('nvim-0.13') == 1 and not vim.tbl_islist then
  vim.tbl_islist = vim.islist
end

vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- Mason's setup() prepends its bin dir to PATH, but setup is deferred and LSP
-- clients can start first. Prepend the same directory cheaply so Mason-installed
-- servers resolve on GUI/non-zsh launches too.
local mason_bin = vim.fs.joinpath(vim.fn.stdpath('data'), 'mason', 'bin')
if vim.fn.isdirectory(mason_bin) == 1 then
  local sep = package.config:sub(1, 1) == '\\' and ';' or ':'
  local path = vim.env.PATH or ''
  local already_present = false
  for entry in path:gmatch('[^' .. sep .. ']+') do
    if entry == mason_bin then
      already_present = true
      break
    end
  end
  if not already_present then
    vim.env.PATH = path == '' and mason_bin or (mason_bin .. sep .. path)
  end
end

-- Disable built-in plugins we don't need
local disabled_built_ins = {
  'netrw', 'netrwPlugin', 'netrwSettings', 'netrwFileHandlers',
  'gzip', 'zip', 'zipPlugin', 'tar', 'tarPlugin',
  'getscript', 'getscriptPlugin', 'vimball', 'vimballPlugin',
  '2html_plugin', 'logipat', 'rrhelper', 'spellfile_plugin', 'matchit',
  -- Neovim 0.13 built-ins: keep previous no-directory-browser/no-zip surface.
  'nvim_dir_plugin', 'nvim_zip_plugin',
}
for _, plugin in ipairs(disabled_built_ins) do
  vim.g['loaded_' .. plugin] = 1
end

-- Core settings
require('core.options')
require('core.keymaps')
require('core.autocmds')

-- Plugin declarations (vim.pack.add with load = no-op) + loading engine setup.
-- require('plugins') does everything: installs plugins, registers the declarative
-- loading rules, and sets up autocmds / keymaps / deferred loaders.
require('plugins')
