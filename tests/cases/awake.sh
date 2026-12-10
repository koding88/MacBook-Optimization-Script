# kind: write
# Power › Keep awake: a 30-minute keep-awake holds caffeinate and its power
# assertions (seen by pmset and by Power › Why the Mac stays awake), and
# stopping it leaves nothing behind. Then "Allow sleep again" undoes a
# system-wide pmset disablesleep.

# caff_pid — the caffeinate that macopt starts (-dims -w <macopt>)
caff_pid() { ps -axo pid=,args= | awk '$2 ~ /(^|\/)caffeinate$/ && $3 == "-dims" { print $1; exit }'; }

sleep_off() { pmset -g 2>/dev/null | awk '$1 == "SleepDisabled" { print $2; exit }'; }

sd_before=$(sleep_off)
check "no keep-awake running" eq "$(caff_pid)" ""

# 1. Keep awake for 30 minutes; it runs in the background until this shell
# has looked at it (it then creates "looked"), and Enter stops it. A fixed
# 60 s idled 33.6-57.2 s after this shell was done (16 runner logs of runs
# 46785011344, 46821170753, 47013415598, 47017589661).
drive en 78 > "$CASE_OUT/keep.out" 2>&1 <<EOF &
key 2
key 2
key 1
expect Time left
timeout 300
wait $CASE_OUT/looked
timeout 120
key
expect Keeps the Mac
home
key q
EOF
bg=$!
DRIVE_N=$(( DRIVE_N + 1 ))

cpid=""
for (( i = 0; i < 60; i++ )); do
    cpid=$(caff_pid)
    [[ -n "$cpid" ]] && break
    sleep 1
done
check "caffeinate running" test -n "$cpid"
args=$(ps -o args= -p "${cpid:-0}" 2>/dev/null)
printf '     %s\n' "$args"
check "ends with macopt, after 30 min" eval '[[ "$args" == *" -w "[0-9]*" -t 1800"* ]]'
check "pmset assertion held" eval 'pmset -g assertions | grep -q "pid ${cpid:-0}(caffeinate)"'

check "why awake shows it" drive zh 50 <<'EOF'
key 2
key 7
expect 阻止 Mac 睡眠
expect caffeinate
key
home
key q
EOF
: > "$CASE_OUT/looked"

wait "$bg"
rc=$?
cat "$CASE_OUT/keep.out"
check "keep awake ran and stopped" eq "$rc" 0
check "caffeinate gone" eval '! kill -0 "${cpid:-0}" 2>/dev/null'
check "no keep-awake running" eq "$(caff_pid)" ""
check "assertion gone" eval '! pmset -g assertions | grep -q "pid ${cpid:-0}(caffeinate)"'
check "sleep setting untouched" eq "$(sleep_off)" "$sd_before"
check "history: run rc 0" eq "$(last_rc K_it_caff)" 0

# 2. Sleep turned off system-wide (as a lid-closed keep-awake leaves it when
# macopt is killed): macopt says so, and "Allow sleep again" puts it back.
# On the runners pmset -g has no SleepDisabled line until sleep is turned off.
if [[ "$sd_before" == 1 ]]; then
    printf 'skip allow sleep again: SleepDisabled starts at "%s"\n' "$sd_before"
else
    check "turn sleep off" sudo -n pmset -a disablesleep 1
    check "sleep is off" eq "$(sleep_off)" 1
    check "allow sleep again" drive vi 50 <<'EOF'
expect sót
key 2
key 2
expect disablesleep
key 6
expect Hoàn tất
key
home
key q
EOF
    printf '     SleepDisabled now "%s" (started "%s")\n' "$(sleep_off)" "$sd_before"
    check "sleep is back on" eval '[[ "$(sleep_off)" != 1 ]]'
    check "history: allow rc 0" eq "$(last_rc K_it_caff)" 0
    [[ "$(sleep_off)" != 1 ]] || sudo -n pmset -a disablesleep 0
fi
