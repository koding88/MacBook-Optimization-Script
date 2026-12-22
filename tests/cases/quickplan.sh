# kind: read
# Quick optimize (key O) on fake commands: what the plan says and which steps
# it holds, and what it does when a value cannot be read. The write case
# quickopt runs the whole of it on a real Mac.
#  1. Before y, one sentence names what the picked steps delete for good.
#  2. A setting is changed only when each value that will be written was read
#     and kept for undo; hard drive protection that only one power source has
#     off is not, since a single value is kept.
#  3. Hard drive protection that is off is offered, whatever was done with it
#     in macopt before.
#  4. Ctrl-C while the next action reads its values: it does not start.

. tests/fake.sh
txt() { app "t $1" < /dev/null; }
# flat — the screen as one line, however it is wrapped
flat() { tr '\n' ' ' | tr -d '│' | tr -s ' '; }
# o <parts> <code> — the screen; of the scan only <parts> look at the fakes,
# the rest finds nothing or is what <code> says.
o() {
    app "for f in tweak cache logs fw dev inst ui; do
        [[ ' $1 ' == *\" \$f \"* ]] || eval \"qo_scan_\$f() { :; }\"
    done; QO_CONF=0; $2; screen_quick_opt" 2>&1
}

# 1. Every step that deletes, then without the caches (1), the logs (2) and
# the developer caches (3): the sentence follows what is picked, and goes.
out=$(o "" '
qo_scan_cache() { qo_add cache 0 "1 MB"; }
qo_scan_logs() { qo_add logs 0 "1 MB"; }
qo_scan_dev() {
    local i
    DC_SEL=(); for (( i = 0; i < ${#DC_IDS[@]}; i++ )); do case "${DC_IDS[i]}" in npm|brew|dd|sim) DC_SEL[${#DC_SEL[@]}]=$i ;; esac; done
    qo_add dev 0 "1 MB"
}
qo_scan_inst() { qo_add inst 0 "1 MB"; }' <<< $'1\n2\n3\n0\n')
gone="Deleted for good once you type y:"
frame() { awk -v n="$1" '/❯/ { n--; next } n == 1' <<< "$out" | flat; } # the plan before the n-th answer
said() { frame "$1" | sed -n "s/.*$gone \([^.]*\)\..*/\1/p"; }
check "all picked: caches, logs, developer caches, Homebrew's old versions, test results, simulators" \
    eq "$(said 1)" "app caches, old logs, developer caches, Homebrew's old versions, Xcode's results of past test runs, unavailable simulators with their apps and data"
check "without the caches" eq "$(said 2 | cut -d, -f1)" "old logs"
check "without the logs" eq "$(said 3 | cut -d, -f1)" "developer caches"
check "installers only: no such sentence" eval '[[ -z "$(said 4)" ]] && frame 4 | grep -qF "$(txt K_qo_s_inst)"'

# Spotlight's state per volume in $CASE_OUT/spl.root and spl.data (on, off;
# err: mdutil cannot tell), delayed_ack in ack; noboot: this boot's ID cannot
# be read.
export BOOT=00000000-1111-2222-3333-444444444444
fake mdutil '
st() {
    case "$(cat "$CASE_OUT/spl.$1")" in
        on)  echo "	Indexing enabled. " ;;
        off) echo "	Indexing disabled." ;;
        *)   echo "	Error: unknown indexing state." ;;
    esac
}
v() { case "$1" in /) echo root ;; *) echo data ;; esac; }
case "$1" in
    -i) on="$2"; shift 2; for p in "$@"; do printf "%s" "$on" > "$CASE_OUT/spl.$(v "$p")"; done ;;
    -s) if [[ "$2" == -a ]]; then set -- / /System/Volumes/Data; else shift; fi
        for p in "$@"; do echo "$p:"; st "$(v "$p")"; done ;;
esac'
fake sysctl '
a="$CASE_OUT/ack"
case "$*" in
    "-w net.inet.tcp.delayed_ack="*) printf "%s" "${2#*=}" > "$a" ;;
    "-n net.inet.tcp.delayed_ack")   echo "$(cat "$a")" ;;
    net.inet.tcp.delayed_ack*)       echo "net.inet.tcp.delayed_ack: $(cat "$a")" ;;
    *kern.boot*) [[ ! -f "$CASE_OUT/noboot" ]] && echo "$BOOT" ;;
    *) exec /usr/sbin/sysctl "$@" ;;
esac'
now() { # now <root> <data> <delayed_ack> <sms on battery> <sms on adapter>
    printf '%s' "$1" > "$CASE_OUT/spl.root"; printf '%s' "$2" > "$CASE_OUT/spl.data"; printf '%s' "$3" > "$CASE_OUT/ack"
    printf 'Battery Power:\n sms                  %s\nAC Power:\n sms                  %s\n' "$4" "$5" > "$CASE_OUT/pmset.custom"
    rm -rf "$MACOPT_STATE_DIR" "$CASE_OUT/noboot"; mkdir -p "$MACOPT_STATE_DIR"; : > "$CALLS"
}
state() { printf '%s %s %s %s' "$(cat "$CASE_OUT/spl.root")" "$(cat "$CASE_OUT/spl.data")" "$(cat "$CASE_OUT/ack")" \
    "$(awk '$1 == "sms" { printf "%s", $2 }' "$CASE_OUT/pmset.custom")"; }
kept() { tr '\t\n' '= ' 2>/dev/null < "$MACOPT_STATE_DIR/saved.tsv"; }
# run <step>... — these steps of the plan; prints what was left alone
run() {
    app "QO_FAIL=(); QO_LEFT=(); QO_PART=(); QO_DID=0; ACT_BATCH=1; ACT_AUTO=1
        for s in $*; do qo_run \$s; done; for s in \${QO_LEFT[@]+\"\${QO_LEFT[@]}\"}; do echo \"left: \$s\"; done" < /dev/null 2>&1 \
        | sed -n 's/^left: //p'
}
sms="Power & battery › Hard drive protection"; unread=$(txt K_qo_unread)

# 2. Protection off for one power source only.
now on on 3 0 1
out=$(o tweak : <<< $'\n' | flat)
check "off on battery only: not offered" grep -qF "$(txt K_qo_none)" <<< "$out"
left=$(run sms)
check "off on battery only by now: left alone, no wrong reason, nothing kept" \
    eq "$(state) / $(kept) / $left" "on on 3 01 /  / $sms"

# Every value known: all kept, all written. Then one that is not.
now off on 2 0 0
left=$(run spl tcp sms)
check "all known: written" eq "$(state) / $left" "on on 3 11 / "
check "all known: each kept" eq "$(kept)" \
    "spl.root=off spl.data=on tcp.delayed_ack=2 tcp.boot=$BOOT sms.value=0 "
now err off 2 0 0; : > "$CASE_OUT/noboot"
left=$(run spl tcp)
check "one volume, or the boot, unknown: nothing written, nothing kept" eq "$(state) / $(kept)" "err off 2 00 / "
check "one volume, or the boot, unknown: says so" \
    eq "$left" "Cleanup › Spotlight · $unread"$'\n'"Network › $(txt K_it_tcp) · $unread"

# 3 and 4. Ctrl-C at the end of a function that runs in macopt itself, not in a
# step (what its trap does: TASK_STOP=1). What did not start is named once in
# the summary and has no History row; what ended before it is recorded.
stop() { # stop <parts> <function> <condition> [code] — the plan, y, Ctrl-C there; $end: the summary
    out=$(o "$1" "${4:-:}; eval \"real_\$(declare -f $2)\"; $2() { real_$2 \"\$@\"; local r=\$?; $3 && TASK_STOP=1; return \$r; }" <<< $'y\n\n')
    rc=$?
    end=$(flat <<< "${out##*╭}")
    ran=$(awk -F '\t' '$3 == "K_act_qo" { printf "%s %s ", $2, $4 }' "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null)
}
not=$(txt K_task_not_started)
now on on 2 0 0
printf '1700000000\tK_it_sms\tK_act_apply\t0\n' > "$MACOPT_STATE_DIR/history.tsv" # turned on in macopt once
stop tweak pm_read '(( ACT_BATCH == 1 ))'
plan=$(flat <<< "${out%%❯*}")
check "protection off: offered, though it was once turned on in macopt" \
    eval '[[ "$plan" == *"$(txt K_qo_s_sms)"* && "$plan" != *"Left out, because you set it"* ]]'
check "Ctrl-C before a step: not written, not kept, no History row" \
    eq "$(state) / $(kept) / $ran" "on on 3 00 / tcp.delayed_ack=2 tcp.boot=$BOOT  / K_it_tcp 0 "
check "Ctrl-C before a step: named as not started, not Done, quits with 130" \
    eval '[[ "$end" == *"$sms · $not"* && "$end" != *"$(txt K_done)"* && $rc -eq 130 ]]'
now off on 2 0 0
stop tweak spl_read '[[ "$CUR_ITEM" == K_it_spot ]]'
check "Ctrl-C in an action that has written nothing yet: none written, none kept, no History" \
    eq "$(state) / $(kept) / $ran" "off on 2 00 /  / "
check "Ctrl-C in an action that has written nothing yet: each named as not started" \
    eval '[[ "$end" == *"Spotlight · $not"*" · $not"*" · $not"* && $rc -eq 130 ]]'
# The signal itself, once a value is kept and before anything is written (a
# Ctrl-C there quit macopt at once and left the record).
now off on 2 0 0
out=$(python3 -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execv("/bin/bash", ["bash", "-c", ". tests/fake.sh && app_load && eval \"$1\"", "app", sys.argv[1]])' \
    'for f in cache logs fw dev inst ui; do eval "qo_scan_$f() { :; }"; done; QO_CONF=0
    eval "real_$(declare -f saved_set)"; saved_set() { real_saved_set "$@"; local r=$?; kill -INT $$; return $r; }
    screen_quick_opt' <<< $'y\n\n' 2>&1); rc=$?
check "Ctrl-C while a value is kept: nothing written, nothing left to undo" eq "$(state) / $(kept) / $rc" "off on 2 00 /  / 130"
check "Ctrl-C while a value is kept: the summary names what did not start" \
    eval 'flat <<< "${out##*╭}" | grep -qF "Spotlight · $not"'
rm -rf "$MACOPT_STATE_DIR"; mkdir -p "$MACOPT_STATE_DIR"
stop ui tw_steps true 'PLAT_OS=1500; TW_REC=(g.NSWindowResizeTime dock.mineffect)'
check "Ctrl-C between two actions of a step: the second is not opened (named once), and has no History row" \
    eq "$(grep -cF "Interface › Dock" <<< "$out") $ran" "1 K_it_anim 0 "
check "Ctrl-C between two actions of a step: named as not started, not as failed" \
    eval '[[ "$end" == *"Interface › Dock · $not"* && "$end" != *"steps did not work"* && $rc -eq 130 ]]'
