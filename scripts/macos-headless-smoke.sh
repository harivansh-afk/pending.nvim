#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/pending.nvim-smoke.XXXXXX")"

cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT

mkdir -p "$tmp_root/home" "$tmp_root/data" "$tmp_root/config" "$tmp_root/cache" "$tmp_root/state"

export HOME="$tmp_root/home"
export XDG_DATA_HOME="$tmp_root/data"
export XDG_CONFIG_HOME="$tmp_root/config"
export XDG_CACHE_HOME="$tmp_root/cache"
export XDG_STATE_HOME="$tmp_root/state"
export PENDING_NVIM_REPO="$repo_root"
export PENDING_NVIM_DATA="$tmp_root/tasks.json"

printf '\n==> nvim headless local plugin smoke\n'
nvim --clean --headless \
  --cmd 'lua vim.opt.runtimepath:prepend(vim.env.PENDING_NVIM_REPO); vim.g.pending = { data_path = vim.env.PENDING_NVIM_DATA }' \
  '+runtime plugin/pending.lua' \
  '+lua assert(vim.fn.exists(":Pending") == 2, ":Pending missing")' \
  '+Pending add smoke-test due:today cat:Smoke' \
  '+Pending' \
  '+lua assert(vim.api.nvim_buf_get_name(0):match("^pending://"), "Pending did not open pending buffer")' \
  '+lua local ok, mod = pcall(require, "pending"); assert(ok and type(mod.store) == "function", "require pending failed")' \
  '+qa!'
