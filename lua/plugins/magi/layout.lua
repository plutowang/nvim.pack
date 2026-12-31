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

local function bar(ratio, cells)
  cells = math.max(1, cells or 10)
  ratio = math.max(0, math.min(1, tonumber(ratio) or 0))
  local filled = math.floor(ratio * cells + 0.5)
  return string.rep('█', filled) .. string.rep('░', cells - filled)
end

local function panel(title, body, w, max_body)
  local lines = {}
  local head = '─ ' .. title .. ' '
  local fill = math.max(0, w - 2 - width(head))
  lines[#lines + 1] = '┌' .. fit(head .. string.rep('─', fill), w - 2) .. '┐'
  local count = math.max(1, max_body or #body)
  for i = 1, count do
    lines[#lines + 1] = '│' .. fit(body[i] or '', w - 2) .. '│'
  end
  lines[#lines + 1] = '└' .. string.rep('─', math.max(0, w - 2)) .. '┘'
  return lines
end

local function detail_lines(snapshot, key)
  local node = (snapshot.nodes or {})[key] or {}
  local detail = node.detail
  local out = {}
  if key == 'casper' and type(detail) == 'table' then
    local h = detail
    if h.load1 and h.ncpu then out[#out + 1] = string.format('LOAD %.2f/%d', h.load1, h.ncpu) end
    if h.mem_used_ratio then
      out[#out + 1] = string.format('MEM [%s] %.0f%% used', bar(h.mem_used_ratio, 10), h.mem_used_ratio * 100)
    end
    if h.disk_free_ratio then
      out[#out + 1] = string.format('DISK [%s] %.0f%% free', bar(h.disk_free_ratio, 10), h.disk_free_ratio * 100)
    end
    local bat = type(h.battery) == 'table' and string.format('%d%% %s', h.battery.percent or 0, h.battery.charging and 'chg' or 'dis') or 'n/a'
    local up = h.uptime and string.format('%.0fh', h.uptime / 3600) or 'n/a'
    out[#out + 1] = 'BAT ' .. bat .. '  UPTIME ' .. up
  elseif key == 'melchior' and type(detail) == 'table' then
    local d = detail
    local ft = type(d.filetype) == 'string' and d.filetype ~= '' and d.filetype or 'n/a'
    local names = type(d.client_names) == 'table' and table.concat(d.client_names, ',') or ''
    local count = d.client_count or (type(d.client_names) == 'table' and #d.client_names or 0)
    out[#out + 1] = 'FT ' .. ft .. ' / TS ' .. (d.has_parser and 'on' or 'off')
    if count > 0 and names ~= '' then
      out[#out + 1] = 'A-10神経接続｜異常なし：' .. names
    else
      out[#out + 1] = string.format('LSP %d: %s', count, names ~= '' and names or 'none')
    end
    out[#out + 1] = string.format('DIAG E%d W%d I%d H%d', d.errors or 0, d.warnings or 0, d.infos or 0, d.hints or 0)
    if ft ~= 'n/a' and not d.has_parser then
      out[#out + 1] = '未確認移動物体｜パターンオレンジ：' .. ft
    end
  elseif key == 'balthasar' and type(detail) == 'table' then
    local git, dna = detail.git, detail.dna
    if type(git) == 'table' then
      out[#out + 1] = string.format('BRANCH %s ↑%d ↓%d', git.head ~= '' and git.head or (git.is_repo and '?' or 'NO REPO'), git.ahead or 0, git.behind or 0)
      out[#out + 1] = string.format('DIRTY +%d ~%d -%d ?%d !%d', git.added or 0, git.changed or 0, git.removed or 0, git.untracked or 0, git.conflict or 0)
      out[#out + 1] = string.format('STASH %d', git.stash or 0)
    end
    if type(dna) == 'table' then
      out[#out + 1] = string.format('DNA %s %s', dna.bars ~= '' and dna.bars or '------------', dna.short ~= '' and dna.short or '--------')
    end
    if #out == 0 then out = node.lines or {} end
    return out
  end
  if #out == 0 then out = node.lines or {} end
  return out
end

local function node_panel(snapshot, key, label, w, max_body)
  local node = (snapshot.nodes or {})[key] or {}
  return panel(label .. ' [' .. (VOTE[node.vote] or VOTE.pending) .. ']', detail_lines(snapshot, key), w, max_body)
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
  local left = 'S.C. MAGI SYSTEM｜マギシステム'
  local right = string.format('CODE:%s  FILE:%s  PRIORITY:%s',
    meta.code or '--------', meta.file or '--', meta.priority or '--')
  local gap = math.max(1, w - width(left) - width(right))
  return fit(left .. string.rep(' ', gap) .. right, w)
end

local function footer(snapshot, w, compact)
  local c = snapshot.consensus or {}
  local ja = c.label_ja or '合議結果：決議中'
  local en = c.label_en or 'MAGI CONSENSUS: PENDING'
  local line = ja .. '｜' .. en
  local v = c.votes
  if v then
    line = line .. string.format('  承認 %d / 注意 %d / 否決 %d', v.approve or 0, v.caution or 0, v.reject or 0)
  end
  if c.code == 'unanimous' then line = line .. '  【三者一致】' end
  if c.code == 'rejected' then line = line .. '  【警報：パターン青】' end
  local keys = compact and '[r]更新 [q]終了' or '[r] 更新  [y] コピー  [q] 終了'
  local status = (c.code == 'reserved') and '自己診断モード' or '通常モード'
  return { fit(line, w), fit(keys .. '  ' .. status, w) }
end

local function consensus_verdict(code)
  if code == 'unanimous' or code == 'approved' then return '承認' end
  if code == 'rejected' then return '否決' end
  if code == 'reserved' then return '保留' end
  return '決議中'
end

local function consensus_stamp(code)
  if code == 'unanimous' then return '【三者一致】' end
  if code == 'rejected' then return '【警報：パターン青】' end
  return '【' .. consensus_verdict(code) .. '】'
end

local function core_lines(snapshot, w, h, pulse)
  local lines = {}
  if h <= 0 then return lines end
  local meta = snapshot.meta or {}
  local c = snapshot.consensus or {}
  local syn = snapshot.synchro or c.synchro or 60
  local code = c.code or 'reserved'
  local verdict = consensus_verdict(code)
  local ring = pulse and '◆' or '◇'
  local iw = math.max(20, math.min(w - 4, 64))
  local pad = math.max(0, math.floor((w - iw) / 2))
  local function centered(s)
    return fit(string.rep(' ', pad) .. fit(s, iw), w)
  end
  local function row(content)
    return centered('│ ' .. fit(content or '', iw - 4) .. ' │')
  end
  local function border(top)
    if top then
      return centered('┌' .. string.rep('─', iw - 2) .. '┐')
    end
    return centered('└' .. string.rep('─', iw - 2) .. '┘')
  end
  local function node_vote(key)
    local node = (snapshot.nodes or {})[key] or {}
    return VOTE[node.vote] or VOTE.pending
  end
  local votes = c.votes or {}
  local status = code == 'reserved' and '自己診断モード' or '通常モード'
  local content = {
    'MAGI 合議コア ｜ 提訴 → 決議 → ' .. verdict,
    string.format('%s シンクロ率 %.1f%% [%s] %s', ring, syn, bar(syn / 100, 12), ring),
    (c.label_ja or '合議結果：決議中') .. ' ｜ ' .. consensus_stamp(code),
    string.format('BALTHASAR %s ｜ CASPER %s ｜ MELCHIOR %s',
      node_vote('balthasar'), node_vote('casper'), node_vote('melchior')),
    string.format('FILE %s ｜ CODE %s ｜ PRIORITY %s',
      meta.file or 'n/a', meta.code or '--------', meta.priority or 'n/a'),
    string.format('承認 %d ｜ 注意 %d ｜ 否決 %d ｜ %s',
      votes.approve or 0, votes.caution or 0, votes.reject or 0, status),
  }
  if h == 1 then
    lines[1] = centered(content[1])
    return lines
  end
  if h == 2 then
    lines[1], lines[2] = centered(content[1]), centered(content[2])
    return lines
  end
  local inner = h - 2
  local rows = {}
  for i = 1, math.min(#content, inner) do rows[i] = content[i] end
  local extra = inner - #rows
  if extra > 0 then
    local ring = pulse and '◆' or '◇'
    local mid = (extra + 1) / 2
    local max_w = math.max(8, iw - 12)
    local inner_w = iw - 4
    local function centered_inner(s)
      local p = math.max(0, math.floor((inner_w - width(s)) / 2))
      return string.rep(' ', p) .. s
    end
    for i = 1, extra do
      local d = math.abs(i - mid)
      local span = math.max(6, math.floor(max_w * (d / (mid + 1))))
      local line
      if i == mid then
        line = ring .. string.rep('─', 6) .. ring
      elseif i < mid then
        line = '╱' .. string.rep('─', span) .. '╲'
      else
        line = '╲' .. string.rep('─', span) .. '╱'
      end
      rows[#rows + 1] = centered_inner(line)
    end
  end
  lines[#lines + 1] = border(true)
  for i = 1, inner do lines[#lines + 1] = row(rows[i] or '') end
  lines[#lines + 1] = border(false)
  return trim_to_height(lines, h)
end

local LABELS = {
  balthasar = 'BALTHASAR・2 バルタザール・母・WORKSPACE',
  casper = 'CASPER・3 カスパー・女・HOST',
  melchior = 'MELCHIOR・1 メルキオール・科学者・LOGIC',
}

function M.render(snapshot, w, h, opts)
  opts = opts or {}
  snapshot = snapshot or { meta = {}, nodes = {}, consensus = {} }
  w = math.max(1, math.floor(w))
  h = math.max(1, math.floor(h))
  local lines = {}

  if w < 60 or h < 14 then
    lines[#lines + 1] = header(snapshot, w)
    for _, item in ipairs({
      { 'casper', 'CASPER・3 カスパー・女・HOST' },
      { 'balthasar', 'BALTHASAR・2 バルタザール・母・WORKSPACE' },
      { 'melchior', 'MELCHIOR・1 メルキオール・科学者・LOGIC' },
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

  if w >= 100 and h >= 22 then
    local row_count = 4
    local top_w = math.max(32, math.min(w, math.floor(w * 0.62)))
    local top = node_panel(snapshot, 'balthasar', LABELS.balthasar, top_w, row_count)
    for _, l in ipairs(top) do lines[#lines + 1] = center(l, w) end
    local lw = math.floor((w - 1) / 2)
    local rw = w - 1 - lw
    local left = node_panel(snapshot, 'casper', LABELS.casper, lw, row_count)
    local right = node_panel(snapshot, 'melchior', LABELS.melchior, rw, row_count)
    for _, l in ipairs(hstack(left, right, lw, rw, ' ')) do lines[#lines + 1] = fit(l, w) end
    local f = footer(snapshot, w, false)
    local core_h = math.max(0, h - #lines - 2)
    for _, l in ipairs(core_lines(snapshot, w, core_h, opts.pulse == true)) do
      lines[#lines + 1] = l
    end
    while #lines < h - 2 do lines[#lines + 1] = '' end
    lines = trim_to_height(lines, h - 2)
    lines[#lines + 1] = f[1]
    lines[#lines + 1] = f[2]
    return trim_to_height(lines, h)
  elseif w >= 100 and h >= 18 then
    local row_count = 4
    local top_w = math.max(32, math.min(w, math.floor(w * 0.62)))
    local top = node_panel(snapshot, 'balthasar', LABELS.balthasar, top_w, row_count)
    for _, l in ipairs(top) do lines[#lines + 1] = center(l, w) end
    local lw = math.floor((w - 1) / 2)
    local rw = w - 1 - lw
    local left = node_panel(snapshot, 'casper', LABELS.casper, lw, row_count)
    local right = node_panel(snapshot, 'melchior', LABELS.melchior, rw, row_count)
    for _, l in ipairs(hstack(left, right, lw, rw, ' ')) do lines[#lines + 1] = fit(l, w) end
    local syn = snapshot.synchro or (snapshot.consensus and snapshot.consensus.synchro) or 60
    local verdict = consensus_verdict(snapshot.consensus and snapshot.consensus.code)
    lines[#lines + 1] = center(string.format('MAGI 合議コア ｜ 提訴 → 決議 → %s ｜ シンクロ率：%.1f%%', verdict, syn), w)
    local f = footer(snapshot, w, false)
    lines[#lines + 1] = f[1]
    lines[#lines + 1] = f[2]
    return trim_to_height(lines, h)
  end

  local w1 = math.floor((w - 2) / 3)
  local w2 = w1
  local w3 = w - 2 - w1 - w2
  local max_body = math.max(2, math.min(6, h - 5))
  local cols = {
    node_panel(snapshot, 'casper', LABELS.casper, w1, max_body),
    node_panel(snapshot, 'balthasar', LABELS.balthasar, w2, max_body),
    node_panel(snapshot, 'melchior', LABELS.melchior, w3, max_body),
  }
  local widths = { w1, w2, w3 }
  for i = 1, math.max(#cols[1], #cols[2], #cols[3]) do
    local row = {}
    for c = 1, 3 do row[#row + 1] = fit(cols[c][i] or '', widths[c]) end
    lines[#lines + 1] = fit(table.concat(row, ' '), w)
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
    { 'MAGI 合議コア', 'MagiTitle' },
    { '提訴', 'MagiAccent' },
    { '◆', 'MagiAccent' },
    { '◇', 'MagiAccent' },
    { 'BALTHASAR', 'MagiAccent' },
    { 'CASPER', 'MagiAccent' },
    { 'MELCHIOR', 'MagiAccent' },
    { 'シンクロ率', 'MagiLabel' },
    { 'A-10神経接続', 'MagiAccent' },
    { '未確認移動物体', 'MagiCaution' },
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
      local start = 1
      while true do
        local s, e = line:find(p[1], start, true)
        if not s then break end
        local col, end_col = s - 1, e
        local overlap = false
        for _, m in ipairs(marks) do
          if m.line == i - 1 and col < m.end_col and end_col > m.col then
            overlap = true
            break
          end
        end
        if not overlap then
          marks[#marks + 1] = { line = i - 1, col = col, end_col = end_col, group = p[2] }
        end
        start = e + 1
        if start > #line then break end
      end
    end
  end
  return marks
end

return M
