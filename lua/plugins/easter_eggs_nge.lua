-- Dark-theme (NGE) Easter eggs: theme transition notifications, synchro rate
-- statusline gauge, and diagnostic-error alarm.
local M = {}

local augroup = vim.api.nvim_create_augroup('nvimpack-easter-eggs-nge', { clear = true })
local last_theme = nil
local alarm_visible = false
local alarm_timer = nil
local error_counts = {}
local ALARM_INTERVAL_MS = 150
local ALARM_FLASH_TICKS = 6
local SYNCHRO_GREEN_MIN = 80
local SYNCHRO_PEACH_MIN = 50

local function enabled()
  return vim.g.nge_eggs ~= false
end

local function active()
  return enabled() and (vim.g.current_color_theme or 'latte') == 'nge'
end

local function stop_alarm_timer()
  if not alarm_timer then return end
  local timer = alarm_timer
  alarm_timer = nil
  local stop_ok, stop_err = pcall(timer.stop, timer)
  local close_ok, close_err = pcall(timer.close, timer)
  if not stop_ok or not close_ok then
    vim.notify(
      'easter_eggs_nge: timer cleanup failed: ' .. tostring(stop_err or close_err),
      vim.log.levels.WARN
    )
  end
end

local function stop_alarm()
  stop_alarm_timer()
  if alarm_visible then
    alarm_visible = false
    vim.cmd.redrawstatus()
  end
end

function M.trigger_alarm()
  if not active() or vim.g.magi_animation == false then
    stop_alarm()
    return
  end
  stop_alarm_timer()
  local timer = vim.uv.new_timer()
  if not timer then
    stop_alarm()
    error('trigger_alarm: failed to create alarm timer')
  end
  alarm_timer = timer
  alarm_visible = true
  local ticks = 0
  local started, start_error = pcall(function()
    timer:start(
      ALARM_INTERVAL_MS,
      ALARM_INTERVAL_MS,
      vim.schedule_wrap(function()
        if alarm_timer ~= timer then return end
        ticks = ticks + 1
        if ticks >= ALARM_FLASH_TICKS then
          stop_alarm_timer()
          alarm_visible = false
          vim.cmd.redrawstatus()
          return
        end
        alarm_visible = not alarm_visible
        vim.cmd.redrawstatus()
      end)
    )
  end)
  if not started then
    stop_alarm()
    error('trigger_alarm: failed to start alarm timer: ' .. tostring(start_error))
  end
  vim.cmd.redrawstatus()
end

local function on_diagnostic(ev)
  local buf = (ev and ev.buf and ev.buf ~= 0) and ev.buf or vim.api.nvim_get_current_buf()
  local count = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR })
  local prev = error_counts[buf]
  error_counts[buf] = count
  if (prev == nil or prev == 0) and count > 0
    and active() and buf == vim.api.nvim_get_current_buf() then
    M.trigger_alarm()
  end
end

local function on_colorscheme()
  local current = vim.g.current_color_theme or 'latte'
  if not active() then
    stop_alarm()
  end
  if not enabled() then
    last_theme = current
    return
  end
  if current ~= last_theme then
    if current == 'nge' then
      vim.notify('シンクロ開始\nSYNC START', vim.log.levels.INFO, { title = 'NGE' })
    elseif last_theme == 'nge' then
      vim.notify('通常モード\nSYNC END', vim.log.levels.INFO, { title = 'NGE' })
    end
  end
  last_theme = current
end

local state_warned = false
local function state_module()
  local ok, state = pcall(require, 'plugins.magi.state')
  if ok then return state end
  if not state_warned then
    state_warned = true
    vim.notify('easter_eggs_nge: failed to load magi.state: ' .. tostring(state), vim.log.levels.WARN)
  end
  return nil
end

function M.setup()
  last_theme = vim.g.current_color_theme or 'latte'
  vim.api.nvim_create_autocmd('ColorScheme', {
    group = augroup,
    callback = on_colorscheme,
  })
  vim.api.nvim_create_autocmd('DiagnosticChanged', { group = augroup, callback = on_diagnostic })
  vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = augroup,
    callback = function(ev)
      error_counts[ev.buf] = nil
    end,
  })
  local function clear_state_cache(ev)
    local state = state_module()
    if not state or not state.clear_cache then return end
    local buf = ev and ev.event ~= 'ColorScheme' and ev.buf and ev.buf ~= 0 and ev.buf or nil
    state.clear_cache(buf)
  end
  vim.api.nvim_create_autocmd({ 'DiagnosticChanged', 'BufEnter', 'ColorScheme' }, {
    group = augroup,
    callback = clear_state_cache,
  })
  vim.api.nvim_create_autocmd('User', {
    group = augroup,
    pattern = 'GitSignsUpdate',
    callback = clear_state_cache,
  })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = augroup,
    callback = stop_alarm,
  })
  require('plugins.easter_eggs').register(M)
end

local function current_score()
  local state = state_module()
  if not state or not state.synchro_rate then return nil end
  return state.synchro_rate(vim.api.nvim_get_current_buf())
end

function M.statusline()
  if not active() then return nil end
  local score = current_score()
  local text = score and string.format('シンクロ率 %.1f%%', score) or 'シンクロ率 --'
  if alarm_visible then text = text .. ' 警報' end
  return text
end

function M.statusline_hl()
  if not active() then return { fg = 'overlay1' } end
  if alarm_visible then return { fg = 'red', bold = true } end
  local score = current_score()
  if score and score >= SYNCHRO_GREEN_MIN then return { fg = 'green' } end
  if score and score >= SYNCHRO_PEACH_MIN then return { fg = 'peach' } end
  if score then return { fg = 'red' } end
  return { fg = 'overlay1' }
end

return M
