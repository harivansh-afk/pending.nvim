local config = require('pending.config')
local markdown = require('pending.markdown')

---@class pending.store.markdown
local M = {}

local SUPPORTED_VERSION = 1

---@class pending.MarkdownStore
---@field path string
---@field root string
---@field kind 'markdown'
---@field _data pending.Data?
local Store = {}
Store.__index = Store

---@return string
local function timestamp()
  return os.date('!%Y-%m-%dT%H:%M:%SZ') --[[@as string]]
end

---@param path string
local function mkdir(path)
  if vim.fn.isdirectory(path) == 0 then
    vim.fn.mkdir(path, 'p')
  end
end

---@param path string
---@return string
local function read_file(path)
  local f = io.open(path, 'r')
  if not f then
    return ''
  end
  local content = f:read('*a')
  f:close()
  return content
end

---@param path string
---@param content string
local function write_file(path, content)
  mkdir(vim.fn.fnamemodify(path, ':h'))
  local tmp = path .. '.tmp'
  local f = io.open(tmp, 'w')
  if not f then
    error('pending.nvim: cannot write to ' .. tmp)
  end
  f:write(content)
  f:close()
  local ok, err = os.rename(tmp, path)
  if not ok then
    os.remove(tmp)
    error('pending.nvim: cannot rename ' .. tmp .. ' to ' .. path .. ': ' .. tostring(err))
  end
end

---@param root string
---@param path string
---@return string
local function relpath(root, path)
  root = vim.fs.normalize(root)
  path = vim.fs.normalize(path)
  if path:sub(1, #root + 1) == root .. '/' then
    return path:sub(#root + 2)
  end
  return path
end

---@param category? string
---@return string
local function category_dir(category)
  local cat = category or config.get().default_category or 'inbox'
  cat = cat:gsub('^%s+', ''):gsub('%s+$', '')
  if cat == '' or cat == 'Todo' then
    cat = 'inbox'
  end
  cat = cat:gsub('[\\/]+', '-'):gsub('^%.+', ''):gsub('%s+', '-')
  if cat == '' then
    cat = 'inbox'
  end
  return cat
end

---@return string
local function make_id()
  local raw = ('%08x%08x'):format(os.time(), math.random(0, 0xffffffff))
  return 'tsk_' .. raw
end

---@param task pending.Task
---@return table<string, any>
local function task_fields(task)
  return {
    id = task.id,
    title = task.description,
    status = task.status or 'pending',
    category = task.category,
    priority = task.priority or 0,
    due = task.due,
    recur = task.recur,
    recur_mode = task.recur_mode,
    created = task.entry,
    modified = task.modified,
    completed = task['end'],
    order = task.order,
  }
end

---@param root string
---@param path string
---@param order integer
---@return pending.Task?
local function load_task_file(root, path, order)
  local fm, body, err = markdown.parse(read_file(path))
  if err or not fm or not fm.id then
    return nil
  end
  local category = fm.category
  if not category or category == '' then
    local rel = relpath(root .. '/tasks', path)
    category = rel:match('^([^/]+)/') or config.get().default_category
  end
  return {
    id = fm.id,
    description = fm.title or '',
    status = fm.status or 'pending',
    category = category,
    priority = tonumber(fm.priority) or 0,
    due = fm.due,
    recur = fm.recur,
    recur_mode = fm.recur_mode,
    entry = fm.created or timestamp(),
    modified = fm.modified or timestamp(),
    ['end'] = fm.completed,
    notes = body ~= '' and body or nil,
    order = tonumber(fm.order) or order,
    source = {
      path = path,
      relpath = relpath(root, path),
      line = 1,
    },
  }
end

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

---@return pending.Data
function Store:load()
  mkdir(self.root .. '/tasks/inbox')
  mkdir(self.root .. '/archive')
  mkdir(self.root .. '/.pending')
  local data = empty_data()
  local index_path = self.root .. '/.pending/index.json'
  local index = vim.json.decode(read_file(index_path) ~= '' and read_file(index_path) or '{}')
  data.folded_categories = index.folded_categories or {}
  local files = vim.fn.globpath(self.root .. '/tasks', '**/*.md', false, true)
  table.sort(files)
  for _, path in ipairs(files) do
    local task = load_task_file(self.root, path, #data.tasks + 1)
    if task then
      table.insert(data.tasks, task)
    end
  end
  self._data = data
  return data
end

---@param task pending.Task
---@return string
local function task_path(self, task)
  if task.source and task.source.path then
    return task.source.path
  end
  return self.root .. '/tasks/' .. category_dir(task.category) .. '/' .. tostring(task.id) .. '.md'
end

---@return nil
function Store:save()
  if not self._data then
    return
  end
  mkdir(self.root .. '/tasks/inbox')
  mkdir(self.root .. '/archive')
  mkdir(self.root .. '/.pending')
  local active = {}
  for _, task in ipairs(self._data.tasks) do
    local path = task_path(self, task)
    if task.status == 'deleted' then
      os.remove(path)
    else
      write_file(path, markdown.serialize(task_fields(task), task.notes))
      task.source = {
        path = path,
        relpath = relpath(self.root, path),
        line = 1,
      }
      active[path] = true
    end
  end
  write_file(
    self.root .. '/.pending/index.json',
    vim.json.encode({
      version = SUPPORTED_VERSION,
      folded_categories = self._data.folded_categories,
    })
  )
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
    id = fields.id or make_id(),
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
  local old_path = task.source and task.source.path or nil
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
  elseif fields.status then
    task['end'] = nil
  end
  local new_path = task_path(self, task)
  if old_path and old_path ~= new_path then
    os.remove(old_path)
    task.source = nil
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
    table.insert(result, vim.deepcopy(task) --[[@as pending.Task]])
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

---@param _id integer
---@return nil
function Store:set_next_id(_id) end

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

---@param root string
---@return pending.Store
function M.new(root)
  root = vim.fs.normalize((vim.fn.fnamemodify(root, ':p'):gsub('/$', '')))
  return setmetatable({ path = root, root = root, kind = 'markdown', _data = nil }, Store) --[[@as pending.Store]]
end

return M
