-- Debugging: nvim-dap + dapui + dap-virtual-text + dap-go + mason-nvim-dap
--
-- Rust/Zig launches share one pipeline: build -> executable candidates ->
-- vim.ui.select -> dSYM (Zig/macOS) -> launch. Other languages (Go, custom
-- adapters) keep using dap-go / nvim-dap's own configurations untouched.

local dap = require('dap')
local dapui = require('dapui')

local M = {}
local _hover_enabled = true

local function _show_dap_hover()
  local word = vim.fn.expand('<cword>')
  local session = dap.session()
  if not word or word == '' or not session then
    return
  end
  session:request('evaluate', { expression = word, context = 'hover' }, function(err, resp)
    if err or not resp or not resp.result then
      return
    end
    local content = ('󰍉 %s = %s'):format(word, resp.result)
    if resp.type then
      content = content .. ('\n󰋼 %s'):format(resp.type)
    end
    vim.lsp.util.open_floating_preview({ content }, 'markdown', {
      border = 'rounded',
      title = ' Debug Value ',
      title_pos = 'center',
      close_events = { 'CursorMoved', 'CursorMovedI', 'InsertEnter' },
    })
  end)
end

-- ---------------------------------------------------------------------------
-- Project specs
--
-- To add a project type: add a PROJECT_SPECS entry, a PROJECT_ORDER entry,
-- and LAUNCH_SPECS rows.
--   build / test  command arrays, run from the project root
--   candidates(stdout, root, is_test) -> { { path, label, score? }, ... }
--   score         higher = more likely to contain the current file's code
--   needs_dsym    true when the toolchain links executables without embedded
--                 DWARF (Zig on macOS; LLDB then needs a sibling .dSYM)
-- ---------------------------------------------------------------------------
local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = 'DAP' })
end

local function canonical(path)
  if not path or path == '' then return nil end
  return vim.uv.fs_realpath(path) or vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))
end

local function current_buffer_path()
  return canonical(vim.api.nvim_buf_get_name(0))
end

local function buffer_start_dir()
  local path = current_buffer_path()
  return path and vim.fs.dirname(path) or vim.uv.cwd()
end

local function find_root(spec, start)
  local marker = vim.fs.find(spec.marker, { path = start or buffer_start_dir(), upward = true })[1]
  return marker and vim.fs.dirname(marker) or nil
end

local function project_root(spec)
  return find_root(spec) or find_root(spec, vim.uv.cwd())
end

local function is_executable(path)
  return vim.fn.executable(path) == 1
end

local function directory_candidates(dir)
  local candidates = {}
  if vim.fn.isdirectory(dir) == 0 then return candidates end
  for name, kind in vim.fs.dir(dir, { depth = 1 }) do
    local path = dir .. '/' .. name
    if (kind == 'file' or kind == 'link') and is_executable(path) then
      table.insert(candidates, { path = path, label = name })
    end
  end
  table.sort(candidates, function(a, b) return a.label < b.label end)
  return candidates
end

-- Ranking weights: exact file > bin source > lib unit tests > same package.
local SCORE_EXACT = 100
local SCORE_BIN = 85
local SCORE_LIB = 80
local SCORE_PACKAGE = 50

-- Prefer the artifact that most likely contains the current file:
--   tests/foo.rs       -> its exact integration-test harness
--   src/unit_module.rs -> the lib harness (unless src/main.rs or src/bin/)
--   src/main.rs, src/bin/foo.rs -> that bin's harness
local function rust_candidate_score(buffer, manifest_path, src_path, kinds)
  if not buffer then return 0 end
  local normalized_src = canonical(src_path)
  if normalized_src == buffer then return SCORE_EXACT end
  local resolved_manifest = canonical(manifest_path)
  local manifest_dir = resolved_manifest and vim.fs.dirname(resolved_manifest)
  if not manifest_dir or buffer:sub(1, #manifest_dir + 1) ~= manifest_dir .. '/' then
    return 0
  end
  local relative = buffer:sub(#manifest_dir + 2)
  local bin_source = relative == 'src/main.rs' or relative:match('^src/bin/') ~= nil
  if vim.tbl_contains(kinds, 'lib') and relative:match('^src/') and not bin_source then
    return SCORE_LIB
  end
  if (vim.tbl_contains(kinds, 'bin') or vim.tbl_contains(kinds, 'test')) and bin_source then
    return SCORE_BIN
  end
  return SCORE_PACKAGE
end

local function rust_candidates(stdout, _root)
  local buffer = current_buffer_path()
  local candidates, seen = {}, {}
  for line in (stdout or ''):gmatch('[^\n]+') do
    local ok, message = pcall(vim.json.decode, line)
    if ok and type(message) == 'table'
      and message.reason == 'compiler-artifact'
      and type(message.executable) == 'string'
      and message.target and message.profile then
      local kinds = message.target.kind or {}
      if not vim.tbl_contains(kinds, 'custom-build') and not seen[message.executable] then
        seen[message.executable] = true
        local kind_label
        if vim.tbl_contains(kinds, 'test') then
          kind_label = 'integration test'
        else
          kind_label = table.concat(kinds, ', ')
          if message.profile.test then kind_label = kind_label .. ' test' end
        end
        table.insert(candidates, {
          path = message.executable,
          label = ('%s (%s)'):format(message.target.name, kind_label),
          score = rust_candidate_score(
            buffer, message.manifest_path, message.target.src_path, kinds),
        })
      end
    end
  end
  table.sort(candidates, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.label < b.label
  end)
  if candidates[1] and candidates[1].score > 0 then
    candidates[1].label = '▸ ' .. candidates[1].label
  end
  return candidates
end

local function line_contains(lines, needle)
  for _, line in ipairs(lines) do
    if line:find(needle, 1, true) then return true end
  end
  return false
end

-- neotest-zig builds test binaries with a custom runner in the same cache;
-- they expect --neotest-* arguments and are not runnable as plain test harnesses.
local function is_neotest_binary(path)
  local ok, lines = pcall(vim.fn.readfile, path, 'b')
  return ok and line_contains(lines, '--neotest-input-path')
end

-- The linked test binary has no DWARF on macOS, but its sibling object does.
-- Use the project-relative current file path in that object to rank binaries.
local function zig_candidate_score(root, path, buffer)
  if not buffer or buffer:sub(1, #root + 1) ~= root .. '/' then return 0 end
  local relative = buffer:sub(#root + 2)
  local object = vim.fs.dirname(path) .. '/test_zcu.o'
  local ok, lines = pcall(vim.fn.readfile, object, 'b')
  return ok and line_contains(lines, relative) and SCORE_EXACT or 0
end

local function zig_test_candidates(_stdout, root)
  local buffer = current_buffer_path()
  local cache = vim.fs.find('.zig-cache', { path = root, upward = true })[1]
  if not cache then return {} end
  local o_dir = cache .. '/o'
  local candidates = {}
  if vim.fn.isdirectory(o_dir) == 0 then return candidates end
  for hash, kind in vim.fs.dir(o_dir, { depth = 1 }) do
    if kind == 'directory' then
      local path = o_dir .. '/' .. hash .. '/test'
      local stat = vim.uv.fs_stat(path)
      if stat and stat.type == 'file' and is_executable(path) and not is_neotest_binary(path) then
        local label = path:sub(1, #root + 1) == root .. '/' and path:sub(#root + 2) or path
        table.insert(candidates, {
          path = path,
          label = ('%s  (%s, %d KB)'):format(
            label,
            os.date('%b %d %H:%M', stat.mtime.sec),
            math.max(1, math.floor(stat.size / 1024))
          ),
          mtime = stat.mtime.sec,
          score = zig_candidate_score(root, path, buffer),
        })
      end
    end
  end
  table.sort(candidates, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.mtime > b.mtime
  end)
  if candidates[1] and candidates[1].score > 0 then
    candidates[1].label = '▸ ' .. candidates[1].label
  end
  return candidates
end

local function zig_candidates(stdout, root, is_test)
  if is_test then
    return zig_test_candidates(stdout, root)
  end
  return directory_candidates(root .. '/zig-out/bin')
end

local PROJECT_SPECS = {
  rust = {
    marker = 'Cargo.toml',
    build = { 'cargo', 'build', '--message-format=json' },
    test = { 'cargo', 'test', '--no-run', '--message-format=json' },
    candidates = rust_candidates,
    needs_dsym = false,
  },
  zig = {
    marker = 'build.zig',
    build = { 'zig', 'build' },
    test = { 'zig', 'build', 'test' },
    candidates = zig_candidates,
    needs_dsym = vim.uv.os_uname().sysname == 'Darwin',
  },
}

-- Marker detection precedence when a directory contains several project types.
local PROJECT_ORDER = { 'rust', 'zig' }

local function project_type_for_buffer()
  local start = buffer_start_dir()
  for _, name in ipairs(PROJECT_ORDER) do
    if find_root(PROJECT_SPECS[name], start) then
      return name
    end
  end
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
local STDERR_LIMIT = 500

local function build_project(spec, is_test, on_done)
  -- Keep every completion asynchronous: the nvim-dap launch coroutine must be
  -- suspended before a failure can resume it with dap.ABORT.
  local function fail()
    if on_done then
      vim.schedule(function() on_done(false) end)
    end
  end

  local root = project_root(spec)
  if not root then
    notify(('No project found (missing %s)'):format(spec.marker), vim.log.levels.WARN)
    fail()
    return
  end

  local cmd = is_test and spec.test or spec.build
  if not is_executable(cmd[1]) then
    notify(cmd[1] .. ' not found; install it or build manually', vim.log.levels.ERROR)
    fail()
    return
  end

  notify(('Building %s%s…'):format(root:match('[^/]+$') or root, is_test and ' tests' or ''))
  local started, start_err = pcall(vim.system, cmd, { cwd = root, text = true }, function(result)
    vim.schedule(function()
      local ok = result.code == 0 and (result.signal or 0) == 0
      local candidates = {}
      if ok then
        candidates = spec.candidates(result.stdout, root, is_test) or {}
        notify(('Build finished: %d candidate%s'):format(#candidates, #candidates == 1 and '' or 's'))
      else
        local err = vim.trim(result.stderr or '')
        if #err > STDERR_LIMIT then err = err:sub(1, STDERR_LIMIT) .. '…' end
        if err == '' then
          err = (result.signal or 0) ~= 0 and ('signal ' .. tostring(result.signal))
            or ('exit ' .. tostring(result.code))
        end
        notify('Build failed: ' .. err, vim.log.levels.ERROR)
      end
      if on_done then on_done(ok, { root = root, candidates = candidates }) end
    end)
  end)
  if not started then
    notify('Build failed to start: ' .. tostring(start_err), vim.log.levels.ERROR)
    fail()
  end
end

-- ---------------------------------------------------------------------------
-- Executable selection (nvim-dap coroutine: build -> candidates -> dSYM)
-- ---------------------------------------------------------------------------
local function mtime_at_least(a, b)
  return a.sec > b.sec or (a.sec == b.sec and a.nsec >= b.nsec)
end

local DSYM_TIMEOUT_MS = 15000

-- Zig/macOS: LLDB needs a sibling .dSYM. Calls on_done exactly once, even on
-- failure, so the launch coroutine is always resumed.
local function ensure_dsym(spec, path, on_done)
  if not spec.needs_dsym then
    on_done()
    return
  end
  local dsym = path .. '.dSYM'
  local dwarf = dsym .. '/Contents/Resources/DWARF/' .. vim.fs.basename(path)
  local binary_stat = vim.uv.fs_stat(path)
  local dwarf_stat = vim.uv.fs_stat(dwarf)
  if binary_stat and dwarf_stat and mtime_at_least(dwarf_stat.mtime, binary_stat.mtime) then
    on_done()
    return
  end
  notify('Generating debug symbols for ' .. vim.fs.basename(path) .. '…')
  local started, start_err = pcall(vim.system,
    { 'xcrun', 'dsymutil', path, '-o', dsym },
    { text = true, timeout = DSYM_TIMEOUT_MS },
    function(result)
      vim.schedule(function()
        if result.code ~= 0 then
          local detail = vim.trim(result.stderr or '')
          if detail == '' then
            detail = result.signal and ('signal ' .. tostring(result.signal))
              or ('exit ' .. tostring(result.code))
          end
          notify('dsymutil failed: ' .. detail, vim.log.levels.WARN)
        end
        on_done()
      end)
    end)
  if not started then
    notify('dsymutil failed to start: ' .. tostring(start_err), vim.log.levels.WARN)
    on_done()
  end
end

local function choose_candidate(candidates, prompt, on_choice)
  if #candidates == 0 then
    notify('No executable found in the build output', vim.log.levels.WARN)
    on_choice(nil)
  elseif #candidates == 1 then
    on_choice(candidates[1])
  else
    vim.ui.select(candidates, {
      prompt = prompt,
      format_item = function(candidate) return candidate.label end,
    }, on_choice)
  end
end

-- nvim-dap coroutine value: build -> choose executable -> dSYM -> program path.
local function make_program(spec, is_test)
  return function()
    return coroutine.create(function(dap_run_co)
      local function abort()
        coroutine.resume(dap_run_co, dap.ABORT)
      end

      build_project(spec, is_test, function(ok, context)
        if not ok then
          abort()
          return
        end
        choose_candidate(context.candidates, is_test and 'Test executable' or 'Executable', function(choice)
          if not choice then
            abort()
            return
          end
          ensure_dsym(spec, choice.path, function()
            coroutine.resume(dap_run_co, choice.path)
          end)
        end)
      end)
    end)
  end
end

-- ---------------------------------------------------------------------------
-- Launch configurations
-- ---------------------------------------------------------------------------
local LAUNCH_SPECS = {
  { ft = 'rust', project = 'rust', name = '󱘗 Launch Rust', is_test = false, args = {} },
  { ft = 'rust', project = 'rust', name = '󰙨 Debug Rust Tests', is_test = true, args = { '--nocapture' } },
  { ft = 'zig', project = 'zig', name = '󰠳 Launch Zig', is_test = false, args = {} },
  { ft = 'zig', project = 'zig', name = '󰙨 Debug Zig Tests', is_test = true, args = {} },
}

-- Append-only: keep rustaceanvim/launch.json/other plugin configurations intact.
local function register_configs(ft, configs)
  local existing = dap.configurations[ft] or {}
  local ours = {}
  for _, config in ipairs(configs) do
    ours[config.name] = true
  end
  local merged = vim.tbl_filter(function(config) return not ours[config.name] end, existing)
  vim.list_extend(merged, configs)
  dap.configurations[ft] = merged
end

local own_configs = {}

local function setup_configs()
  own_configs = {}
  local generated = {}
  for _, launch in ipairs(LAUNCH_SPECS) do
    local spec = PROJECT_SPECS[launch.project]
    local config = {
      name = launch.name,
      type = 'codelldb',
      request = 'launch',
      program = make_program(spec, launch.is_test),
      cwd = function() return project_root(spec) or vim.uv.cwd() end,
      args = launch.args,
      stopOnEntry = false,
    }
    own_configs[config] = true
    generated[launch.ft] = generated[launch.ft] or {}
    table.insert(generated[launch.ft], config)
  end
  for ft, configs in pairs(generated) do
    register_configs(ft, configs)
  end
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
  require('dap-go').setup({
    delve = {
      detached = vim.fn.has('win32') == 0,
      build_flags = { '-tags', 'debug' },
    },
    dap_configurations = {
      { type = 'go', name = ' Debug Package', request = 'launch', program = '${workspaceFolder}' },
      { type = 'go', name = '󰙨 Debug Test', request = 'launch', mode = 'test', program = '${workspaceFolder}' },
      { type = 'go', name = '󰈔 Debug File', request = 'launch', program = '${file}' },
      { type = 'go', name = '󰌘 Attach Remote', mode = 'remote', request = 'attach' },
    },
  })

  -- Ensure Mason has run even if the deferred entry has not fired yet.
  require('plugins.lsp').mason()
  require('mason-nvim-dap').setup({
    automatic_installation = true,
    ensure_installed = {
      'delve',
      'codelldb',
    },
    handlers = {},
  })

  dap.adapters.codelldb = {
    type = 'server',
    port = '${port}',
    executable = {
      command = 'codelldb',
      args = { '--port', '${port}' },
    },
  }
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
  local project = args[1] or project_type_for_buffer()
  local is_test = args[2] == 'test'
  local spec = PROJECT_SPECS[project]
  if not spec then
    notify('DapBuild: use :DapBuild rust|zig [test]', vim.log.levels.WARN)
    return
  end
  build_project(spec, is_test)
end

function M.launch()
  if dap.session() then
    dap.continue()
    return
  end
  local ft = vim.bo.filetype
  -- F5 shows only the pipeline configs; third-party configs stay in
  -- dap.configurations for :DapContinue / rustaceanvim debuggables.
  local configs = vim.tbl_filter(function(config)
    return own_configs[config] == true
  end, dap.configurations[ft] or {})
  if not PROJECT_SPECS[ft] or #configs == 0 then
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
