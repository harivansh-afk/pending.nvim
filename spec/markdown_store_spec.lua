require('spec.helpers')

local config = require('pending.config')
local store = require('pending.store')

describe('markdown store', function()
  local tmpdir
  local s

  before_each(function()
    tmpdir = vim.fn.tempname()
    vim.fn.mkdir(tmpdir, 'p')
    vim.g.pending = { store = { backend = 'markdown', root = tmpdir } }
    config.reset()
    s = store.new(tmpdir)
    s:load()
  end)

  after_each(function()
    vim.fn.delete(tmpdir, 'rf')
    vim.g.pending = nil
    config.reset()
  end)

  it('creates a task file from a new task', function()
    local task = s:add({ description = 'Write file task', category = 'Work', priority = 1 })
    s:save()
    assert.is_string(task.id)
    assert.are.equal(1, #vim.fn.globpath(tmpdir .. '/tasks/Work', '*.md', false, true))
    s:load()
    local loaded = s:get(task.id)
    assert.are.equal('Write file task', loaded.description)
    assert.are.equal('Work', loaded.category)
    assert.is_not_nil(loaded.source)
  end)

  it('routes default category tasks to inbox', function()
    local task = s:add({ description = 'Inbox task', category = 'Todo' })
    s:save()
    assert.are.equal(1, #vim.fn.globpath(tmpdir .. '/tasks/inbox', '*.md', false, true))
    assert.truthy(s:get(task.id).source.relpath:match('^tasks/inbox/'))
  end)

  it('persists direct Markdown file edits after reload', function()
    local task = s:add({ description = 'Old title', category = 'Work' })
    s:save()
    local path = s:get(task.id).source.path
    local content = assert(io.open(path, 'r')):read('*a')
    content = content:gsub('title: Old title', 'title: New title')
    local f = assert(io.open(path, 'w'))
    f:write(content)
    f:close()
    s:load()
    assert.are.equal('New title', s:get(task.id).description)
  end)
end)
