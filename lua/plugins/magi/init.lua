local M = {}
local state = require('plugins.magi.state')
local layout = require('plugins.magi.layout')
local animation = require('plugins.magi.animation')
local AMBIENT_INTERVAL_MS = 600

local magi = {
  win = nil,
  buf = nil,
  source_buf = nil,
  origin_win = nil,
  snapshot = nil,
  anim = nil,
  animating = false,
  stage = 1,
  gen = 0,
  on_key_ns = nil,
  alarm_done = false,
  ambient = { timer = nil, phase = 0, requested = false },
}

local ns = vim.api.nvim_create_namespace('nvimpack-magi')
local augroup = vim.api.nvim_create_augroup('nvimpack-magi', { clear = true })
local setup_done = false

local function theme_colors()
  local ok, palettes = pcall(require, 'catppuccin.palettes')
  local p = ok and palettes.get_palette() or nil
  local function c(name, fallback)
    return (p and p[name]) or fallback
  end
  return {
    MagiNormal = { fg = c('text', '#e8e3f0'), bg = c('base', '#1a0a2e') },
    MagiBorder = { fg = c('lavender', '#a463db'), bg = c('base', '#1a0a2e') },
    MagiTitle = { fg = c('lavender', '#a463db'), bold = true },
    MagiLabel = { fg = c('overlay1', '#8b7fa0') },
    MagiApprove = { fg = c('green', '#39ff14'), bold = true },
    MagiCaution = { fg = c('peach', '#f0903a'), bold = true },
    MagiReject = { fg = c('red', '#e52c2c'), bold = true },
    MagiPending = { fg = c('blue', '#a4d2ec') },
    MagiAccent = { fg = c('mauve', '#b87fee'), bold = true },
    MagiDim = { fg = c('overlay0', '#65547e') },
    MagiAlarm = { fg = c('red', '#e52c2c'), bold = true },
  }
end

local function apply_hl()
  for name, spec in pairs(theme_colors()) do
    vim.api.nvim_set_hl(0, name, spec)
  end
end

local function resolving_consensus(synchro)
  return {
    code = 'reserved',
    label_ja = '合議結果：決議中',
    label_en = 'MAGI CONSENSUS: RESOLVING',
    color = 'caution',
    votes = { approve = 0, caution = 0, reject = 0 },
    synchro = synchro or 60,
  }
end

local function pending_snapshot(buf)
  local name = vim.api.nvim_buf_get_name(buf or 0)
  local file = name ~= '' and vim.fn.fnamemodify(name, ':t') or '[No Name]'
  return {
    meta = { time = os.date('%H:%M:%S'), file = file, code = '--------', priority = '...' },
    nodes = {
      balthasar = { vote = 'pending', lines = { 'WORKSPACE・自己診断モード' } },
      casper = { vote = 'pending', lines = { 'HOST・RUNTIME', '自己診断モード' } },
      melchior = { vote = 'pending', lines = { 'LOGIC・自己診断モード' } },
    },
    consensus = resolving_consensus(60),
    synchro = 60,
  }
end

local function display_snapshot()
  local snapshot = magi.snapshot or pending_snapshot(magi.source_buf)
  if not magi.animating then return snapshot end
  local revealed = ({ 0, 1, 2, 3, 3 })[magi.stage] or 3
  local order = { 'balthasar', 'casper', 'melchior' }
  local copy = {}
  for key, value in pairs(snapshot) do
    if key ~= 'nodes' then copy[key] = vim.deepcopy(value) end
  end
  copy.nodes = {}
  for key, node in pairs(snapshot.nodes or {}) do
    if type(node) == 'table' then
      copy.nodes[key] = {}
      for field, value in pairs(node) do
        if field ~= 'detail' then copy.nodes[key][field] = vim.deepcopy(value) end
      end
    end
  end
  for i, key in ipairs(order) do
    local node = (snapshot.nodes or {})[key] or {}
    if i <= revealed then
      local c = copy.nodes[key] or {}
      c.vote = node.vote or 'pending'
      c.lines = c.lines or {}
      c.detail = node.detail
      copy.nodes[key] = c
    else
      copy.nodes[key] = { vote = 'pending', lines = { '自己診断モード', '決議中...' } }
    end
  end
  copy.consensus = resolving_consensus(snapshot.synchro)
  return copy
end

local function render()
  if not (magi.win and vim.api.nvim_win_is_valid(magi.win)) then return end
  if not (magi.buf and vim.api.nvim_buf_is_valid(magi.buf)) then return end
  local content_w = math.max(1, vim.api.nvim_win_get_width(magi.win))
  local content_h = math.max(1, vim.api.nvim_win_get_height(magi.win))
  local lines = layout.render(display_snapshot(), content_w, content_h,
    { pulse = magi.ambient.phase == 1 })
  vim.bo[magi.buf].modifiable = true
  vim.api.nvim_buf_set_lines(magi.buf, 0, -1, false, lines)
  vim.bo[magi.buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(magi.buf, ns, 0, -1)
  for _, m in ipairs(layout.decorate(lines)) do
    pcall(vim.api.nvim_buf_set_extmark, magi.buf, ns, m.line, m.col, {
      end_col = m.end_col,
      hl_group = m.group,
    })
  end
  vim.cmd.redraw()
end

local function stop_on_key()
  if magi.on_key_ns then
    vim.on_key(nil, magi.on_key_ns)
    magi.on_key_ns = nil
  end
end

local function stop_ambient()
  if magi.ambient.timer then
    local timer = magi.ambient.timer
    magi.ambient.timer = nil
    local stop_ok, stop_err = pcall(timer.stop, timer)
    local close_ok, close_err = pcall(timer.close, timer)
    local err = nil
    if not stop_ok then
      err = stop_err
    elseif not close_ok then
      err = close_err
    end
    if err then
      vim.notify('magi: ambient timer cleanup failed: ' .. tostring(err), vim.log.levels.WARN)
    end
  end
  magi.ambient.phase = 0
  magi.ambient.requested = false
end

local function start_ambient()
  if not M.is_open() or vim.g.magi_animation == false then return end
  if magi.ambient.timer then return end
  local win = magi.win
  local timer = vim.uv.new_timer()
  if not timer then
    vim.notify('magi: failed to create ambient timer', vim.log.levels.WARN)
    return
  end
  magi.ambient.timer = timer
  local started, start_err = pcall(function()
    timer:start(
      AMBIENT_INTERVAL_MS,
      AMBIENT_INTERVAL_MS,
      vim.schedule_wrap(function()
        if magi.ambient.timer ~= timer then return end
        if magi.win ~= win or not M.is_open() then
          stop_ambient()
          return
        end
        magi.ambient.phase = 1 - (magi.ambient.phase or 0)
        render()
      end)
    )
  end)
  if not started then
    magi.ambient.timer = nil
    pcall(timer.stop, timer)
    pcall(timer.close, timer)
    vim.notify('magi: failed to start ambient timer: ' .. tostring(start_err), vim.log.levels.WARN)
  end
end

local function trigger_alarm_if_needed()
  if magi.animating or not M.is_open() then return end
  if magi.alarm_done then return end
  local snap = magi.snapshot
  if snap and snap.consensus and snap.consensus.code == 'rejected' then
    magi.alarm_done = true
    local ok, nge = pcall(require, 'plugins.easter_eggs_nge')
    if ok and nge.trigger_alarm then nge.trigger_alarm() end
  end
end

local function finish_animation()
  if magi.anim then
    magi.anim.cancel()
    magi.anim = nil
  end
  stop_on_key()
  magi.animating = false
  magi.stage = 5
  render()
  trigger_alarm_if_needed()
  if magi.ambient.requested and vim.g.magi_animation ~= false then
    start_ambient()
  end
end

local function snapshot_text()
  local s = magi.snapshot or pending_snapshot(magi.source_buf)
  local out = {
    'S.C. MAGI SYSTEM｜マギシステム',
    ('TIME %s  FILE %s  CODE %s  PRIORITY %s'):format(s.meta.time, s.meta.file, s.meta.code, s.meta.priority),
  }
  for _, key in ipairs({ 'balthasar', 'casper', 'melchior' }) do
    local n = s.nodes[key] or {}
    out[#out + 1] = ('%s [%s]'):format(key:upper(), n.vote or 'pending')
    for _, l in ipairs(n.lines or {}) do out[#out + 1] = '  ' .. l end
  end
  out[#out + 1] = ('%s｜%s'):format(s.consensus.label_ja or '', s.consensus.label_en or '')
  out[#out + 1] = 'SHA256 ' .. ((s.dna and s.dna.hash ~= '' and s.dna.hash) or '(n/a)')
  return table.concat(out, '\n')
end

function M.is_open()
  return magi.win ~= nil and vim.api.nvim_win_is_valid(magi.win)
end

function M.close()
  if magi.anim then
    magi.anim.cancel()
    magi.anim = nil
  end
  stop_ambient()
  stop_on_key()
  magi.gen = magi.gen + 1
  magi.animating = false
  local origin = magi.origin_win
  local win = magi.win
  magi.win = nil -- clear before close so WinClosed does not re-enter close()
  if win and vim.api.nvim_win_is_valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
  if magi.buf and vim.api.nvim_buf_is_valid(magi.buf) then
    pcall(vim.api.nvim_buf_delete, magi.buf, { force = true })
  end
  magi.win, magi.buf, magi.source_buf, magi.origin_win, magi.snapshot, magi.alarm_done = nil, nil, nil, nil, nil, false
  if origin and vim.api.nvim_win_is_valid(origin) then
    pcall(vim.api.nvim_set_current_win, origin)
  end
end

local function refresh()
  if not M.is_open() then return end
  magi.gen = magi.gen + 1
  magi.alarm_done = false
  local gen = magi.gen
  state.collect(magi.source_buf, function(snap)
    if gen ~= magi.gen or not M.is_open() then return end
    magi.snapshot = snap
    if not magi.animating then
      render()
      trigger_alarm_if_needed()
    end
  end)
end

function M.open(opts)
  opts = opts or {}
  if M.is_open() then
    pcall(vim.api.nvim_set_current_win, magi.win)
    return
  end
  if magi.anim then
    magi.anim.cancel()
    magi.anim = nil
  end
  stop_ambient()
  stop_on_key()
  magi.animating = false
  magi.origin_win = vim.api.nvim_get_current_win()
  magi.source_buf = vim.api.nvim_get_current_buf()
  magi.snapshot = nil
  magi.alarm_done = false
  magi.gen = magi.gen + 1
  apply_hl()

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = 'magi'
  vim.bo[buf].modifiable = false

  local cols, rows = vim.o.columns, vim.o.lines
  local max_w = math.max(1, cols - 2)
  local reserved_rows = vim.o.cmdheight + (vim.o.laststatus == 3 and 1 or 0)
  local available_rows = math.max(1, rows - reserved_rows)
  local max_h = math.max(4, available_rows - 2)
  local w = math.min(120, max_w, math.max(60, math.floor(cols * 0.88)))
  local h = math.min(40, max_h, math.max(14, math.floor(rows * 0.88)))
  local row = math.max(0, math.floor((available_rows - (h + 2)) / 2))
  local col = math.max(0, math.floor((cols - (w + 2)) / 2))
  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor', width = w, height = h, row = row, col = col,
    style = 'minimal', border = 'double',
    title = ' S.C. MAGI SYSTEM｜マギシステム ', title_pos = 'center',
    zindex = 60, focusable = true, noautocmd = true,
  })
  vim.wo[win].winblend = 0
  vim.wo[win].winhl = 'Normal:MagiNormal,NormalFloat:MagiNormal,FloatBorder:MagiBorder,FloatTitle:MagiTitle'
  vim.wo[win].cursorline = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].wrap = false
  vim.wo[win].signcolumn = 'no'

  magi.buf, magi.win = buf, win

  vim.keymap.set('n', 'q', function() M.close() end, { buffer = buf, nowait = true, desc = 'Close MAGI' })
  vim.keymap.set('n', '<Esc>', function() M.close() end, { buffer = buf, nowait = true, desc = 'Close MAGI' })
  vim.keymap.set('n', 'r', function() refresh() end, { buffer = buf, desc = 'Refresh MAGI' })
  vim.keymap.set('n', 'y', function()
    vim.fn.setreg('+', snapshot_text())
    vim.notify('MAGI：記録をコピー', vim.log.levels.INFO, { title = 'MAGI' })
  end, { buffer = buf, desc = 'Copy MAGI snapshot' })

  local gen = magi.gen
  local animate = opts.animate ~= false and vim.g.magi_animation ~= false
  magi.stage = 1
  magi.animating = animate
  magi.ambient.requested = animate
  render()

  if animate then
    magi.on_key_ns = vim.api.nvim_create_namespace('nvimpack-magi-anim-skip')
    vim.on_key(function()
      if magi.animating then finish_animation() end
    end, magi.on_key_ns)
    magi.anim = animation.new(
      140,
      { 'boot', 'balthasar', 'casper', 'melchior', 'settle' },
      function(_, step)
        magi.stage = step
        render()
      end,
      finish_animation
    )
  end

  state.collect(magi.source_buf, function(snap)
    if gen ~= magi.gen or not M.is_open() then return end
    magi.snapshot = snap
    render()
    trigger_alarm_if_needed()
  end)
end

function M.toggle(opts)
  if M.is_open() then
    M.close()
  else
    M.open(opts)
  end
end

function M.refresh()
  refresh()
end

function M.setup()
  if setup_done then return end
  setup_done = true
  vim.keymap.set('n', '<leader>zm', function() M.toggle() end, { desc = 'Open MAGI console' })
  vim.api.nvim_create_autocmd('ColorScheme', {
    group = augroup,
    callback = function()
      if M.is_open() then
        apply_hl()
        render()
      end
    end,
  })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = augroup,
    callback = function()
      if M.is_open() then M.close() end
    end,
  })
  vim.api.nvim_create_autocmd('WinClosed', {
    group = augroup,
    callback = function(ev)
      if magi.win and tonumber(ev.match) == magi.win then
        M.close()
      end
    end,
  })
end

return M
