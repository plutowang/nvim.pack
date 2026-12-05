local M = {}

function M.setup()
  require('plugins.lsp').mason()
  require('mason-nvim-dap').setup({
    automatic_installation = true,
    ensure_installed = { 'delve', 'codelldb', 'js-debug-adapter', 'dart-debug-adapter' },
    handlers = {},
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

  require('dap-vscode-js').setup({
    adapters = { 'pwa-node' },
    debugger_cmd = { vim.fn.stdpath('data') .. '/mason/bin/js-debug-adapter' },
  })

  require('dap').adapters.dart = {
    type = 'executable',
    command = vim.fn.stdpath('data') .. '/mason/bin/dart-debug-adapter',
    args = { 'flutter_test' },
  }
end

return M
