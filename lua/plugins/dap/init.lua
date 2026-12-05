-- DAP entry point: UI, listeners, keymaps, and public entry points.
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
local dapui = require('dapui')

local M = {}

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = 'DAP' })
end

local function setup_ui()
  dapui.setup({
    icons = {
      expanded = '󰅀',
      collapsed = '󰅂',
      current_frame = '󰁕',
    },
    controls = {
      enabled = true,
      element = 'repl',
      icons = {
        pause = '󰏤',
        play = '󰐊',
        step_into = '󰆹',
        step_over = '󰆷',
        step_out = '󰆸',
        step_back = '󰜢',
        run_last = '󰑮',
        terminate = '󰝤',
        disconnect = '󰖟',
      },
    },
    layouts = {
      {
        elements = {
          { id = 'scopes', size = 0.25 },
          { id = 'breakpoints', size = 0.25 },
          { id = 'stacks', size = 0.25 },
          { id = 'watches', size = 0.25 },
        },
        size = 40,
        position = 'left',
      },
      {
        elements = {
          { id = 'repl', size = 0.5 },
          { id = 'console', size = 0.5 },
        },
        size = 0.25,
        position = 'bottom',
      },
    },
    floating = {
      max_height = nil,
      max_width = nil,
      border = 'rounded',
      mappings = {
        close = { 'q', '<Esc>' },
      },
    },
    windows = { indent = 2 },
    render = {
      max_type_length = nil,
      max_value_lines = 100,
    },
  })

  require('nvim-dap-virtual-text').setup({
    enabled = true,
    highlight_changed_variables = true,
    highlight_new_as_changed = true,
    show_stop_reason = true,
    only_first_definition = true,
    clear_on_continue = false,
    display_callback = function(variable)
      local value = variable.value or ''
      if #value > 50 then
        value = value:sub(1, 47) .. '...'
      end
      return ' = ' .. value
    end,
    virt_text_pos = vim.fn.has('nvim-0.10') == 1 and 'inline' or 'eol',
    all_frames = false,
    virt_lines = false,
    virt_text_win_col = nil,
  })
end

local function setup_adapters()
  require('plugins.dap.adapters').setup()
end

local function setup_configs()
  require('plugins.dap.configs').setup()
  require('plugins.dap.js').setup()
  require('plugins.dap.dart').setup()
end

local function setup_breakpoints()
  local breakpoint_icons = {
    Breakpoint = '●',
    BreakpointCondition = '◐',
    BreakpointRejected = '◌',
    LogPoint = '◆',
    Stopped = '▶',
  }
  for name, icon in pairs(breakpoint_icons) do
    local hl = name == 'Stopped' and 'DiagnosticWarn' or 'DiagnosticError'
    vim.fn.sign_define('Dap' .. name, { text = icon, texthl = hl, numhl = hl })
  end
end

local function setup_listeners()
  dap.listeners.after.event_initialized['dapui_config'] = function()
    require('plugins.snacks').close_explorer()
    dapui.open()
    notify('󰃤 Debug session started')
  end

  dap.listeners.before.event_terminated['dapui_config'] = function()
    dapui.close()
    notify('󰄬 Debug session terminated')
  end

  dap.listeners.before.event_exited['dapui_config'] = function()
    dapui.close()
    notify('󰙨 Debug session exited')
  end
end

local function setup_hover()
  vim.api.nvim_create_autocmd('CursorHold', {
    group = vim.api.nvim_create_augroup('DapHover', { clear = true }),
    callback = function()
      if _hover_enabled and dap.session() then
        _show_dap_hover()
      end
    end,
  })
end

function M.setup()
  setup_ui()
  setup_adapters()
  setup_breakpoints()
  setup_listeners()
  setup_configs()
  setup_hover()
end

function M.build(args)
  args = args or {}
  local project = args[1] or require("plugins.dap.pipeline").project_type_for_buffer()
  local is_test = args[2] == 'test'
  local spec = require('plugins.dap.pipeline').PROJECT_SPECS[project]
  if not spec then
    notify('DapBuild: use :DapBuild rust|zig [test]', vim.log.levels.WARN)
    return
  end
  require("plugins.dap.pipeline").build_project(spec, is_test)
end

local function launch_with_configs(configs)
  if #configs == 0 then
    dap.continue()
    return
  end
  vim.ui.select(configs, {
    prompt = 'Debug configuration',
    format_item = function(config) return config.name end,
  }, function(choice)
    if choice then dap.run(choice) end
  end)
end

function M.launch()
  if dap.session() then
    dap.continue()
    return
  end

  -- Filetype-specific configs (JS/TS/Dart/Go) take precedence over project
  -- detection. Otherwise a nested project could pick the wrong toolchain.
  local ft = vim.bo.filetype
  if require('plugins.dap.configs').direct_filetypes[ft] then
    launch_with_configs(dap.configurations[ft] or {})
    return
  end

  local pipeline = require('plugins.dap.pipeline')
  local project = pipeline.project_type_for_buffer()
  if not project then
    dap.continue()
    return
  end
  local own = require('plugins.dap.configs').own_configs()
  local configs = vim.tbl_filter(function(config)
    return own[config] == true
  end, dap.configurations[project] or {})
  launch_with_configs(configs)
end

M.setup()

-- Keymaps
vim.keymap.set('n', '<F5>', M.launch, { desc = 'Debug: Start/Continue' })
vim.keymap.set('n', '<F1>', function() dap.step_into() end, { desc = 'Debug: Step Into' })
vim.keymap.set('n', '<F2>', function() dap.step_over() end, { desc = 'Debug: Step Over' })
vim.keymap.set('n', '<F3>', function() dap.step_out() end, { desc = 'Debug: Step Out' })
vim.keymap.set('n', '<F7>', function() dapui.toggle() end, { desc = 'Debug: See last session result' })
vim.keymap.set('n', '<leader>dx', function() dap.clear_breakpoints() end, { desc = '[D]ebug Clear All Breakpoints' })
vim.keymap.set('n', '<leader>dC', function() dap.run_to_cursor() end, { desc = '[D]ebug Run to [C]ursor' })
vim.keymap.set('n', '<leader>dl', function() dap.run_last() end, { desc = '[D]ebug Run [L]ast' })
vim.keymap.set('n', '<leader>dt', function() dap.terminate() end, { desc = '[D]ebug [T]erminate' })
vim.keymap.set('n', '<leader>dp', function() dap.pause() end, { desc = '[D]ebug [P]ause' })
vim.keymap.set('n', '<leader>dfc', M.launch, { desc = '<F5> [D]ebug [C]ontinue/Start' })
vim.keymap.set('n', '<leader>dfi', function() dap.step_into() end, { desc = '<F1> [D]ebug Step [I]nto' })
vim.keymap.set('n', '<leader>dfO', function() dap.step_over() end, { desc = '<F2> [D]ebug Step [O]ver' })
vim.keymap.set('n', '<leader>dfo', function() dap.step_out() end, { desc = '<F3> [D]ebug Step [O]ut' })
vim.keymap.set('n', '<leader>dir', function() dap.repl.toggle() end, { desc = '[D]ebug [I]nspection Toggle [R]EPL' })
vim.keymap.set('n', '<leader>dis', function() dap.session() end, { desc = '[D]ebug [I]nspection [S]ession Info' })
vim.keymap.set('n', '<leader>dgt', function() require('dap-go').debug_test() end, { desc = '[D]ebug [G]o [T]est' })
vim.keymap.set('n', '<leader>dgl', function() require('dap-go').debug_last_test() end, { desc = '[D]ebug [G]o [L]ast Test' })

vim.keymap.set('n', '<leader>dv', function()
  _hover_enabled = not _hover_enabled
  local status = _hover_enabled and '󰄬 Enabled' or '󰄭 Disabled'
  notify('󰍉 Debug Hover: ' .. status)
end, { desc = 'Debug: Toggle variable hover', silent = true })

vim.keymap.set('n', '<leader>dr', function()
  local word = vim.fn.expand('<cword>')
  if word and word ~= '' then
    dap.repl.execute('p ' .. word)
  end
end, { desc = 'Debug: Evaluate in REPL', silent = true })

vim.keymap.set('n', '<leader>db', function()
  dap.toggle_breakpoint()
end, { desc = 'Toggle [D]ebug [B]reakpoint' })

vim.keymap.set('n', '<leader>dB', function()
  dap.set_breakpoint(vim.fn.input('Breakpoint condition: '))
end, { desc = '[D]ebug [B]reakpoint Conditional' })

vim.keymap.set('n', '<leader>dfu', function()
  local current_wins = vim.api.nvim_list_wins()
  local dap_ui_open = false
  for _, win in ipairs(current_wins) do
    local buf = vim.api.nvim_win_get_buf(win)
    local buf_name = vim.api.nvim_buf_get_name(buf)
    if buf_name:match('dap%-') then
      dap_ui_open = true
      break
    end
  end
  if not dap_ui_open then
    require('plugins.snacks').close_explorer()
  end
  dapui.toggle()
end, { desc = '<F7> [D]ebug [U]I Toggle' })

vim.keymap.set('n', '<leader>diw', function()
  require('dap.ui.widgets').hover()
end, { desc = '[D]ebug [I]nspection [W]idget Hover' })

vim.keymap.set('n', '<leader>diW', function()
  local widgets = require('dap.ui.widgets')
  widgets.centered_float(widgets.scopes)
end, { desc = '[D]ebug [I]nspection [W]idget Scopes' })

vim.keymap.set({ 'n', 'v' }, '<leader>diE', function()
  dapui.eval()
end, { desc = '[D]ebug [I]nspection [E]val Expression' })

return M
