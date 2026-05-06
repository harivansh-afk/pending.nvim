# pending.nvim

**Edit tasks like text.**

Oil-like task management for todos in Neovim, inspired by
[oil.nvim](https://github.com/stevearc/oil.nvim) and
[vim-fugitive](https://github.com/tpope/vim-fugitive)

https://github.com/user-attachments/assets/f3898ecb-ec95-43fe-a71f-9c9f49628ba9

## Features

- Oil-style buffer editing: standard Vim motions for all task operations
- Inline metadata: `due:`, `cat:`, `rec:` tokens parsed on `:w`
- Rich date input: relative (`+3d`, `tomorrow`), weekdays, ordinals, custom formats, time suffixes
- Recurring tasks with automatic next-date spawning on completion
- Category and queue views with foldable sections
- Multi-level undo (up to 20 saves, persisted across sessions)
- Text objects (`at`/`it`/`aC`/`iC`) and motions (`]]`/`[[`/`]t`/`[t`)
- Omnifunc completion for `due:`, `cat:`, and `rec:` tokens
- Filters: `cat:X`, `overdue`, `today`, `priority`, `wip`, `blocked`
- Optional Markdown task store: one `.md` file per task, with Git sync
- Google Calendar one-way push via OAuth PKCE
- Google Tasks bidirectional sync via OAuth PKCE
- S3 whole-store sync via AWS CLI with cross-device merge
- Auto-authentication: sync actions trigger auth flows automatically
- Forge links: reference GitHub/GitLab/Codeberg issues and PRs inline

## Requirements

- Neovim 0.10+
- (Optionally) `curl` for Google Calendar and Google Tasks sync
- (Optionally) `aws` CLI for S3 sync

## Installation

Install with your package manager of choice or via
[luarocks](https://luarocks.org/modules/barrettruth/pending.nvim):

```
luarocks install pending.nvim
```

## Documentation

```vim
:help pending.nvim
```

## Markdown task store

The default store is still the JSON file at `data_path`. To use Markdown
files as the source of truth:

```lua
vim.g.pending = {
  store = {
    backend = 'markdown',
    root = '~/Documents/GitHub/pending-tasks',
  },
}
```

Initialize the task repo, optionally with a remote:

```vim
:Pending init ~/Documents/GitHub/pending-tasks git@git.harivan.sh:harivansh-afk/pending-tasks.git
```

Tasks are stored as one Markdown file each under `tasks/<category>/`. From
`:Pending`, use the normal agenda buffer; `ge` opens the backing task file
for notes and details. Writes auto-commit and push to the configured Git
remote by default; set `store.git_autosync = false` to disable that. Git
helpers are available as `:Pending git status`, `:Pending git commit`,
`:Pending git pull`, `:Pending git push`, and `:Pending git sync`.

## Acknowledgements

- [dooing](https://github.com/atiladefreitas/dooing)
- [todo-comments.nvim](https://github.com/folke/todo-comments.nvim)
- [todotxt.nvim](https://github.com/arnarg/todotxt.nvim)
