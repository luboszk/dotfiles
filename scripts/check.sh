#!/usr/bin/env bash
# Read-only workstation checks. Do not install tools or apply macOS defaults.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1
failed=0
fail() { printf 'dotfiles: %s\n' "$*" >&2; failed=1; }
for tool in git brew jq stow uv trivy pi codex opencode wt memo himalaya; do
  command -v "$tool" >/dev/null || fail "missing $tool; run scripts/bootstrap.sh manually"
done
[[ $failed == 0 ]] || exit 1
[[ $(git config --get core.hooksPath || :) == .githooks ]] || fail 'run git config --local core.hooksPath .githooks'
for hook in pre-push post-merge post-rewrite; do
  [[ -x .githooks/$hook ]] || fail "run chmod +x .githooks/$hook"
done
for script in scripts/*.sh scripts/k8s/*.sh .githooks/*; do
  bash -n "$script" || fail "fix syntax in $script"
done
zsh -n dot-zshrc || fail 'fix syntax in dot-zshrc'
links=$(git ls-files -- 'dot-*')
while IFS= read -r file; do
  target="$HOME/.${file#dot-}"
  [[ -e $file && $file -ef $target ]] || fail "$target does not resolve to $file; inspect conflicts and run scripts/sync.sh"
done <<< "$links"
for private in dot-pi/agent/settings.json dot-config/himalaya/config.toml dot-config/opencode/service.json .claude/settings.local.json; do
  git check-ignore -q "$private" || fail "$private must be ignored and untracked"
done
live=$HOME/.pi/agent/settings.json
[[ -L $live && $live -ef dot-pi/agent/settings.json ]] || fail 'Pi settings link missing or incorrect; run scripts/sync.sh'
if ! jq -esf scripts/pi-settings.jq scripts/pi-settings.json "$live" | jq -e --slurpfile current "$live" '. == $current[0]' >/dev/null; then
  fail 'Pi preferences differ; run scripts/sync.sh'
fi
brew bundle check --no-upgrade --file=./Brewfile || fail 'install missing Brewfile dependencies manually'
if ! result=$(./scripts/macos.sh check 2>&1); then
  printf '%s\n' "$result" >&2
  fail 'review macOS drift; run scripts/macos.sh apply if intended'
fi
[[ $failed == 0 ]] || exit 1
echo 'dotfiles: links, settings, hooks and dependencies OK'
