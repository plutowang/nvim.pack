-- Async build runner for the DAP pipeline.
-- Calls on_done(ok, { root = root, candidates = candidates }) exactly once.

local util = require('plugins.dap.pipeline.util')

local STDERR_LIMIT = 500

local function build_project(spec, root, is_test, on_done)
  local function fail()
    if on_done then
      vim.schedule(function() on_done(false) end)
    end
  end

  if not root then
    util.notify(('No project found (missing %s)'):format(spec.marker), vim.log.levels.WARN)
    fail()
    return
  end

  local cmd = is_test and spec.test or spec.build
  if not util.is_executable(cmd[1]) then
    util.notify(cmd[1] .. ' not found; install it or build manually', vim.log.levels.ERROR)
    fail()
    return
  end

  util.notify(('Building %s%s…'):format(root:match('[^/]+$') or root, is_test and ' tests' or ''))
  local started, start_err = pcall(vim.system, cmd, { cwd = root, text = true }, function(result)
    vim.schedule(function()
      local ok = result.code == 0 and (result.signal or 0) == 0
      local candidates = {}
      if ok then
        candidates = spec.candidates(result.stdout, root, is_test) or {}
        util.notify(('Build finished: %d candidate%s'):format(#candidates, #candidates == 1 and '' or 's'))
      else
        local err = vim.trim(result.stderr or '')
        if #err > STDERR_LIMIT then err = err:sub(1, STDERR_LIMIT) .. '…' end
        if err == '' then
          err = (result.signal or 0) ~= 0 and ('signal ' .. tostring(result.signal))
            or ('exit ' .. tostring(result.code))
        end
        util.notify('Build failed: ' .. err, vim.log.levels.ERROR)
      end
      if on_done then on_done(ok, { root = root, candidates = candidates }) end
    end)
  end)
  if not started then
    util.notify('Build failed to start: ' .. tostring(start_err), vim.log.levels.ERROR)
    fail()
  end
end

return { build = build_project }
