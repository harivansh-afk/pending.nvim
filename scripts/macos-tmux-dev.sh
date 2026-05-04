#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
session="${1:-pending-nvim}"
file="${2:-README.md}"
state_root="${TMPDIR:-/tmp}/pending.nvim-tmux-dev"
init_lua="$state_root/init.lua"
data_file="$state_root/tasks.json"

mkdir -p "$state_root"

cat > "$init_lua" <<'LUA'
local repo = vim.env.PENDING_NVIM_REPO
vim.opt.runtimepath:prepend(repo)
vim.g.pending = { data_path = vim.env.PENDING_NVIM_DATA }
vim.cmd.runtime "plugin/pending.lua"

vim.api.nvim_create_user_command("PendingReload", function()
  for name in pairs(package.loaded) do
    if name == "pending" or name:match "^pending%." then
      package.loaded[name] = nil
    end
  end

  vim.g.loaded_pending = nil
  pcall(vim.api.nvim_del_user_command, "Pending")
  pcall(vim.api.nvim_del_user_command, "PendingTab")
  vim.cmd.runtime "plugin/pending.lua"
  vim.notify("reloaded pending.nvim", vim.log.levels.INFO)
end, {})
LUA

quote() {
  printf '%q' "$1"
}

if tmux has-session -t "$session" 2>/dev/null; then
  tmux kill-session -t "$session"
fi

cmd="PENDING_NVIM_REPO=$(quote "$repo_root") PENDING_NVIM_DATA=$(quote "$data_file") nvim -u $(quote "$init_lua") $(quote "$file")"
pane_id="$(tmux new-session -d -s "$session" -c "$repo_root" -P -F '#{pane_id}' "$cmd")"

sleep 0.2
tmux send-keys -t "$pane_id" Escape ':echo expand("%:p")' Enter
sleep 0.1
tmux send-keys -t "$pane_id" ':echo exists(":Pending") . " " . exists(":PendingReload")' Enter

printf 'tmux session: %s\n' "$session"
printf 'tmux pane: %s\n' "$pane_id"
printf 'attach: tmux attach -t %s\n' "$session"
