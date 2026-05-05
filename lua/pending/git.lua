local log = require('pending.log')
local store = require('pending.store')

---@class pending.git
local M = {}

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

return M
