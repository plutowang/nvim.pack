local M = {}

function M.new(interval, steps, on_step, on_done)
  local timer = vim.uv.new_timer()
  local idx = 0
  local stopped = false
  local controller = {}

  local function stop()
    if stopped then return end
    stopped = true
    pcall(function()
      timer:stop()
      timer:close()
    end)
  end

  function controller.cancel()
    stop()
  end

  local ok, err = pcall(function()
    if on_step then on_step(steps[1], 1) end
    local started, start_err = timer:start(
      interval,
      interval,
      vim.schedule_wrap(function()
        if stopped then return end
        idx = idx + 1
        if idx >= #steps then
          stop()
          if on_done then on_done() end
          return
        end
        if on_step then on_step(steps[idx + 1], idx + 1) end
      end)
    )
    if not started then
      error(start_err or 'animation timer failed to start', 0)
    end
  end)
  if not ok then
    stop()
    error(err, 0)
  end
  return controller
end

return M
