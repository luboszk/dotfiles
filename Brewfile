# Taps
tap "common-fate/granted"

# ---- Foundational ----
brew "git"            # brew git > macOS bundled (older version)
brew "bash"           # modern bash 5.x > macOS bundled 3.2 (assoc arrays, ${var,,}, mapfile, globstar)
brew "stow"
brew "tmux"
brew "pam-reattach"   # attach sudo in tmux to the Aqua session for Touch ID / Apple Watch
brew "herdr"          # terminal workspace manager for AI coding agents
brew "rtk"            # LLM token killer: compresses CLI output for agents; run `rtk init` per-project to enable
brew "neovim"
brew "starship"
brew "zinit"          # zsh plugin manager; fetches plugins from GitHub (not brew versions)
brew "fzf"
brew "fd"
brew "ripgrep"
brew "bat"
brew "eza"
brew "zoxide"
brew "jq"
brew "yq"
brew "tlrc"
brew "git-delta"
brew "lazygit"
brew "yazi"
brew "httpie"

# ---- Toolchain managers ----
brew "mise"           # per-repo tool versions (matches work .mise.toml configs)
brew "tenv"           # terraform / tofu / terragrunt version switcher; reads .terraform-version
brew "uv"             # python end-to-end: versions + deps + scripts (replaces pyenv/venv/pipx)

# ---- Platform engineering ----
brew "gh"
brew "awscli"
brew "common-fate/granted/granted"   # AWS SSO role-assume + sso populate
# NOTE: terraform binary is managed by tenv, NOT brew, to avoid PATH conflicts
brew "tflint"
brew "terraform-docs"
brew "trivy"          # IaC + container vuln scanning
brew "kubectl"
brew "helm"
brew "k9s"
brew "kubectx"        # provides kubectx + kubens
brew "stern"          # multi-pod log tailer
brew "kustomize"
brew "colima"
brew "docker"
brew "docker-compose"
brew "docker-credential-helper"  # docker-credential-osxkeychain; credsStore target in bootstrap step 3
brew "lazydocker"
tap "steipete/tap"
brew "steipete/tap/remindctl"  # Apple Reminders CLI (EventKit); formula ships a prebuilt zip, no Swift build
brew "steipete/tap/imsg"       # iMessage/SMS CLI (reads Messages DB, sends via Messages.app); needs Full Disk Access + Automation
tap "raine/workmux"
brew "raine/workmux/workmux"   # git worktree + tmux window per task, for parallel agents; formula ships prebuilt darwin-amd64/arm64
# opencode + worktrunk are NOT here on purpose: no Intel bottles, brew builds
# llvm/rust/bun/zig from source (hours). bootstrap.sh installs prebuilt binaries
# via npm (@opencode/cli) and uv (worktrunk) instead.
brew "direnv"
brew "sops"
brew "age"
brew "act"            # run GitHub Actions locally

# ---- Casks ----
cask "wezterm"
cask "visual-studio-code"
cask "obsidian"  # second-brain vault; CLI needs installer >= 1.12.7, so keep the cask current (in-app updates don't bump the installer)
cask "1password"
cask "1password-cli"
cask "nikitabobko/tap/aerospace"
cask "font-meslo-lg-nerd-font"
