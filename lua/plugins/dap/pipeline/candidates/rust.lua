-- Rust candidate discovery and scoring.
-- Reads cargo's JSON artifact stream and ranks executables by how likely they
-- are to contain the current buffer's code.

local util = require('plugins.dap.pipeline.util')

local SCORE_EXACT = util.SCORE_EXACT
local SCORE_BIN = util.SCORE_BIN
local SCORE_LIB = util.SCORE_LIB
local SCORE_PACKAGE = util.SCORE_PACKAGE

-- Prefer the artifact that most likely contains the current file:
--   tests/foo.rs       -> its exact integration-test harness
--   src/unit_module.rs -> the lib harness (unless src/main.rs or src/bin/)
--   src/main.rs, src/bin/foo.rs -> that bin's harness
local function rust_candidate_score(buffer, manifest_path, src_path, kinds)
  if not buffer then return 0 end
  local normalized_src = util.canonical(src_path)
  if normalized_src == buffer then return SCORE_EXACT end
  local resolved_manifest = util.canonical(manifest_path)
  local manifest_dir = resolved_manifest and vim.fs.dirname(resolved_manifest)
  if not manifest_dir or buffer:sub(1, #manifest_dir + 1) ~= manifest_dir .. '/' then
    return 0
  end
  local relative = buffer:sub(#manifest_dir + 2)
  local bin_source = relative == 'src/main.rs' or relative:match('^src/bin/') ~= nil
  if vim.list_contains(kinds, 'lib') and relative:match('^src/') and not bin_source then
    return SCORE_LIB
  end
  if (vim.list_contains(kinds, 'bin') or vim.list_contains(kinds, 'test')) and bin_source then
    return SCORE_BIN
  end
  return SCORE_PACKAGE
end

local function rust_candidates(stdout, _root)
  local buffer = util.current_buffer_path()
  local candidates, seen = {}, {}
  for line in (stdout or ''):gmatch('[^\n]+') do
    local ok, message = pcall(vim.json.decode, line)
    if ok and type(message) == 'table'
      and message.reason == 'compiler-artifact'
      and type(message.executable) == 'string'
      and message.target and message.profile then
      local kinds = message.target.kind or {}
      if not vim.list_contains(kinds, 'custom-build') and not seen[message.executable] then
        seen[message.executable] = true
        local kind_label
        if vim.list_contains(kinds, 'test') then
          kind_label = 'integration test'
        else
          kind_label = table.concat(kinds, ', ')
          if message.profile.test then kind_label = kind_label .. ' test' end
        end
        table.insert(candidates, {
          path = message.executable,
          label = ('%s (%s)'):format(message.target.name, kind_label),
          score = rust_candidate_score(
            buffer, message.manifest_path, message.target.src_path, kinds),
        })
      end
    end
  end
  table.sort(candidates, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.label < b.label
  end)
  if candidates[1] and candidates[1].score > 0 then
    candidates[1].label = '▸ ' .. candidates[1].label
  end
  return candidates
end

return { candidates = rust_candidates }
