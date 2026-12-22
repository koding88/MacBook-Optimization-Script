# kind: read
# Quick optimize (key O) on fake commands: what the plan says and which steps
# it holds, and what it does when a value cannot be read. The write case
# quickopt runs the whole of it on a real Mac.
#  1. Before y, one sentence names what the picked steps delete for good.
#  2. Hard drive protection that is off is offered, whatever was done with it
#     in macopt before; not when only one power source has it off.
#  3. A setting is changed only when each value that will be written was read
#     and kept for undo.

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
    *kern.boot*) [[ ! -f "$CASE_OUT/noboot" ]] && echo 00000000-1111-2222-3333-444444444444 ;;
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

# 2. Hard drive protection. The history says it was turned on in macopt.
now on on 3 0 0
printf '1700000000\tK_it_sms\tK_act_apply\t0\n' > "$MACOPT_STATE_DIR/history.tsv"
out=$(o tweak : <<< $'0\n' | flat)
check "protection off: offered, though it was once turned on in macopt" \
    eval '[[ "$out" == *"$(txt K_qo_s_sms)"* && "$out" != *"Left out, because you set it"* ]]'
now on on 3 0 1
out=$(o tweak : <<< $'\n' | flat)
check "off on battery only: not offered" grep -qF "$(txt K_qo_none)" <<< "$out"
left=$(run sms)
check "off on battery only by now: left alone, no wrong reason, nothing kept" \
    eq "$(state) / $(kept) / $left" "on on 3 01 /  / $sms"

# 3. Every value known: all kept, all written.
now off on 2 0 0
left=$(run spl tcp sms)
check "all known: written" eq "$(state) / $left" "on on 3 11 / "
check "all known: each kept" eq "$(kept)" \
    "spl.root=off spl.data=on tcp.delayed_ack=2 tcp.boot=00000000-1111-2222-3333-444444444444 sms.value=0 "
now err off 2 0 0; : > "$CASE_OUT/noboot"
left=$(run spl tcp)
check "one volume, or the boot, unknown: nothing written, nothing kept" eq "$(state) / $(kept)" "err off 2 00 / "
check "one volume, or the boot, unknown: says so" \
    eq "$left" "Cleanup › Spotlight · $unread"$'\n'"Network › $(txt K_it_tcp) · $unread"
