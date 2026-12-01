# shellcheck shell=bash
# lib.sh — helpers for tests/cases. tests/run.sh sources it in a subshell per
# case, with CASE (the case name) and CASE_OUT (its output folder) set. Each
# case gets its own macopt state folder, so history and saved values start
# empty.

export MACOPT_STATE_DIR="$CASE_OUT/state"
export LANG="${LANG:-en_US.UTF-8}"
FAILS=0
DRIVE_N=0

# drive [lang] [cols] — type the steps on stdin into macopt (tests/drive.py).
# Fails on a timeout, a non-zero exit, a shell error, or a line wider than
# <cols>.
drive() {
    local lang="${1:-en}" cols="${2:-78}" log
    DRIVE_N=$(( DRIVE_N + 1 ))
    log="$CASE_OUT/drive$DRIVE_N.$lang.$cols.log"
    printf '…    %s %s at %s columns (%s)\n' "$CASE" "$lang" "$cols" "$(date +%H:%M:%S)"
    if ! python3 tests/drive.py "$log" "$cols" "$lang"; then
        show_log "$log"
        return 1
    fi
    if ! python3 tools/width.py "$cols" "$log" > "$log.width"; then
        grep OVER "$log.width" | head -5
        return 1
    fi
    if grep -aqE 'unbound variable|command not found|syntax error|bad array subscript' "$log"; then
        grep -aE 'unbound variable|command not found|syntax error|bad array subscript' "$log" | head -5
        return 1
    fi
    return 0
}

# show_log <log> — its last lines, colours stripped
show_log() {
    sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$1" | tr '\r' '\n' | grep -av '^[[:space:]]*$' | tail -40
}

# skip <reason> — the case does not apply on this Mac: stop it here. It counts
# as skipped, or as failed when a check already failed.
skip() {
    printf 'skip %s\n' "$*"
    exit $(( FAILS > 0 ? 1 : 77 ))
}

# finder_trash_ok — Finder moves a probe file to the Trash, trying for up to
# 2 minutes. On macos-26-intel, Finder relaunched by an earlier case can
# answer "get name" yet refuse "delete" with "Application isn't running"
# (-600) for many minutes (runs 46398744207, 46552180233).
finder_trash_ok() {
    local f="$HOME/macopt-trash-probe-$$" n
    : > "$f" || return 1
    for (( n = 0; n < 12; n++ )); do
        if osascript -e 'with timeout of 10 seconds' \
            -e "tell application \"Finder\" to delete (POSIX file \"$f\" as alias)" \
            -e 'end timeout' > /dev/null 2>&1 && [[ ! -e "$f" ]]; then
            rm -f "$HOME/.Trash/${f##*/}"*
            return 0
        fi
        sleep 5
    done
    rm -f "$f"
    return 1
}

# check <what> <command...> — run it; print ok or FAIL and count failures
check() {
    local what="$1"
    shift
    if "$@"; then
        printf 'ok   %s\n' "$what"
    else
        printf 'FAIL %s\n' "$what"
        FAILS=$(( FAILS + 1 ))
    fi
}

eq() { # eq <got> <want>
    [[ "$1" == "$2" ]] && return 0
    printf '     got "%s", want "%s"\n' "$1" "$2"
    return 1
}

# last_rc <item key> — the exit code macopt recorded for that item's last run
last_rc() {
    awk -F '\t' -v k="$1" '$2 == k { rc = $4 } END { print rc }' "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null
}

# menu_counts — "<group> <number of items>" for each group, from src/menu.sh
menu_counts() {
    sed -n 's/^[[:space:]]*"\([1-9]\)|.*/\1/p' src/menu.sh | uniq -c | awk '{ print $2, $1 }'
}
