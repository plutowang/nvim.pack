-- =============================================================================
-- Core Autocommands
-- Includes: highlight-on-yank, auto-save, session management,
--           build hooks (PackChanged), LSP log rotation
-- =============================================================================

-- =============================================================================
-- HIGHLIGHT ON YANK
-- =============================================================================
-- 0.13 adds TextPutPost and hl_op; keep 0.12 fallback via on_yank.
local highlight_events = { 'TextYankPost' }
local highlight_callback = vim.hl.on_yank
local highlight_desc = 'Highlight when yanking (copying) text'
if vim.hl.hl_op then
  highlight_events[#highlight_events + 1] = 'TextPutPost'
  highlight_callback = vim.hl.hl_op
  highlight_desc = 'Highlight when yanking (copying) or putting text'
end

vim.api.nvim_create_autocmd(highlight_events, {
  desc = highlight_desc,
  group = vim.api.nvim_create_augroup('nvimpack-highlight-op', { clear = true }),
  callback = function()
    highlight_callback()
  end,
})

-- =============================================================================
-- AUTO-SAVE (replaces auto-save.nvim)
-- Immediate save on BufLeave/FocusLost; debounced 3s save on text change.
-- =============================================================================

local _save_timer = nil
local _autosave_group = vim.api.nvim_create_augroup('nvimpack-autosave', { clear = true })

local function cancel_debounce()
  if _save_timer then
    _save_timer:stop()
  end
end

local function is_saveable(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  return vim.bo[bufnr].modifiable
    and not vim.bo[bufnr].readonly
    and vim.bo[bufnr].buftype == ''
    and vim.bo[bufnr].modified
end

vim.api.nvim_create_autocmd({ 'InsertLeave', 'TextChanged' }, {
  desc = 'Auto-save with 3s debounce',
  group = _autosave_group,
  callback = function()
    if not is_saveable() then return end
    cancel_debounce()
    if not _save_timer then
      _save_timer = vim.uv.new_timer()
    end
    _save_timer:start(3000, 0, vim.schedule_wrap(function()
      cancel_debounce()
      if is_saveable() then
        vim.cmd('silent! write')
      end
    end))
  end,
})

vim.api.nvim_create_autocmd('InsertEnter', {
  desc = 'Cancel deferred auto-save when entering insert mode',
  group = _autosave_group,
  callback = cancel_debounce,
})

vim.api.nvim_create_autocmd({ 'BufLeave', 'FocusLost' }, {
  desc = 'Immediate auto-save on focus/buffer leave',
  group = _autosave_group,
  callback = function()
    cancel_debounce()
    if is_saveable() then
      vim.cmd('silent! write')
    end
  end,
})

vim.api.nvim_create_autocmd('VimLeavePre', {
  desc = 'Close the autosave timer',
  group = _autosave_group,
  callback = function()
    if _save_timer then
      _save_timer:stop()
      _save_timer:close()
      _save_timer = nil
    end
  end,
})

-- =============================================================================
-- SESSION MANAGEMENT (replaces persistence.nvim)
-- Saves session to stdpath('data')/sessions/ on exit; loads on demand.
-- =============================================================================

local _session_dir = vim.fn.stdpath('data') .. '/sessions'
vim.fn.mkdir(_session_dir, 'p')

-- Expose session dir for keymaps in tools.lua
vim.g._native_session_dir = _session_dir

local _session_save_enabled = true
local _session_group = vim.api.nvim_create_augroup('nvimpack-session', { clear = true })

vim.api.nvim_create_autocmd('VimLeavePre', {
  desc = 'Auto-save session on exit',
  group = _session_group,
  callback = function()
    if not _session_save_enabled then return end
    -- Only save if Neovim was opened without file arguments
    if #vim.fn.argv() == 0 then
      local session_file = _session_dir .. '/last.vim'
      pcall(vim.cmd, 'mksession! ' .. vim.fn.fnameescape(session_file))
    end
  end,
})

-- Expose session control for keymap callbacks
function vim.g._session_disable()
  _session_save_enabled = false
  -- Clear the autocmd so the current session is not saved
  vim.api.nvim_create_augroup('nvimpack-session', { clear = true })
  vim.notify('Session auto-save disabled for this session', vim.log.levels.INFO)
end

-- =============================================================================
-- BUILD HOOKS (PackChanged)
-- Run after vim.pack installs/updates a plugin.
-- Uses ev.data.spec.name and ev.data.kind directly per the official
-- vim.pack API.
-- =============================================================================

vim.api.nvim_create_autocmd('PackChanged', {
  desc = 'Run build steps after plugin install/update',
  callback = function(ev)
    local name = ev.data.spec.name
    local kind = ev.data.kind  -- 'install' | 'update' | 'delete'

    if kind ~= 'install' and kind ~= 'update' then
      return
    end

    -- nvim-treesitter: run :TSUpdate after install/update
    if name == 'nvim-treesitter' then
      vim.schedule(function()
        local ok, _ = pcall(vim.cmd, 'TSUpdate')
        if not ok then
          vim.notify('TSUpdate failed — run :TSUpdate manually.', vim.log.levels.WARN)
        end
      end)
    end

    -- blink.cmp v2: build the Rust fuzzy matcher into lib/
    if name == 'blink.cmp' then
      if vim.fn.executable('cargo') == 0 then
        vim.notify('blink.cmp: cargo not found; fuzzy matching will use Lua', vim.log.levels.WARN)
        return
      end
      vim.schedule(function()
        pcall(function() vim.cmd.packadd('blink.lib') end)
        pcall(function() vim.cmd.packadd('blink.cmp') end)
        local called, ok, err = pcall(function()
          return require('blink.cmp').build():pwait()
        end)
        if called and ok then
          vim.notify('blink.cmp Rust fuzzy library built', vim.log.levels.INFO)
        else
          local msg = called and err or ok
          vim.notify('blink.cmp Rust build failed: ' .. tostring(msg), vim.log.levels.ERROR)
        end
      end)
    end

    -- blink.pairs: download the prebuilt parser binary
    if name == 'blink.pairs' then
      vim.schedule(function()
        pcall(function() vim.cmd.packadd('blink.lib') end)
        pcall(function() vim.cmd.packadd('blink.pairs') end)
        local ok, err = pcall(function()
          require('blink.pairs').download():pwait(60000)
        end)
        if ok then
          vim.notify('blink.pairs prebuilt binary downloaded', vim.log.levels.INFO)
        else
          vim.notify(
            'blink.pairs download failed: ' .. tostring(err)
              .. ' — run :lua require("blink.pairs").build()',
            vim.log.levels.ERROR
          )
        end
      end)
    end
  end,
})

-- =============================================================================
-- LSP LOG ROTATION
-- Truncate the LSP log file on VimEnter if it exceeds 10 MB to prevent
-- unbounded growth (the default log level is WARN, which still accumulates).
-- The log is recreated automatically when LSP clients start.
-- =============================================================================
vim.api.nvim_create_autocmd('VimEnter', {
  desc = 'Truncate oversized LSP log file',
  group = vim.api.nvim_create_augroup('nvimpack-lsp-log-rotation', { clear = true }),
  callback = function()
    local log_path = vim.lsp.log.get_filename()
    if not log_path then return end
    local ok, stat = pcall(vim.uv.fs_stat, log_path)
    if ok and stat and stat.size > 10 * 1024 * 1024 then
      pcall(vim.uv.fs_unlink, log_path)
    end
  end,
})
