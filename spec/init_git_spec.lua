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
end)
