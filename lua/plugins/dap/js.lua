-- JS/TS debug configurations: pwa-node + js-debug-adapter.
-- Do NOT use --inspect-brk (conflicts with the js-debug bootloader).

local M = {}

local function js_root()
  return vim.fs.root(0, 'package.json') or vim.uv.cwd()
end

local function vitest_config()
  return vim.fs.find({ 'vitest.config.ts', 'vitest.config.js', 'vitest.config.mts', 'vitest.config.mjs' }, { upward = true })[1]
end

local function jest_config()
  return vim.fs.find({ 'jest.config.ts', 'jest.config.js', 'jest.config.mjs', 'jest.config.cjs' }, { upward = true })[1]
end

function M.vitest()
  local args = { './node_modules/vitest/vitest.mjs', 'run', '--no-file-parallelism', '--test-timeout=0' }
  local config = vitest_config()
  if config then
    vim.list_extend(args, { '--config', config })
  end
  table.insert(args, '${file}')
  return {
    type = 'pwa-node',
    request = 'launch',
    name = '󰙨 Debug Vitest',
    runtimeExecutable = 'node',
    runtimeArgs = args,
    cwd = js_root,
    console = 'integratedTerminal',
    skipFiles = { '<node_internals>/**', '**/node_modules/**' },
    smartStep = true,
  }
end

function M.jest()
  local args = { './node_modules/jest/bin/jest.js', '--runInBand' }
  local config = jest_config()
  if config then
    vim.list_extend(args, { '--config', config })
  end
  table.insert(args, '${file}')
  return {
    type = 'pwa-node',
    request = 'launch',
    name = '󰙨 Debug Jest',
    runtimeExecutable = 'node',
    runtimeArgs = args,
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
    runtimeExecutable = 'node',
    runtimeArgs = { './node_modules/mocha/bin/mocha.js', '${file}' },
    cwd = js_root,
    console = 'integratedTerminal',
    internalConsoleOptions = 'neverOpen',
  }
end

function M.setup()
  local configs = { M.vitest(), M.jest(), M.mocha() }
  for _, ft in ipairs({ 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' }) do
    local existing = require('dap').configurations[ft] or {}
    vim.list_extend(existing, configs)
    require('dap').configurations[ft] = existing
  end
end

return M
