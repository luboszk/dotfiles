#!/usr/bin/env bash
# Configure sudo for Touch ID / Apple Watch, including from local tmux panes.
#
#   ./scripts/sudo-watch.sh check   # read-only drift report
#   ./scripts/sudo-watch.sh apply   # build, sign, install, and enable
#   ./scripts/sudo-watch.sh remove  # remove only this script's PAM configuration
set -euo pipefail

WTID_REPO="https://github.com/inickt/pam_wtid.git"
WTID_COMMIT="55fafdc892fb0ee019b2a4806fee991961f8785b"
WTID_PATCH_SHA256="04ed889e489cd1e107c3ddf4d98b5c21eb3e6e04891505126dc58d1b081774ec"

PAM_DIR="/usr/local/lib/pam"
WTID_MODULE="$PAM_DIR/pam_wtid.so.2"
REATTACH_MODULE="$PAM_DIR/pam_reattach.so"
SOURCE_HASH="$PAM_DIR/pam_wtid.source.sha256"
SUDO_PAM="/etc/pam.d/sudo"
SUDO_LOCAL="/etc/pam.d/sudo_local"
SYSTEM_TID="/usr/lib/pam/pam_tid.so.2"

if [[ -t 1 ]]; then
  RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; RST=$'\033[0m'
else
  RED=; GRN=; YEL=; RST=
fi
DRIFT=0
ok()    { printf "  ${GRN}ok${RST}    %s\n" "$1"; }
drift() { printf "  ${RED}DRIFT${RST} %s\n" "$1"; DRIFT=1; }
note()  { printf "  ${YEL}note${RST}  %s\n" "$1"; }
die()   { printf "  ${RED}error${RST} %s\n" "$1" >&2; exit 1; }

sha256() { shasum -a 256 "$1" | awk '{print $1}'; }
brew_has_reattach() { [[ -d "$(brew --cellar 2>/dev/null)/pam-reattach" ]]; }

write_config() {
  local path=$1
  printf '%s\n' \
    '# sudo_local: managed by ~/dotfiles/scripts/sudo-watch.sh' \
    '# Reattach local tmux sudo to Aqua; never trigger local auth from SSH.' \
    'auth       optional       pam_reattach.so ignore_ssh' \
    '# Apple pam_tid uses Touch ID only; pam_wtid changes the policy to biometrics-or-Watch.' \
    'auth       sufficient     pam_wtid.so' > "$path"
}

config_is_managed() {
  [[ -f $SUDO_LOCAL ]] || return 1
  local auth_lines auth_count
  auth_lines=$(grep -E '^[[:space:]]*auth[[:space:]]' "$SUDO_LOCAL" || true)
  auth_count=$(printf '%s\n' "$auth_lines" | sed '/^[[:space:]]*$/d' | wc -l | xargs)
  [[ $auth_count == 2 ]] &&
    grep -Eq '^auth[[:space:]]+optional[[:space:]]+pam_reattach\.so[[:space:]]+ignore_ssh[[:space:]]*$' "$SUDO_LOCAL" &&
    grep -Eq '^auth[[:space:]]+sufficient[[:space:]]+pam_wtid\.so[[:space:]]*$' "$SUDO_LOCAL"
}

check() {
  [[ $(uname -s) == Darwin ]] || die 'macOS is required'

  if command -v brew >/dev/null && brew_has_reattach; then
    ok "Homebrew pam-reattach installed"
  else
    drift 'Homebrew pam-reattach is not installed'
  fi

  if grep -Eq '^auth[[:space:]]+include[[:space:]]+sudo_local[[:space:]]*$' "$SUDO_PAM"; then
    ok "$SUDO_PAM includes sudo_local"
  else
    drift "$SUDO_PAM does not include sudo_local"
  fi

  local module
  for module in "$REATTACH_MODULE" "$WTID_MODULE"; do
    if [[ ! -f $module ]]; then
      drift "$module is missing"
    elif ! codesign --verify --strict "$module" >/dev/null 2>&1; then
      drift "$module has an invalid or missing code signature"
    elif [[ $(stat -f '%Su:%Sg %Lp' "$module") != 'root:wheel 444' ]]; then
      drift "$module ownership/mode is $(stat -f '%Su:%Sg %Lp' "$module") (want root:wheel 444)"
    else
      ok "$module is signed and root-owned"
    fi
  done

  if [[ ! -f $SOURCE_HASH ]]; then
    drift "$SOURCE_HASH is missing"
  elif [[ $(<"$SOURCE_HASH") != "$(sha256 "$SYSTEM_TID")" ]]; then
    drift 'Apple pam_tid changed (usually after a macOS update); re-run apply'
  else
    ok 'pam_wtid was built from the current Apple pam_tid module'
  fi

  if config_is_managed; then
    local reattach_line wtid_line
    reattach_line=$(grep -n -m1 '^[[:space:]]*auth.*pam_reattach\.so' "$SUDO_LOCAL" | cut -d: -f1)
    wtid_line=$(grep -n -m1 '^[[:space:]]*auth.*pam_wtid\.so' "$SUDO_LOCAL" | cut -d: -f1)
    if (( reattach_line < wtid_line )); then
      ok "$SUDO_LOCAL enables reattach before Touch ID / Watch"
    else
      drift "$SUDO_LOCAL has the PAM modules in the wrong order"
    fi
  else
    drift "$SUDO_LOCAL is missing the managed PAM entries"
  fi

  if [[ $DRIFT == 0 ]]; then
    printf '\n%s\n' "${GRN}No drift.${RST}"
  else
    printf '\n%s\n' "${RED}Drift detected.${RST} Run: ./scripts/sudo-watch.sh apply"
  fi
  return "$DRIFT"
}

apply() {
  [[ $(uname -s) == Darwin ]] || die 'macOS is required'
  command -v brew >/dev/null || die 'Homebrew is required; run scripts/bootstrap.sh first'
  command -v git >/dev/null || die 'git is required'
  command -v python3 >/dev/null || die 'python3 is required'
  command -v objdump >/dev/null || die 'Xcode Command Line Tools are required'
  grep -Eq '^auth[[:space:]]+include[[:space:]]+sudo_local[[:space:]]*$' "$SUDO_PAM" || \
    die "$SUDO_PAM does not include sudo_local; refusing to modify the system PAM stack"

  brew_has_reattach || brew install pam-reattach

  # Refuse to overwrite an unrelated local PAM policy.
  if [[ -f $SUDO_LOCAL ]] && grep -Eq '^[[:space:]]*auth[[:space:]]' "$SUDO_LOCAL" && ! config_is_managed; then
    die "$SUDO_LOCAL contains unmanaged auth entries; review it manually before applying"
  fi

  local tmp repo reattach_src source_digest
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/sudo-watch.XXXXXX")
  # Expand the function-local path while installing the trap. At process exit
  # the function scope is gone, and referencing $tmp then would fail under -u.
  trap "rm -rf $(printf '%q' "$tmp")" EXIT
  repo="$tmp/pam_wtid"

  note "fetching pinned pam_wtid commit $WTID_COMMIT"
  git init -q "$repo"
  git -C "$repo" remote add origin "$WTID_REPO"
  git -C "$repo" fetch -q --depth 1 origin "$WTID_COMMIT"
  git -C "$repo" checkout -q --detach FETCH_HEAD
  [[ $(sha256 "$repo/patch.py") == "$WTID_PATCH_SHA256" ]] || die 'pinned pam_wtid patch.py checksum mismatch'

  note 'patching a copy of Apple pam_tid: LocalAuthentication policy 1 -> 4'
  python3 "$repo/patch.py" "$SYSTEM_TID" "$tmp/pam_wtid.so"
  codesign --force -s - "$tmp/pam_wtid.so"
  codesign --verify --strict "$tmp/pam_wtid.so"

  reattach_src="$(brew --prefix pam-reattach)/lib/pam/pam_reattach.so"
  [[ -f $reattach_src ]] || die "Homebrew pam_reattach module not found at $reattach_src"
  cp "$reattach_src" "$tmp/pam_reattach.so"
  codesign --force -s - "$tmp/pam_reattach.so"
  codesign --verify --strict "$tmp/pam_reattach.so"

  source_digest=$(sha256 "$SYSTEM_TID")
  printf '%s' "$source_digest" > "$tmp/pam_wtid.source.sha256"
  write_config "$tmp/sudo_local"

  note 'installing root-owned PAM modules and sudo_local (sudo required)'
  sudo install -d -o root -g wheel -m 755 "$PAM_DIR"
  sudo install -o root -g wheel -m 444 "$tmp/pam_wtid.so" "$WTID_MODULE"
  sudo install -o root -g wheel -m 444 "$tmp/pam_reattach.so" "$REATTACH_MODULE"
  sudo install -o root -g wheel -m 444 "$tmp/pam_wtid.source.sha256" "$SOURCE_HASH"
  sudo install -o root -g wheel -m 444 "$tmp/sudo_local" "$SUDO_LOCAL"

  printf '\n'
  check
  rm -rf "$tmp"
  trap - EXIT
  note 'live test: run `sudo -k; sudo -v` in Terminal and in a new local tmux pane'
}

remove() {
  if [[ -f $SUDO_LOCAL ]] && ! config_is_managed; then
    die "$SUDO_LOCAL is not managed by this script; refusing to remove it"
  fi
  note 'removing dotfiles-managed sudo authentication files (sudo required)'
  [[ -e $SUDO_LOCAL ]] && sudo rm "$SUDO_LOCAL"
  [[ -e $WTID_MODULE ]] && sudo rm "$WTID_MODULE"
  [[ -e $REATTACH_MODULE ]] && sudo rm "$REATTACH_MODULE"
  [[ -e $SOURCE_HASH ]] && sudo rm "$SOURCE_HASH"
  ok 'removed; password and the system sudo PAM stack are unchanged'
}

case "${1:-check}" in
  check|diff) check ;;
  apply) apply ;;
  remove) remove ;;
  *) echo "usage: $0 {check|apply|remove}" >&2; exit 2 ;;
esac
