# kind: read
# alone: it reads the real Mac on every screen, and has its own WALK_JOBS
# Open every item of every group and go back, then About, History, Put
# everything back and Quick optimize (their lists, not confirmed) and Update
# (a checkout: it only names the git command), in each language of
# $WALK_LANGS (default all three) at each width of $WALK_COLS (default 78
# and 50).
# Nothing is confirmed. Four items act as soon as they open (a report file on
# the Desktop, a speed test, sudo for DNS and Wi-Fi); they are opened on CI
# only.
# WALK_JOBS=2 to 4 walks that many side by side (unset, or anything else:
# one at a time).
export HOME="$REAL_HOME"
WALK_CI_ONLY=" K_it_report K_it_netq K_it_dns K_it_wifi "

walk_steps() {
    local g k last="" i=0
    printf 'timeout 180\n'
    while IFS='|' read -r g k; do
        [[ "$g" == "$last" ]] || { last=$g; i=0; }
        i=$(( i + 1 ))
        if [[ "${GITHUB_ACTIONS:-}" != true && "$WALK_CI_ONLY" == *" $k "* ]]; then
            continue
        fi
        printf 'key %s\nkey %s\nhome\n' "$g" "$i"
    done < <(sed -n 's/^[[:space:]]*"\([1-9]\)|\([A-Za-z_]*\)|.*/\1|\2/p' src/menu.sh)
    printf 'key a\nhome\nkey h\nhome\nkey r\nhome\nkey o\nhome\nkey u\nhome\nkey q\n'
}

# Side by side, each walk is its own macopt with its own state folder (so its
# History screen shows only its own runs) and its output kept in a file. A
# check in a background child would be lost: the walk only returns its
# status, and walk_end shows the outputs and makes the checks here, in order,
# once the batch is done. A walk's progress is in its file until then.
# Ctrl-C does not reach them (a script's background jobs ignore it): an
# interrupted run leaves them to finish.
walk_jobs=1 walk_pids="" walk_names=""
case "${WALK_JOBS:-}" in 2|3|4) walk_jobs=$WALK_JOBS ;; esac
walk() { # walk <lang> <cols>
    if (( walk_jobs == 1 )); then
        check "walk $1 $2" drive "$1" "$2" < <(walk_steps)
        return
    fi
    MACOPT_STATE_DIR="$CASE_OUT/state.$1.$2" drive "$1" "$2" < <(walk_steps) \
        > "$CASE_OUT/walk.$1.$2.out" 2>&1 &
    walk_pids="$walk_pids $!" walk_names="$walk_names $1.$2"
    DRIVE_N=$(( DRIVE_N + 1 ))   # the child took this number for its log
    set -- $walk_pids
    (( $# < walk_jobs )) || walk_end
}
walk_end() { # walk_end — wait for the walks started; show and check each
    local p rc
    set -- $walk_names
    for p in $walk_pids; do
        wait "$p"
        rc=$?
        cat "$CASE_OUT/walk.$1.out"
        check "walk ${1%.*} ${1#*.}" test "$rc" -eq 0
        shift
    done
    walk_pids="" walk_names=""
}

for lang in ${WALK_LANGS:-en vi zh}; do
    for cols in ${WALK_COLS:-78 50}; do
        walk "$lang" "$cols"
    done
done
# Right after the loop: it waits for and checks the last batch.
walk_end

# Without a UTF-8 locale (LANG=C, or SSH from Linux with C.UTF-8) text cut to
# fit must still end on whole characters: tools/width.py fails on a broken
# one. The groups and About, in Vietnamese at 50 columns.
c_steps() {
    printf 'timeout 180\n'
    printf 'key %s\nhome\n' 1 2 3 4 5 6 7 8 9 a
    printf 'key q\n'
}
LC_ALL=C check "walk vi 50 under LC_ALL=C" drive vi 50 < <(c_steps)
