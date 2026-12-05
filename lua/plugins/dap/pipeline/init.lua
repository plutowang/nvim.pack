-- DAP pipeline orchestration: build -> candidates -> dSYM -> program.
--
-- Module layout rules:
--
-- adapters.lua: Mason installation and adapter registration only.
-- pipeline/init.lua: orchestration only (build -> candidates -> dSYM).
-- pipeline/build.lua: async build runner and error handling.
-- pipeline/select.lua: candidate selection and dSYM generation.
-- pipeline/candidates/*.lua: per-language candidate discovery and scoring.
-- configs.lua: Rust/Zig launch specs, registration, and direct_filetypes.
-- js.lua: pwa-node configs for Jest/Vitest/Mocha.
-- dart.lua: dart configs for Flutter tests.
-- init.lua: UI, listeners, keymaps, and public entry points.
--
-- When adding or changing code:
--   1. Put it in the module that owns that responsibility.
--   2. If it belongs to another module, move it there instead of duplicating it.
--   3. Do not add language-specific parsing to init.lua or adapters.lua.
--   4. Keep Rust/Zig behavior stable; readability refactors must not change it.
--   5. New compiled languages require one PROJECT_SPECS entry and one
--      candidates/<lang>.lua file; the orchestrator must not change.
--   6. New direct-adapter languages belong in configs.direct_filetypes plus
--      their own module (js.lua/dart.lua), not in M.launch().

local dap = require('dap')
local util = require('plugins.dap.pipeline.util')
local build = require('plugins.dap.pipeline.build')
local select = require('plugins.dap.pipeline.select')
local rust = require('plugins.dap.pipeline.candidates.rust')
local zig = require('plugins.dap.pipeline.candidates.zig')

local M = {}

local function find_root(spec, start)
  local marker = vim.fs.find(spec.marker, { path = start or util.buffer_start_dir(), upward = true })[1]
  return marker and vim.fs.dirname(marker) or nil
end

local function project_root(spec)
  return find_root(spec) or find_root(spec, vim.uv.cwd())
end

local PROJECT_SPECS = {
  rust = {
    marker = 'Cargo.toml',
    build = { 'cargo', 'build', '--message-format=json' },
    test = { 'cargo', 'test', '--no-run', '--message-format=json' },
    candidates = rust.candidates,
    needs_dsym = false,
  },
  zig = {
    marker = 'build.zig',
    build = { 'zig', 'build' },
    test = { 'zig', 'build', 'test' },
    candidates = zig.candidates,
    needs_dsym = vim.uv.os_uname().sysname == 'Darwin',
  },
}

local PROJECT_ORDER = { 'rust', 'zig' }

local function project_type_for_buffer()
  local start = util.buffer_start_dir()
  for _, name in ipairs(PROJECT_ORDER) do
    if find_root(PROJECT_SPECS[name], start) then
      return name
    end
  end
end

local function build_project(spec, is_test, on_done)
  build.build(spec, project_root(spec), is_test, on_done)
end

local function make_program(spec, is_test)
  return function()
    return coroutine.create(function(dap_run_co)
      local function abort()
        coroutine.resume(dap_run_co, dap.ABORT)
      end

      build.build(spec, project_root(spec), is_test, function(ok, context)
        if not ok then
          abort()
          return
        end
        select.choose(context.candidates, is_test and 'Test executable' or 'Executable', function(choice)
          if not choice then
            abort()
            return
          end
          select.ensure_dsym(spec, choice.path, function()
            coroutine.resume(dap_run_co, choice.path)
          end)
        end)
      end)
    end)
  end
end

M.PROJECT_SPECS = PROJECT_SPECS
M.PROJECT_ORDER = PROJECT_ORDER
M.project_root = project_root
M.project_type_for_buffer = project_type_for_buffer
M.make_program = make_program
M.build_project = build_project

return M
