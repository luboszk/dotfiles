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

# 10. Colima — write default profile (CPU/memory/disk) without starting it.
# Start manually with `docker-start` when needed.
if [[ ! -f ~/.colima/default/colima.yaml ]]; then
  colima start --cpu 4 --memory 8 --disk 60
  colima stop
fi

# 11. Stow dotfiles — force-adopt pre-existing real files, then restore the
# repo version so the symlinks point at our copies (not the system's).
# WARNING: this also wipes uncommitted edits inside the repo. Bootstrap is
# expected to run from a clean checkout.
# Stow reads .stowrc from cwd; the repo ships a tracked symlink
# .stowrc -> dot-stowrc so --target, --dotfiles, and --ignore=... apply
# from the very first run (no chicken-and-egg with ~/.stowrc).
stow --adopt .
git restore .

# 12. Skills — re-hydrate global skills from ~/.agents/.skill-lock.json
# (stowed in step 11). Local-only skills like apple-mail-cleanup are not
# in the lock file and stay machine-local.
if [[ -f ~/.agents/.skill-lock.json ]] && command -v npx >/dev/null; then
  npx -y skills update -g -y || true
fi

# 13. Per-machine identity. Idempotent: prompts only for files that don't
# already exist.
# - ~/.zshenv sets DOTFILES_PROFILE so zsh sources ~/.zshrc.$PROFILE.
# - ~/.gitconfig-{work,personal} layer real emails on top of dot-gitconfig's
#   noreply default, scoped per-directory via includeIf.
write_zshenv_profile() {
  [[ -f ~/.zshenv ]] && { echo ">>> ~/.zshenv exists — skipping"; return; }
  echo ""
  local profile
  while true; do
    read -rp ">>> DOTFILES_PROFILE (work/personal, blank to skip): " profile
    [[ -z $profile ]] && { echo ">>> Skipped ~/.zshenv"; return; }
    [[ $profile == work || $profile == personal ]] && break
    echo ">>> Invalid — must be 'work' or 'personal'"
  done
  echo "export DOTFILES_PROFILE=$profile" > ~/.zshenv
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
write_gitconfig_identity ~/.gitconfig-work     "work"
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
echo "    All machines:"
echo "    - Open VSCode → Cmd+Shift+P → 'Settings Sync: Turn On' → sign in with GitHub"
echo ""
echo "    Work machine (M4):"
echo "    - Run: op signin"
echo "    - Run: granted sso login --sso-region <region> --start-url https://<org>.awsapps.com/start"
echo "    - Run: granted sso populate --sso-region <region> --start-url https://<org>.awsapps.com/start"
echo ""
echo "    Personal machine (Intel):"
echo "    - Run: security add-generic-password -a \"\$USER\" -s OPENAI_API_KEY -w '<key>'"
echo "    - Run: security add-generic-password -a \"\$USER\" -s PULUMI_ACCESS_TOKEN -w '<token>'"
