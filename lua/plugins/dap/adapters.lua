-- Mason installation and adapter registration only.
-- Do not put launch configurations or language-specific parsing here.

local M = {}

function M.setup()
  require('plugins.lsp').mason()
  require('mason-nvim-dap').setup({
    automatic_installation = true,
    ensure_installed = { 'delve', 'codelldb', 'js-debug-adapter' },
    -- Keep Mason's default dart adapter from overwriting the SDK DAP below.
    handlers = { dart = function() end },
  })

  require('dap-go').setup({
    delve = { detached = vim.fn.has('win32') == 0, build_flags = { '-tags', 'debug' } },
    dap_configurations = {
      { type = 'go', name = ' Debug Package', request = 'launch', program = '${workspaceFolder}' },
      { type = 'go', name = '󰙨 Debug Test', request = 'launch', mode = 'test', program = '${workspaceFolder}' },
      { type = 'go', name = '󰈔 Debug File', request = 'launch', program = '${file}' },
      { type = 'go', name = '󰌘 Attach Remote', mode = 'remote', request = 'attach' },
    },
  })

  require('dap').adapters.codelldb = {
    type = 'server',
    port = '${port}',
    executable = { command = 'codelldb', args = { '--port', '${port}' } },
  }

  -- Direct js-debug registration. nvim-dap resolves a free port, substitutes
  -- ${port} in argv, spawns node directly, and SIGTERMs it on session close.
  -- Do not wrap this in sh/sed: that would leave the server orphaned.
  require('dap').adapters['pwa-node'] = {
    type = 'server',
    host = '127.0.0.1',
    port = '${port}',
    executable = {
      command = 'node',
      args = {
        vim.fn.stdpath('data') .. '/mason/packages/js-debug-adapter/js-debug/src/dapDebugServer.js',
        '${port}',
        '127.0.0.1',
      },
    },
  }

  require('dap').adapters.dart = {
    type = 'executable',
    command = vim.fn.exepath('flutter'),
    args = { 'debug_adapter' },
  }

  require('dap').adapters.dart_test = {
    type = 'executable',
    command = vim.fn.exepath('flutter'),
    args = { 'debug_adapter', '--test' },
  }
end

return M
