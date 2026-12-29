local M = {}

local SCORE = { approve = 100, caution = 60, reject = 20, pending = 60 }
local CONSENSUS = {
  unanimous = { ja = '三者一致・承認', en = 'MAGI CONSENSUS: APPROVED', color = 'approve' },
  approved = { ja = '合議結果：承認', en = 'MAGI CONSENSUS: APPROVED', color = 'approve' },
  rejected = { ja = '合議結果：否決', en = 'MAGI CONSENSUS: REJECTED', color = 'reject' },
  reserved = { ja = '合議結果：保留', en = 'MAGI CONSENSUS: RESERVED', color = 'caution' },
}

local function num(v)
  return tonumber(v) or 0
end

function M.score(vote)
  return SCORE[vote] or SCORE.caution
end

local function uv_number(fn)
  if type(fn) ~= 'function' then return nil end
  local ok, value = pcall(fn)
  if ok and type(value) == 'number' then return value end
  return nil
end

function M.memory_used_ratio()
  local total = uv_number(vim.uv.get_total_memory)
  if not total or total <= 0 then return 0 end
  local available = uv_number(vim.uv.get_available_memory)
  if not available then
    available = uv_number(vim.uv.get_free_memory)
  end
  if not available then return 0 end
  return math.max(0, math.min(1, 1 - available / total))
end

function M.classify_logic(info)
  if num(info.errors) > 0 then return 'reject' end
  if num(info.warnings) > 0
    or not info.filetype or info.filetype == ''
    or not info.has_parser or num(info.lsp_count) == 0 then
    return 'caution'
  end
  return 'approve'
end

function M.classify_workspace(git)
  if num(git.conflict) > 0 then return 'reject' end
  if not git.is_repo
    or num(git.changed) + num(git.added) + num(git.removed) > 0
    or num(git.untracked) > 0 or num(git.stash) > 0 then
    return 'caution'
  end
  return 'approve'
end

function M.classify_host(h)
  local mem = num(h.mem_used_ratio)
  local load1, ncpu = h.load1, h.ncpu
  local bat = h.battery
  if mem >= 0.90
    or (h.disk_free_ratio and h.disk_free_ratio <= 0.05)
    or (load1 and ncpu and load1 >= 2 * ncpu)
    or (bat and bat.percent <= 10 and not bat.charging) then
    return 'reject'
  end
  if mem >= 0.75
    or (h.disk_free_ratio and h.disk_free_ratio <= 0.15)
    or (load1 and ncpu and load1 >= ncpu)
    or (bat and bat.percent <= 20 and not bat.charging) then
    return 'caution'
  end
  return 'approve'
end

function M.synchro(votes)
  local total = M.score(votes.melchior) + M.score(votes.balthasar) + M.score(votes.casper)
  return math.floor((total / 3) * 10 + 0.5) / 10
end

function M.consensus(votes)
  local a, c, r = 0, 0, 0
  for _, v in ipairs({ votes.melchior, votes.balthasar, votes.casper }) do
    if v == 'approve' then
      a = a + 1
    elseif v == 'reject' then
      r = r + 1
    else
      c = c + 1
    end
  end
  local code = 'reserved'
  if a == 3 then
    code = 'unanimous'
  elseif a >= 2 then
    code = 'approved'
  elseif r >= 2 then
    code = 'rejected'
  end
  local cdef = CONSENSUS[code]
  return {
    code = code,
    label_ja = cdef.ja,
    label_en = cdef.en,
    color = cdef.color,
    votes = { approve = a, caution = c, reject = r },
    synchro = M.synchro(votes),
  }
end

function M.parse_git_status(text)
  local out = {
    is_repo = true, head = '', ahead = 0, behind = 0,
    added = 0, changed = 0, removed = 0, untracked = 0, conflict = 0, stash = 0,
  }
  for line in (text or ''):gmatch('[^\r\n]+') do
    if line:sub(1, 14) == '# branch.head ' then
      out.head = line:sub(15)
    elseif line:sub(1, 12) == '# branch.ab ' then
      local a, b = line:match('^# branch%.ab %+(%d+) %-(%d+)')
      out.ahead, out.behind = tonumber(a) or 0, tonumber(b) or 0
    elseif line:sub(1, 2) == '? ' then
      out.untracked = out.untracked + 1
    elseif line:sub(1, 2) == 'u ' then
      out.conflict = out.conflict + 1
    elseif line:sub(1, 2) == '1 ' or line:sub(1, 2) == '2 ' then
      local xy = line:sub(3, 4)
      if xy:find('A', 1, true) then
        out.added = out.added + 1
      elseif xy:find('D', 1, true) then
        out.removed = out.removed + 1
      else
        out.changed = out.changed + 1
      end
    end
  end
  return out
end

function M.parse_df(text)
  local rows = {}
  for line in (text or ''):gmatch('[^\r\n]+') do
    rows[#rows + 1] = line
  end
  if #rows < 2 then return nil end
  local cols = {}
  for col in rows[2]:gmatch('%S+') do
    cols[#cols + 1] = col
  end
  local total, avail = tonumber(cols[2]), tonumber(cols[4])
  if not total or total <= 0 or not avail then return nil end
  return avail / total
end

function M.parse_battery(text)
  local pct = tonumber((text or ''):match('(%d+)%%'))
  if not pct then return nil end
  local charging = text:match(';%s*charging') ~= nil or text:match('AC Power') ~= nil
  return { percent = pct, charging = charging }
end

local synchro_cache = {}

function M.synchro_rate(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local now = vim.uv.now()
  local cached = synchro_cache[buf]
  if cached and now - cached.ts < 1000 then return cached.value end

  local errors = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR })
  local warnings = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.WARN })
  -- Avoid creating/attaching a parser from statusline evaluation.
  local has_parser = vim.treesitter.highlighter.active[buf] ~= nil
  local lsp = vim.lsp.get_clients({ bufnr = buf })
  local logic = M.classify_logic({
    errors = errors,
    warnings = warnings,
    filetype = vim.bo[buf].filetype,
    has_parser = has_parser,
    lsp_count = #lsp,
  })

  local gs = vim.b[buf].gitsigns_status_dict
  local workspace = 'caution'
  if gs then
    workspace = M.classify_workspace({
      is_repo = true,
      changed = gs.changed,
      added = gs.added,
      removed = gs.removed,
    })
  end

  local load1 = vim.uv.loadavg()
  local ncpu = vim.uv.available_parallelism and vim.uv.available_parallelism() or nil
  local host = M.classify_host({
    mem_used_ratio = M.memory_used_ratio(),
    load1 = type(load1) == 'number' and load1 or nil,
    ncpu = ncpu,
  })

  local value = M.synchro({ melchior = logic, balthasar = workspace, casper = host })
  synchro_cache[buf] = { value = value, ts = now }
  return value
end

function M.clear_cache(buf)
  if buf then
    synchro_cache[buf] = nil
  else
    synchro_cache = {}
  end
end

local function shq(args, opts, cb)
  vim.system(args, opts, vim.schedule_wrap(cb))
end

function M.collect(buf, cb)
  buf = buf or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  local git_root = vim.fs.root(buf, { '.git' })
  local root = git_root or vim.uv.cwd() or '.'
  local rel = '[No Name]'
  if name ~= '' then
    if vim.startswith(name, root .. '/') then
      rel = name:sub(#root + 2)
    else
      rel = vim.fn.fnamemodify(name, ':t')
    end
  end

  local dna_ok, barcode = pcall(require, 'plugins.statusline.widgets.barcode')
  local dna = (dna_ok and barcode.fingerprint and barcode.fingerprint(buf))
    or { hash = '', bars = '', short = '', placeholder = true }

  local ft = vim.bo[buf].filetype
  local okp, parser = pcall(vim.treesitter.get_parser, buf)
  local has_parser = okp and parser ~= nil
  local clients = vim.lsp.get_clients({ bufnr = buf })
  local lsp_names = {}
  for _, c in ipairs(clients) do
    lsp_names[#lsp_names + 1] = c.name
  end
  local errs = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR })
  local warns = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.WARN })
  local infos = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.INFO })
  local hints = #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.HINT })
  local inlay_ok, inlay = pcall(vim.lsp.inlay_hint.is_enabled, { bufnr = buf })
  local logic_vote = M.classify_logic({
    errors = errs,
    warnings = warns,
    filetype = ft,
    has_parser = has_parser,
    lsp_count = #clients,
  })

  local git = {
    is_repo = git_root ~= nil,
    failed = false,
    head = '', ahead = 0, behind = 0,
    added = 0, changed = 0, removed = 0, untracked = 0, conflict = 0, stash = 0,
  }
  local git_fallback = false
  local host = {
    mem_used_ratio = 0, load1 = nil, ncpu = nil,
    disk_free_ratio = nil, battery = nil, uptime = nil,
  }
  local pending = 3
  local function done()
    pending = pending - 1
    if pending > 0 then return end

    if git.is_repo and git.failed then
      local gsd = vim.b[buf].gitsigns_status_dict
      if gsd then
        git.failed = false
        git_fallback = true
        git.head = gsd.head or git.head
        git.added = gsd.added or 0
        git.changed = gsd.changed or 0
        git.removed = gsd.removed or 0
        git.untracked = gsd.untracked or 0
      else
        git.is_repo = false
      end
    end
    local workspace_vote = (git.is_repo and M.classify_workspace(git)) or 'caution'
    local host_vote = M.classify_host(host)
    local votes = { melchior = logic_vote, balthasar = workspace_vote, casper = host_vote }
    local cons = M.consensus(votes)
    local load_txt = host.load1 and host.ncpu and string.format('%.2f/%d', host.load1, host.ncpu) or 'n/a'
    local mem_txt = host.mem_used_ratio and string.format('%.0f%%', host.mem_used_ratio * 100) or 'n/a'
    local disk_txt = host.disk_free_ratio and string.format('%.0f%%', host.disk_free_ratio * 100) or 'n/a'
    local bat_txt = host.battery
        and string.format('%d%% %s', host.battery.percent, host.battery.charging and 'chg' or 'dis')
      or 'n/a'
    local up_txt = host.uptime and string.format('%.0fh', host.uptime / 3600) or 'n/a'

    cb({
      meta = {
        time = os.date('%H:%M:%S'),
        file = rel,
        code = (#dna.short > 0 and dna.short or '--------'),
        priority = errs > 0 and 'ERROR' or (warns > 0 and 'WARN' or ((infos + hints) > 0 and 'INFO' or 'OK')),
      },
      nodes = {
        balthasar = {
          vote = workspace_vote,
          lines = {
            'FILE ' .. rel,
            string.format('BRANCH %s ↑%d ↓%d%s', git.head ~= '' and git.head or (git.is_repo and '?' or 'NO REPO'), git.ahead, git.behind, git_fallback and ' (gitsigns)' or ''),
            string.format('DIRTY +%d ~%d -%d ?%d !%d', git.added, git.changed, git.removed, git.untracked, git.conflict),
            string.format('STASH %d  DNA %s %s', git.stash, dna.bars ~= '' and dna.bars or '------------', dna.short ~= '' and dna.short or '--------'),
          },
          detail = { git = git, dna = dna },
        },
        casper = {
          vote = host_vote,
          lines = {
            'LOAD ' .. load_txt,
            'MEM ' .. mem_txt,
            'DISK ' .. disk_txt .. ' free',
            'BAT ' .. bat_txt .. '  UPTIME ' .. up_txt,
          },
          detail = host,
        },
        melchior = {
          vote = logic_vote,
          lines = {
            'FT ' .. (ft ~= '' and ft or 'n/a') .. ' / TS ' .. (has_parser and 'on' or 'off'),
            'LSP ' .. #clients .. ': ' .. (table.concat(lsp_names, ',') ~= '' and table.concat(lsp_names, ',') or 'none'),
            string.format('DIAG E%d W%d I%d H%d', errs, warns, infos, hints),
            'INLAY ' .. ((inlay_ok and inlay) and 'on' or 'off'),
          },
          detail = {
            filetype = ft, has_parser = has_parser,
            client_names = lsp_names, client_count = #clients,
            errors = errs, warnings = warns, infos = infos, hints = hints,
          },
        },
      },
      consensus = cons,
      synchro = cons.synchro,
      dna = dna,
    })
  end

  if git.is_repo then
    shq({ 'git', 'status', '--porcelain=v2', '--branch' }, { cwd = root, text = true, timeout = 2000 }, function(res)
      if res.code == 0 and res.stdout then
        local parsed = M.parse_git_status(res.stdout)
        for k, v in pairs(parsed) do git[k] = v end
      else
        git.failed = true
      end
      done()
    end)
    shq({ 'git', 'stash', 'list' }, { cwd = root, text = true, timeout = 2000 }, function(res)
      if res.code == 0 and res.stdout then
        local count = 0
        for line in res.stdout:gmatch('[^\r\n]+') do
          if line ~= '' then count = count + 1 end
        end
        git.stash = count
      end
      done()
    end)
  else
    done()
    done()
  end

  host.mem_used_ratio = M.memory_used_ratio()
  local load1 = vim.uv.loadavg()
  host.load1 = type(load1) == 'number' and load1 or nil
  host.ncpu = vim.uv.available_parallelism and vim.uv.available_parallelism() or nil
  host.uptime = vim.uv.uptime and vim.uv.uptime() or nil
  shq({ 'df', '-kP', root }, { text = true, timeout = 2000 }, function(res)
    if res.code == 0 and res.stdout then
      host.disk_free_ratio = M.parse_df(res.stdout)
    end
    if vim.uv.os_uname().sysname == 'Darwin' then
      shq({ 'pmset', '-g', 'batt' }, { text = true, timeout = 2000 }, function(r2)
        if r2.code == 0 and r2.stdout then
          host.battery = M.parse_battery(r2.stdout)
        end
        done()
      end)
    else
      done()
    end
  end)
end

return M
