local M = {}

M.WIDTH = 12

local BAR_CHARS = { '▏', '▎', '▍', '▌', '▋', '▊', '▉', '█' }
local PLACEHOLDER = string.rep('▌', M.WIDTH)
local GROUP = 'nvimpack-statusline-barcode'
local cache = {}
local configured = false

local function buffer_text(buf)
  local lines = vim.api.nvim_buf_line_count(buf)
  if lines > 20000 then
    local head = vim.api.nvim_buf_get_lines(buf, 0, 128, false)
    local tail_start = math.max(0, lines - 128)
    local tail = vim.api.nvim_buf_get_lines(buf, tail_start, lines, false)
    local name = vim.api.nvim_buf_get_name(buf)
    local stat = name ~= '' and vim.uv.fs_stat(name) or nil
    return table.concat(head, '\n')
      .. '\n--tail--\n'
      .. table.concat(tail, '\n')
      .. '\n' .. lines
      .. '\n' .. (stat and stat.size or 0)
  end
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n')
end

local function build(buf)
  local ok, text = pcall(buffer_text, buf)
  if not ok or not text then
    return { bars = PLACEHOLDER }
  end

  local hash = vim.fn.sha256(text)
  if not hash or #hash < M.WIDTH * 2 then
    return { bars = PLACEHOLDER }
  end

  local chars = {}
  for i = 1, M.WIDTH do
    local byte = tonumber(hash:sub((i - 1) * 2 + 1, i * 2), 16) or 0
    chars[i] = BAR_CHARS[(byte % 8) + 1]
  end

  return { hash = hash, bars = table.concat(chars) }
end

local function ensure(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local entry = cache[buf]
  if entry then return entry end

  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= '' then
    entry = { bars = PLACEHOLDER }
  else
    entry = build(buf)
  end

  cache[buf] = entry
  return entry
end

local function setup()
  if configured then return end
  configured = true

  local group = vim.api.nvim_create_augroup(GROUP, { clear = true })

  vim.api.nvim_create_autocmd({ 'BufEnter', 'BufReadPost' }, {
    group = group,
    callback = function(args) ensure(args.buf) end,
  })

  vim.api.nvim_create_autocmd('BufWritePost', {
    group = group,
    callback = function(args)
      cache[args.buf] = nil
      ensure(args.buf)
      vim.cmd('redrawstatus')
    end,
  })

  vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = group,
    callback = function(args) cache[args.buf] = nil end,
  })
end

M.setup = setup

M.condition = function()
  return vim.o.columns >= 100 and vim.bo.buftype == ''
end

M.provider = function()
  return ensure().bars
end

M.fingerprint = function(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= '' then
    return { hash = '', bars = PLACEHOLDER, short = '', placeholder = true }
  end
  local entry = build(buf)
  if not entry.hash then
    return { hash = '', bars = PLACEHOLDER, short = '', placeholder = true }
  end
  return {
    hash = entry.hash,
    bars = entry.bars,
    short = entry.hash:sub(1, 8),
    placeholder = false,
  }
end

M.hl = function(self)
  local fg = vim.bo.modified and 'overlay0' or self:mode_color()
  return { fg = fg }
end

return M
