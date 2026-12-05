-- JavaScript test adapters: jest and vitest with mutual exclusion.
-- Detects which runner an Nx project uses (project.json or config files)
-- and prevents the wrong adapter from claiming files.

local M = {}

local runner_cache = {}

--- Detect the JavaScript test runner for a file's project.
--- Checks project.json for @nx/vitest/@nx/jest, then falls back to config files.
--- Cached per project root directory.
local function detect_runner(file)
  local project_json = vim.fs.find('project.json', { upward = true, path = file })[1]
  local dir = project_json and vim.fs.dirname(project_json) or vim.fs.root(file, 'package.json')
  if not dir then
    return nil
  end
  local cached = runner_cache[dir]
  if cached ~= nil then
    return cached or nil
  end

  local runner
  if project_json then
    local ok, lines = pcall(vim.fn.readfile, project_json)
    if ok then
      local text = table.concat(lines, '\n')
      local test_block = text:match('"test"%s*:%s*(%b{})')
      local scope = test_block or text
      if scope:find('@nx/vitest', 1, true) or scope:find('"vitest"', 1, true) then
        runner = 'vitest'
      elseif scope:find('@nx/jest', 1, true) or scope:find('"jest"', 1, true) then
        runner = 'jest'
      end
    end
  end
  if not runner then
    local vitest_config = vim.fs.find(
      { 'vitest.config.ts', 'vitest.config.js', 'vitest.config.mts', 'vitest.config.mjs' },
      { upward = true, path = file }
    )[1]
    if vitest_config then
      runner = 'vitest'
    else
      local jest_config = vim.fs.find(
        { 'jest.config.ts', 'jest.config.js', 'jest.config.mjs', 'jest.config.cjs' },
        { upward = true, path = file }
      )[1]
      if jest_config then
        runner = 'jest'
      end
    end
  end
  runner_cache[dir] = runner or false
  return runner
end

--- Resolve the project root for a JS file.
local function project_root(file)
  local project_json = vim.fs.find('project.json', { upward = true, path = file })[1]
  if project_json then
    return vim.fs.dirname(project_json)
  end
  return vim.fs.root(file, 'package.json')
end

--- Find the nearest jest config, or fall back to cwd/jest.config.ts.
local function jest_config(file)
  local config = vim.fs.find(
    { 'jest.config.ts', 'jest.config.js', 'jest.config.mjs', 'jest.config.cjs' },
    { upward = true, path = file }
  )[1]
  return config or (vim.fn.getcwd() .. '/jest.config.ts')
end

--- Resolve cwd for a JS file.
local function cwd(file)
  return project_root(file) or vim.fn.getcwd()
end

--- True when a path looks like a JS/TS test file.
local function is_test_file(path)
  if type(path) ~= 'string' then
    return false
  end
  if path:find('__tests__', 1, true) then
    return true
  end
  for _, kind in ipairs({ 'spec', 'e2e-spec', 'test', 'unit', 'regression', 'integration', 'e2e' }) do
    for _, ext in ipairs({ 'js', 'jsx', 'coffee', 'ts', 'tsx' }) do
      if path:match('%.' .. kind .. '%.' .. ext .. '$') then
        return true
      end
    end
  end
  return false
end

--- Return the jest and vitest adapters with mutual exclusion wired.
--- jest rejects files belonging to vitest projects and vice versa.
function M.adapters()
  local jest_adapter = require('neotest-jest')({
    jestCommand = 'pnpm exec jest',
    jest_test_discovery = false,
    jestConfigFile = jest_config,
    cwd = cwd,
    env = { CI = true },
  })
  local vitest_adapter = require('neotest-vitest')({
    env = { CI = true },
  })

  -- Mutual exclusion: jest rejects vitest files, vitest rejects jest files.
  local jest_is_test_file = jest_adapter.is_test_file
  jest_adapter.is_test_file = function(file)
    local runner = detect_runner(file)
    if runner == 'vitest' then
      return false
    end
    if runner == 'jest' then
      return is_test_file(file)
    end
    return jest_is_test_file(file)
  end
  local vitest_is_test_file = vitest_adapter.is_test_file
  vitest_adapter.is_test_file = function(file)
    local runner = detect_runner(file)
    if runner == 'jest' then
      return false
    end
    if runner == 'vitest' then
      return is_test_file(file)
    end
    return vitest_is_test_file(file)
  end

  return { jest = jest_adapter, vitest = vitest_adapter }
end

return M
