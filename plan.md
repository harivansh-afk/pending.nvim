# Markdown Task Store Refactor Plan

## Goal

Make Markdown files the source of truth for tasks while keeping the current
`pending://` buffer as the main agenda/editing surface.

## Target Layout

```text
pending-tasks/
  tasks/
    inbox/
      tsk_01HX6Q8E3N9X.md
    pending.nvim/
      tsk_01HX6QCF9R2A.md
    personal/
  archive/
    2026-05/
  .pending/
    index.json
```

Each task is one Markdown file. Category remains the current grouped view in
`pending://`, but on disk it maps naturally to folders under `tasks/`.

## Task File Format

```markdown
---
id: tsk_01HX6QCF9R2A
title: Refactor pending.nvim to filesystem store
status: wip
category: pending.nvim
priority: 2
due: 2026-05-08
recur:
recur_mode:
created: 2026-05-05T12:00:00Z
modified: 2026-05-05T12:30:00Z
completed:
---

Need to make tasks first-class Markdown files.

## Notes

Keep `pending://` as the agenda. Opening a task from the agenda should jump
to this Markdown file for details, notes, links, and subtasks.
```

Status mapping:

```text
pending    -> [ ]
done       -> [x]
wip        -> [w]
blocked    -> [b]
cancelled  -> [/]
deleted    -> absent from active task folders, or moved to trash/archive
```

## User Experience

- `:Pending` still opens the agenda buffer.
- Category view stays the default grouped view.
- `<C-]>` or the existing task detail mapping should open the task's Markdown
  file.
- Editing the agenda and running `:w` updates task frontmatter/files.
- Editing the Markdown file directly updates the agenda after reload.
- New agenda lines create new task files in `tasks/inbox/` unless category
  routing chooses a better folder.

## Init

Add:

```vim
:Pending init
:Pending init ~/Documents/GitHub/pending-tasks
:Pending init ~/Documents/GitHub/pending-tasks git@git.harivan.sh:harivansh-afk/pending-tasks.git
```

Default path should be a dedicated repo:

```text
~/Documents/GitHub/pending-tasks
```

Init should:

1. Expand/create the root path.
2. Create `tasks/inbox/`, `archive/`, and `.pending/`.
3. Create `.pending/index.json` for plugin-only view state.
4. Run `git init`.
5. Add `origin` when a URL is provided.
6. Create an initial commit if files changed.
7. Avoid pushing unless the user runs an explicit git sync/push command.

## Lua Structure

```text
lua/pending/store.lua              store factory and shared interface
lua/pending/store/json.lua         current JSON backend
lua/pending/store/markdown.lua     file-per-task Markdown backend
lua/pending/markdown.lua           frontmatter parse/serialize helpers
lua/pending/git.lua                git status/pull/commit/push/sync
lua/pending/init_repo.lua          :Pending init implementation
```

Keep the internal task shape close to today's `pending.Task`, but use string
IDs for Markdown tasks:

```lua
---@class pending.Task
---@field id string|integer
---@field description string
---@field status 'pending'|'done'|'deleted'|'wip'|'blocked'|'cancelled'
---@field category? string
---@field priority integer
---@field due? string
---@field recur? string
---@field recur_mode? 'scheduled'|'completion'
---@field notes? string
---@field entry string
---@field modified string
---@field end? string
---@field order integer
---@field source? pending.TaskSource
---@field _extra? table<string, any>

---@class pending.TaskSource
---@field path string
---@field relpath string
---@field line integer
---@field heading? string
```

## Git Sync

Git is the sync backend for Markdown mode, with `git.harivan.sh` as the
remote.

```vim
:Pending git status
:Pending git pull
:Pending git commit
:Pending git push
:Pending git sync
```

`sync` should:

1. Refuse to continue if `pending://` has unsaved edits.
2. Write current store changes.
3. Run `git pull --rebase <remote> <branch>`.
4. Stop on conflicts and report conflicted files.
5. Stage task files and `.pending/index.json`.
6. Commit with a configurable message if anything changed.
7. Push to the configured remote/branch.

Autosync should be opt-in after manual sync is stable.

## Verification

Use the existing Bash scripts as the main verification gates.

```sh
scripts/ci.sh
```

Runs formatting checks, Selene, Prettier, Nix formatting diff check, LuaLS, and
Busted.

```sh
scripts/macos-full-test-loop.sh
```

Runs the full local loop and then the headless plugin smoke test. Use this as
the broad verification command after backend, command, or parser changes.

```sh
scripts/macos-headless-smoke.sh
```

Use this for quick smoke coverage that the plugin loads, `:Pending add` works,
and `:Pending` opens the agenda buffer.

```sh
scripts/macos-tmux-dev.sh
```

Use this for manual interactive checks: open `:Pending`, create a task, save,
jump into the Markdown task file, edit frontmatter/body, reload, and verify the
agenda reflects the file.

Add focused Busted specs for:

- Markdown frontmatter parse/serialize round trips.
- Task file creation from a new agenda line.
- Category folder routing.
- Opening a task file from agenda metadata.
- Git command dispatch and dirty/conflict handling.
- JSON backend compatibility.
