local log = require('pending.log')
local store = require('pending.store')
local util = require('pending.sync.util')

---@class pending.git
local M = {}

local autosync_running = false
local autosync_pending = false

local function root()
  local s = require('pending').store()
  if s.kind ~= 'markdown' then
    log.error('git commands require markdown store mode')
    return nil
  end
  return s.path
end

local function run(argv, cwd)
  local result = vim.system(argv, { cwd = cwd, text = true }):wait()
  local out = vim.trim((result.stdout or '') .. (result.stderr or ''))
  if out ~= '' then
    log.info(out)
  end
  return result.code == 0, out
end

---@alias pending.GitRunner fun(argv: string[], cwd: string): pending.SystemResult

local function run_blocking(argv, cwd)
  return vim.system(argv, { cwd = cwd, text = true }):wait()
end

local function run_async(argv, cwd)
  return util.system(argv, { cwd = cwd, text = true })
end

local function output(result)
  return vim.trim((result.stdout or '') .. (result.stderr or ''))
end

---@param message? string
---@param runner pending.GitRunner
---@return boolean
local function sync_once_with(message, runner)
  local r = root()
  if not r then
    return false
  end
  if runner({ 'git', 'rev-parse', '--is-inside-work-tree' }, r).code ~= 0 then
    return false
  end
  if runner({ 'git', 'remote', 'get-url', 'origin' }, r).code ~= 0 then
    return false
  end

  local result = runner({ 'git', 'add', 'tasks', 'archive', '.pending/index.json' }, r)
  if result.code ~= 0 then
    log.error('git autosync add failed: ' .. output(result))
    return false
  end

  local diff_result = runner({ 'git', 'diff', '--cached', '--quiet' }, r)
  local dirty = diff_result.code ~= 0
  if dirty then
    result = runner({ 'git', 'commit', '-m', message or 'update pending tasks' }, r)
    if result.code ~= 0 then
      log.error('git autosync commit failed: ' .. output(result))
      return false
    end
  end

  local upstream_result =
    runner({ 'git', 'rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}' }, r)
  local upstream = upstream_result.code == 0
  if upstream then
    result = runner({ 'git', 'pull', '--rebase' }, r)
    if result.code ~= 0 then
      log.error('git autosync pull failed: ' .. output(result))
      return false
    end
  end

  local push_cmd = upstream and { 'git', 'push' } or { 'git', 'push', '-u', 'origin', 'HEAD' }
  result = runner(push_cmd, r)
  if result.code ~= 0 then
    log.error('git autosync push failed: ' .. output(result))
    return false
  end
  return dirty
end

---@param message? string
---@return boolean
local function sync_once(message)
  return sync_once_with(message, run_blocking)
end

---@param message? string
---@return boolean
local function sync_once_async(message)
  return sync_once_with(message, run_async)
end

function M.status()
  local r = root()
  if r then
    run({ 'git', 'status', '--short', '--branch' }, r)
  end
end

function M.pull()
  local r = root()
  if r then
    run({ 'git', 'pull', '--rebase' }, r)
  end
end

---@param message? string
function M.commit(message)
  local r = root()
  if not r then
    return
  end
  run({ 'git', 'add', 'tasks', 'archive', '.pending/index.json' }, r)
  local dirty = vim.system({ 'git', 'diff', '--cached', '--quiet' }, { cwd = r }):wait().code ~= 0
  if not dirty then
    log.info('nothing to commit')
    return
  end
  run({ 'git', 'commit', '-m', message and message ~= '' and message or 'update pending tasks' }, r)
end

function M.push()
  local r = root()
  if r then
    run({ 'git', 'push' }, r)
  end
end

---@param message? string
function M.sync(message)
  local buffer = require('pending.buffer')
  local bufnr = buffer.bufnr()
  if bufnr and vim.bo[bufnr].modified then
    log.error('save pending:// before git sync')
    return
  end
  local r = root()
  if not r then
    return
  end
  local s = store.new(store.resolve_path())
  s:load()
  s:save()
  local ok = run({ 'git', 'pull', '--rebase' }, r)
  if not ok then
    local conflicts = vim
      .system({ 'git', 'diff', '--name-only', '--diff-filter=U' }, { cwd = r, text = true })
      :wait()
    local files = vim.trim(conflicts.stdout or '')
    if files ~= '' then
      log.error('git sync stopped on conflicts: ' .. files)
    end
    return
  end
  M.commit(message)
  M.push()
end

---@param message? string
function M.autosync(message)
  local cfg = require('pending.config').get()
  if cfg.store and cfg.store.git_autosync == false then
    return
  end

  local s = require('pending').store()
  if s.kind ~= 'markdown' then
    return
  end

  if autosync_running then
    autosync_pending = true
    return
  end

  autosync_running = true
  autosync_pending = false
  util.async(function()
    local ok, changed = pcall(sync_once_async, message)
    if not ok then
      log.error('git autosync failed: ' .. tostring(changed))
    elseif changed then
      log.info('git autosync complete')
    end
    autosync_running = false
    if autosync_pending then
      autosync_pending = false
      vim.defer_fn(function()
        M.autosync(message)
      end, 100)
    end
  end)
end

M._sync_once = sync_once
M._sync_once_async = sync_once_async

return M
