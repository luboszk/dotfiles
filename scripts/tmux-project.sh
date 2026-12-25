#!/usr/bin/env bash
set -eu

if [[ $1 == move ]]; then
    # Use stable IDs so a rename or renumber cannot change the target.
    target=$(tmux list-sessions -F '#{session_id} #{session_name}' |
        awk -v current="$3" '$1 != current' |
        fzf --with-nth=2.. --prompt='Move window to > ') || exit 0
    exec tmux move-window -s "$2" -t "${target%% *}:"
fi

projects() {
    tmux list-sessions -F '#{session_name}'
    for dir in "$HOME"/src/* "$HOME/dotfiles" "$HOME/qmk_firmware"; do
        [[ -d $dir ]] || continue
        name=${dir##*/}
        # The current Apotrope checkout and the original repo coexist.
        case $name in
            authagents-v2) name=apotrope ;;
            apotrope) name=apotrope-src ;;
        esac
        printf '%s\t%s\n' "${name//./_}" "$dir"
    done
}

# Existing sessions win, including manually named sessions without a directory.
pick=$(projects | awk -F '\t' '!seen[$1]++' | fzf --prompt='Project > ') || exit 0
name=${pick%%$'\t'*}
if [[ $pick == *$'\t'* ]]; then
    tmux new-session -d -s "$name" -c "${pick#*$'\t'}"
fi
exec tmux switch-client -c "$2" -t "=$name:"
