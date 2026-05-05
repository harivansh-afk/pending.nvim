require('spec.helpers')

local markdown = require('pending.markdown')

describe('markdown', function()
  it('round-trips task frontmatter and body', function()
    local text = markdown.serialize({
      id = 'tsk_abc',
      title = 'Refactor pending.nvim',
      status = 'wip',
      category = 'pending.nvim',
      priority = 2,
      due = '2026-05-08',
      created = '2026-05-05T12:00:00Z',
      modified = '2026-05-05T12:30:00Z',
    }, 'Need details.\n\n## Notes')

    local fm, body, err = markdown.parse(text)
    assert.is_nil(err)
    assert.are.equal('tsk_abc', fm.id)
    assert.are.equal('Refactor pending.nvim', fm.title)
    assert.are.equal('wip', fm.status)
    assert.are.equal('pending.nvim', fm.category)
    assert.are.equal('2', fm.priority)
    assert.are.equal('Need details.\n\n## Notes', body)
  end)
end)
