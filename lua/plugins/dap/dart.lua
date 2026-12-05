-- Dart/Flutter debug configuration.
-- The Dart and Dart-test adapters are registered directly in adapters.lua;
-- no nvim-dap-dart plugin is required.

local M = {}

function M.app()
  return {
    type = 'dart',
    request = 'launch',
    name = '󱘗 Launch Dart',
    program = function() return vim.fn.expand('%:p') end,
    cwd = function() return vim.fs.root(0, 'pubspec.yaml') or vim.uv.cwd() end,
    toolArgs = {},
    stopOnEntry = true,
    runTestsOnDevice = false,
  }
end

function M.setup()
  require('dap').configurations.dart = {
    M.app(),
    {
      type = 'dart_test',
      request = 'launch',
      name = '󰙨 Debug Flutter Test',
      program = function() return vim.fn.expand('%:p') end,
      cwd = function() return vim.fs.root(0, 'pubspec.yaml') or vim.uv.cwd() end,
      toolArgs = {},
      stopOnEntry = true,
      runTestsOnDevice = false,
    },
  }
end

return M
