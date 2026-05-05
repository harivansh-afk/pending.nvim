local log = require('pending.log')

---@class pending.init_repo
local M = {}

local function run(argv, cwd)
  local result = vim.system(argv, { cwd = cwd, text = true }):wait()
  return result.code == 0, (result.stdout or '') .. (result.stderr or '')
end

---@param root? string
---@param remote? string
---@return boolean
function M.init(root, remote)
  root = root and root ~= '' and root or '~/Documents/GitHub/pending-tasks'
  root = vim.fs.normalize((vim.fn.fnamemodify(vim.fn.expand(root), ':p'):gsub('/$', '')))
  vim.fn.mkdir(root .. '/tasks/inbox', 'p')
  vim.fn.mkdir(root .. '/archive', 'p')
  vim.fn.mkdir(root .. '/.pending', 'p')
  local index = root .. '/.pending/index.json'
  if vim.fn.filereadable(index) == 0 then
    local f = io.open(index, 'w')
    if not f then
      log.error('init: cannot write ' .. index)
      return false
    end
    f:write(vim.json.encode({ version = 1, folded_categories = {} }))
    f:close()
  end
  if vim.fn.isdirectory(root .. '/.git') == 0 then
    local ok, out = run({ 'git', 'init' }, root)
    if not ok then
      log.error('init: git init failed: ' .. out)
      return false
    end
  end
  if remote and remote ~= '' then
    local ok = run({ 'git', 'remote', 'get-url', 'origin' }, root)
    if ok then
      run({ 'git', 'remote', 'set-url', 'origin', remote }, root)
    else
      local added, out = run({ 'git', 'remote', 'add', 'origin', remote }, root)
      if not added then
        log.error('init: git remote add failed: ' .. out)
        return false
      end
    end
  end
  run({ 'git', 'add', 'tasks', 'archive', '.pending/index.json' }, root)
  local dirty = vim.system({ 'git', 'diff', '--cached', '--quiet' }, { cwd = root }):wait().code
    ~= 0
  if dirty then
    local ok, out = run({ 'git', 'commit', '-m', 'init pending task store' }, root)
    if not ok then
      log.error('init: initial commit failed: ' .. out)
      return false
    end
  end
  log.info('initialized pending task store: ' .. root)
  return true
end

return M
