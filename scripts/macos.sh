#!/usr/bin/env bash
# macos.sh — declarative macOS settings, applied and drift-checked from one spec.
#
#   ./scripts/macos.sh check    # read-only: report drift vs desired state (exit 1 if any)
#   ./scripts/macos.sh apply    # converge this machine to the desired state
#   ./scripts/macos.sh diff     # alias for check
#
# The SPEC table below is the single source of truth. `check` and `apply` both
# iterate it, so the applier and the drift report can never disagree.
#
# Settings that aren't plain `defaults` keys (clamshell sleep, screenshot
# hotkeys) live in the SPECIAL section further down and are handled explicitly.
set -uo pipefail

# ---------------------------------------------------------------------------
# SPEC  —  one line per setting:  domain | key | type | desired
#   type: bool | int | float | string | path   (path expands ~ before compare)
# Comment lines (#) and blanks are ignored. Edit freely; check/apply follow.
# ---------------------------------------------------------------------------
read -r -d '' SPEC <<'EOF'
# --- Dock ---
com.apple.dock | autohide                  | bool   | true
com.apple.dock | autohide-delay            | float  | 0
com.apple.dock | autohide-time-modifier    | float  | 0.4
com.apple.dock | mru-spaces                | bool   | false
com.apple.dock | show-recents              | bool   | false
com.apple.dock | tilesize                  | int    | 48
com.apple.dock | minimize-to-application   | bool   | true

# --- Finder ---
com.apple.finder | ShowPathbar             | bool   | true
com.apple.finder | ShowStatusBar           | bool   | true
com.apple.finder | _FXSortFoldersFirst     | bool   | true
com.apple.finder | FXDefaultSearchScope    | string | SCcf
com.apple.finder | FXEnableExtensionChangeWarning | bool | false
com.apple.finder | NewWindowTarget         | string | PfHm

# --- Global / keyboard ---
NSGlobalDomain | AppleShowAllExtensions      | bool | true
NSGlobalDomain | AppleInterfaceStyle         | string | Dark
NSGlobalDomain | KeyRepeat                   | int  | 2
NSGlobalDomain | InitialKeyRepeat            | int  | 15
NSGlobalDomain | ApplePressAndHoldEnabled    | bool | false
NSGlobalDomain | NSAutomaticCapitalizationEnabled     | bool | false
NSGlobalDomain | NSAutomaticPeriodSubstitutionEnabled | bool | false
NSGlobalDomain | NSDocumentSaveNewDocumentsToCloud    | bool | false

# --- Screenshots ---
com.apple.screencapture | location       | path   | ~/Desktop
com.apple.screencapture | target         | string | file
com.apple.screencapture | type           | string | png
com.apple.screencapture | disable-shadow | bool   | true
com.apple.screencapture | show-thumbnail | bool   | true

# --- Misc ---
com.apple.desktopservices | DSDontWriteNetworkStores | bool | true
com.apple.desktopservices | DSDontWriteUSBStores     | bool | true
EOF

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'
else RED=; GRN=; YEL=; DIM=; RST=; fi
DRIFT=0
ok()    { printf "  ${GRN}ok${RST}    %s\n" "$1"; }
drift() { printf "  ${RED}DRIFT${RST} %s\n" "$1"; DRIFT=1; }
note()  { printf "  ${YEL}note${RST}  %s\n" "$1"; }
hdr()   { printf "\n${DIM}== %s ==${RST}\n" "$1"; }

# bool/path values are normalized so `defaults read` output (1/0, expanded ~)
# compares equal to the spec's human-friendly form.
norm() { # norm <type> <value>
  case "$1" in
    bool) case "$2" in true|yes|1) echo 1;; false|no|0) echo 0;; *) echo "$2";; esac ;;
    path) echo "${2/#\~/$HOME}" ;;
    *)    echo "$2" ;;
  esac
}

# ---------------------------------------------------------------------------
# defaults spec loop
# ---------------------------------------------------------------------------
process_spec() { # process_spec <check|apply>
  local mode=$1 line domain key type val cur want
  while IFS='|' read -r domain key type val; do
    domain=$(echo "$domain" | xargs); [[ -z $domain || $domain == \#* ]] && continue
    key=$(echo "$key" | xargs); type=$(echo "$type" | xargs); val=$(echo "$val" | xargs)
    want=$(norm "$type" "$val")
    cur=$(defaults read "$domain" "$key" 2>/dev/null)
    local curn; curn=$(norm "$type" "$cur")
    if [[ $mode == check ]]; then
      if [[ -z $cur ]]; then drift "$domain $key  (unset, want '$val')"
      elif [[ $curn == "$want" ]]; then ok "$domain $key = $val"
      else drift "$domain $key = '$cur'  (want '$val')"; fi
    else # apply
      [[ $curn == "$want" ]] && { ok "$domain $key already = $val"; continue; }
      # map spec type -> real `defaults` write flag and value
      local wflag wval
      case "$type" in
        bool)   wflag=-bool;   [[ $want == 1 ]] && wval=true || wval=false ;;
        int)    wflag=-int;    wval=$want ;;
        float)  wflag=-float;  wval=$want ;;
        path)   wflag=-string; wval=$(norm path "$val") ;;
        *)      wflag=-string; wval=$val ;;
      esac
      defaults write "$domain" "$key" "$wflag" "$wval" && drift_apply "$domain $key -> $val"
    fi
  done <<< "$SPEC"
}
drift_apply() { printf "  ${YEL}set${RST}   %s\n" "$1"; }

# ---------------------------------------------------------------------------
# SPECIAL settings (not plain `defaults` keys)
# ---------------------------------------------------------------------------
SHK_PLIST="$HOME/Library/Preferences/com.apple.symbolichotkeys.plist"
# Screenshot hotkeys. A missing entry = macOS default = enabled with the standard
# binding. If an entry exists, enforce both enabled=true and the expected binding.
# id | ascii | keycode | modifiers | label
# modifiers: 1179648=⌘⇧, 1441792=⌃⌘⇧
read -r -d '' SCREENSHOT_HOTKEY_SPEC <<'EOF'
28 | 35 | 20 | 1179648 | ⌘⇧3 fullscreen → file
29 | 35 | 20 | 1441792 | ⌃⌘⇧3 fullscreen → clipboard
30 | 36 | 21 | 1179648 | ⌘⇧4 selected area → file
31 | 36 | 21 | 1441792 | ⌃⌘⇧4 selected area → clipboard
184 | 37 | 23 | 1179648 | ⌘⇧5 screenshot toolbar
EOF

hotkey_spec_lines() { printf '%s\n' "$SCREENSHOT_HOTKEY_SPEC" | sed '/^[[:space:]]*$/d'; }

hotkey_state() { # echoes enabled|disabled|default
  local s; s=$(/usr/libexec/PlistBuddy -c "Print :AppleSymbolicHotKeys:$1:enabled" "$SHK_PLIST" 2>/dev/null)
  case "$s" in "") echo default;; true|1) echo enabled;; false|0) echo disabled;; *) echo "$s";; esac
}

hotkey_params() { # echoes "ascii keycode modifiers", or "" when absent/default
  local id=$1 a k m
  a=$(/usr/libexec/PlistBuddy -c "Print :AppleSymbolicHotKeys:$id:value:parameters:0" "$SHK_PLIST" 2>/dev/null) || return 0
  k=$(/usr/libexec/PlistBuddy -c "Print :AppleSymbolicHotKeys:$id:value:parameters:1" "$SHK_PLIST" 2>/dev/null) || return 0
  m=$(/usr/libexec/PlistBuddy -c "Print :AppleSymbolicHotKeys:$id:value:parameters:2" "$SHK_PLIST" 2>/dev/null) || return 0
  printf '%s %s %s\n' "$a" "$k" "$m"
}

hotkey_matches() { # hotkey_matches <id> <ascii> <keycode> <modifiers>
  local id=$1 want="$2 $3 $4" cur
  cur=$(hotkey_params "$id")
  [[ -z $cur || $cur == "$want" ]] # missing means macOS default, which matches this spec
}

set_hotkey() { # set_hotkey <id> <ascii> <keycode> <modifiers>
  local id=$1 ascii=$2 keycode=$3 modifiers=$4
  /usr/libexec/PlistBuddy -c "Print :AppleSymbolicHotKeys:$id" "$SHK_PLIST" >/dev/null 2>&1 || \
    /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id dict" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Delete :AppleSymbolicHotKeys:$id:enabled" "$SHK_PLIST" >/dev/null 2>&1 || true
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:enabled bool true" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Delete :AppleSymbolicHotKeys:$id:value" "$SHK_PLIST" >/dev/null 2>&1 || true
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:value dict" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:value:type string standard" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:value:parameters array" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:value:parameters:0 integer $ascii" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:value:parameters:1 integer $keycode" "$SHK_PLIST"
  /usr/libexec/PlistBuddy -c "Add :AppleSymbolicHotKeys:$id:value:parameters:2 integer $modifiers" "$SHK_PLIST"
}

check_specials() {
  hdr "Screenshot hotkeys (⌘⇧3/4/5)"
  local line id ascii keycode modifiers label st
  while IFS='|' read -r id ascii keycode modifiers label; do
    id=$(echo "$id" | xargs); ascii=$(echo "$ascii" | xargs); keycode=$(echo "$keycode" | xargs)
    modifiers=$(echo "$modifiers" | xargs); label=$(echo "$label" | xargs)
    st=$(hotkey_state "$id")
    if [[ $st == disabled ]]; then
      drift "hotkey $id ($label) is DISABLED"
    elif hotkey_matches "$id" "$ascii" "$keycode" "$modifiers"; then
      ok "hotkey $id ($label)"
    else
      drift "hotkey $id has custom binding $(hotkey_params "$id") (want $ascii $keycode $modifiers: $label)"
    fi
  done < <(hotkey_spec_lines)

  hdr "Clamshell / lid-sleep (pmset)"
  local ds; ds=$(pmset -g | awk '/SleepDisabled/{print $2}')
  if [[ ${CLAMSHELL:-0} == 1 ]]; then
    [[ $ds == 1 ]] && ok "disablesleep = 1 (clamshell on battery enabled)" \
                   || drift "disablesleep = ${ds:-0} (want 1; run: apply --clamshell, needs sudo)"
  else
    note "clamshell check skipped — run with CLAMSHELL=1 to enforce disablesleep=1"
  fi
}

apply_specials() {
  hdr "Screenshot hotkeys"
  local changed=0 line id ascii keycode modifiers label st
  while IFS='|' read -r id ascii keycode modifiers label; do
    id=$(echo "$id" | xargs); ascii=$(echo "$ascii" | xargs); keycode=$(echo "$keycode" | xargs)
    modifiers=$(echo "$modifiers" | xargs); label=$(echo "$label" | xargs)
    st=$(hotkey_state "$id")
    if [[ $st == disabled ]] || ! hotkey_matches "$id" "$ascii" "$keycode" "$modifiers"; then
      set_hotkey "$id" "$ascii" "$keycode" "$modifiers" && \
        { drift_apply "hotkey $id -> $label"; changed=1; }
    else ok "hotkey $id already = $label"; fi
  done < <(hotkey_spec_lines)
  [[ $changed == 1 ]] && /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>/dev/null || true

  hdr "Clamshell / lid-sleep"
  if [[ ${CLAMSHELL:-0} == 1 ]]; then
    note "enabling clamshell on battery (sudo):"
    sudo pmset -a disablesleep 1 && drift_apply "pmset disablesleep -> 1"
  else
    note "skipped — re-run as: CLAMSHELL=1 ./scripts/macos.sh apply"
  fi
}

restart_ui() {
  hdr "Restarting affected apps"
  for app in Dock Finder SystemUIServer; do killall "$app" 2>/dev/null && ok "restarted $app" || true; done
}

# ---------------------------------------------------------------------------
main() {
  case "${1:-check}" in
    check|diff)
      hdr "defaults"; process_spec check
      check_specials
      echo
      [[ $DRIFT == 0 ]] && printf "${GRN}No drift.${RST}\n" || printf "${RED}Drift detected.${RST} Run: ./scripts/macos.sh apply\n"
      exit $DRIFT ;;
    apply)
      hdr "defaults"; process_spec apply
      apply_specials
      restart_ui
      printf "\n${GRN}Applied.${RST} Some changes need a logout/login to fully take effect.\n" ;;
    *) echo "usage: $0 {check|apply|diff}" >&2; exit 2 ;;
  esac
}
main "$@"
