-- Rust test adapter: wraps rustaceanvim's neotest adapter with three fixes:
--   1. root: resolve directories via Cargo.toml, normalize paths
--   2. discover_positions: skip non-test .rs files, re-key trees by position id
--   3. Project registration: disable whole-tree discovery per Rust root
--
-- is_test_file is NOT narrowed: it is the adapter-matching gate for new buffers.

local M = {}

--- True when a Rust file may contain tests.
--- Tests can live inline (#[cfg(test)] mod foo_tests), so the path alone is
--- not enough: also look for a test attribute on its own line.
local function is_rust_test_file(path)
  if type(path) ~= 'string' or not path:match('%.rs$') then
    return false
  end
  if path:match('_tests?%.rs$') or path:match('^tests/') or path:match('/tests/') then
    return true
  end
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok then
    return false
  end
  for _, line in ipairs(lines) do
    local attr = line:match('^%s*#%[([^%]]*)%]')
    if attr and attr:find('test', 1, true) then
      return true
    end
  end
  return false
end

--- Re-key an adapter tree by position id.
--- rustaceanvim's adapter keys its tree by position name (impl.rs), so two
--- files with the same basename collide in neotest's state and the second
--- buffer resolves to the first file's tree. Position ids are unique
--- (paths/namespaced test ids); rebuild the tree with them as keys.
local function rekey_positions(tree)
  if type(tree) ~= 'table' or type(tree.to_list) ~= 'function' then
    return tree
  end
  return require('neotest.types.tree').from_list(tree:to_list(), function(position)
    return position.id
  end)
end

--- Return the wrapped rustaceanvim adapter table.
--- Wraps the shared module table in place (not a copy).
function M.adapter()
  local rust_adapter = require('rustaceanvim.neotest')

  -- Wrap root: resolve directories via Cargo.toml, normalize the result.
  local rust_root = rust_adapter.root
  rust_adapter.root = function(path)
    if not path or path == '' then
      return nil
    end
    local probe = path
    if vim.fn.isdirectory(path) == 1 then
      local manifest = vim.fs.find('Cargo.toml', { upward = true, path = path })[1]
      if not manifest then
        return nil
      end
      probe = manifest
    end
    local root = rust_root(probe)
    if not root then
      return nil
    end
    return vim.uv.fs_realpath(root) or vim.fn.fnamemodify(root, ':p')
  end

  -- Wrap discover_positions: skip non-test .rs files to avoid one
  -- experimental/runnables LSP request per file during discovery.
  local rust_discover_positions = rust_adapter.discover_positions
  rust_adapter.discover_positions = function(path)
    if not is_rust_test_file(path) then
      -- Return a childless file tree (not an empty parse_tree, which asserts)
      -- so neotest replaces stale positions if tests were removed.
      return require('neotest.lib').positions.parse_tree({
        {
          type = 'file',
          path = path,
          name = vim.fn.fnamemodify(path, ':t'),
          range = { 0, 0, 0, 0 },
        },
      })
    end
    return rekey_positions(rust_discover_positions(path))
  end

  return rust_adapter
end

--- Register per-project discovery overrides for Rust.
--- Whole-tree discovery sends one experimental/runnables request per .rs
--- file. Disable it per Rust project root; BufAdd/BufWritePost still
--- discover the opened file (one request), and plain files are filtered by
--- the discover_positions wrapper above.
function M.register_projects()
  local rust_adapter = require('rustaceanvim.neotest')
  local rust_project_roots = {}
  local rust_root_by_manifest = {}

  local function register(path)
    if not path or path == '' then
      path = vim.api.nvim_buf_get_name(0)
    end
    if not path:match('%.rs$') then
      return
    end
    local manifest_dir = vim.fs.root(path, 'Cargo.toml')
    if not manifest_dir then
      return
    end
    local root = rust_root_by_manifest[manifest_dir]
    if root == nil then
      root = rust_adapter.root(path) or manifest_dir
      rust_root_by_manifest[manifest_dir] = root
    end
    if rust_project_roots[root] then
      return
    end
    rust_project_roots[root] = true
    require('neotest').setup_project(root, { discovery = { enabled = false } })
  end

  register(nil)
  vim.api.nvim_create_autocmd({ 'BufAdd', 'BufNewFile', 'BufReadPost' }, {
    group = vim.api.nvim_create_augroup('NeotestRustProjects', { clear = true }),
    pattern = '*.rs',
    callback = function(args)
      register(vim.api.nvim_buf_get_name(args.buf))
    end,
  })
end

return M
