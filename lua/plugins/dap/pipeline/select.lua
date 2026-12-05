-- Candidate selection and dSYM generation for the DAP pipeline.

local util = require('plugins.dap.pipeline.util')

local function mtime_at_least(a, b)
  return a.sec > b.sec or (a.sec == b.sec and a.nsec >= b.nsec)
end

local DSYM_TIMEOUT_MS = 15000

-- Zig/macOS: LLDB needs a sibling .dSYM. Calls on_done exactly once, even on
-- failure, so the launch coroutine is always resumed.
local function ensure_dsym(spec, path, on_done)
  if not spec.needs_dsym then
    on_done()
    return
  end
  local dsym = path .. '.dSYM'
  local dwarf = dsym .. '/Contents/Resources/DWARF/' .. vim.fs.basename(path)
  local binary_stat = vim.uv.fs_stat(path)
  local dwarf_stat = vim.uv.fs_stat(dwarf)
  if binary_stat and dwarf_stat and mtime_at_least(dwarf_stat.mtime, binary_stat.mtime) then
    on_done()
    return
  end
  util.notify('Generating debug symbols for ' .. vim.fs.basename(path) .. '…')
  local started, start_err = pcall(vim.system,
    { 'xcrun', 'dsymutil', path, '-o', dsym },
    { text = true, timeout = DSYM_TIMEOUT_MS },
    function(result)
      vim.schedule(function()
        if result.code ~= 0 then
          local detail = vim.trim(result.stderr or '')
          if detail == '' then
            detail = result.signal and ('signal ' .. tostring(result.signal))
              or ('exit ' .. tostring(result.code))
          end
          util.notify('dsymutil failed: ' .. detail, vim.log.levels.WARN)
        end
        on_done()
      end)
    end)
  if not started then
    util.notify('dsymutil failed to start: ' .. tostring(start_err), vim.log.levels.WARN)
    on_done()
  end
end

local function choose_candidate(candidates, prompt, on_choice)
  if #candidates == 0 then
    util.notify('No executable found in the build output', vim.log.levels.WARN)
    on_choice(nil)
  elseif #candidates == 1 then
    on_choice(candidates[1])
  else
    vim.ui.select(candidates, {
      prompt = prompt,
      format_item = function(candidate) return candidate.label end,
    }, on_choice)
  end
end

return { choose = choose_candidate, ensure_dsym = ensure_dsym }
