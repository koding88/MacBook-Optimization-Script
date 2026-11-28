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

    tmp=$(mktemp "$dir/.macopt.XXXXXX") || return 1
    if cat > "$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$file"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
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
    [[ -f "$MACOPT_CONFIG" ]] || return 1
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
history_add() { # history_add <item key> <action key> <exit code>
    local line
    # An unreadable file would be replaced by just the new line.
    [[ ! -e "$STATE_HISTORY" || -r "$STATE_HISTORY" ]] || return 1
    printf -v line '%s\t%s\t%s\t%s' "$(date +%s)" "$1" "$2" "$3"
    {
        [[ -f "$STATE_HISTORY" ]] && tail -n "$(( STATE_HISTORY_MAX - 1 ))" "$STATE_HISTORY"
        printf '%s\n' "$line"
    } | file_write "$STATE_HISTORY"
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
saved_get() { # saved_get <key> — prints the value; 1 when absent or malformed
    local k v
    [[ -f "$STATE_SAVED" ]] || return 1
    while IFS=$'\t' read -r k v || [[ -n "$k" ]]; do
        [[ "$k" == "$1" ]] || continue
        [[ "$v" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
        printf '%s' "$v"
        return 0
    done < "$STATE_SAVED"
    return 1
}

saved_set() { # saved_set <key> <value>
    [[ "$1" =~ ^[A-Za-z0-9_.-]+$ && "$2" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    # Unreadable: stop, rather than write a file missing the other keys.
    [[ ! -e "$STATE_SAVED" || -r "$STATE_SAVED" ]] || return 1
    {
        saved_others "$1"
        printf '%s\t%s\n' "$1" "$2"
    } | file_write "$STATE_SAVED"
}

saved_del() { # saved_del <key>
    [[ -f "$STATE_SAVED" ]] || return 0
    [[ -r "$STATE_SAVED" ]] || return 1
    saved_others "$1" | file_write "$STATE_SAVED"
}

saved_others() { # every well-formed line except <key>
    [[ -f "$STATE_SAVED" ]] || return 0
    grep -E $'^[A-Za-z0-9_.-]+\t[A-Za-z0-9_.-]+$' "$STATE_SAVED" \
        | awk -F '\t' -v k="$1" '$1 != k'
}
