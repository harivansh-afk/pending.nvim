---@class pending.markdown
local M = {}

local function yaml_quote(value)
  if value == '' then
    return '""'
  end
  if value:find('[:#%[%]{},&*?|-]') or value:match('^%s') or value:match('%s$') then
    return vim.json.encode(value)
  end
  return value
end

local function yaml_unquote(value)
  if value == '' then
    return nil
  end
  if value == 'null' or value == '~' then
    return nil
  end
  if value:sub(1, 1) == '"' then
    local ok, decoded = pcall(vim.json.decode, value)
    if ok then
      return decoded
    end
  end
  return value
end

---@param content string
---@return table<string, any>? fm
---@return string body
---@return string? err
function M.parse(content)
  local lines = vim.split(content, '\n', { plain = true })
  if lines[1] ~= '---' then
    return nil, content, 'missing frontmatter'
  end
  local close = nil
  for i = 2, #lines do
    if lines[i] == '---' then
      close = i
      break
    end
  end
  if not close then
    return nil, content, 'unterminated frontmatter'
  end
  local fm = {}
  for i = 2, close - 1 do
    local line = lines[i]
    if line ~= '' then
      local key, value = line:match('^([%w_]+):%s*(.*)$')
      if not key then
        return nil, content, 'invalid frontmatter line: ' .. line
      end
      fm[key] = yaml_unquote(value)
    end
  end
  local body_lines = {}
  local body_start = close + 1
  if lines[body_start] == '' then
    body_start = body_start + 1
  end
  for i = body_start, #lines do
    table.insert(body_lines, lines[i])
  end
  local body = table.concat(body_lines, '\n'):gsub('\n$', '')
  return fm, body, nil
end

---@param fields table<string, any>
---@param body string?
---@return string
function M.serialize(fields, body)
  local order = {
    'id',
    'title',
    'status',
    'category',
    'priority',
    'due',
    'recur',
    'recur_mode',
    'created',
    'modified',
    'completed',
    'order',
  }
  local lines = { '---' }
  local emitted = {}
  for _, key in ipairs(order) do
    if fields[key] ~= nil and fields[key] ~= vim.NIL then
      table.insert(lines, key .. ': ' .. yaml_quote(tostring(fields[key])))
      emitted[key] = true
    else
      table.insert(lines, key .. ':')
      emitted[key] = true
    end
  end
  local extra = {}
  for key in pairs(fields) do
    if not emitted[key] then
      table.insert(extra, key)
    end
  end
  table.sort(extra)
  for _, key in ipairs(extra) do
    local value = fields[key]
    if value ~= nil and value ~= vim.NIL then
      table.insert(lines, key .. ': ' .. yaml_quote(tostring(value)))
    end
  end
  table.insert(lines, '---')
  table.insert(lines, '')
  if body and body ~= '' then
    for _, line in ipairs(vim.split(body, '\n', { plain = true })) do
      table.insert(lines, line)
    end
  end
  return table.concat(lines, '\n') .. '\n'
end

return M
