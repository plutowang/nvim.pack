-- JS/TS debug configurations: pwa-node + js-debug-adapter.
-- Do NOT use --inspect-brk (conflicts with the js-debug bootloader).
-- Tests use stopOnEntry = false so the runner CLI does not open; breakpoints
-- in the test file are used instead. Runner entrypoints are realpathed because
-- pnpm symlinks otherwise prevent URL breakpoints from binding.

local M = {}

local function js_root()
  return vim.fs.root(0, 'package.json') or vim.uv.cwd()
end

local function vitest_config()
  return vim.fs.find({ 'vitest.config.ts', 'vitest.config.js', 'vitest.config.mts', 'vitest.config.mjs' }, { path = vim.fn.expand('%:p:h'), upward = true })[1]
end

local function jest_config()
  return vim.fs.find({ 'jest.config.ts', 'jest.config.js', 'jest.config.mjs', 'jest.config.cjs' }, { path = vim.fn.expand('%:p:h'), upward = true })[1]
end

-- pnpm symlinks runner entrypoints into .pnpm/. js-debug resolves the entry
-- breakpoint by URL, so the symlink path would not bind. Resolve it to the
-- realpath before launching.
local function runner(relative)
  local path = js_root() .. '/' .. relative
  return vim.uv.fs_realpath(path) or path
end

function M.vitest()
  local args = { 'run', '--no-file-parallelism', '--test-timeout=0' }
  local config = vitest_config()
  if config then
    vim.list_extend(args, { '--config', config })
  end
  table.insert(args, '${file}')
  return {
    type = 'pwa-node',
    request = 'launch',
    name = '󰙨 Debug Vitest',
    program = function() return runner('node_modules/vitest/vitest.mjs') end,
    args = args,
    stopOnEntry = false,
    cwd = js_root,
    console = 'integratedTerminal',
    skipFiles = { '<node_internals>/**', '**/node_modules/**' },
    smartStep = true,
  }
end

function M.jest()
  local args = { '--runInBand' }
  local config = jest_config()
  if config then
    vim.list_extend(args, { '--config', config })
  end
  table.insert(args, '${file}')
  return {
    type = 'pwa-node',
    request = 'launch',
    name = '󰙨 Debug Jest',
    program = function() return runner('node_modules/jest/bin/jest.js') end,
    args = args,
    stopOnEntry = false,
    cwd = js_root,
    console = 'integratedTerminal',
    internalConsoleOptions = 'neverOpen',
  }
end

function M.mocha()
  return {
    type = 'pwa-node',
    request = 'launch',
    name = '󰙨 Debug Mocha',
    program = function() return runner('node_modules/mocha/bin/mocha.js') end,
    args = { '${file}' },
    stopOnEntry = false,
    cwd = js_root,
    console = 'integratedTerminal',
    internalConsoleOptions = 'neverOpen',
  }
end

function M.app()
  return {
    type = 'pwa-node',
    request = 'launch',
    name = '󱘗 Launch TS',
    program = function() return vim.fn.expand('%:p') end,
    runtimeExecutable = 'node',
    runtimeArgs = { '--require', 'ts-node/register' },
    env = { TS_NODE_TRANSPILE_ONLY = 'true' },
    cwd = js_root,
    console = 'integratedTerminal',
    skipFiles = { '<node_internals>/**', '**/node_modules/**' },
    smartStep = true,
  }
end

function M.setup()
  local configs = { M.app(), M.vitest(), M.jest(), M.mocha() }
  for _, ft in ipairs({ 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' }) do
    local existing = require('dap').configurations[ft] or {}
    vim.list_extend(existing, configs)
    require('dap').configurations[ft] = existing
  end
end

return M
