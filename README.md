# dotfiles

macOS dotfiles for platform engineering. Managed with [GNU Stow](https://www.gnu.org/software/stow/). Works on Intel and Apple Silicon.

## Bootstrap

```sh
git clone git@github.com:luboszkosnik/dotfiles.git ~/dotfiles
cd ~/dotfiles
./scripts/bootstrap.sh
```

The script installs Xcode CLT, Homebrew, all tools via `Brewfile`, sets up tmux plugins, bat themes, and runs `stow .` to link everything.

## What's included

| Layer | Tool |
|---|---|
| Terminal | [WezTerm](https://wezfurlong.org/wezterm/) |
| Multiplexer | tmux + TPM |
| Agent orchestration | [Herdr](https://herdr.dev/) |
| Shell | zsh + [zinit](https://github.com/zdharma-continuum/zinit) + [Starship](https://starship.rs/) |
| Window manager | [Aerospace](https://github.com/nikitabobko/AeroSpace) |
| Editor (primary) | VSCode — configured via built-in Settings Sync |
| Editor (secondary) | Neovim + [NvChad](https://nvchad.com/) |
| Git diffs | [delta](https://github.com/dandavison/delta) side-by-side |
| File explorer | [yazi](https://github.com/sxyazi/yazi) |
| macOS system defaults | `scripts/macos.sh` (declarative, drift-checked) |

## Platform engineering tools

Installed via Brewfile:

```
gh            GitHub CLI + gh-dash extension
awscli        AWS CLI
granted       AWS SSO role picker + sso populate (auto-discovers all accounts)
tenv          Terraform version switcher (reads .terraform-version per repo)
tflint        Terraform linter
terraform-docs  Auto-generate module docs
trivy         IaC + container vuln scanning
kubectl       Kubernetes CLI
helm          Kubernetes package manager
k9s           TUI for Kubernetes
kubectx/ns    Switch clusters and namespaces
stern         Multi-pod log tailer
kustomize     Kubernetes overlays
colima        Container runtime (docker-compatible)
docker        Docker CLI
lazydocker    TUI for docker
direnv        Per-directory env vars
sops + age    Secret encryption
act           Run GitHub Actions locally
```

## Version management

| Tool | Manager | Single source of truth |
|---|---|---|
| Terraform | `tenv` | `.terraform-version` per repo |
| Go | `GOTOOLCHAIN=auto` (built-in) | `toolchain` directive in `go.mod` |
| Python | `uv` | `pyproject.toml` / `.python-version` |
| Node, Java, etc. | `mise` | `.mise.toml` per repo |

### Python (uv) — no virtualenv nonsense

```sh
uv init my-project        # scaffold pyproject.toml
uv add requests           # install dep into auto-managed .venv
uv run main.py            # runs in .venv automatically — no activate
uv tool install ruff      # global CLI, isolated
```

### Terraform (tenv)

```sh
tenv tf install latest           # install latest
tenv tf install 1.5.7            # install specific version
# In a repo: add .terraform-version, tenv handles the rest
```

### AWS SSO (granted) — one-time per machine

```sh
granted sso login --sso-region <region> --start-url https://<org>.awsapps.com/start
granted sso populate --sso-region <region> --start-url https://<org>.awsapps.com/start
# Day-to-day:
assume                     # interactive picker
assume <profile-name>      # jump straight in
assume -c                  # open AWS Console in browser
```

## Profile system (personal vs work)

Set `DOTFILES_PROFILE=work` in `~/.zshenv` on the work machine. This switches:

- **Secrets backend:** work → 1Password CLI (`op`), personal → macOS Keychain
- **Git identity:** repos under `~/work/` automatically get the work email via `includeIf` in `.gitconfig`

### Adding a secret

**Personal (Keychain):**
```sh
security add-generic-password -a "$USER" -s MY_SECRET_KEY -w '<value>'
# Then source it in ~/.secrets.local or add to the loader in dot-zshrc
```

**Work (1Password):**
```sh
op item create --category=login --title="my-secret" --vault=Personal credential='<value>'
# Reference as: op read op://Personal/my-secret/credential
```

**One-offs (not committing):** add to `~/.secrets.local` (gitignored, sourced automatically).

## VSCode vim setup

Install the `vscodevim.vim` extension, then paste the vim block from below into `Cmd+Shift+P` → "Open User Settings (JSON)". Key mappings mirror the old nvim workflow:

| Binding | Action |
|---|---|
| `<leader>ff` | Quick open file (was telescope) |
| `<leader>fg` | Find in files (was telescope live\_grep) |
| `<leader>e` | Toggle file explorer (was nvim-tree) |
| `<leader>xx` | Problems panel (was trouble) |
| `<C-h/j/k/l>` | Focus split left/down/up/right |
| `<S-h>` / `<S-l>` | Previous / next tab (was bufferline) |
| `gd` / `gr` / `gi` / `gh` | Go to definition / references / implementation / hover |
| `<leader>ca` | Code actions (quick fix) |
| `<leader>rn` | Rename symbol |
| `gcc` / `gc{motion}` | Comment line / block (built-in, no config needed) |
| `ys` / `cs` / `ds` | Surround add / change / delete (was surround.lua) |
| `gr{motion}` | Replace without clobbering yank register |
| `<leader><leader>w/b/f` | EasyMotion jump |

### Ctrl key conflicts

VSCodeVim handles `<C-h/j/k/l>` automatically in Normal mode. The one real conflict is **`Ctrl+K`** — VSCode treats it as a chord prefix and swallows it before VSCodeVim gets it. Fix it in `Cmd+Shift+P` → "Open Keyboard Shortcuts (JSON)":

```json
[
  {
    "key": "ctrl+k",
    "command": "-workbench.action.focusActiveEditorGroup",
    "when": "vim.active && vim.mode == 'Normal' && editorTextFocus"
  },
  {
    "key": "ctrl+j",
    "command": "-workbench.action.togglePanel",
    "when": "vim.active && vim.mode == 'Normal' && editorTextFocus"
  }
]
```

The `-` prefix removes the built-in binding rather than adding a new one, unblocking the key for VSCodeVim. Only add these if you actually hit the conflict — most setups only need the `Ctrl+K` one.

### Extensions

Managed via Settings Sync (sign in with GitHub on first launch). The reference list lives in `scripts/vscode-extensions.txt`. To bootstrap a new machine before signing in:

```sh
./scripts/install-vscode-extensions.sh
```

To exclude a work-only extension from syncing to your personal machine, add it to `settings.json`:
```json
"settingsSync.ignoredExtensions": ["bazelbuild.vscode-bazel"]
```

---

## macOS system defaults (`scripts/macos.sh`)

System-level settings that aren't files (Dock, Finder, keyboard, screenshots,
screenshot hotkeys, clamshell sleep) are managed declaratively. The `SPEC`
table at the top of `scripts/macos.sh` is the single source of truth — both
commands read it, so the applier and the drift report can never disagree.

```sh
./scripts/macos.sh check    # read-only drift report vs the spec (exit 1 if drift)
./scripts/macos.sh apply    # converge this machine to the spec
```

`bootstrap.sh` runs `apply` automatically (step 15). Run `check` any time to
catch a machine that's drifted out of spec.

### Clamshell mode (lid closed, on battery)

Normal clamshell (AC power + external display + keyboard) needs no config.
Running lid-closed **on battery / without an external display** requires
disabling lid sleep, which needs sudo and is therefore opt-in:

```sh
CLAMSHELL=1 ./scripts/macos.sh apply     # runs: sudo pmset -a disablesleep 1
CLAMSHELL=1 ./scripts/macos.sh check      # include it in the drift report
```

### Why ⌘⇧4 (screenshots) breaks on one machine

The screenshot shortcuts live in `com.apple.symbolichotkeys` (IDs 28–31, 184),
not in a normal `defaults` domain. A **missing** entry means macOS default =
*enabled*; toggling the shortcut off in System Settings writes `enabled = 0`.
`check` reads each ID and flags any that are `DISABLED`, and `apply` flips them
back on (via PlistBuddy, without clobbering custom key combos) — which is the
fix for the Intel laptop where ⌘⇧4 stopped firing.

### Editing the spec

Add a line to the `SPEC` heredoc: `domain | key | type | value`
(`type` = `bool|int|float|string|path`). To discover a setting's domain/key,
change it in System Settings, then diff: `defaults read com.apple.dock` etc.

---

## Per-machine git identity (`~/.gitconfig-work`)

The tracked `dot-gitconfig` holds your personal identity. On the **work machine**, create `~/.gitconfig-work` (never committed) — git loads it automatically for any repo under `~/work/`:

```ini
[user]
    name = Lubosz Kosnik
    email = lubosz@<your-company>.com
    # Optional: pin a specific key instead of relying on the SSH agent
    # signingkey = ~/.ssh/id_ed25519.pub
```

Commit signing is on by default (`commit.gpgsign = true`, `gpg.format = ssh`). By default, git uses `ssh-add -L` to pick the signing key from your SSH agent — macOS loads keys from Keychain automatically, so this Just Works on both machines without any hardcoded paths.

If you ever need to pin a specific key (e.g. you have multiple SSH keys and want to be explicit):

```sh
# Check what keys are in your agent
ssh-add -L

# Pin one explicitly
git config --global user.signingkey ~/.ssh/id_ed25519.pub
```

To register this machine's key as a signing key on GitHub, run the included script:

```sh
./scripts/setup-github-signing.sh            # uses hostname as key title
./scripts/setup-github-signing.sh "work-m4"  # custom title
```

Once registered, commits will show "Verified" on GitHub.

---

## First-time setup checklist

### Both machines
- [ ] Run `./scripts/bootstrap.sh`
- [ ] Open VSCode → `Cmd+Shift+P` → `Settings Sync: Turn On` → sign in with GitHub
- [ ] Open nvim (`nvim`) — NvChad auto-installs plugins on first launch

### Work machine (M4 Apple Silicon)
- [ ] Add `export DOTFILES_PROFILE=work` to `~/.zshenv`
- [ ] Create `~/.gitconfig-work` (see [Per-machine git identity](#per-machine-git-identity-gitconfig-work) above)
- [ ] Run `./scripts/setup-github-signing.sh "work-m4"` to register the signing key on GitHub
- [ ] Run `op signin`
- [ ] Run `granted sso login` + `granted sso populate` (see AWS SSO section above)

### Personal machine (Intel)
- [ ] Store API keys in Keychain (`security add-generic-password ...`)
- [ ] Run `./scripts/setup-github-signing.sh` to register the signing key on GitHub

## Updating

```sh
cd ~/dotfiles && git pull && brew bundle && stow .
```
