local config = require('pending.config')

---@alias pending.TaskStatus 'pending'|'done'|'deleted'|'wip'|'blocked'|'cancelled'
---@alias pending.RecurMode 'scheduled'|'completion'

---@class pending.TaskExtra
---@field _forge_ref? pending.ForgeRef
---@field _forge_cache? pending.ForgeCache
---@field _gtasks_task_id? string
---@field _gtasks_list_id? string
---@field _gcal_event_id? string
---@field _gcal_calendar_id? string
---@field [string] any

---@class pending.TaskSource
---@field path string
---@field relpath string
---@field line integer
---@field heading? string

---@class pending.Task
---@field id string|integer
---@field description string
---@field status pending.TaskStatus
---@field category? string
---@field priority integer
---@field due? string
---@field recur? string
---@field recur_mode? pending.RecurMode
---@field entry string
---@field modified string
---@field end? string
---@field notes? string
---@field order integer
---@field source? pending.TaskSource
---@field _extra? pending.TaskExtra

---@class pending.Data
---@field version integer
---@field next_id integer
---@field tasks pending.Task[]
---@field undo pending.Task[][]
---@field folded_categories string[]

---@class pending.TaskFields
---@field id? string|integer
---@field description string
---@field status? pending.TaskStatus
---@field category? string
---@field priority? integer
---@field due? string
---@field recur? string
---@field recur_mode? pending.RecurMode
---@field notes? string
---@field order? integer
---@field _extra? pending.TaskExtra

---@class pending.Store
---@field path string
---@field kind 'json'|'markdown'
---@field load fun(self: pending.Store): pending.Data
---@field save fun(self: pending.Store)
---@field data fun(self: pending.Store): pending.Data
---@field tasks fun(self: pending.Store): pending.Task[]
---@field active_tasks fun(self: pending.Store): pending.Task[]
---@field get fun(self: pending.Store, id: string|integer): pending.Task?
---@field add fun(self: pending.Store, fields: pending.TaskFields): pending.Task
---@field update fun(self: pending.Store, id: string|integer, fields: table<string, any>): pending.Task?
---@field delete fun(self: pending.Store, id: string|integer): pending.Task?
---@field find_index fun(self: pending.Store, id: string|integer): integer?
---@field replace_tasks fun(self: pending.Store, tasks: pending.Task[])
---@field snapshot fun(self: pending.Store): pending.Task[]
---@field undo_stack fun(self: pending.Store): pending.Task[][]
---@field set_undo_stack fun(self: pending.Store, stack: pending.Task[][])
---@field set_next_id fun(self: pending.Store, id: integer)
---@field get_folded_categories fun(self: pending.Store): string[]
---@field set_folded_categories fun(self: pending.Store, cats: string[])
---@field unload fun(self: pending.Store)

---@class pending.store
local M = {}

---@return string
function M.resolve_path()
  local cfg = config.get()
  if cfg.store and cfg.store.root then
    return cfg.store.root
  end
  return cfg.data_path
end

---@param path? string
---@return 'json'|'markdown'
local function resolve_kind(path)
  local cfg = config.get()
  if cfg.store and cfg.store.backend then
    return cfg.store.backend
  end
  path = path or M.resolve_path()
  if path:sub(-5) == '.json' then
    return 'json'
  end
  return 'markdown'
end

---@param path string
---@param opts? { backend?: 'json'|'markdown' }
---@return pending.Store
function M.new(path, opts)
  local kind = (opts and opts.backend) or resolve_kind(path)
  if kind == 'markdown' then
    return require('pending.store.markdown').new(path)
  end
  return require('pending.store.json').new(path)
end

return M
