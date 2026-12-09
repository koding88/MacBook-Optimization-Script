# shellcheck shell=bash
# lib.sh — helpers for tests/cases. tests/run.sh sources it in a subshell per
# case, with CASE (the case name) and CASE_OUT (its output folder) set. Each
# case gets its own macopt state folder, so history and saved values start
# empty.

export MACOPT_STATE_DIR="$CASE_OUT/state"
# macopt never asks GitHub for a new version on its own during tests.
export MACOPT_NO_UPDATE_CHECK=1
export LANG="${LANG:-en_US.UTF-8}"
FAILS=0
DRIVE_N=0

# drive [lang] [cols] — type the steps on stdin into macopt (tests/drive.py).
# Fails on a timeout, a non-zero exit, a shell error, or a line wider than
# <cols>. A shell error does not always stop the step it is in, and a step
# run by task_run prints into a log the screen never shows: macopt copies
# those logs to <log>.task (MACOPT_TEST_ERRLOG), and bash's own messages
# ("<file>: line N: ...") are looked for there and on the screen.
drive() {
    local lang="${1:-en}" cols="${2:-78}" log
    DRIVE_N=$(( DRIVE_N + 1 ))
    log="$CASE_OUT/drive$DRIVE_N.$lang.$cols.log"
    printf '…    %s %s at %s columns (%s)\n' "$CASE" "$lang" "$cols" "$(date +%H:%M:%S)"
    : > "$log.task"
    if ! MACOPT_TEST_ERRLOG="$log.task" python3 tests/drive.py "$log" "$cols" "$lang"; then
        show_log "$log"
        return 1
    fi
    if ! python3 tools/width.py "$cols" "$log" > "$log.width"; then
        grep OVER "$log.width" | head -5
        return 1
    fi
    # A key with no text in the language shows as itself (t() gives the key);
    # a colour code counts as a word break.
    if LC_ALL=C sed 's/\x1b\[[0-9;?]*[A-Za-z]/ /g' "$log" | grep -aqE '(^|[^A-Za-z0-9_])K_[a-z]+_[A-Za-z0-9_]+'; then
        LC_ALL=C sed 's/\x1b\[[0-9;?]*[A-Za-z]/ /g' "$log" | grep -aoE '(^|[^A-Za-z0-9_])K_[a-z]+_[A-Za-z0-9_]+' | sort -u | head -5
        return 1
    fi
    if grep -aqE 'unbound variable|command not found|syntax error|bad array subscript' "$log"; then
        grep -aE 'unbound variable|command not found|syntax error|bad array subscript' "$log" | head -5
        return 1
    fi
    # Not bash's note on a job that was stopped on purpose ("line N: <pid>
    # Terminated: 15  <command>").
    if grep -ahE '(sh|/macopt): line [0-9]+: ' "$log" "$log.task" \
        | grep -avE ': line [0-9]+: +[0-9]+ Terminated: 15 ' > "$log.err"; then
        head -5 "$log.err"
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

# finder_trash_ok — Finder moves a probe file to the Trash. 0 when it did;
# 1 when Finder stayed unavailable for 2 minutes (not running -600, timed out
# -1712, connection invalid -609); 2 on any other error (e.g. -1743, not
# allowed to control Finder). On macos-26-intel, Finder relaunched by an
# earlier case answered "get name" yet refused "delete" with -600 for many
# minutes (runs 46398744207, 46552180233).
finder_trash_ok() {
    local f="$HOME/macopt-trash-probe-$$" n out
    : > "$f" || return 2
    for (( n = 0; n < 12; n++ )); do
        out=$(osascript -e 'with timeout of 10 seconds' \
            -e "tell application \"Finder\" to delete (POSIX file \"$f\" as alias)" \
            -e 'end timeout' 2>&1)
        if [[ ! -e "$f" ]]; then
            rm -f "$HOME/.Trash/${f##*/}"*
            return 0
        fi
        case "$out" in
            *-600*|*-1712*|*-609*) sleep 5 ;;
            *) printf '     Finder: %s\n' "$out"; rm -f "$f"; return 2 ;;
        esac
    done
    rm -f "$f"
    return 1
}

# need_finder_trash <what> — go on when Finder can move files to the Trash;
# skip the case when it stays unavailable (and leave a CI warning); fail it
# on any other error.
need_finder_trash() {
    finder_trash_ok
    case $? in
        0) return 0 ;;
        1) printf '::warning::%s: %s skipped, Finder would not move a file to the Trash for 2 minutes\n' \
               "$CASE" "$1" >> "$CASE_OUT/warnings"
           skip "$1: Finder would not move a file to the Trash for 2 minutes" ;;
        *) check "Finder moves a file to the Trash" false
           exit 1 ;;
    esac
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
