local M = { modules = {} }

function M.register(mod)
  if type(mod) ~= 'table' then return end
  for _, existing in ipairs(M.modules) do
    if existing == mod then return end
  end
  M.modules[#M.modules + 1] = mod
end

function M.statusline()
  for _, mod in ipairs(M.modules) do
    if type(mod.statusline) == 'function' then
      local ok, text = pcall(mod.statusline)
      if ok and type(text) == 'string' and text ~= '' then
        return mod, text
      end
    end
  end
  return nil
end

function M.mode()
  for _, mod in ipairs(M.modules) do
    if type(mod.mode) == 'function' then
      local ok, spec = pcall(mod.mode)
      if ok and type(spec) == 'table' and type(spec.provider) == 'string' then
        return spec
      end
    end
  end
  return nil
end

return M
