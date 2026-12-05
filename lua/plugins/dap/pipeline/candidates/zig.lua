-- Zig candidate discovery and scoring.
-- Uses .zig-cache/o/*/test for tests and zig-out/bin for normal launches.

local util = require('plugins.dap.pipeline.util')

-- neotest-zig builds test binaries with a custom runner in the same cache;
-- they expect --neotest-* arguments and are not runnable as plain test harnesses.
local function is_neotest_binary(path)
  local ok, lines = pcall(vim.fn.readfile, path, 'b')
  return ok and util.line_contains(lines, '--neotest-input-path')
end

-- The linked test binary has no DWARF on macOS, but its sibling object does.
-- Use the project-relative current file path in that object to rank binaries.
local function zig_candidate_score(root, path, buffer)
  if not buffer or buffer:sub(1, #root + 1) ~= root .. '/' then return 0 end
  local relative = buffer:sub(#root + 2)
  local object = vim.fs.dirname(path) .. '/test_zcu.o'
  local ok, lines = pcall(vim.fn.readfile, object, 'b')
  return ok and util.line_contains(lines, relative) and util.SCORE_EXACT or 0
end

local function zig_test_candidates(_stdout, root)
  local buffer = util.current_buffer_path()
  local cache = vim.fs.find('.zig-cache', { path = root, upward = true })[1]
  if not cache then return {} end
  local o_dir = cache .. '/o'
  local candidates = {}
  if vim.fn.isdirectory(o_dir) == 0 then return candidates end
  for hash, kind in vim.fs.dir(o_dir, { depth = 1 }) do
    if kind == 'directory' then
      local path = o_dir .. '/' .. hash .. '/test'
      local stat = vim.uv.fs_stat(path)
      if stat and stat.type == 'file' and util.is_executable(path) and not is_neotest_binary(path) then
        local label = path:sub(1, #root + 1) == root .. '/' and path:sub(#root + 2) or path
        table.insert(candidates, {
          path = path,
          label = ('%s  (%s, %d KB)'):format(
            label,
            os.date('%b %d %H:%M', stat.mtime.sec),
            math.max(1, math.floor(stat.size / 1024))
          ),
          mtime = stat.mtime.sec,
          score = zig_candidate_score(root, path, buffer),
        })
      end
    end
  end
  table.sort(candidates, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.mtime > b.mtime
  end)
  if candidates[1] and candidates[1].score > 0 then
    candidates[1].label = '▸ ' .. candidates[1].label
  end
  return candidates
end

local function zig_candidates(stdout, root, is_test)
  if is_test then
    return zig_test_candidates(stdout, root)
  end
  return util.directory_candidates(root .. '/zig-out/bin')
end

return { candidates = zig_candidates }
