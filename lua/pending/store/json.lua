local config = require('pending.config')

---@class pending.store.json
local M = {}

local SUPPORTED_VERSION = 1

---@class pending.JsonStore
---@field path string
---@field kind 'json'
---@field _data pending.Data?
local Store = {}
Store.__index = Store

---@return pending.Data
local function empty_data()
  return {
    version = SUPPORTED_VERSION,
    next_id = 1,
    tasks = {},
    undo = {},
    folded_categories = {},
  }
end

---@param path string
local function ensure_dir(path)
  local dir = vim.fn.fnamemodify(path, ':h')
  if vim.fn.isdirectory(dir) == 0 then
    vim.fn.mkdir(dir, 'p')
  end
end

---@return string
local function timestamp()
  return os.date('!%Y-%m-%dT%H:%M:%SZ') --[[@as string]]
end

---@type table<string, true>
local known_fields = {
  id = true,
  description = true,
  status = true,
  category = true,
  priority = true,
  due = true,
  recur = true,
  recur_mode = true,
  entry = true,
  modified = true,
  ['end'] = true,
  notes = true,
  order = true,
  source = true,
}

---@param task pending.Task
---@return table
local function task_to_table(task)
  local t = {
    id = task.id,
    description = task.description,
    status = task.status,
    entry = task.entry,
    modified = task.modified,
  }
  if task.category then
    t.category = task.category
  end
  if task.priority and task.priority ~= 0 then
    t.priority = task.priority
  end
  if task.due then
    t.due = task.due
  end
  if task.recur then
    t.recur = task.recur
  end
  if task.recur_mode then
    t.recur_mode = task.recur_mode
  end
  if task['end'] then
    t['end'] = task['end']
  end
  if task.notes then
    t.notes = task.notes
  end
  if task.order and task.order ~= 0 then
    t.order = task.order
  end
  if task._extra then
    for k, v in pairs(task._extra) do
      t[k] = v
    end
  end
  return t
end

---@param t table
---@return pending.Task
local function table_to_task(t)
  local task = {
    id = t.id,
    description = t.description,
    status = t.status or 'pending',
    category = t.category,
    priority = t.priority or 0,
    due = t.due,
    recur = t.recur,
    recur_mode = t.recur_mode,
    entry = t.entry,
    modified = t.modified,
    ['end'] = t['end'],
    notes = t.notes,
    order = t.order or 0,
    source = t.source,
    _extra = {},
  }
  for k, v in pairs(t) do
    if not known_fields[k] then
      task._extra[k] = v
    end
  end
  if next(task._extra) == nil then
    task._extra = nil
  end
  return task
end

---@return pending.Data
function Store:load()
  local f = io.open(self.path, 'r')
  if not f then
    self._data = empty_data()
    return self._data
  end
  local content = f:read('*a')
  f:close()
  if content == '' then
    self._data = empty_data()
    return self._data
  end
  local ok, decoded = pcall(vim.json.decode, content)
  if not ok then
    error('pending.nvim: failed to parse ' .. self.path .. ': ' .. tostring(decoded))
  end
  if decoded.version and decoded.version > SUPPORTED_VERSION then
    error(
      'pending.nvim: data file version '
        .. decoded.version
        .. ' is newer than supported version '
        .. SUPPORTED_VERSION
    )
  end
  self._data = {
    version = decoded.version or SUPPORTED_VERSION,
    next_id = decoded.next_id or 1,
    tasks = {},
    undo = {},
    folded_categories = decoded.folded_categories or {},
  }
  for _, t in ipairs(decoded.tasks or {}) do
    table.insert(self._data.tasks, table_to_task(t))
  end
  for _, snapshot in ipairs(decoded.undo or {}) do
    if type(snapshot) == 'table' then
      local tasks = {}
      for _, raw in ipairs(snapshot) do
        table.insert(tasks, table_to_task(raw))
      end
      table.insert(self._data.undo, tasks)
    end
  end
  return self._data
end

---@return nil
function Store:save()
  if not self._data then
    return
  end
  ensure_dir(self.path)
  local out = {
    version = self._data.version,
    next_id = self._data.next_id,
    tasks = {},
    undo = {},
    folded_categories = self._data.folded_categories,
  }
  for _, task in ipairs(self._data.tasks) do
    table.insert(out.tasks, task_to_table(task))
  end
  for _, snapshot in ipairs(self._data.undo) do
    local serialized = {}
    for _, task in ipairs(snapshot) do
      table.insert(serialized, task_to_table(task))
    end
    table.insert(out.undo, serialized)
  end
  local tmp = self.path .. '.tmp'
  local f = io.open(tmp, 'w')
  if not f then
    error('pending.nvim: cannot write to ' .. tmp)
  end
  f:write(vim.json.encode(out))
  f:close()
  local ok, rename_err = os.rename(tmp, self.path)
  if not ok then
    os.remove(tmp)
    error(
      'pending.nvim: cannot rename ' .. tmp .. ' to ' .. self.path .. ': ' .. tostring(rename_err)
    )
  end
end

---@return pending.Data
function Store:data()
  if not self._data then
    self:load()
  end
  return self._data --[[@as pending.Data]]
end

---@return pending.Task[]
function Store:tasks()
  return self:data().tasks
end

---@return pending.Task[]
function Store:active_tasks()
  local result = {}
  for _, task in ipairs(self:tasks()) do
    if task.status ~= 'deleted' then
      table.insert(result, task)
    end
  end
  return result
end

---@param id string|integer
---@return pending.Task?
function Store:get(id)
  for _, task in ipairs(self:tasks()) do
    if tostring(task.id) == tostring(id) then
      return task
    end
  end
  return nil
end

---@param fields pending.TaskFields
---@return pending.Task
function Store:add(fields)
  local data = self:data()
  local now = timestamp()
  local task = {
    id = data.next_id,
    description = fields.description,
    status = fields.status or 'pending',
    category = fields.category or config.get().default_category,
    priority = fields.priority or 0,
    due = fields.due,
    recur = fields.recur,
    recur_mode = fields.recur_mode,
    entry = now,
    modified = now,
    ['end'] = nil,
    notes = fields.notes,
    order = fields.order or 0,
    _extra = fields._extra,
  }
  data.next_id = data.next_id + 1
  table.insert(data.tasks, task)
  return task
end

---@param id string|integer
---@param fields table<string, any>
---@return pending.Task?
function Store:update(id, fields)
  local task = self:get(id)
  if not task then
    return nil
  end
  local now = timestamp()
  for k, v in pairs(fields) do
    if k ~= 'id' and k ~= 'entry' then
      if v == vim.NIL then
        task[k] = nil
      else
        task[k] = v
      end
    end
  end
  task.modified = now
  if fields.status == 'done' or fields.status == 'deleted' or fields.status == 'cancelled' then
    task['end'] = task['end'] or now
  end
  return task
end

---@param id string|integer
---@return pending.Task?
function Store:delete(id)
  return self:update(id, { status = 'deleted', ['end'] = timestamp() })
end

---@param id string|integer
---@return integer?
function Store:find_index(id)
  for i, task in ipairs(self:tasks()) do
    if tostring(task.id) == tostring(id) then
      return i
    end
  end
  return nil
end

---@param tasks pending.Task[]
---@return nil
function Store:replace_tasks(tasks)
  self:data().tasks = tasks
end

---@return pending.Task[]
function Store:snapshot()
  local result = {}
  for _, task in ipairs(self:active_tasks()) do
    local copy = vim.deepcopy(task)
    table.insert(result, copy --[[@as pending.Task]])
  end
  return result
end

---@return pending.Task[][]
function Store:undo_stack()
  return self:data().undo
end

---@param stack pending.Task[][]
---@return nil
function Store:set_undo_stack(stack)
  self:data().undo = stack
end

---@param id integer
---@return nil
function Store:set_next_id(id)
  self:data().next_id = id
end

---@return string[]
function Store:get_folded_categories()
  return self:data().folded_categories
end

---@param cats string[]
---@return nil
function Store:set_folded_categories(cats)
  self:data().folded_categories = cats
end

---@return nil
function Store:unload()
  self._data = nil
end

---@param path string
---@return pending.Store
function M.new(path)
  return setmetatable({ path = path, kind = 'json', _data = nil }, Store) --[[@as pending.Store]]
end

return M
