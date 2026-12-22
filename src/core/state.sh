# shellcheck shell=bash
# state.sh — macopt's own files: language setting, history, values to undo.
#
# Rules: plain text, mode 600, written all-or-nothing (temp file in the same
# directory, then mv), read line by line and never sourced. A value read back
# is only a string; the caller checks it against an allowlist before use.

STATE_DIR="${MACOPT_STATE_DIR:-$HOME/Library/Application Support/macopt}"
STATE_HISTORY="$STATE_DIR/history.tsv"
STATE_SAVED="$STATE_DIR/saved.tsv"
STATE_HISTORY_MAX=500

# file_write <file> — replace <file> with stdin. Refuses files or folders that
# belong to someone else (e.g. root, after an old `sudo macopt`).
file_write() {
    local file="$1" dir tmp
    dir="${file%/*}"
    [[ -d "$dir" ]] || mkdir -p -m 700 "$dir" 2>/dev/null || return 1
    [[ -O "$dir" && -w "$dir" ]] || return 1
    [[ ! -e "$file" || -O "$file" ]] || return 1
    # mv would put the new file into a folder of that name, where nothing
    # reads it.
    [[ ! -d "$file" ]] || return 1

    tmp=$(mktemp "$dir/.macopt.XXXXXX") || return 1
    if cat > "$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$file"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}

# state_lock — history.tsv and saved.tsv are read, changed and written whole:
# one macopt at a time, so two windows cannot drop each other's lines. The
# lock is a symlink to the holder's pid ($$, the same inside task_run). One
# left by a macopt that is gone (Ctrl-C, crash), or older than 10 s, is
# removed, by one waiter at a time (.lock.break) that checks it again first.
# 1 after about 7 s, or at once when the folder cannot be written.
# history_add, saved_set and saved_del run in a subshell that ignores Ctrl-C
# (macopt itself still hears it): the terminal sends it to every command of a
# write, which could leave the lock behind, or an empty file with rc 0.
state_lock() {
    local lock="$STATE_DIR/.lock" i
    [[ -d "$STATE_DIR" ]] || mkdir -p -m 700 "$STATE_DIR" 2>/dev/null || return 1
    [[ -O "$STATE_DIR" && -w "$STATE_DIR" ]] || return 1
    # A folder there is not macopt's: ln would make the link inside it.
    [[ -d "$lock" && ! -L "$lock" || -d "$lock.break" && ! -L "$lock.break" ]] && return 1
    for (( i = 0; i < 100; i++ )); do
        ln -sn "$$" "$lock" 2>/dev/null && return 0
        if state_stale "$lock" && ln -sn "$$" "$lock.break" 2>/dev/null; then
            state_stale "$lock" && rm -f "$lock"
            rm -f "$lock.break"
            continue
        fi
        state_stale "$lock.break" && rm -f "$lock.break"
        sleep 0.05
    done
    return 1
}

state_stale() { # state_stale <lock> — 0 when its holder is gone or it is old
    local p age
    # Not a symlink (a plain file): no macopt made it.
    [[ -e "$1" && ! -L "$1" ]] && return 0
    p=$(readlink "$1" 2>/dev/null) || return 1
    age=$(stat -f %m "$1" 2>/dev/null)
    [[ "$age" =~ ^[0-9]+$ ]] && age=$(( $(date +%s) - age )) || age=0
    [[ "$p" =~ ^[0-9]+$ ]] && kill -0 "$p" 2>/dev/null && (( age <= 10 )) && return 1
    # Read again: a holder that let go and quit in between left no lock.
    [[ "$(readlink "$1" 2>/dev/null)" == "$p" ]]
}

state_unlock() {
    [[ "$(readlink "$STATE_DIR/.lock" 2>/dev/null)" == "$$" ]] && rm -f "$STATE_DIR/.lock"
    return 0
}

tilde() { # tilde <path> — shorter on screen: $HOME becomes ~
    case "$1" in
        "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
        *) printf '%s' "$1" ;;
    esac
}

# ---------------------------------------------------------------- language
config_read_lang() {
    local line
    [[ -f "$MACOPT_CONFIG" && -r "$MACOPT_CONFIG" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        case "$line" in
            MACOPT_LANG=en|MACOPT_LANG=vi|MACOPT_LANG=zh)
                printf '%s' "${line#MACOPT_LANG=}"
                return 0 ;;
        esac
    done < "$MACOPT_CONFIG"
    return 1
}

config_write_lang() {
    printf 'MACOPT_LANG=%s\n' "$1" | file_write "$MACOPT_CONFIG"
}

# ---------------------------------------------------------------- history
# One line per run: <epoch> TAB <item key> TAB <action key> TAB <exit code>
history_add() ( # history_add <item key> <action key> <exit code>
    trap '' INT # see state_lock
    local line rc
    # An unreadable file would be replaced by just the new line.
    [[ ! -e "$STATE_HISTORY" || -r "$STATE_HISTORY" ]] || return 1
    printf -v line '%s\t%s\t%s\t%s' "$(date +%s)" "$1" "$2" "$3"
    state_lock || return 1
    {
        [[ -f "$STATE_HISTORY" ]] && history_keep
        printf '%s\n' "$line"
    } | file_write "$STATE_HISTORY"
    rc=$?
    state_unlock
    return "$rc"
)

# history_keep — the lines that stay when one is added: the newest ones and,
# of the older ones, each item's last Apply or Undo that worked, by which
# Quick optimize knows the user's own choice (qo_chosen).
history_keep() {
    awk -F '\t' -v max="$(( STATE_HISTORY_MAX - 1 ))" '
        { line[NR] = $0 }
        $4 == 0 && ($3 == "K_act_apply" || $3 == "K_act_undo") { item[NR] = $2; last[$2] = NR }
        END { for (i = 1; i <= NR; i++) if (i > NR - max || ((i in item) && last[item[i]] == i)) print line[i] }' \
        "$STATE_HISTORY"
}

# history_lines <count> — newest first; malformed lines are skipped.
history_lines() {
    [[ -f "$STATE_HISTORY" ]] || return 0
    tail -n "$1" "$STATE_HISTORY" | tail -r | grep -E \
        $'^[0-9]+\tK_[A-Za-z0-9_]+\tK_[A-Za-z0-9_]+\t[0-9]+$'
}

# ---------------------------------------------------------------- saved values
# The value a setting had before macopt changed it, so it can be put back.
# <key> TAB <value>; both limited to [A-Za-z0-9_.-].
# saved_get <key> — prints the value and leaves it in SAVED_VAL; 1, and "" there,
# when absent or malformed. What forgets a value it finds absent or unusable
# goes by SAVED_VAL, not by a $( ): in an action a Ctrl-C ends the $( ) and not
# macopt, and its empty answer would pass for an absent value.
saved_get() {
    local k v
    SAVED_VAL=""
    [[ -f "$STATE_SAVED" ]] || return 1
    while IFS=$'\t' read -r k v || [[ -n "$k" ]]; do
        [[ "$k" == "$1" ]] || continue
        [[ "$v" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
        SAVED_VAL="$v"
        printf '%s' "$v"
        return 0
    done 2>/dev/null < "$STATE_SAVED"   # not readable: see saved_unread
    return 1
}

# saved_unread — 0 when what is kept cannot be read: a file or folder of
# another owner, e.g. after a home folder was copied back as root. saved_get
# finds nothing then, which is not the same as nothing kept.
saved_unread() {
    [[ -e "$STATE_SAVED" && ! -r "$STATE_SAVED" ]] || [[ -d "$STATE_DIR" && ! -x "$STATE_DIR" ]]
}

# undo_none — why an Undo row is greyed out
undo_none() { if saved_unread; then t K_mf_unread; else t K_ds_no_undo; fi; }

saved_set() ( # saved_set <key> <value>
    trap '' INT # see state_lock
    local rc
    [[ "$1" =~ ^[A-Za-z0-9_.-]+$ && "$2" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    # Unreadable: stop, rather than write a file missing the other keys.
    [[ ! -e "$STATE_SAVED" || -r "$STATE_SAVED" ]] || return 1
    state_lock || return 1
    {
        saved_others "$1"
        printf '%s\t%s\n' "$1" "$2"
    } | file_write "$STATE_SAVED"
    rc=$?
    state_unlock
    return "$rc"
)

saved_del() ( # saved_del <key>
    trap '' INT # see state_lock
    local rc
    [[ -f "$STATE_SAVED" ]] || return 0
    [[ -r "$STATE_SAVED" ]] || return 1
    state_lock || return 1
    saved_others "$1" | file_write "$STATE_SAVED"
    rc=$?
    state_unlock
    return "$rc"
)

saved_others() { # every well-formed line except <key>
    [[ -f "$STATE_SAVED" ]] || return 0
    grep -E $'^[A-Za-z0-9_.-]+\t[A-Za-z0-9_.-]+$' "$STATE_SAVED" \
        | awk -F '\t' -v k="$1" '$1 != k'
}
