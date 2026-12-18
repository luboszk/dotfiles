# dotfiles

macOS dotfiles for platform engineering. Managed with [GNU Stow](https://www.gnu.org/software/stow/). Works on Intel and Apple Silicon.

## Bootstrap

```sh
git clone git@github.com:luboszk/dotfiles.git ~/dotfiles
cd ~/dotfiles
./scripts/bootstrap.sh
```

The script installs Xcode CLT, Homebrew, all tools via `Brewfile`, sets up tmux plugins, bat themes, and runs `stow .` to link everything.

## Sync and verification

Bootstrap enables `.githooks` for this repository only. In an existing trusted
checkout, run `git config --local core.hooksPath .githooks` to enable them without
reinstalling anything. Review incoming changes to hooks and scripts: they run
with your account's permissions.

- `./scripts/sync.sh` links files with Stow, merges Pi defaults and runs checks.
  It runs after a merge (including a fast-forward pull) or a rebase that rewrites
  commits. A failed check does not undo the pull. Resolve conflicts and rerun sync.
- Sync runs `./scripts/pi-sync-models.sh`. Run it directly after `codex update`
  to refresh `dot-pi/agent/models.json` offline. It uses the bundled Codex maximum
  for OpenAI models matching `enabledModels` in `scripts/pi-settings.json`.
  Missing models retain their previous overrides.
- `./scripts/check.sh` checks links, private-file exclusions, shared Pi settings,
  shell syntax, dependencies and macOS drift. It does not apply changes.
- Before pushing, Git checks outgoing commits for private files, email addresses,
  device IDs and credentials, then runs the workstation checks. Fix the offending
  commit, not just the latest file. Scanning cannot detect every possible secret.

Hooks never run bootstrap. Install or upgrade packages and apply macOS defaults
manually. If Stow reports a conflict, back up and reconcile the file first.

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
| sudo authentication | Touch ID / Apple Watch, including local tmux (`scripts/sudo-watch.sh`) |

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

## Colima: docker + k8s profiles

Two independent Colima VMs, each sized by its own stowed file (`dot-colima/<profile>/colima.yaml` -> `~/.colima/<profile>/colima.yaml`). No sizing flags in aliases or bootstrap.

- `default`: docker runtime for the Apotrope compose stack (`docker-start`, 4 CPU / 8 GB).
- `k8s`: containerd + k3s with Traefik (`k8s-start`, 4 CPU / 10 GB / 120 GB). Context: `colima-k8s` (autoActivate is off, pass `--context colima-k8s`).

Persistent volumes live on the host in `~/k8s-data` (mounted into the VM). One-time after a fresh cluster:

```sh
kubectl --context colima-k8s apply -f scripts/k8s/storage.yaml   # StorageClass local-retain (default, Retain)
```

- Rebuild: `colima delete -p k8s`, `k8s-start`, apply the storage manifest. Data stays in `~/k8s-data/<namespace>/<pvc>`; re-bind it with a static PV.
- Images built with docker: `scripts/k8s/load-image.sh image:tag` (set `imagePullPolicy: IfNotPresent`).
- Pre-create `~/.colima/<profile>/` before `stow` (bootstrap does) so stow links only the yaml, not the whole dir.

## Secrets

Edit `scripts/pi-settings.json` for shared Pi defaults. Bootstrap merges them into
the ignored `dot-pi/agent/settings.json`, which Stow links into `~/.pi/agent/`.
Pi's device ID stays in that local copy. Auth and sessions stay in `~/.pi/agent/`.

Himalaya account settings and OpenCode's `service.json` are local only. Back up
these files separately with an encrypted backup. A Git clone cannot restore them.

Secrets live in the macOS Keychain (`DOTFILES_PROFILE=personal` in `~/.zshenv` loads `dot-zshrc.personal`).

```sh
security add-generic-password -a "$USER" -s MY_SECRET_KEY -w '<value>'
# Then source it in ~/.secrets.local or add to the loader in dot-zshrc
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

## sudo with Touch ID / Apple Watch

This is intentionally opt-in because it installs third-party PAM modules into
the authentication path. It keeps password authentication as the final
fallback and leaves Apple's `/usr/lib/pam/pam_tid.so.2` untouched.

```sh
./scripts/sudo-watch.sh check    # read-only drift report
./scripts/sudo-watch.sh apply    # build, sign, install, and enable (needs sudo)
./scripts/sudo-watch.sh remove   # return to the system sudo PAM stack
```

The setup combines two narrowly scoped modules:

- [`pam_wtid`](https://github.com/inickt/pam_wtid), pinned to a reviewed commit,
  patches a **copy** of Apple's `pam_tid` policy from Touch ID-only to Touch
  ID-or-Apple-Watch. The script verifies the patch source checksum and ad-hoc
  signs the result before installing it in `/usr/local/lib/pam`.
- [`pam-reattach`](https://github.com/fabianishere/pam_reattach), installed by
  Homebrew, attaches sudo launched inside tmux to the active Aqua session.
  `ignore_ssh` prevents remote tmux clients from triggering a local Watch prompt.

The generated `/etc/pam.d/sudo_local` is included by Apple's standard sudo PAM
stack and survives macOS updates. Run `check` after an OS update: if Apple has
replaced `pam_tid`, it reports drift and `apply` rebuilds the Watch-enabled copy
from the new system module.

Test both paths after applying:

```sh
sudo -k; sudo -v                 # regular Terminal / WezTerm
tmux new-window 'sudo -k; sudo -v; exec "$SHELL" -l'
```

---

## First-time setup checklist

### Setup
- [ ] Run `./scripts/bootstrap.sh`
- [ ] Open VSCode → `Cmd+Shift+P` → `Settings Sync: Turn On` → sign in with GitHub
- [ ] Open nvim (`nvim`) — NvChad auto-installs plugins on first launch

### Personal machine (Intel)
- [ ] Store API keys in Keychain (`security add-generic-password ...`)
- [ ] Run `./scripts/setup-github-signing.sh` to register the signing key on GitHub

## Updating

```sh
cd ~/dotfiles && git pull && brew bundle && stow .
```
