rockspec_format = '3.0'
package = 'pending.nvim'
version = 'scm-1'

source = {
  url = 'git+https://github.com/barrettruth/pending.nvim.git',
}

description = {
  summary = 'Oil-like task management for Neovim',
  homepage = 'https://github.com/barrettruth/pending.nvim',
  license = 'MIT',
}

dependencies = {
  'lua >= 5.1',
}

test_dependencies = {
  'nlua',
  'busted >= 2.1.1',
}

test = {
  type = 'busted',
}

build = {
  type = 'builtin',
}
