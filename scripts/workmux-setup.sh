#!/usr/bin/env bash
# Limit Workmux discovery to Claude Code and OpenCode, not every installed agent.
set -euo pipefail
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/.config" "$HOME/.claude" "$HOME/.config/opencode"
ln -s "$HOME/.claude" "$root/.claude"
ln -s "$HOME/.config/opencode" "$root/.config/opencode"
cd "$root"
unset CLAUDE_CONFIG_DIR OPENCODE_CONFIG_DIR CODEX_HOME
export HOME="$root" XDG_CONFIG_HOME="$root/.config"
# setup requires a TTY. Never agree to unknown prompts or overwrite requests.
/usr/bin/expect <<'TCL'
set timeout 15
spawn workmux setup
expect {
    -exact {Install or update status tracking hooks? [Y/n]} { send "y\r"; exp_continue }
    -exact {Install bundled skills? [Y/n]} { send "y\r"; exp_continue }
    timeout { puts stderr "Unexpected Workmux prompt; review setup manually."; exit 1 }
    eof { exit [lindex [wait] 3] }
}
TCL
jq -e 'any(.hooks.SessionStart[]?.hooks[]?; .command == "workmux register-agent")' .claude/settings.json >/dev/null
test -s .config/opencode/plugins/workmux-status/index.ts
for agent in .claude .config/opencode; do
  for skill in coordinator merge open-pr rebase workmux worktree; do
    test -s "$agent/skills/$skill/SKILL.md"
  done
done
