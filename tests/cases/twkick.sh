# kind: read
# alone: a stuck Dock and one that quits differ by seconds of clock time
# The restart after a switch (tw_kick): a process that ends on killall is
# left to launchd; one that ignores it (a stuck Dock) is killed after 5 s;
# a PID killall -d lists that is no longer that process is never killed;
# killall failing fails the step, but a process that is not running does not.
# The "Dock" here is sleep run through a link in CASE_OUT, and killall a fake
# that only ever signals that process.

. tests/fake.sh
S="$CASE_OUT/st"; mkdir -p "$S" "$CASE_OUT/bin"
ln -s /bin/sleep "$CASE_OUT/bin/Dock"   # a copied system binary is killed at launch
ln -s /bin/sleep "$CASE_OUT/bin/Other"
# killall -d lists $S/pids as killall does; killall itself does what $S/mode
# says. "gone" is what the real one does, with and without -d, when there is no
# such process.
fake killall '
if [[ "$(cat "'"$S"'/mode")" == gone ]]; then
    echo "No matching processes belonging to you were found" >&2
    exit 1
fi
if [[ "$1" == -d ]]; then
    for p in $(cat "'"$S"'/pids" 2>/dev/null); do printf "sig:15, cmd:%s, pid:%s, dev:0xffffffffffffffff\n" "$2" "$p"; done
    exit 0
fi
case "$(cat "'"$S"'/mode")" in
    quits) for p in $(cat "'"$S"'/pids"); do kill -TERM "$p"; done ;;
    stuck) ;;
    none)  exit 1 ;;
esac'
start_dock() { "$CASE_OUT/bin/Dock" 60 < /dev/null > /dev/null 2>&1 & DOCK=$!; disown "$DOCK" 2>/dev/null; MINE+=" $DOCK"; printf '%s\n' "$DOCK" > "$S/pids"; }
alive() { ps -p "$1" > /dev/null 2>&1; }
# Nothing started here outlives the case: each PID only while it is still
# one of the links in CASE_OUT (a PID can be reused).
MINE=""; DOCK=""; OTHER=""
trap 'for p in $MINE; do c=$(ps -p "$p" -o comm= 2>/dev/null) && [[ "$c" == "$CASE_OUT/bin/"* ]] && kill -KILL "$p" 2>/dev/null; done' EXIT
kick() { app "${1:-}"'tw_kick Dock; printf "rc=%s" $?' < /dev/null; }

start_dock; printf quits > "$S/mode"; t0=$SECONDS
check "quits on killall: rc 0" eq "$(kick)" rc=0
check "quits on killall: gone" eval '! alive $DOCK'
# Under the 5 s a stuck one waits (a slow runner took 3 s to start macopt).
check "quits on killall: no wait" test $(( SECONDS - t0 )) -lt 5

start_dock; printf stuck > "$S/mode"; t0=$SECONDS
check "stuck: rc 0" eq "$(kick)" rc=0
check "stuck: killed" eval '! alive $DOCK'
check "stuck: after the 5 s wait" test $(( SECONDS - t0 )) -ge 5
check "stuck: within 9 s" test $(( SECONDS - t0 )) -lt 9

# A stuck Dock, and a listed PID that is now another program: only the
# Dock is killed, and the other is not waited for.
start_dock
"$CASE_OUT/bin/Other" 60 < /dev/null > /dev/null 2>&1 & OTHER=$!; disown "$OTHER" 2>/dev/null; MINE+=" $OTHER"
printf '%s\n' "$OTHER" >> "$S/pids"; printf stuck > "$S/mode"
check "another program under a listed PID: rc 0" eq "$(kick)" rc=0
check "another program under a listed PID: the Dock killed" eval '! alive $DOCK'
check "another program under a listed PID: not killed" eval 'alive $OTHER'

: > "$S/pids"; printf none > "$S/mode"
check "killall fails: the step fails" eq "$(kick)" rc=1
# Not running at all (a Finder that was quit): nothing to restart. When
# killall -d lists nothing and yet exits 0, that is not known: the restart is
# tried, and fails here.
out=$(app 'S="$CASE_OUT/st"; tw_steps set finder.ShowStatusBar; echo "rc=$?"
    printf gone > "$S/mode"; echo GONE; tw_steps set finder.ShowPathbar; printf "rc=%s" $?' < /dev/null)
check "not running: the change is a success" eq "${out##*$'\n'}" rc=0
check "not running: no restart shown" eval '[[ "${out#*GONE}" == *"Path bar"* && "${out#*GONE}" != *Restarting* ]]'
check "none listed and no error: restarted, and it fails" eval '[[ "${out%GONE*}" == *Restarting*rc=1* ]]'

# after <n> — the process ends during the nth half second (no real wait, and
# no real PID: kill is a stub too)
after() { printf 'N=0; sleep() { N=$(( N + 1 )); }; kill() { :; }; tw_kick_left() { (( N < %s )); }; ' "$1"; }
printf '999999\n' > "$S/pids"; printf stuck > "$S/mode"
check "ends during the last wait: rc 0" eq "$(kick "$(after 14)")" rc=0
check "never ends: the step fails" eq "$(kick "$(after 99)")" rc=1
