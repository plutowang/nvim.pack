-- Neotest configuration: adapter assembly, discovery settings, keymaps.
--
-- Module layout rules:
--
-- Unwrapped languages (zig, golang, mocha, dart) are configured inline in
-- M.setup(). Each is 1-3 lines of options; separate files would be noise.
--
-- A language gets its own module (rust.lua, js.lua) ONLY when it needs
-- wrapper functions on the adapter table (root, discover_positions,
-- is_test_file overrides, etc.) or multi-step detection logic.
--
-- To add a new language:
--   1. No wrappers needed? Add 1-3 lines to M.setup() below.
--   2. Needs wrappers? Create testing/<lang>.lua exporting an adapter()
--      or adapters() function, then add one require() + one entry to
--      the adapters table below.
--
-- Keep adapter order stable: neotest matches adapters first-come-first-served.
-- Reordering adapters changes which one claims a file.

local M = {}

local ready = false

--- Safety net: never walk generated/vendored trees during discovery.
local skip_discovery_dirs = {
  target = true,
  node_modules = true,
  build = true,
  dist = true,
  ['zig-out'] = true,
  Pods = true,
  vendor = true,
}

function M.setup()
  if ready then
    return
  end

  local js_adapters = require('plugins.testing.js').adapters()
  local rust = require('plugins.testing.rust')

  require('neotest').setup({
    adapters = {
      -- Unwrapped languages: 1-3 lines each.
      require('neotest-zig')(),
      require('neotest-golang')({
        extra_args = { '-count=1' },
        warn_test_name_dupes = false,
      }),
      -- JS: mutual exclusion via runner detection (js.lua).
      js_adapters.jest,
      js_adapters.vitest,
      -- Plain mocha: the project's own .mocharc supplies --require and --timeout.
      require('neotest-mocha')({
        cwd = function(file)
          return vim.fs.root(file, 'package.json') or vim.fn.getcwd()
        end,
      }),
      -- Rust: wrapped adapter (rust.lua).
      rust.adapter(),
      require('neotest-dart')({
        command = 'flutter',
        use_lsp = true,
      }),
    },
    status = { virtual_text = true },
    output = { open_on_run = true, close_on_exit = true },
    quickfix = {
      open = function()
        vim.cmd('copen 10')
      end,
    },
    discovery = {
      enabled = true,
      concurrent = 2,
      filter_dir = function(name)
        return not skip_discovery_dirs[name]
      end,
    },
    diagnostic = { enabled = true },
  })

  -- Per-project Rust discovery override.
  rust.register_projects()

  -- Keymaps
  local map = vim.keymap.set
  map('n', '<leader>rt', function() require('neotest').run.run() end, { desc = '[R]un Nearest [T]est' })
  map('n', '<leader>rf', function() require('neotest').run.run(vim.fn.expand('%')) end, { desc = '[R]un [F]ile tests' })
  map('n', '<leader>ra', function() require('neotest').run.run(vim.uv.cwd()) end, { desc = '[R]un [A]ll tests' })
  map('n', '<leader>rl', function() require('neotest').run.run_last() end, { desc = '[R]un [L]ast test' })
  map('n', '<leader>rs', function() require('neotest').run.stop() end, { desc = '[R]un [S]top' })
  map('n', '<leader>rS', function() require('neotest').summary.toggle() end, { desc = '[R]un Toggle [S]ummary' })
  map('n', '<leader>ro', function() require('neotest').output.open({ enter = true, auto_close = true }) end, { desc = '[R]un [O]utput show' })
  map('n', '<leader>rO', function() require('neotest').output_panel.toggle() end, { desc = '[R]un [O]utput Panel' })
  map('n', '<leader>rC', function() require('neotest').output_panel.clear() end, { desc = '[R]un [C]lear Output Panel' })
  map('n', '<leader>rw', function() require('neotest').watch.toggle(vim.fn.expand('%')) end, { desc = '[R]un [W]atch toggle' })

  ready = true
end

--- Debug keymaps: lazy-load nvim-dap only when debugging a test.
function M.debug_test()
  local function debug(run_args)
    M.setup()
    require('plugins.debugging')
    require('neotest').run.run(run_args)
  end

  vim.keymap.set('n', '<leader>rd', function()
    debug({ strategy = 'dap' })
  end, { desc = '[R]un [D]ebug Nearest Test' })
  vim.keymap.set('n', '<leader>rD', function()
    debug({ vim.fn.expand('%'), strategy = 'dap' })
  end, { desc = '[R]un [D]ebug File Tests' })
end

return M
