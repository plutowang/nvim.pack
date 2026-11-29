local M = {}

function M.testing()
  -- neotest + adapters
  require('neotest').setup({
    adapters = {
      require('neotest-zig')({
        dap = {
          adapter = 'lldb',
        },
      }),
      require('neotest-golang')({
        extra_args = { '-count=1' },
        warn_test_name_dupes = false,
      }),
      require('neotest-jest')({
        jestCommand = 'pnpm test --',
        jestConfigFile = function(file)
          local pkg = file:match('(.*/[^/]+/)src')
          if pkg then
            return pkg .. 'jest.config.ts'
          end
          return vim.fn.getcwd() .. '/jest.config.ts'
        end,
        cwd = function(file)
          local pkg = file:match('(.*/[^/]+/)src')
          return pkg or vim.fn.getcwd()
        end,
        env = { CI = true },
      }),
      require('neotest-vitest')({
        vitestCommand = 'pnpm vitest',
        cwd = function(_file)
          return vim.fn.getcwd()
        end,
        env = { CI = true },
      }),
      require('rustaceanvim.neotest'),
    },
    status = { virtual_text = true },
    output = { open_on_run = true, close_on_exit = true },
    quickfix = {
      open = function()
        vim.cmd('copen 10')
      end,
    },
    discovery = { enabled = true },
    diagnostic = { enabled = true },
  })

  -- Keymaps
  vim.keymap.set('n', '<leader>rt', function() require('neotest').run.run() end, { desc = '[R]un Nearest [T]est' })
  vim.keymap.set('n', '<leader>rf', function() require('neotest').run.run(vim.fn.expand('%')) end, { desc = '[R]un [F]ile tests' })
  vim.keymap.set('n', '<leader>ra', function() require('neotest').run.run(vim.uv.cwd()) end, { desc = '[R]un [A]ll tests' })
  vim.keymap.set('n', '<leader>rl', function() require('neotest').run.run_last() end, { desc = '[R]un [L]ast test' })
  vim.keymap.set('n', '<leader>rs', function() require('neotest').run.stop() end, { desc = '[R]un [S]top' })
  vim.keymap.set('n', '<leader>rS', function() require('neotest').summary.toggle() end, { desc = '[R]un Toggle [S]ummary' })
  vim.keymap.set('n', '<leader>ro', function() require('neotest').output.open({ enter = true, auto_close = true }) end, { desc = '[R]un [O]utput show' })
  vim.keymap.set('n', '<leader>rO', function() require('neotest').output_panel.toggle() end, { desc = '[R]un Toggle [O]utput Panel' })
  vim.keymap.set('n', '<leader>rC', function() require('neotest').output_panel.clear() end, { desc = '[R]un [C]lear Output Panel' })
  vim.keymap.set('n', '<leader>rw', function() require('neotest').watch.toggle(vim.fn.expand('%')) end, { desc = '[R]un [W]atch toggle' })
end

--- First non-empty database URL from the environment.
---@return string|nil
function M._env_db_url()
  for _, name in ipairs({ 'DB', 'DATABASE', 'POSTGRES' }) do
    local value = vim.fn.getenv(name)
    if value ~= vim.NIL and value ~= '' then
      return value
    end
  end
  return nil
end

--- Map a database URL scheme to a dbee adapter type.
---@param url string
---@return string|nil
function M._db_type(url)
  local scheme = url and url:match('^(%w+)')
  if not scheme then
    return nil
  end
  local type_map = {
    postgres = 'postgres',
    postgresql = 'postgres',
    mysql = 'mysql',
    mariadb = 'mysql',
    sqlite = 'sqlite',
    sqlite3 = 'sqlite',
    duck = 'duckdb',
    duckdb = 'duckdb',
    sqlserver = 'sqlserver',
    mssql = 'sqlserver',
    mongo = 'mongo',
    mongodb = 'mongo',
    redis = 'redis',
    clickhouse = 'clickhouse',
    bigquery = 'bigquery',
    databricks = 'databricks',
    oracle = 'oracle',
    redshift = 'redshift',
  }
  return type_map[scheme:lower()]
end

function M.database()
  local url = M._env_db_url()
  local conn_type = url and M._db_type(url)
  if url and not conn_type then
    local scheme = url:match('^(%w+)')
    vim.notify(
      'DBee: unsupported database URL scheme "' .. tostring(scheme) .. '"; skipping environment connection',
      vim.log.levels.WARN
    )
    url = nil
  end

  local sources = {
    require('dbee.sources').EnvSource:new('DBEE_CONNECTIONS'),
    require('dbee.sources').FileSource:new(vim.fn.stdpath('state') .. '/dbee/persistence.json'),
  }

  local default_connection
  if url then
    table.insert(
      sources,
      1,
      require('dbee.sources').MemorySource:new({
        { name = 'env', type = conn_type, url = url },
      }, 'env')
    )
    default_connection = 'memory_source_env1'
  end

  require('dbee').setup({
    sources = sources,
    default_connection = default_connection,
    extra_helpers = {
      postgres = {
        ['Count'] = 'SELECT count(*) FROM "{{ .Schema }}"."{{ .Table }}"',
      },
    },
  })

  -- Lazy binary install: no startup hook. On a fresh machine the first
  -- <leader>Dt starts the download; retry once it finishes.
  local install = require('dbee.install')
  if vim.fn.executable(install.bin()) == 0 then
    install.exec()
    vim.notify('DBee: installing database binary; retry <leader>Dt in a few seconds', vim.log.levels.INFO)
  end

  vim.keymap.set('n', '<leader>Dt', function()
    require('dbee').toggle()
  end, { desc = '[D]atabase [T]oggle UI' })

  -- Best-effort schema warm so the first completion is not a cold fetch.
  vim.defer_fn(function()
    pcall(function()
      require('plugins.dbee_completion').warm()
    end)
  end, 500)
end

function M.diagnostics()
  -- trouble.nvim
  require('trouble').setup({
    modes = {
      preview_float = {
        mode = 'diagnostics',
        preview = {
          type = 'float',
          relative = 'editor',
          border = 'rounded',
          title = ' Preview ',
          title_pos = 'center',
          position = { 0, -2 },
          size = { width = 0.3, height = 0.3 },
          zindex = 200,
        },
      },
    },
    icons = {
      indent = {
        middle = ' ',
        last = ' ',
        top = ' ',
        ws = '│  ',
      },
    },
    focus = false,
    follow = true,
    restore = true,
    multiline = true,
    indent_lines = true,
    win_config = {
      border = 'rounded',
    },
    auto_open = false,
    auto_close = false,
    auto_preview = true,
    auto_fold = false,
    auto_jump = { 'lsp_definitions' },
    use_diagnostic_signs = true,
  })

  -- Keymaps
  vim.keymap.set('n', '<leader>xx', function()
    vim.cmd('Trouble diagnostics toggle')
  end, { desc = 'Diagnostics (Trouble)' })

  vim.keymap.set('n', '<leader>xs', function()
    vim.cmd('Trouble symbols toggle focus=false')
  end, { desc = 'Symbols (Trouble)' })

  vim.keymap.set('n', '<leader>xQ', function()
    vim.cmd('Trouble qflist toggle')
  end, { desc = 'Quickfix List (Trouble)' })
end

function M.productivity()
  -- Native file operations (replaces nvim-genghis)
  vim.keymap.set('n', '<leader>fr', function()
    local old = vim.fn.expand('%:p')
    local old_rel = vim.fn.expand('%:t')
    vim.ui.input({ prompt = 'Rename to: ', default = old_rel }, function(new_name)
      if not new_name or new_name == '' or new_name == old_rel then return end
      local new_path = vim.fn.expand('%:p:h') .. '/' .. new_name
      if vim.fn.rename(old, new_path) == 0 then
        vim.cmd('edit ' .. vim.fn.fnameescape(new_path))
        vim.notify('Renamed to ' .. new_name, vim.log.levels.INFO)
      else
        vim.notify('Rename failed: ' .. new_path, vim.log.levels.ERROR)
      end
    end)
  end, { desc = '[F]ile [R]ename' })

  vim.keymap.set('n', '<leader>fd', function()
    local src = vim.fn.expand('%:p')
    local base = vim.fn.expand('%:t:r')
    local ext  = vim.fn.expand('%:e')
    local default = base .. '-copy' .. (ext ~= '' and '.' .. ext or '')
    vim.ui.input({ prompt = 'Duplicate as: ', default = default }, function(new_name)
      if not new_name or new_name == '' then return end
      local dest = vim.fn.expand('%:p:h') .. '/' .. new_name
      local ok, err = vim.uv.fs_copyfile(src, dest)
      if ok then
        vim.cmd('edit ' .. vim.fn.fnameescape(dest))
        vim.notify('Duplicated to ' .. new_name, vim.log.levels.INFO)
      else
        vim.notify('Duplicate failed: ' .. tostring(err), vim.log.levels.ERROR)
      end
    end)
  end, { desc = '[F]ile [D]uplicate' })

  vim.keymap.set('n', '<leader>fn', function()
    local dir = vim.fn.expand('%:p:h')
    vim.ui.input({ prompt = 'New file: ', default = dir .. '/' }, function(path)
      if not path or path == '' then return end
      vim.cmd('edit ' .. vim.fn.fnameescape(path))
    end)
  end, { desc = '[F]ile [N]ew' })

  vim.keymap.set('n', '<leader>fx', function()
    local old = vim.fn.expand('%:p')
    vim.ui.input({ prompt = 'Move/rename to: ', default = old }, function(new_path)
      if not new_path or new_path == '' or new_path == old then return end
      -- Create parent directories if needed
      local dir = vim.fn.fnamemodify(new_path, ':h')
      vim.fn.mkdir(dir, 'p')
      if vim.fn.rename(old, new_path) == 0 then
        vim.cmd('edit ' .. vim.fn.fnameescape(new_path))
        vim.notify('Moved to ' .. new_path, vim.log.levels.INFO)
      else
        vim.notify('Move failed: ' .. new_path, vim.log.levels.ERROR)
      end
    end)
  end, { desc = '[F]ile move and rename' })

  vim.keymap.set('n', '<leader>fc', function()
    local path = vim.fn.expand('%:p')
    vim.fn.setreg('+', path)
    vim.notify('Copied: ' .. path, vim.log.levels.INFO)
  end, { desc = '[F]ile path [C]opy' })

  vim.keymap.set('n', '<leader>fy', function()
    local file = vim.fn.expand('%:p')
    local root = vim.fs.root(0, '.git') or vim.fn.getcwd()
    local rel
    if vim.startswith(file, root) then
      rel = file:sub(#root + 2) -- skip root + '/'
    else
      rel = file -- fallback: absolute path
    end
    local prefixed = '@' .. rel
    vim.fn.setreg('+', prefixed)
    vim.notify('Copied: ' .. prefixed, vim.log.levels.INFO)
  end, { desc = '[F]ile path relative cop[Y]' })

  -- Native session management (replaces persistence.nvim)
  local session_dir = vim.g._native_session_dir
    or (vim.fn.stdpath('data') .. '/sessions')

  vim.keymap.set('n', '<leader>us', function()
    local f = session_dir .. '/last.vim'
    if vim.fn.filereadable(f) == 1 then
      vim.cmd('source ' .. vim.fn.fnameescape(f))
      vim.notify('Session restored', vim.log.levels.INFO)
    else
      vim.notify('No saved session found', vim.log.levels.WARN)
    end
  end, { desc = '[U]tility [S]ession restore' })

  vim.keymap.set('n', '<leader>ud', function()
    if vim.g._session_disable then
      vim.g._session_disable()
    end
  end, { desc = "[U]tility session [D]on't save" })

  -- Undotree (native 0.12 package; loaded via :packadd nvim.undotree)
  vim.keymap.set('n', '<leader>uu', '<cmd>Undotree<cr>', { desc = '[U]ndotree toggle' })
end

function M.crates()
  require('crates').setup({
    lsp = {
      enabled = true,
      actions = true,
      completion = true,
      hover = true,
    },
  })
end

return M