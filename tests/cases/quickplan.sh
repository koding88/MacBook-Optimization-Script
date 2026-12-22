# kind: read
# Quick optimize (key O) on fake commands: what the plan says and which steps
# it holds, and what it does when a value cannot be read. The write case
# quickopt runs the whole of it on a real Mac.
#  1. Before y, one sentence names what the picked steps delete for good.

. tests/fake.sh
txt() { app "t $1" < /dev/null; }
# flat — the screen as one line, however it is wrapped
flat() { tr '\n' ' ' | tr -d '│' | tr -s ' '; }
# STUB: a scan that finds nothing; a check puts back the parts it is about.
STUB='for f in tweak cache logs fw dev inst ui; do eval "qo_scan_$f() { :; }"; done; QO_CONF=0'
o() { app "$STUB; $1; screen_quick_opt" 2>&1; }

# 1. Every step that deletes, then without the caches (1), the logs (2) and
# the developer caches (3): the sentence follows what is picked, and goes.
out=$(o '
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
