-- Plugin declarations (vim.pack.add) + declarative loading registry (core.pack)

-- Install plugins but DO NOT add to runtimepath. The pack engine will call
-- :packadd <name> right before loading each plugin's module, keeping startup
-- to only catppuccin sourced on the first frame.
vim.pack.add({

  -- UI / Colorscheme
  { src = 'https://github.com/catppuccin/nvim', name = 'catppuccin' },

  -- Core utilities
  'https://github.com/nvim-lua/plenary.nvim',
  'https://github.com/nvim-tree/nvim-web-devicons',
  'https://github.com/MunifTanjim/nui.nvim',
  'https://github.com/nvim-neotest/nvim-nio',

  -- Editor helpers
  'https://github.com/folke/which-key.nvim',
  'https://github.com/NMAC427/guess-indent.nvim',
  'https://github.com/folke/todo-comments.nvim',

  -- LSP + Mason
  'https://github.com/mason-org/mason.nvim',
  'https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim',
  'https://github.com/folke/lazydev.nvim',

  -- Completion (blink.cmp v2 tracks main; the lock pins the exact rev)
  'https://github.com/saghen/blink.lib',
  { src = 'https://github.com/saghen/blink.cmp', version = 'main' },
  { src = 'https://github.com/saghen/blink.pairs', version = vim.version.range('*') },
  'https://github.com/rafamadriz/friendly-snippets',

  -- Formatting
  'https://github.com/stevearc/conform.nvim',

  -- Treesitter
  { src = 'https://github.com/nvim-treesitter/nvim-treesitter', version = 'main' },
  { src = 'https://github.com/nvim-treesitter/nvim-treesitter-context', version = 'master' },
  { src = 'https://github.com/nvim-treesitter/nvim-treesitter-textobjects', version = 'main' },

  -- Git
  'https://github.com/lewis6991/gitsigns.nvim',
  'https://github.com/sindrets/diffview.nvim',

  -- Editing enhancements
  'https://github.com/lukas-reineke/indent-blankline.nvim',
  'https://github.com/MagicDuck/grug-far.nvim',
  'https://github.com/kylechui/nvim-surround',
  'https://github.com/Wansmer/treesj',
  { src = 'https://github.com/windwp/nvim-ts-autotag', version = 'main' },

  -- Navigation
  'https://github.com/folke/flash.nvim',
  'https://github.com/chrisgrieser/nvim-spider',

  -- Debugging
  'https://github.com/jay-babu/mason-nvim-dap.nvim',
  'https://github.com/mfussenegger/nvim-dap',
  'https://github.com/rcarriga/nvim-dap-ui',
  'https://github.com/leoluz/nvim-dap-go',
  'https://github.com/theHamsta/nvim-dap-virtual-text',

  -- Testing
  'https://github.com/nvim-neotest/neotest',
  -- Fork: upstream is unmaintained and incompatible with Zig 0.17+ (issue #41);
  -- this fork supports Zig 0.16 and 0.17.1.
  'https://github.com/natpuncher/neotest-zig',
  'https://github.com/fredrikaverpil/neotest-golang',
  'https://github.com/mrcjkb/rustaceanvim',
  'https://github.com/nvim-neotest/neotest-jest',
  'https://github.com/marilari88/neotest-vitest',
  'https://github.com/adrigzr/neotest-mocha',
  -- No license file upstream: install from the URL, never vendor.
  'https://github.com/sidlatau/neotest-dart',

  -- Diagnostics
  'https://github.com/folke/trouble.nvim',

  -- Database
  'https://github.com/kndndrj/nvim-dbee',

  -- Productivity
  -- (nvim-genghis and persistence.nvim replaced by native implementations in tools.lua and core/autocmds.lua)

  -- Language-specific
  { src = 'https://github.com/saecki/crates.nvim', version = 'v0.7.1' },
  'https://github.com/folke/snacks.nvim',
  'https://github.com/MeanderingProgrammer/render-markdown.nvim',

  -- Visual effects
  'https://github.com/catgoose/nvim-colorizer.lua',

  -- Statusline
  'https://github.com/rebelot/heirline.nvim',

  -- AI / OpenCode integration
  'https://github.com/nickjvandyke/opencode.nvim',

}, { confirm = false, load = function() end })

-- =============================================================================
-- Declarative loading registry
-- Each entry describes when and how to load a plugin module.
-- Fields:
--   mod     — module name under plugins/ (e.g. 'catppuccin' → plugins/catppuccin.lua)
--   event   — autocmd event (string or array) to trigger loading (once=true by default)
--   keys    — keymaps that trigger loading on first press; engine replays the key after
--   defer   — milliseconds to delay via vim.defer_fn
--   packadd — plugin directory names to :packadd before requiring the module
-- =============================================================================

local pack = require('core.pack')

local dap_plugins = {
  'nvim-dap',
  'nvim-dap-ui',
  'nvim-nio',
  'nvim-dap-go',
  'nvim-dap-virtual-text',
  'mason.nvim',
  'mason-tool-installer.nvim',
  'mason-nvim-dap.nvim',
}

local test_plugins = {
  'neotest',
  'nvim-nio',
  'plenary.nvim',
  'neotest-zig',
  'neotest-golang',
  'rustaceanvim',
  'neotest-jest',
  'neotest-vitest',
  'neotest-mocha',
  'neotest-dart',
}
local debug_test_plugins = vim.list_extend(vim.deepcopy(test_plugins), dap_plugins)

pack.setup({

  -- -------------------------------------------------------------------------
  -- Immediate (first frame — keep minimal; only catppuccin)
  -- -------------------------------------------------------------------------
  { mod = 'catppuccin', packadd = { 'catppuccin' } },

  -- -------------------------------------------------------------------------
  -- VimEnter (non-blocking — loads after init but before UI renders)
  -- Snacks setup (picker/explorer/image) + native bigfile/lazygit/terminal keymaps
  -- -------------------------------------------------------------------------
  { mod = 'snacks', fn = 'setup', event = 'VimEnter', packadd = { 'snacks.nvim' } },
  { mod = 'ui', fn = 'native',    event = 'VimEnter' },
  { mod = 'ui', fn = 'bigfile' },
  { mod = 'ui', fn = 'quickfile', event = 'VimEnter' },

  -- -------------------------------------------------------------------------
  -- UIEnter (non-blocking — loads after first frame renders)
  -- -------------------------------------------------------------------------
  -- { mod = 'lualine',    event = 'UIEnter', packadd = { 'lualine.nvim', 'nvim-web-devicons' } },
  { mod = 'heirline',   event = 'UIEnter', packadd = { 'heirline.nvim', 'nvim-web-devicons' } },
  { mod = 'easter_eggs_nge', fn = 'setup', event = 'UIEnter' },
  { mod = 'easter_eggs_conan', fn = 'setup', event = 'UIEnter' },
  { mod = 'magi', fn = 'setup', keys = { { '<leader>zm', desc = 'Open MAGI console' } } },
  { mod = 'ui',         fn = 'which_key', event = 'UIEnter', packadd = { 'which-key.nvim' } },
  { mod = 'opencode',   fn = 'setup', keys = {
      { '<leader>oa', mode = { 'n', 'x' }, desc = '[O]penCode [A]sk' },
      { '<leader>os', mode = { 'n', 'x' }, desc = '[O]penCode [S]elect' },
      { 'go', mode = 'n', desc = 'Send range to OpenCode' },
      { 'goo', mode = 'n', desc = 'Send line to OpenCode' },
    }, packadd = { 'opencode.nvim' } },
  { mod = 'navigation', event = 'UIEnter', packadd = { 'flash.nvim', 'nvim-spider' } },
  { mod = 'editing',    fn = 'base_ui', event = 'UIEnter', packadd = { 'indent-blankline.nvim' } },
  { mod = 'editing',    fn = 'pairs',   event = { 'InsertEnter', 'CmdlineEnter' }, packadd = { 'blink.lib', 'blink.pairs' } },
  { mod = 'editing',    fn = 'surround',   keys = {
    { 'ys', mode = 'n', desc = 'Add Surround' },
    { 'cs', mode = 'n', desc = 'Change Surround' },
    { 'ds', mode = 'n', desc = 'Delete Surround' },
    { 'S',  mode = 'v', desc = 'Add Surround (Visual)' },
  }, packadd = { 'nvim-surround' } },
  { mod = 'editing',    fn = 'grug_far',   keys = {
    { '<leader>sR', desc = '[S]earch and [R]eplace' },
    { '<leader>sW', desc = '[S]earch and replace current [W]ord' },
  }, packadd = { 'grug-far.nvim' } },
  { mod = 'editing',    fn = 'treesj',     keys = {
    { 'gS', desc = 'Split node under cursor' },
    { 'gJ', desc = 'Join node under cursor' },
  }, packadd = { 'treesj' } },

  -- -------------------------------------------------------------------------
  -- BufReadPre / BufNewFile (core file-level features)
  -- -------------------------------------------------------------------------
  { mod = 'treesitter', fn = 'base',    event = { 'BufReadPre', 'BufNewFile' }, packadd = { 'nvim-treesitter' } },
  -- FileType fires after BufReadPre/BufNewFile; setup must run first so
  -- nvim-ts-autotag's own Filetype autocmd catches the current buffer.
  { mod = 'editing', fn = 'autotag',   event = { 'BufReadPre', 'BufNewFile' },
    pattern = {
      '*.html', '*.htm', '*.js', '*.jsx', '*.ts', '*.tsx',
      '*.astro', '*.xml',
    },
    packadd = { 'nvim-ts-autotag' } },
  { mod = 'lsp',                        event = { 'BufReadPre', 'BufNewFile' } },
  { mod = 'lsp', fn = 'lazydev',        event = 'FileType', pattern = { 'lua' }, packadd = { 'lazydev.nvim' } },
  -- 500 ms: keep Mason off first paint; the DAP path calls mason() explicitly.
  { mod = 'lsp', fn = 'mason',          defer = 500, packadd = { 'mason.nvim', 'mason-tool-installer.nvim' } },
  { mod = 'lsp', fn = 'rustacean',      event = { 'BufReadPre', 'BufNewFile' }, pattern = { '*.rs' }, packadd = { 'rustaceanvim' } },
  { mod = 'tools', fn = 'crates',       event = { 'BufRead', 'BufNewFile' }, pattern = { 'Cargo.toml' }, packadd = { 'plenary.nvim', 'crates.nvim' } },
  { mod = 'git',        fn = 'signs',   event = { 'BufReadPost', 'BufNewFile' }, packadd = { 'gitsigns.nvim' } },
  { mod = 'treesitter', fn = 'context', event = 'UIEnter', packadd = { 'nvim-treesitter-context' } },
  { mod = 'treesitter', fn = 'textobjects', event = 'UIEnter', packadd = { 'nvim-treesitter-textobjects' } },
  -- -------------------------------------------------------------------------
  -- InsertEnter / CmdlineEnter (completion)
  -- -------------------------------------------------------------------------
  { mod = 'completion', event = { 'InsertEnter', 'CmdlineEnter' }, packadd = { 'blink.lib', 'blink.cmp', 'friendly-snippets' } },

  -- -------------------------------------------------------------------------
  -- BufReadPost / BufNewFile (format-on-save must exist before the first write)
  -- -------------------------------------------------------------------------
  { mod = 'editing', fn = 'format', event = { 'BufReadPost', 'BufNewFile' }, packadd = { 'conform.nvim' } },

  -- -------------------------------------------------------------------------
  -- Keymap-triggered (first keypress loads the module, then replays the key)
  -- -------------------------------------------------------------------------

  { mod = 'dap', keys = {
      { '<F5>',   desc = 'Debug Continue' },
      { '<F1>',   desc = 'Debug Step Into' },
      { '<F2>',   desc = 'Debug Step Over' },
      { '<F3>',   desc = 'Debug Step Out' },
      { '<F7>',   desc = 'Debug UI' },
      { '<leader>db',    desc = 'Debug Breakpoint' },
      { '<leader>dB',    desc = 'Debug Conditional BP' },
      { '<leader>dx',    desc = 'Debug Clear BPs' },
      { '<leader>dC',    desc = 'Debug Run to Cursor' },
      { '<leader>dl',    desc = 'Debug Run Last' },
      { '<leader>dt',    desc = 'Debug Terminate' },
      { '<leader>dp',    desc = 'Debug Pause' },
      { '<leader>dv',    desc = 'Debug Hover Toggle' },
      { '<leader>dr',    desc = 'Debug REPL Eval' },
      { '<leader>dfc',   desc = 'Debug Continue' },
      { '<leader>dfi',   desc = 'Debug Step Into' },
      { '<leader>dfO',   desc = 'Debug Step Over' },
      { '<leader>dfo',   desc = 'Debug Step Out' },
      { '<leader>dfu',   desc = 'Debug UI Toggle' },
      { '<leader>dir',   desc = 'Debug REPL' },
      { '<leader>dis',   desc = 'Debug Session' },
      { '<leader>diw',   desc = 'Debug Widget Hover' },
      { '<leader>diW',   desc = 'Debug Widget Scopes' },
      { '<leader>diE',   desc = 'Debug Eval', mode = { 'n', 'v' } },
      { '<leader>dgt',   desc = 'Debug Go Test' },
      { '<leader>dgl',   desc = 'Debug Go Last Test' },
    }, packadd = dap_plugins },

  { mod = 'tools', fn = 'testing', keys = {
      { '<leader>rt',   desc = 'Run Nearest Test' },
      { '<leader>rf',   desc = 'Run File Tests' },
      { '<leader>ra',   desc = 'Run All Tests' },
      { '<leader>rl',   desc = 'Run Last Test' },
      { '<leader>rs',   desc = 'Run Stop' },
      { '<leader>rS',   desc = 'Run Toggle Summary' },
      { '<leader>ro',   desc = 'Run Output Show' },
      { '<leader>rO',   desc = 'Run Toggle Output Panel' },
      { '<leader>rC',   desc = 'Run Clear Output Panel' },
      { '<leader>rw',   desc = 'Run Watch Toggle' },
    }, packadd = test_plugins },

  { mod = 'tools', fn = 'debug_test', keys = {
      { '<leader>rd',   desc = 'Debug Nearest Test' },
      { '<leader>rD',   desc = 'Debug File Tests' },
    }, packadd = debug_test_plugins },

  { mod = 'tools', fn = 'database', keys = {
      { '<leader>Dt',   desc = 'DB Toggle UI' },
    }, packadd = { 'nui.nvim', 'nvim-dbee' } },

  { mod = 'git', fn = 'diff', keys = {
      { '<leader>hd',   desc = 'Git Diff against index' },
      { '<leader>hD',   desc = 'Git Diff Last Commit' },
      { '<leader>hH',   desc = 'Git History of Current File' },
      { '<leader>hm',   desc = 'Git Diff vs Latest origin/main' },
    }, packadd = { 'diffview.nvim' } },

  { mod = 'tools', fn = 'diagnostics', keys = {
      { '<leader>xx',   desc = 'Diagnostics (Trouble)' },
      { '<leader>xs',   desc = 'Symbols (Trouble)' },
      { '<leader>xQ',   desc = 'Quickfix List (Trouble)' },
    }, packadd = { 'trouble.nvim' } },

  { mod = 'tools', fn = 'productivity', keys = {
      { '<leader>uu',   desc = '[U]ndotree Toggle' },
      { '<leader>us',   desc = 'Session Restore' },
      { '<leader>ud',   desc = "Don't Save Session" },
      { '<leader>fr',   desc = 'File Rename' },
      { '<leader>fd',   desc = 'File Duplicate' },
      { '<leader>fn',   desc = 'File New' },
      { '<leader>fx',   desc = 'File Move' },
      { '<leader>fc',   desc = 'File Copy Path' },
      { '<leader>fy',   desc = 'File Copy Relative Path' },
    }, packadd = { 'nvim.undotree' } },

  -- -------------------------------------------------------------------------
  -- Deferred (idle — load after defer ms)
  -- -------------------------------------------------------------------------
  { mod = 'deferred', fn = 'markdown',      event = { 'BufReadPre', 'BufNewFile' }, pattern = { '*.md', '*.markdown' }, packadd = { 'render-markdown.nvim' } },
  { mod = 'deferred', fn = 'images',        event = { 'BufReadPre', 'BufNewFile' }, pattern = { '*.md', '*.markdown' }, packadd = { 'snacks.nvim' } },
  { mod = 'deferred', fn = 'colorizer',     defer = 50, packadd = { 'nvim-colorizer.lua' } },
  { mod = 'deferred', fn = 'guess_indent',  defer = 1,  packadd = { 'guess-indent.nvim' } },
  { mod = 'deferred', fn = 'todo_comments', defer = 50, packadd = { 'todo-comments.nvim' } },

})

-- DAP is key-triggered; expose :DapBuild before the DAP module loads.
vim.api.nvim_create_user_command('DapBuild', function(opts)
  for _, name in ipairs(dap_plugins) do
    local packed, pack_err = pcall(vim.cmd, 'packadd ' .. name)
    if not packed then
      vim.notify('DapBuild: packadd ' .. name .. ': ' .. tostring(pack_err), vim.log.levels.ERROR, { title = 'DAP' })
      return
    end
  end
  local ok, mod = pcall(require, 'plugins.dap')
  if not ok then
    vim.notify('DapBuild: ' .. tostring(mod), vim.log.levels.ERROR, { title = 'DAP' })
    return
  end
  mod.build(vim.split(opts.args or '', '%s+', { trimempty = true }))
end, {
  nargs = '*',
  complete = function()
    return { 'rust', 'zig', 'test' }
  end,
  desc = 'Build Rust/Zig project asynchronously',
})

-- MAGI console is key-triggered; expose :MAGI before the module loads.
vim.api.nvim_create_user_command('MAGI', function(opts)
  local ok, mod = pcall(require, 'plugins.magi')
  if not ok then
    vim.notify('MAGI: ' .. tostring(mod), vim.log.levels.ERROR, { title = 'MAGI' })
    return
  end
  mod.setup()
  mod.toggle({ animate = not opts.bang })
end, { bang = true, desc = 'Toggle MAGI console' })
