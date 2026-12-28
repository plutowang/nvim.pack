local M = {}

local VOTE = { approve = '承認', caution = '注意', reject = '否決', pending = '決議中' }

local function width(s)
  return vim.fn.strdisplaywidth(s or '')
end

local function fit(s, w)
  s = tostring(s or '')
  if w <= 0 then return '' end
  while #s > 0 and width(s) > w do
    local n = vim.fn.strchars(s)
    if n <= 0 then break end
    s = vim.fn.strcharpart(s, 0, n - 1)
  end
  return s .. string.rep(' ', math.max(0, w - width(s)))
end

local function center(s, w)
  local pad = math.max(0, math.floor((w - width(s)) / 2))
  return fit(string.rep(' ', pad) .. s, w)
end

local function panel(title, body, w, max_body)
  local lines = {}
  local head = '─ ' .. title .. ' '
  local fill = math.max(0, w - 2 - width(head))
  lines[#lines + 1] = '┌' .. fit(head .. string.rep('─', fill), w - 2) .. '┐'
  local count = math.min(#body, max_body or #body)
  for i = 1, math.max(1, count) do
    lines[#lines + 1] = '│' .. fit(body[i] or '', w - 2) .. '│'
  end
  lines[#lines + 1] = '└' .. string.rep('─', math.max(0, w - 2)) .. '┘'
  return lines
end

local function node_panel(snapshot, key, label, w, max_body)
  local node = (snapshot.nodes or {})[key] or {}
  local title = label .. ' [' .. (VOTE[node.vote] or VOTE.pending) .. ']'
  return panel(title, node.lines or {}, w, max_body)
end

local function hstack(left, right, lw, rw, gap)
  local out = {}
  for i = 1, math.max(#left, #right) do
    out[#out + 1] = fit(left[i] or '', lw) .. gap .. fit(right[i] or '', rw)
  end
  return out
end

local function trim_to_height(lines, h)
  if #lines <= h then return lines end
  local out = {}
  for i = 1, h do out[i] = lines[i] end
  return out
end

local function header(snapshot, w)
  local meta = snapshot.meta or {}
  local left = 'S.C. MAGI SYSTEM // マギシステム'
  local right = string.format('CODE:%s  FILE:%s  PRIORITY:%s',
    meta.code or '--------', meta.file or '--', meta.priority or '--')
  local gap = math.max(1, w - width(left) - width(right))
  return fit(left .. string.rep(' ', gap) .. right, w)
end

local function footer(snapshot, w, compact)
  local c = snapshot.consensus or {}
  local ja = c.label_ja or '合議結果：決議中'
  local en = c.label_en or 'MAGI CONSENSUS: PENDING'
  local line = ja .. '  //  ' .. en
  local v = c.votes
  if v then
    line = line .. string.format('  承認 %d / 注意 %d / 否決 %d', v.approve or 0, v.caution or 0, v.reject or 0)
  end
  if c.code == 'unanimous' then line = line .. '  【三者一致】' end
  if c.code == 'rejected' then line = line .. '  【警報 // パターン青】' end
  local keys = compact and '[r]更新 [q]終了' or '[r] 更新  [y] コピー  [q] 終了'
  local status = (c.code == 'reserved') and '自己診断モード' or '通常モード'
  return { fit(line, w), fit(keys .. '  ' .. status, w) }
end

function M.render(snapshot, w, h)
  snapshot = snapshot or { meta = {}, nodes = {}, consensus = {} }
  w = math.max(1, math.floor(w))
  h = math.max(1, math.floor(h))
  local lines = {}

  if w < 60 or h < 14 then
    lines[#lines + 1] = header(snapshot, w)
    for _, item in ipairs({
      { 'casper', 'CASPER・3 カスパー / 女 / HOST' },
      { 'balthasar', 'BALTHASAR・2 バルタザール / 母 / WORKSPACE' },
      { 'melchior', 'MELCHIOR・1 メルキオール / 科学者 / LOGIC' },
    }) do
      local node = (snapshot.nodes or {})[item[1]] or {}
      lines[#lines + 1] = fit(item[2] .. ' [' .. (VOTE[node.vote] or VOTE.pending) .. ']', w)
    end
    local f = footer(snapshot, w, true)
    lines[#lines + 1] = f[1]
    lines[#lines + 1] = f[2]
    return trim_to_height(lines, h)
  end

  lines[#lines + 1] = header(snapshot, w)

  if w >= 100 and h >= 18 then
    local top_w = math.max(32, math.floor(w * 0.62))
    local top = node_panel(snapshot, 'balthasar', 'BALTHASAR・2 バルタザール / 母 / WORKSPACE', top_w, 3)
    for _, l in ipairs(top) do
      lines[#lines + 1] = center(l, w)
    end
    local lw = math.floor((w - 1) / 2)
    local rw = w - 1 - lw
    local left = node_panel(snapshot, 'casper', 'CASPER・3 カスパー / 女 / HOST', lw, 3)
    local right = node_panel(snapshot, 'melchior', 'MELCHIOR・1 メルキオール / 科学者 / LOGIC', rw, 3)
    for _, l in ipairs(hstack(left, right, lw, rw, ' ')) do
      lines[#lines + 1] = fit(l, w)
    end
  else
    local w1 = math.floor((w - 2) / 3)
    local w2 = w1
    local w3 = w - 2 - w1 - w2
    local cols = {
      node_panel(snapshot, 'casper', 'CASPER・3 カスパー / 女 / HOST', w1, 4),
      node_panel(snapshot, 'balthasar', 'BALTHASAR・2 バルタザール / 母 / WORKSPACE', w2, 4),
      node_panel(snapshot, 'melchior', 'MELCHIOR・1 メルキオール / 科学者 / LOGIC', w3, 4),
    }
    local widths = { w1, w2, w3 }
    for i = 1, math.max(#cols[1], #cols[2], #cols[3]) do
      local row = {}
      for c = 1, 3 do
        row[#row + 1] = fit(cols[c][i] or '', widths[c])
      end
      lines[#lines + 1] = fit(table.concat(row, ' '), w)
    end
  end

  local f = footer(snapshot, w, false)
  lines[#lines + 1] = f[1]
  lines[#lines + 1] = f[2]
  return trim_to_height(lines, h)
end

function M.decorate(lines)
  local marks = {}
  local patterns = {
    { 'S.C. MAGI SYSTEM', 'MagiTitle' },
    { 'BALTHASAR', 'MagiAccent' },
    { 'CASPER', 'MagiAccent' },
    { 'MELCHIOR', 'MagiAccent' },
    { '三者一致', 'MagiApprove' },
    { '承認', 'MagiApprove' },
    { '否決', 'MagiReject' },
    { '警報', 'MagiReject' },
    { '注意', 'MagiCaution' },
    { '保留', 'MagiCaution' },
    { '決議中', 'MagiPending' },
  }
  for i, line in ipairs(lines or {}) do
    for _, p in ipairs(patterns) do
      local start = line:find(p[1], 1, true)
      if start then
        marks[#marks + 1] = {
          line = i - 1,
          col = start - 1,
          end_col = start - 1 + #p[1],
          group = p[2],
        }
      end
    end
  end
  return marks
end

return M
