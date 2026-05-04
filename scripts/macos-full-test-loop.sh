#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

export NIX_CONFIG="${NIX_CONFIG:-experimental-features = nix-command flakes}"

run_in_shell() {
  printf '\n==> %s\n' "$*"
  nix develop --command "$@"
}

run_in_shell stylua --check .

lua_files="$(git ls-files '*.lua')"
if [ -n "$lua_files" ]; then
  printf '\n==> selene --display-style quiet <tracked lua files>\n'
  printf '%s\n' "$lua_files" | xargs nix develop --command selene --display-style quiet
fi

run_in_shell prettier --check .

printf '\n==> nix fmt\n'
nix fmt

printf '\n==> git diff --exit-code -- *.nix\n'
git diff --exit-code -- '*.nix'

run_in_shell lua-language-server --check lua --configpath "$repo_root/.luarc.json" --checklevel=Warning
run_in_shell busted

"$repo_root/scripts/macos-headless-smoke.sh"
