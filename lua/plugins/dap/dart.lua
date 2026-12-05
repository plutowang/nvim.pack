-- Dart/Flutter debug configuration.
-- nvim-dap-dart is deleted; register the adapter directly in adapters.lua.

local M = {}

function M.setup()
  require('dap').configurations.dart = {
    {
      type = 'dart',
      request = 'launch',
      name = '󰙨 Debug Flutter Test',
      program = function() return vim.fn.expand('%:p') end,
      cwd = function() return vim.fs.root(0, 'pubspec.yaml') or vim.uv.cwd() end,
      toolArgs = {},
      runTestsOnDevice = false,
    },
  }
end

return M
