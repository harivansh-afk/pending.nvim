---@class pending.GcalConfig
---@field calendar? string
---@field credentials_path? string

---@class pending.Config
---@field data_path string
---@field default_view 'category'|'priority'
---@field default_category string
---@field date_format string
---@field date_syntax string
---@field category_order? string[]
---@field drawer_height? integer
---@field gcal? pending.GcalConfig

---@class pending.config
local M = {}

---@type pending.Config
local defaults = {
  data_path = vim.fn.stdpath('data') .. '/pending/tasks.json',
  default_view = 'category',
  default_category = 'Todo',
  date_format = '%b %d',
  date_syntax = 'due',
  category_order = {},
}

---@type pending.Config?
local _resolved = nil

---@return pending.Config
function M.get()
  if _resolved then
    return _resolved
  end
  local user = vim.g.pending or {}
  _resolved = vim.tbl_deep_extend('force', defaults, user)
  return _resolved
end

function M.reset()
  _resolved = nil
end

return M
