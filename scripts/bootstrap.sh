#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# 1. Xcode Command Line Tools
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install
  echo ">>> Re-run this script after Xcode CLT finishes installing."
  exit 0
fi

# 2. Homebrew (arch-aware: Apple Silicon /opt/homebrew, Intel /usr/local)
if ! command -v brew >/dev/null; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
else
  eval "$(/usr/local/bin/brew shellenv)"
fi

# 3. Bundle install (idempotent)
# If terraform was previously installed directly alongside tenv, remove it first
# to avoid a PATH conflict (tenv provides the terraform shim).
if brew list terraform &>/dev/null && brew list tenv &>/dev/null; then
  echo ">>> Removing direct terraform install — tenv manages terraform versions"
  brew uninstall terraform
fi

brew bundle --file=./Brewfile

# tenv shims need to be linked if terraform was just removed
brew link tenv 2>/dev/null || true

# Docker Desktop (if installed outside of brew) owns /usr/local/bin/docker,
# docker-compose, and kubectl symlinks — overwrite them with brew-managed versions
# so colima + brew CLI is the consistent runtime, not Docker Desktop's bundled CLIs.
brew link --overwrite docker docker-compose kubernetes-cli 2>/dev/null || true

# Docker Desktop also leaves `"credsStore": "desktop"` in ~/.docker/config.json.
# That helper binary only ships with Docker Desktop, so under colima every
# `docker pull` fails with "docker-credential-desktop: executable file not found".
# Converge credsStore to osxkeychain (brew docker-credential-helper). Idempotent.
mkdir -p ~/.docker
[[ -f ~/.docker/config.json ]] || echo '{}' > ~/.docker/config.json
if [[ "$(jq -r '.credsStore // ""' ~/.docker/config.json)" != "osxkeychain" ]]; then
  echo ">>> Setting ~/.docker/config.json credsStore -> osxkeychain"
  tmp=$(mktemp)
  jq '.credsStore = "osxkeychain"' ~/.docker/config.json > "$tmp" && mv "$tmp" ~/.docker/config.json
fi

# 4. TPM (tmux plugin manager)
[[ -d ~/.tmux/plugins/tpm ]] || git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm

# 5. fzf-git.sh
[[ -d ~/fzf-git.sh ]] || git clone https://github.com/junegunn/fzf-git.sh ~/fzf-git.sh

# 6. bat themes
mkdir -p "$(bat --config-dir)/themes"
[[ -f "$(bat --config-dir)/themes/Catppuccin Mocha.tmTheme" ]] || \
  curl -fsSL "https://github.com/catppuccin/bat/raw/main/themes/Catppuccin%20Mocha.tmTheme" \
    -o "$(bat --config-dir)/themes/Catppuccin Mocha.tmTheme"
bat cache --build

# 7. mise global tool install
[[ -f ~/.mise.toml ]] && mise install

# 8. tenv — install latest terraform as the default version
tenv tf install latest >/dev/null
tenv tf use latest

# 9. gh extensions (idempotent)
gh extension install dlvhdr/gh-dash 2>/dev/null || true

# 9b. Prebuilt CLIs that are deliberately NOT in the Brewfile: on Intel macOS
# their formulae have no bottles and drag llvm/rust/bun/zig source builds
# (hours). Both publish x86_64 binaries through package registries instead.
# - opencode: OpenCode 2 ships as @opencode/cli on npm (opencode-ai is the 1.x
#   line and will never see 2.x). Config is stowed to ~/.config/opencode.
# - worktrunk: PyPI wheels carry the `wt` binary; uv keeps it isolated.
# - pi: JS bundle on Node (@earendil-works/pi-coding-agent; the old
#   @mariozechner/pi-coding-agent name is deprecated). Claude Max goes through
#   the two Claude Code bridges in scripts/pi-settings.json (never Pi's
#   own Anthropic /login, which bills extra usage).
# All commands are idempotent (upgrade-in-place if already present).
npm install -g @opencode/cli >/dev/null
uv tool install --upgrade worktrunk >/dev/null
npm install -g @earendil-works/pi-coding-agent >/dev/null
# - memo: Python CLI for Apple Notes (+Reminders) by antoniorodr. Its brew tap
#   would pull a from-source python build on Intel; uv installs it isolated.
#   First run asks for Automation access to Notes.app (user must click Allow).
uv tool install --upgrade git+https://github.com/antoniorodr/memo >/dev/null
# - himalaya: IMAP/SMTP mail CLI (Hermes reads iCloud mail with it). The brew
#   formula builds from source with rust; the GitHub release ships a prebuilt
#   x86_64-darwin binary. Installs to ~/.local/bin; re-run to upgrade.
hima_tmp=$(mktemp -d) hima_arch=$(uname -m)
curl -fsSL "https://github.com/pimalaya/himalaya/releases/latest/download/himalaya.${hima_arch/arm64/aarch64}-darwin.tgz" \
  | tar xz -C "$hima_tmp" himalaya
mkdir -p ~/.local/bin
install -m 755 "$hima_tmp/himalaya" ~/.local/bin/himalaya
rm -rf "$hima_tmp"
# Pi writes a device ID into its settings. Stow an ignored copy, not the defaults.
mkdir -p ~/.pi/agent dot-pi/agent
pi_live="$HOME/.pi/agent/settings.json"
pi_local=dot-pi/agent/settings.json
if [[ -e "$pi_live" && ! "$pi_live" -ef "$pi_local" ]]; then
  if [[ -e "$pi_local" || -L "$pi_live" ]]; then
    echo 'Conflicting Pi settings; reconcile them before running bootstrap.' >&2
    exit 1
  fi
  mv "$pi_live" "$pi_local"
fi
[[ -e "$pi_local" ]] || install -m 600 /dev/null "$pi_local"
tmp=$(mktemp dot-pi/agent/settings.XXXXXX)
jq -s '.[0] as $defaults | (.[1] // {}) as $local |
  $local + $defaults | .packages = ($defaults.packages + (($local.packages // []) - $defaults.packages))' \
  scripts/pi-settings.json "$pi_local" > "$tmp"
mv "$tmp" "$pi_local"

# 10. Colima — sizing lives in dot-colima/<profile>/colima.yaml (stowed in
# step 11). Pre-create the profile dirs so stow links only the yaml file
# (tree folding would otherwise symlink the whole dir and push Colima's VM
# state into this repo), plus the host dir that backs k8s PVs.
# Nothing is started here: `docker-start` (default) / `k8s-start` (k8s).
mkdir -p ~/.colima/default ~/.colima/k8s ~/k8s-data

# 11. Stow dotfiles — force-adopt pre-existing real files, then restore the
# repo version so the symlinks point at our copies (not the system's).
# WARNING: this also wipes uncommitted edits inside the repo. Bootstrap is
# expected to run from a clean checkout.
# Stow reads .stowrc from cwd; the repo ships a tracked symlink
# .stowrc -> dot-stowrc so --target, --dotfiles, and --ignore=... apply
# from the very first run (no chicken-and-egg with ~/.stowrc).
stow --adopt .
git restore .

# One-time per machine, interactive: `pi auth login openai` (browser OAuth).
while IFS= read -r package; do
  pi install "$package" >/dev/null
done < <(jq -r '.packages[]' scripts/pi-settings.json)

# 12. Skills — re-hydrate global skills from ~/.agents/.skill-lock.json
# (stowed in step 11). Local-only skills like apple-mail-cleanup are not
# in the lock file and stay machine-local.
if [[ -f ~/.agents/.skill-lock.json ]] && command -v npx >/dev/null; then
  npx -y skills update -g -y || true
fi

# 13. Per-machine identity. Idempotent: prompts only for files that don't
# already exist.
# - ~/.zshenv sets DOTFILES_PROFILE=personal so zsh sources ~/.zshrc.personal.
# - ~/.gitconfig-personal layers a real email on top of dot-gitconfig's
#   noreply default, scoped per-directory via includeIf.
write_zshenv_profile() {
  [[ -f ~/.zshenv ]] && { echo ">>> ~/.zshenv exists — skipping"; return; }
  echo "export DOTFILES_PROFILE=personal" > ~/.zshenv
  echo ">>> Wrote ~/.zshenv"
}

write_gitconfig_identity() {
  local path=$1 label=$2 default_email=${3:-}
  [[ -f $path ]] && { echo ">>> $path exists — skipping"; return; }
  echo ""
  local prompt=">>> $label email"
  [[ -n $default_email ]] && prompt+=" [$default_email]"
  read -rp "$prompt (blank to skip): " email
  email=${email:-$default_email}
  [[ -z $email ]] && { echo ">>> Skipped $label identity"; return; }
  read -rp ">>> $label name [Lubosz Kosnik]: " name
  name=${name:-Lubosz Kosnik}
  cat > "$path" <<EOF
[user]
	name = $name
	email = $email
EOF
  echo ">>> Wrote $path"
}

write_zshenv_profile
write_gitconfig_identity ~/.gitconfig-personal "personal"

# 14. TPM plugins (needs ~/.tmux.conf in place, i.e. post-stow)
~/.tmux/plugins/tpm/bin/install_plugins

# 15. macOS system defaults — converge this machine to the declarative spec
# in scripts/macos.sh (Dock/Finder/keyboard/screenshots/screenshot-hotkeys).
# Clamshell (lid-closed on battery) needs sudo, so it's opt-in: re-run with
# CLAMSHELL=1 to enable it. Drift-check any time with: ./scripts/macos.sh check
./scripts/macos.sh apply

echo ""
echo ">>> Bootstrap complete."
echo ""
echo ">>> Next steps:"
echo "    - Open VSCode → Cmd+Shift+P → 'Settings Sync: Turn On' → sign in with GitHub"
echo "    - Optional sudo Touch ID / Apple Watch (including tmux): ./scripts/sudo-watch.sh apply"
echo ""
echo "    Secrets (Keychain):"
echo "    - Run: security add-generic-password -a \"\$USER\" -s OPENAI_API_KEY -w '<key>'"
echo "    - Run: security add-generic-password -a \"\$USER\" -s PULUMI_ACCESS_TOKEN -w '<token>'"
