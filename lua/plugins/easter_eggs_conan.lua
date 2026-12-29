-- Light-theme (Latte) Easter eggs.
-- Phase 1a: APTX4869 persistent review mode (foldlevel=1 skeleton).
local M = {}

local augroup = vim.api.nvim_create_augroup('nvimpack-easter-eggs-conan', { clear = true })
local aptx = {} -- winid -> { foldlevel, foldenable, view, target }
local triggered = {}
local last_trigger_ts = 0
local hint_text, hint_until, hint_timer = nil, 0, nil
local idle_visible, idle_timer = false, nil
local last_errors = {}

local function enabled()
  return vim.g.conan_eggs ~= false
end

local function active()
  return enabled() and (vim.g.current_color_theme or 'latte') ~= 'nge'
end

local function restore_win(win)
  local st = aptx[win]
  aptx[win] = nil
  if not st or not vim.api.nvim_win_is_valid(win) then return end
  vim.cmd.redrawstatus()
  vim.wo[win].foldlevel = st.foldlevel
  vim.wo[win].foldenable = st.foldenable
  vim.api.nvim_win_call(win, function()
    if st.view then vim.fn.winrestview(st.view) end
  end)
end

local function restore_all()
  for win in pairs(aptx) do restore_win(win) end
end

local function enter_win(win, level)
  local view = vim.api.nvim_win_call(win, function() return vim.fn.winsaveview() end)
  aptx[win] = {
    foldlevel = vim.wo[win].foldlevel,
    foldenable = vim.wo[win].foldenable,
    view = view,
    target = level,
  }
  vim.wo[win].foldenable = true
  if level == 1 and vim.wo[win].foldlevel > 2 then
    local st = aptx[win]
    vim.wo[win].foldlevel = 2
    vim.defer_fn(function()
      if aptx[win] ~= st or not vim.api.nvim_win_is_valid(win) then return end
      vim.wo[win].foldlevel = 1
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview(st.view)
      end)
      vim.cmd.redrawstatus()
    end, 80)
  else
    vim.wo[win].foldlevel = level
    vim.api.nvim_win_call(win, function()
      vim.fn.winrestview(view)
    end)
  end
  vim.cmd.redrawstatus()
end

local function toggle_aptx(win, bang)
  if not active() then return end
  if aptx[win] then
    restore_win(win)
  else
    enter_win(win, bang and 0 or 1)
  end
end

local function stop_handle(handle)
  if not handle then return end
  pcall(handle.stop, handle)
  pcall(handle.close, handle)
end

local function clear_hint()
  stop_handle(hint_timer)
  hint_timer = nil
  if hint_text then
    hint_text, hint_until = nil, 0
    vim.cmd.redrawstatus()
  end
end

local function show_hint(text)
  if not active() then return end
  hint_text, hint_until = text, vim.uv.now() + 2000
  stop_handle(hint_timer)
  local timer = vim.uv.new_timer()
  hint_timer = timer
  if not timer then
    vim.cmd.redrawstatus()
    return
  end
  timer:start(
    2000,
    0,
    vim.schedule_wrap(function()
      if hint_timer ~= timer then return end
      stop_handle(timer)
      hint_timer = nil
      hint_text, hint_until = nil, 0
      vim.cmd.redrawstatus()
    end)
  )
  vim.cmd.redrawstatus()
end

local function stop_idle()
  stop_handle(idle_timer)
  idle_timer = nil
  if idle_visible then
    idle_visible = false
    vim.cmd.redrawstatus()
  end
end

local function arm_idle()
  if not active() then return end
  stop_handle(idle_timer)
  local timer = vim.uv.new_timer()
  idle_timer = timer
  if not timer then return end
  timer:start(
    2000,
    0,
    vim.schedule_wrap(function()
      if idle_timer ~= timer then return end
      stop_handle(timer)
      idle_timer = nil
      if active() and vim.fn.mode() == 'n' then
        idle_visible = true
        vim.cmd.redrawstatus()
      end
    end)
  )
end

local function trigger_4869()
  local buf = vim.api.nvim_get_current_buf()
  if triggered[buf] then return end
  local now = vim.uv.now()
  if now - last_trigger_ts < 15000 then return end
  triggered[buf] = true
  last_trigger_ts = now
  if vim.g.conan_aptx_auto == true then
    local win = vim.api.nvim_get_current_win()
    if not aptx[win] then enter_win(win, 1) end
  else
    show_hint('APTX4869｜:APTX4869')
  end
end

local function check_4869_line()
  if active() and vim.fn.line('.') == 4869 then trigger_4869() end
end

local function check_4869_buffer()
  if active() and vim.fn.line('$') == 4869 then trigger_4869() end
end

local function on_diagnostic(ev)
  local buf = (ev and ev.buf and ev.buf ~= 0) and ev.buf or vim.api.nvim_get_current_buf()
  local count = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR })
  local prev = last_errors[buf]
  last_errors[buf] = count
  if active() and prev ~= nil and prev > 0 and count == 0 and buf == vim.api.nvim_get_current_buf() then
    show_hint('真実はいつもひとつ｜CASE CLOSED')
  end
end

local function define_aptx_hl()
  local groups = {
    AptxCapsuleLeft = { bg = '#ffffff', fg = '#b00020', bold = true },
    AptxCapsuleLeftCap = { fg = '#ffffff' },
    AptxCapsuleTransition = { fg = '#ffffff', bg = '#d20f39' },
    AptxCapsuleRight = { bg = '#d20f39', fg = '#eff1f5', bold = true },
    AptxCapsuleRightCap = { fg = '#d20f39' },
    AptxSuffix = { fg = '#b00020', bold = true },
  }
  for name, spec in pairs(groups) do
    vim.api.nvim_set_hl(0, name, spec)
  end
end

local function mode_provider()
  local style = vim.g.aptx_capsule_style or 'capsule'
  if style == 'half' then
    return '%#AptxSuffix#◐ 見た目は子供、頭脳は大人'
  elseif style == 'text' then
    return '%#AptxCapsuleLeft# APTX-4869 %#AptxSuffix#見た目は子供、頭脳は大人'
  end
  return '%#AptxCapsuleLeftCap#%#AptxCapsuleLeft# APTX %#AptxCapsuleTransition#%#AptxCapsuleRight# 4869 %#AptxCapsuleRightCap# %#AptxSuffix#見た目は子供、頭脳は大人'
end

function M.mode()
  if not active() then return nil end
  if not aptx[vim.api.nvim_get_current_win()] then return nil end
  return { provider = mode_provider(), hl = { fg = 'lavender' } }
end

local function on_colorscheme()
  define_aptx_hl()
  if not active() then
    restore_all()
    stop_idle()
    clear_hint()
    vim.cmd.redrawstatus()
  end
end

function M.setup()
  define_aptx_hl()
  vim.api.nvim_create_user_command('APTX4869', function(opts)
    toggle_aptx(vim.api.nvim_get_current_win(), opts.bang)
  end, { bang = true, desc = 'Toggle APTX4869 review mode (light theme)' })

  vim.api.nvim_create_autocmd('ColorScheme', { group = augroup, callback = on_colorscheme })
  vim.api.nvim_create_autocmd('WinClosed', {
    group = augroup,
    callback = function(ev)
      local win = tonumber(ev.match)
      if win then aptx[win] = nil end
    end,
  })
  vim.api.nvim_create_autocmd('CursorMoved', {
    group = augroup,
    callback = function()
      stop_idle()
      check_4869_line()
    end,
  })
  vim.api.nvim_create_autocmd('CursorHold', { group = augroup, callback = arm_idle })
  vim.api.nvim_create_autocmd('InsertEnter', { group = augroup, callback = stop_idle })
  vim.api.nvim_create_autocmd('DiagnosticChanged', { group = augroup, callback = on_diagnostic })
  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufEnter' }, { group = augroup, callback = check_4869_buffer })
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = augroup,
    callback = function(ev)
      triggered[ev.buf] = nil
      last_errors[ev.buf] = nil
    end,
  })
  -- Initial buffer was loaded before UIEnter: seed error baseline and check 4869.
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      last_errors[buf] = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR })
    end
  end
  local cur = vim.api.nvim_get_current_buf()
  if active() and vim.api.nvim_buf_line_count(cur) == 4869 then
    check_4869_buffer()
  end
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = augroup,
    callback = function()
      stop_idle()
      clear_hint()
      restore_all()
    end,
  })
  require('plugins.easter_eggs').register(M)
end

function M.statusline()
  if not active() then return nil end
  local win = vim.api.nvim_get_current_win()
  if aptx[win] then return nil end
  if hint_text and vim.uv.now() < hint_until then
    return hint_text
  end
  if idle_visible and vim.fn.mode() == 'n' then
    return '眠りの小五郎'
  end
  return nil
end

function M.statusline_hl()
  if not active() then return { fg = 'lavender' } end
  if aptx[vim.api.nvim_get_current_win()] then
    return { fg = 'lavender' }
  end
  if hint_text and vim.uv.now() < hint_until then
    if hint_text:find('真実はいつもひとつ', 1, true) then
      return { fg = 'blue', bold = true }
    end
    return { fg = 'blue' }
  end
  if idle_visible and vim.fn.mode() == 'n' then
    return { fg = 'overlay1' }
  end
  return { fg = 'lavender' }
end

return M
