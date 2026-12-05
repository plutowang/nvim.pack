-- Shared helpers for the DAP pipeline.
-- No language-specific parsing here; candidates/*.lua owns that.

local M = {}

function M.notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = 'DAP' })
end

function M.canonical(path)
  if not path or path == '' then return nil end
  return vim.uv.fs_realpath(path) or vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))
end

function M.current_buffer_path()
  return M.canonical(vim.api.nvim_buf_get_name(0))
end

function M.buffer_start_dir()
  local path = M.current_buffer_path()
  return path and vim.fs.dirname(path) or vim.uv.cwd()
end

function M.is_executable(path)
  return vim.fn.executable(path) == 1
end

function M.line_contains(lines, needle)
  for _, line in ipairs(lines) do
    if line:find(needle, 1, true) then return true end
  end
  return false
end

function M.directory_candidates(dir)
  local candidates = {}
  if vim.fn.isdirectory(dir) == 0 then return candidates end
  for name, kind in vim.fs.dir(dir, { depth = 1 }) do
    local path = dir .. '/' .. name
    if (kind == 'file' or kind == 'link') and M.is_executable(path) then
      table.insert(candidates, { path = path, label = name })
    end
  end
  table.sort(candidates, function(a, b) return a.label < b.label end)
  return candidates
end

M.SCORE_EXACT = 100
M.SCORE_BIN = 85
M.SCORE_LIB = 80
M.SCORE_PACKAGE = 50

return M
