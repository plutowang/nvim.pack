-- Native blink.cmp source for nvim-dbee SQL completion.
-- Loaded lazily by blink; this module must not require dbee at load time.

local M = {}

local KIND_FIELD = 5
local KIND_MODULE = 6
local KIND_KEYWORD = 14

local STRUCTURE_TTL = 60
local COLUMN_TTL = 300
local MAX_COLUMN_TABLES = 8

local SQL_KEYWORDS = {
  'SELECT', 'FROM', 'WHERE', 'JOIN', 'LEFT JOIN', 'RIGHT JOIN', 'INNER JOIN',
  'FULL OUTER JOIN', 'ON', 'GROUP BY', 'ORDER BY', 'HAVING', 'LIMIT', 'OFFSET',
  'UNION', 'UNION ALL', 'INTERSECT', 'EXCEPT', 'WITH', 'AS', 'DISTINCT',
  'INSERT INTO', 'UPDATE', 'DELETE FROM', 'SET', 'VALUES',
  'AND', 'OR', 'NOT', 'NULL', 'IS NULL', 'IS NOT NULL', 'IN', 'NOT IN',
  'LIKE', 'ILIKE', 'BETWEEN', 'CASE', 'WHEN', 'THEN', 'ELSE', 'END',
  'COUNT', 'SUM', 'AVG', 'MIN', 'MAX', 'COALESCE', 'NULLIF', 'CAST',
}

local ALIAS_SKIP = {
  where = true, on = true, set = true, inner = true, left = true, right = true,
  full = true, outer = true, cross = true, having = true, group = true,
  order = true, limit = true, offset = true, union = true, intersect = true,
  except = true, into = true, as = true, ['and'] = true, ['or'] = true, ['not'] = true,
  ['null'] = true, is = true, ['in'] = true, like = true, between = true, when = true,
  ['then'] = true, ['else'] = true, ['end'] = true, case = true, with = true,
  select = true, from = true, join = true, by = true, using = true, values = true,
}

local CLAUSES = {
  { 'FROM', 'table' }, { 'JOIN', 'table' }, { 'UPDATE', 'table' }, { 'INTO', 'table' },
  { 'SELECT', 'column' }, { 'WHERE', 'column' }, { 'HAVING', 'column' },
  { 'ORDER BY', 'column' }, { 'GROUP BY', 'column' }, { 'ON', 'column' },
  { 'SET', 'column' }, { 'USING', 'column' }, { 'VALUES', 'column' },
}

local structure_cache = {}
local column_cache = {}
local events_registered = false

local function dbee_core()
  local ok, dbee = pcall(require, 'dbee')
  if not ok or not dbee or not dbee.api then
    return nil
  end
  return dbee.api.core
end

--- Parse the SQL context at the end of `before`.
-- `before` is the buffer text from the START of the file to the cursor.
-- Only the current statement (text after the last `;`) is considered.
---@param before string|nil
---@return { type: 'table'|'column'|'dotted', word: string, qualifier?: string }|nil
function M.parse_context(before)
  if not before or before == '' then
    return nil
  end

  local statement = before:match('([^;]*)$') or before

  local qualifier, word = statement:match('([%w_]+)%.([%w_]*)$')
  if qualifier then
    return { type = 'dotted', qualifier = qualifier, word = word }
  end

  local up = statement:upper()
  local best_pos, best_type = 0, nil
  for _, clause in ipairs(CLAUSES) do
    local keyword, kind = clause[1], clause[2]
    local pos = 0
    while true do
      local found = up:find(keyword, pos + 1, true)
      if not found then break end
      pos = found
    end
    if pos > best_pos then
      best_pos = pos
      best_type = kind
    end
  end

  if not best_type then
    return nil
  end

  local word2 = statement:match('([%w_]*)$') or ''
  return { type = best_type, word = word2 }
end

--- Extract `FROM`/`JOIN` aliases from a SQL statement.
--- Returns { alias = "schema.table" | "table" } with lowercased keys/values.
---@param sql string|nil
---@return table<string, string>
function M.extract_aliases(sql)
  local aliases = {}
  if not sql or sql == '' then
    return aliases
  end

  local up = sql:upper()
  local function add(table_name, alias)
    if not alias or alias == '' then
      return
    end
    local key = alias:lower()
    if ALIAS_SKIP[key] then
      return
    end
    aliases[key] = table_name:lower()
  end

  for table_name, alias in up:gmatch('FROM%s+([%w_%.]+)%s+AS%s+([%w_]+)') do
    add(table_name, alias)
  end
  for table_name, alias in up:gmatch('JOIN%s+([%w_%.]+)%s+AS%s+([%w_]+)') do
    add(table_name, alias)
  end
  for table_name, alias in up:gmatch('FROM%s+([%w_%.]+)%s+([%w_]+)') do
    local key = alias:lower()
    if not aliases[key] then
      add(table_name, alias)
    end
  end
  for table_name, alias in up:gmatch('JOIN%s+([%w_%.]+)%s+([%w_]+)') do
    local key = alias:lower()
    if not aliases[key] then
      add(table_name, alias)
    end
  end

  return aliases
end

--- Flatten dbee's nested DBStructure[] into table/view entries.
-- Carries the enclosing schema down when a node lacks its own.
---@param structure table|nil
---@param parent_schema string|nil
---@param out table|nil
---@return { schema: string|nil, name: string, materialization: string }[]
function M.flatten_structure(structure, parent_schema, out)
  out = out or {}
  for _, node in ipairs(structure or {}) do
    local schema = node.schema or parent_schema
    local kind = (node.type or ''):lower()
    if node.name and (kind == 'table' or kind == 'view' or kind == 'materialized_view') then
      out[#out + 1] = {
        schema = schema,
        name = node.name,
        materialization = kind,
      }
    end
    if node.children then
      local child_schema = schema
      if kind == 'schema' and not child_schema then
        child_schema = node.name
      end
      M.flatten_structure(node.children, child_schema, out)
    end
  end
  return out
end

--- Resolve a table name (bare or schema-qualified) against a flat table list.
--- Prefers the `public` schema when a bare name is ambiguous.
---@param tables { schema: string|nil, name: string, materialization: string }[]
---@param name string|nil
---@return { schema: string|nil, name: string, materialization: string }|nil
function M.resolve_table(tables, name)
  if not name or name == '' then
    return nil
  end

  local target = name:lower()
  local matches = {}
  for _, table in ipairs(tables or {}) do
    local full = table.schema and (table.schema .. '.' .. table.name):lower() or nil
    if full == target or table.name:lower() == target then
      matches[#matches + 1] = table
    end
  end

  if #matches == 0 then
    return nil
  end
  for _, table in ipairs(matches) do
    if (table.schema or ''):lower() == 'public' then
      return table
    end
  end
  return matches[1]
end

--- True when the buffer is a dbee editor note buffer (filetype sql + notes dir).
---@param bufnr integer|nil
---@return boolean
local function is_dbee_editor(bufnr)
  bufnr = bufnr or 0
  if vim.bo[bufnr].filetype ~= 'sql' then
    return false
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  local root = vim.fn.stdpath('state') .. '/dbee/notes'
  return name:find(root, 1, true) == 1
end
M.is_dbee_editor = is_dbee_editor

--- Collect table references from FROM/JOIN clauses.
---@param sql string|nil
---@return string[]
local function table_refs(sql)
  local refs, seen = {}, {}
  local up = (sql or ''):upper()
  local function add(name)
    if name and not seen[name] then
      seen[name] = true
      refs[#refs + 1] = name
    end
  end
  for name in up:gmatch('FROM%s+([%w_%.]+)') do
    add(name)
  end
  for name in up:gmatch('JOIN%s+([%w_%.]+)') do
    add(name)
  end
  return refs
end

--- Cached structure lookup. dbee's API is synchronous, so cache aggressively.
---@param conn_id string
---@param core table
---@return { schema: string|nil, name: string, materialization: string }[]
local function get_structure(conn_id, core)
  local cached = structure_cache[conn_id]
  if cached and os.time() - cached.at < STRUCTURE_TTL then
    return cached.tables
  end
  local ok, structure = pcall(core.connection_get_structure, conn_id)
  local tables = ok and M.flatten_structure(structure) or {}
  structure_cache[conn_id] = { at = os.time(), tables = tables }
  return tables
end

--- Cached column lookup for one table.
---@param conn_id string
---@param table { schema: string|nil, name: string, materialization: string }
---@param core table
---@return { name: string, type: string|nil }[]
local function get_columns(conn_id, table, core)
  local key = (table.schema or '') .. '.' .. table.name .. '.' .. (table.materialization or 'table')
  local by_conn = column_cache[conn_id]
  if not by_conn then
    by_conn = {}
    column_cache[conn_id] = by_conn
  end
  local cached = by_conn[key]
  if cached and os.time() - cached.at < COLUMN_TTL then
    return cached.cols
  end

  local ok, columns = pcall(core.connection_get_columns, conn_id, {
    table = table.name,
    schema = table.schema,
    materialization = table.materialization,
  })
  columns = ok and columns or {}
  by_conn[key] = { at = os.time(), cols = columns }
  return columns
end

--- Register core event listeners once so caches invalidate on connection/db change.
---@param core table
local function ensure_events(core)
  if events_registered then
    return
  end
  events_registered = true
  local function clear()
    structure_cache = {}
    column_cache = {}
  end
  pcall(core.register_event_listener, 'current_connection_changed', clear)
  pcall(core.register_event_listener, 'database_selected', clear)
end

--- Build blink completion items for a parsed context.
---@param ctx { type: 'table'|'column'|'dotted', word: string, qualifier?: string }|nil
---@param before string
---@param conn_id string
---@param core table
---@return table[]
function M.items_for_context(ctx, before, conn_id, core)
  local statement = (before or ''):match('([^;]*)$') or (before or '')
  local word = ctx and ctx.word or ((before or ''):match('([%w_]*)$') or '')
  word = word:lower()

  local tables = get_structure(conn_id, core)
  local items, seen = {}, {}
  local function add(label, kind, detail)
    if not label or label == '' then
      return
    end
    if word ~= '' and label:lower():sub(1, #word) ~= word then
      return
    end
    if seen[label] then
      return
    end
    seen[label] = true
    items[#items + 1] = {
      label = label,
      insertText = label,
      kind = kind,
      detail = detail,
    }
  end
  local function add_keywords()
    local up = word:upper()
    if up == '' then
      return
    end
    for _, keyword in ipairs(SQL_KEYWORDS) do
      if keyword:sub(1, #up) == up then
        add(keyword, KIND_KEYWORD, '[keyword]')
      end
    end
  end

  if not ctx then
    add_keywords()
    return items
  end

  if ctx.type == 'table' then
    for _, table in ipairs(tables) do
      add(table.name, KIND_MODULE, '[table]')
      if table.schema then
        add(table.schema .. '.' .. table.name, KIND_MODULE, '[table]')
      end
    end
    add_keywords()
  elseif ctx.type == 'column' then
    local aliases = M.extract_aliases(statement)
    local fetched = 0
    for _, ref in ipairs(table_refs(statement)) do
      local table = M.resolve_table(tables, aliases[ref:lower()] or ref)
      if table then
        fetched = fetched + 1
        if fetched > MAX_COLUMN_TABLES then
          break
        end
        for _, column in ipairs(get_columns(conn_id, table, core)) do
          add(column.name, KIND_FIELD, '[' .. (column.type or '?') .. ']')
        end
      end
    end
    add_keywords()
  elseif ctx.type == 'dotted' then
    local qualifier = (ctx.qualifier or ''):lower()
    local aliases = M.extract_aliases(statement)
    local table = M.resolve_table(tables, aliases[qualifier] or qualifier)
    if table then
      for _, column in ipairs(get_columns(conn_id, table, core)) do
        add(column.name, KIND_FIELD, '[' .. (column.type or '?') .. ']')
      end
    else
      local is_schema = false
      for _, candidate in ipairs(tables) do
        if (candidate.schema or ''):lower() == qualifier then
          is_schema = true
          break
        end
      end
      if is_schema then
        for _, candidate in ipairs(tables) do
          if (candidate.schema or ''):lower() == qualifier then
            add(candidate.name, KIND_MODULE, '[table]')
          end
        end
      end
    end
  end

  return items
end

--- Best-effort schema pre-fetch for the current connection.
function M.warm()
  local core = dbee_core()
  if not core then
    return
  end
  local ok, conn = pcall(core.get_current_connection)
  if ok and conn and conn.id then
    get_structure(conn.id, core)
  end
end

--- Text from the start of the buffer to the cursor.
---@param bufnr integer
---@return string
function M.before_cursor(bufnr)
  local position = vim.api.nvim_win_get_cursor(0)
  local row, col = position[1], position[2]
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, row - 1, false)
  local current = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)[1] or ''
  lines[#lines + 1] = current:sub(1, col)
  return table.concat(lines, '\n')
end

-- ── blink.cmp source ──────────────────────────────────────────────────────────

local Source = {}
Source.__index = Source

function Source.new()
  return setmetatable({}, Source)
end

function Source:enabled()
  if package.loaded['dbee'] == nil then
    return false
  end
  if not is_dbee_editor(vim.api.nvim_get_current_buf()) then
    return false
  end
  local core = dbee_core()
  if not core then
    return false
  end
  local ok, loaded = pcall(core.is_loaded)
  return ok and loaded == true
end

function Source:get_trigger_characters()
  return { '.' }
end

function Source:get_completions(ctx, callback)
  local bufnr = (ctx and ctx.bufnr) or vim.api.nvim_get_current_buf()
  if not is_dbee_editor(bufnr) then
    callback({ items = {}, is_incomplete_backward = false })
    return
  end

  local core = dbee_core()
  if not core then
    callback({ items = {}, is_incomplete_backward = false })
    return
  end

  local ok, conn = pcall(core.get_current_connection)
  if not ok or not conn or not conn.id then
    callback({ items = {}, is_incomplete_backward = false })
    return
  end

  ensure_events(core)
  local before = M.before_cursor(bufnr)
  local context = M.parse_context(before)
  local ok_items, items = pcall(M.items_for_context, context, before, conn.id, core)
  callback({
    items = ok_items and items or {},
    is_incomplete_backward = true,
  })
end

--- Create the blink.cmp source (used by the provider registration).
---@return table
function M.new()
  return Source.new()
end

return M
