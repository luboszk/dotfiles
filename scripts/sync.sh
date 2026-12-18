#!/usr/bin/env bash
# Noninteractive. Never install software, adopt conflicts or reset the checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
[[ $PWD -ef "$HOME/dotfiles" ]] || { echo 'Sync only from ~/dotfiles, not a second checkout.' >&2; exit 1; }
for tool in jq stow codex; do
  command -v "$tool" >/dev/null || { echo "Missing $tool; run scripts/bootstrap.sh manually." >&2; exit 1; }
done
# Keep application state out of folded Stow directories.
mkdir -p ~/.pi/agent dot-pi/agent ~/.colima/default ~/.colima/k8s ~/k8s-data
live=$HOME/.pi/agent/settings.json
local_pi=dot-pi/agent/settings.json
if [[ -L $local_pi ]] || ! git check-ignore -q "$local_pi"; then
  echo 'Refusing to write Pi state: expected an ignored, regular settings file.' >&2
  exit 1
fi
if [[ -e $live || -L $live ]] && [[ ! $live -ef $local_pi ]]; then
  echo "Conflict: back up $live and reconcile it with $local_pi before syncing." >&2
  exit 1
fi
[[ -e $local_pi ]] || install -m 600 /dev/null "$local_pi"
# Stow checks the full plan for conflicts before changing links.
stow --target="$HOME" .
tmp=$(mktemp dot-pi/agent/settings.XXXXXX)
trap 'rm -f "$tmp"' EXIT
jq -esf scripts/pi-settings.jq scripts/pi-settings.json "$local_pi" > "$tmp"
if ! cmp -s "$tmp" "$local_pi"; then
  mv "$tmp" "$local_pi"
  echo 'Updated shared Pi settings.'
fi
./scripts/pi-sync-models.sh
# Bootstrap checks after installing packages and applying macOS defaults.
[[ ${1:-} == --bootstrap ]] || ./scripts/check.sh
