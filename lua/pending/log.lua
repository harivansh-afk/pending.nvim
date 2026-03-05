---@class pending.log
local M = {}

local PREFIX = '[pending.nvim]: '

---@param msg string
function M.info(msg)
  vim.notify(PREFIX .. msg)
end

---@param msg string
function M.warn(msg)
  vim.notify(PREFIX .. msg, vim.log.levels.WARN)
end

---@param msg string
function M.error(msg)
  vim.notify(PREFIX .. msg, vim.log.levels.ERROR)
end

---@param msg string
---@param override? boolean
function M.debug(msg, override)
  local cfg = require('pending.config').get()
  if cfg.debug or override then
    vim.notify(PREFIX .. msg, vim.log.levels.DEBUG)
  end
end

return M
