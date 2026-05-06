require('spec.helpers')

local config = require('pending.config')

describe('init and git commands', function()
  local tmpdir

  before_each(function()
    tmpdir = vim.fn.tempname()
    vim.g.pending = { store = { backend = 'markdown', root = tmpdir } }
    config.reset()
  end)

  after_each(function()
    vim.fn.delete(tmpdir, 'rf')
    vim.g.pending = nil
    config.reset()
    package.loaded['pending'] = nil
  end)

  it('initializes the markdown task repo layout', function()
    local ok = require('pending.init_repo').init(tmpdir)
    assert.is_true(ok)
    assert.are.equal(1, vim.fn.isdirectory(tmpdir .. '/tasks/inbox'))
    assert.are.equal(1, vim.fn.isdirectory(tmpdir .. '/archive'))
    assert.are.equal(1, vim.fn.isdirectory(tmpdir .. '/.pending'))
    assert.are.equal(1, vim.fn.isdirectory(tmpdir .. '/.git'))
    assert.are.equal(1, vim.fn.filereadable(tmpdir .. '/.pending/index.json'))
  end)

  it('dispatches git status without raising in markdown mode', function()
    assert.is_true(require('pending.init_repo').init(tmpdir))
    require('pending.git').status()
  end)

  it('commits and pushes markdown task writes during git autosync', function()
    local remote = vim.fn.tempname()
    vim.fn.mkdir(remote, 'p')
    assert.are.equal(0, vim.system({ 'git', 'init', '--bare' }, { cwd = remote }):wait().code)

    assert.is_true(require('pending.init_repo').init(tmpdir, remote))
    assert.are.equal(
      0,
      vim
        .system({ 'git', 'config', 'user.email', 'pending@example.invalid' }, { cwd = tmpdir })
        :wait().code
    )
    assert.are.equal(
      0,
      vim.system({ 'git', 'config', 'user.name', 'pending.nvim' }, { cwd = tmpdir }):wait().code
    )

    local s = require('pending').store()
    s:load()
    s:add({ description = 'autosynced task' })
    s:save()

    assert.is_true(require('pending.git')._sync_once())

    local log = vim
      .system({ 'git', 'log', '--oneline', '--all' }, { cwd = remote, text = true })
      :wait()
    assert.are.equal(0, log.code)
    assert.truthy((log.stdout or ''):find('update pending tasks', 1, true))

    vim.fn.delete(remote, 'rf')
  end)

  it('returns from markdown task files so ge keeps working across repeated opens', function()
    assert.is_true(require('pending.init_repo').init(tmpdir))
    vim.g.pending.store.git_autosync = false

    local pending = require('pending')
    local s = pending.store()
    s:load()
    for i = 1, 3 do
      s:add({ description = 'task ' .. i })
    end
    s:save()

    pending.open()
    local pending_bufnr = vim.api.nvim_get_current_buf()

    for i = 1, 7 do
      vim.api.nvim_win_set_cursor(0, { 2 + ((i - 1) % 3), 0 })
      vim.api.nvim_feedkeys('ge', 'xt', false)
      assert.not_equal(pending_bufnr, vim.api.nvim_get_current_buf())
      assert.truthy(vim.api.nvim_buf_get_name(0):match('/tasks/.+%.md$'))

      vim.api.nvim_feedkeys('q', 'xt', false)
      assert.are.equal(pending_bufnr, vim.api.nvim_get_current_buf())
      assert.are.equal('pending://category', vim.api.nvim_buf_get_name(0))
    end
  end)
end)

describe('detail buffer navigation', function()
  local tmpfile

  before_each(function()
    tmpfile = vim.fn.tempname()
    vim.g.pending = { data_path = tmpfile, store = { backend = 'json', git_autosync = false } }
    config.reset()
  end)

  after_each(function()
    vim.fn.delete(tmpfile)
    vim.g.pending = nil
    config.reset()
    package.loaded['pending'] = nil
  end)

  it('returns from JSON detail buffers so ge keeps working across repeated opens', function()
    local pending = require('pending')
    local s = pending.store()
    s:load()
    for i = 1, 3 do
      s:add({ description = 'task ' .. i })
    end
    s:save()

    pending.open()
    local pending_bufnr = vim.api.nvim_get_current_buf()

    for i = 1, 7 do
      vim.api.nvim_win_set_cursor(0, { 2 + ((i - 1) % 3), 0 })
      vim.api.nvim_feedkeys('ge', 'xt', false)
      assert.not_equal(pending_bufnr, vim.api.nvim_get_current_buf())
      assert.truthy(vim.api.nvim_buf_get_name(0):match('^pending://task/'))

      vim.api.nvim_feedkeys('q', 'xt', false)
      assert.are.equal(pending_bufnr, vim.api.nvim_get_current_buf())
      assert.are.equal('pending://category', vim.api.nvim_buf_get_name(0))
    end
  end)
end)
