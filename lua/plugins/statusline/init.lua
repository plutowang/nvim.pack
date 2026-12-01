local M = {}

-- Change this one line to swap widgets.
local active = 'barcode'

local registry = {
  scrollbar = 'plugins.statusline.widgets.scrollbar',
  barcode = 'plugins.statusline.widgets.barcode',
}

local initialized = {}

local function fallback()
  return require('plugins.statusline.widgets.scrollbar')
end

function M.get()
  local module = registry[active]
  if not module then return fallback() end

  local ok, widget = pcall(require, module)
  if not ok then
    vim.notify(
      ('statusline widget %q unavailable: %s'):format(active, widget),
      vim.log.levels.WARN,
      { title = 'Statusline' }
    )
    return fallback()
  end

  if type(widget.setup) == 'function' and not initialized[active] then
    initialized[active] = true
    widget.setup()
  end

  return widget
end

return M
