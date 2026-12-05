-- Rust/Zig launch specs, registration, and direct-filetype dispatch data.
-- Keep launch configuration and the direct_filetypes map here; M.launch()
-- should only dispatch, not accumulate per-language branches.

local pipeline = require('plugins.dap.pipeline')
local dap = require('dap')

local LAUNCH_SPECS = {
  { ft = 'rust', project = 'rust', name = '󱘗 Launch Rust', is_test = false, args = {} },
  { ft = 'rust', project = 'rust', name = '󰙨 Debug Rust Tests', is_test = true, args = { '--nocapture' } },
  { ft = 'zig', project = 'zig', name = '󰠳 Launch Zig', is_test = false, args = {} },
  { ft = 'zig', project = 'zig', name = '󰙨 Debug Zig Tests', is_test = true, args = {} },
}

local M = {}

-- Filetypes that bypass the Rust/Zig project pipeline and use their own
-- adapter configurations directly. Keep this list in one place so M.launch()
-- stays a dispatch function rather than accumulating per-language branches.
M.direct_filetypes = {
  go = true,
  gomod = true,
  gowork = true,
  gotmpl = true,
  javascript = true,
  javascriptreact = true,
  typescript = true,
  typescriptreact = true,
  dart = true,
}

local own_configs = {}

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

function M.setup()
  own_configs = {}
  local generated = {}
  for _, launch in ipairs(LAUNCH_SPECS) do
    local spec = pipeline.PROJECT_SPECS[launch.project]
    local config = {
      name = launch.name,
      type = 'codelldb',
      request = 'launch',
      program = pipeline.make_program(spec, launch.is_test),
      cwd = function() return pipeline.project_root(spec) or vim.uv.cwd() end,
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

function M.own_configs()
  return own_configs
end

return M
