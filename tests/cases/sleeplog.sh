# kind: read
# Power › Sleep history, on a fake pmset and a fake log (tests/fake.sh) fed
# invented lines in the forms seen on a Mac (docs/research/verification/
# sleep_history.md): opening the screen reads nothing slow; the history
# comes from `pmset -g log` when it has sleeps, else from the unified log;
# each sleep's times, length, charge, short wakes and their most common
# reason; only the newest 12 sleeps listed, the older ones counted;
# a short wake to show a notification does not end a sleep; a sleep the
# log begins in (a dark wake, maintenance or back-to-sleep line first) is
# not listed; one that a restart or a power loss ended is counted, never
# joined to the next; a stray NUL byte does not hide the log; a charger in
# the middle is said, not turned into a percentage, and one put in at the
# end stops the count there; a failing `log` is shown as failed, with its
# own error, not pmset's; nothing understood says so; a Mac without a
# battery gets no charge at all; 10,000 lines are read without a long freeze.

. tests/fake.sh
P="$CASE_OUT/pmset"
slg() { app "CUR_G=1; CUR_ITEM=K_it_sleeplog; $1"; }
txt() { app "t $1" < /dev/null; }
has() { grep -qF -- "$2" <<< "$1"; }

# pmset: -g custom and cap as the stock fake, plus -g sched and -g log.
fake pmset '
f="$CASE_OUT/pmset"
case "${1:-} ${2:-}" in
    "-g custom") cat "$f.custom" 2>/dev/null ;;
    "-g cap")    cat "$f.cap" 2>/dev/null ;;
    "-g sched")  cat "$f.sched" 2>/dev/null ;;
    "-g log")    cat "$f.log" 2>/dev/null; exit "$(cat "$f.logrc" 2>/dev/null || echo 0)" ;;
    *) echo "pmset: refused $*"; exit 1 ;;
esac'
# log: only `log show`, printing log.out, exiting with log.rc
fake log '
[[ "${1:-}" == show ]] || exit 9
cat "$CASE_OUT/log.out"
exit "$(cat "$CASE_OUT/log.rc" 2>/dev/null || echo 0)"'

printf 'Battery Power:\n powernap             0\n tcpkeepalive         1\nAC Power:\n powernap             1\n tcpkeepalive         1\n womp                 1\n' > "$P.custom"
cat > "$P.sched" <<'EOF'
Repeating power events:
  wakepoweron at 8:00AM weekdays only
Scheduled power events:
 [0]  wake at 03/09/2031 06:30:00 by 'com.example.nhắc-việc 提醒 l'alarme'
 [1]  wake at 12/22/31 14:39:28 by 'com.example.alarm.user-visible-com.example.CalendarNotification.TravelTime.refreshTimer' leeway secs: 60
EOF
printf 'Error - no messages found in PM ASL data store at: /var/log/powermanagement\n' > "$P.log"

# 1. Opening the screen: settings and schedule, no log search.
: > "$CALLS"
out=$(slg screen_sleeplog <<< $'0\n')
check "open: no log search" eval '! called "^log "'
check "open: pmset -g log not read" eval '! called "^pmset -g log"'
check "open: schedule read" called '^pmset -g sched'
check "open: a repeating event listed" eval 'has "$out" "8:00AM weekdays only"'
check "open: an owner with an apostrophe, Vietnamese, Chinese" eval 'has "$out" "nhắc-việc 提醒 l'"'"'alarme"'
# pmset prints month/day/year (two digits of the year up to macOS 12).
check "open: the date day first, as everywhere in macopt" eval 'grep -qE "^  wake +09/03/2031 06:30:00 by .com\.example" <<< "$out"'
check "open: a long owner leaves the date in its column" eval 'grep -qE "^  wake +22/12/31 14:39:28 by$" <<< "$out"'
check "open: a long owner is not cut short" eval 'tr -d " \n" <<< "$out" | grep -qF "by'"'"'com.example.alarm.user-visible-com.example.CalendarNotification.TravelTime.refreshTimer'"'"'leewaysecs:60"'
check "open: powernap per power source" eval 'has "$out" "On battery: Off · On adapter: On"'
check "open: tcpkeepalive the same on both" eval 'grep -qE "tcpkeepalive +On$" <<< "$out"'
check "open: womp listed only under AC Power still shown" eval 'grep -qE "womp +On battery: Unknown · On adapter: On$" <<< "$out"'
check "open: the choice says how long" eval 'has "$out" "$(txt K_slg_o_read)"'
: > "$P.sched"
out=$(slg screen_sleeplog <<< $'0\n')
check "open: nothing scheduled says so" eval 'has "$out" "$(txt K_slg_sch_none)"'

# 2. pmset -g log has nothing: the unified log, one night with everything.
cat > "$CASE_OUT/log.out" <<'EOF'
Timestamp               Ty Process[PID:TID]
2031-03-01 20:00:00.100 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt wlan/
2031-03-01 20:00:09.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Maintenance Sleep'
2031-03-01 20:30:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 lid/UserActivity Assertion
2031-03-01 20:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'
2031-03-01 21:20:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 wifibt bluetooth-pcie/HID Activity
2031-03-01 21:59:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80064). Capacity:100 Source:Batt
2031-03-01 22:00:05.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Clamshell Sleep'
2031-03-01 22:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to AOP.OutboxNotEmpty spu_queue_overflow_ep44/
2031-03-01 22:40:09.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Maintenance Sleep'
2031-03-01 23:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt bluetooth-pcie/
2031-03-02 00:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt wlan/
2031-03-02 01:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt wlan/
2031-03-02 02:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to AOP.OutboxNotEmpty spu_queue_overflow_ep44/
2031-03-02 03:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake to FullWake from Deep Idle [CDNVA] : due to Notification
2031-03-02 03:00:04.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering DarkWake state due to 'Notification Wake Back to Sleep'
2031-03-02 03:00:20.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Notification Wake Back to Sleep'
2031-03-02 04:40:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to NUB.SPMI0Sw3IRQ nub-spmi0.0x02 rtc/Maintenance
2031-03-02 04:40:00.500 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80061). Capacity:97 Source:Batt
    "AC Power" =     {
2031-03-02 07:30:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 lid/UserActivity Assertion
2031-03-02 07:31:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80060). Capacity:96 Source:Batt
2031-03-02 12:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'
2031-03-02 12:02:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 wifibt bluetooth-pcie/HID Activity
2031-03-02 12:59:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x90050). Capacity:80 Source:AC
2031-03-02 13:00:10.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'
2031-03-02 14:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to MTP.DOCK.CHANNELS.AP0.IRQ/UserActivity Assertion
2031-03-02 14:30:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80050). Capacity:80 Source:Batt
2031-03-02 15:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Software Sleep pid=321'
2031-03-02 15:20:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to XYZ.Unheard/
2031-03-02 15:50:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x9004e). Capacity:78 Source:AC
2031-03-02 16:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake to FullWake from Deep Idle [CDNVA] : due to UserActivity Assertion
2031-03-02 16:05:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x8004f). Capacity:79 Source:Batt
2031-03-02 16:30:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x8004f). Capacity:79 Source:Batt
2031-03-02 17:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Clamshell Sleep'
2031-03-02 17:45:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 smc.70200000 USB-C_plug/
2031-03-02 17:45:00.500 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x9004d). Capacity:77 Source:AC
2031-03-02 17:45:05.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake to FullWake from Deep Idle [CDNVA] : due to UserActivity Assertion
2031-03-02 18:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'
EOF
# One stray NUL byte must not turn the whole log into "binary".
printf '2031-03-02 18:00:01.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] stray \000 byte\n' >> "$CASE_OUT/log.out"
: > "$CALLS"
out=$(slg screen_sleeplog <<< $'1\n\n0\n')
night=$(grep -A1 -F '01/03 22:00 → 02/03 07:30' <<< "$out")
check "log: pmset -g log tried first" called '^pmset -g log'
check "log: then the unified log, powerd only" called '^log show --last 7d --style compact --predicate subsystem == "com.apple.powerd"'
check "log: source named" eval 'has "$out" "system log (log show)"'
check "log: sleep data from the first line" eval 'grep -qE "Sleep data from +01/03 20:00" <<< "$out"'
check "log: battery data from its first line" eval 'grep -qE "Battery data from +01/03 21:59" <<< "$out"'
check "night: one sleep 22:00 → 07:30, 9 h 29 min" eval 'has "$night" "9 h 29 min"'
check "night: 100% → 96% (first reading after waking)" eval 'has "$night" "100% → 96%"'
check "night: 6 dark wakes + 1 notification = 7" eval 'has "$night" "short wakes: 7"'
check "night: mostly Wi-Fi or Bluetooth (the most often, not the first: AOP)" eval 'has "$night" "mostly: Wi-Fi or Bluetooth"'
check "night: the notification did not end it" eval '! has "$out" "→ 02/03 03:00"'
check "2 min sleep: not listed, counted" eval 'has "$out" "Sleeps under 5 minutes, not listed: 1."'
check "adapter before sleep: said, no percent" eval 'grep -A1 -F "02/03 13:00 → 02/03 14:00" <<< "$out" | grep -qF "on the adapter · short wakes: 0"'
check "plugged in during the sleep: said, no percent" eval 'grep -A1 -F "02/03 15:00 → 02/03 16:00" <<< "$out" | grep -qF "on the adapter"'
check "an undocumented reason says so" eval 'has "$out" "mostly: Other (not documented)"'
check "a sleep with no wake line: said" eval 'has "$out" "$(txt K_slg_open)"'
check "log begins in a sleep: that sleep not listed" eval '! has "$out" "01/03 20:00 →"'
check "log begins in a sleep: said" eval 'has "$out" "The log begins during a sleep"'
check "no reading before the sleep: ?" eval 'grep -A1 -F "01/03 20:40 → 01/03 21:20" <<< "$out" | grep -qF "? · short wakes: 0"'
check "charger in at the end: the level then, and said" eval 'grep -A1 -F "02/03 17:00 → 02/03 17:45" <<< "$out" | grep -qF "79% → 77%, then on the adapter · short wakes: 1"'
check "newest first" eval '[[ $(grep -nF "02/03 15:00 →" <<< "$out" | cut -d: -f1) -lt $(grep -nF "01/03 22:00 →" <<< "$out" | cut -d: -f1) ]]'
check "5 sleeps listed" eq "$(grep -c ' → ../.. ..:..  ' <<< "$out")" 5
check "a read writes no History line" eq "$(last_rc K_it_sleeplog)" ""
check "log: says the system log keeps only a few days" eval 'tr "\n" " " <<< "$out" | tr -s " " | grep -qF "only for a few days"'

# 3. No battery: no charge anywhere.
out=$(slg 'PLAT_BATT=0; screen_sleeplog' <<< $'1\n\n0\n')
check "no battery: no percent" eval '! grep -q "[0-9]%" <<< "$out"'
check "no battery: no battery data row" eval '! has "$out" "Battery data from"'
check "no battery: wakes still counted" eval 'has "$out" "short wakes: 7"'

# 3b. A log that begins with a maintenance or back-to-sleep line begins
# during a sleep too (old lines expire mid-night): no sleep starts there.
# This one ended in a restart: the next sleep is listed, without a charge
# from before the restart.
cat > "$CASE_OUT/log.cut" <<'EOF'
2031-03-03 01:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Maintenance Sleep'
2031-03-03 03:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt wlan/
2031-03-03 03:00:00.500 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80032). Capacity:50 Source:Batt
2031-03-03 03:00:09.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Maintenance Sleep'
2031-03-03 08:00:00.000 Df powerd[71:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'
2031-03-03 09:00:00.000 Df powerd[71:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 wifibt bluetooth-pcie/HID Activity
2031-03-03 09:01:00.000 Df powerd[71:a1] [com.apple.powerd:battery] Battery capacity change posted(0x8002d). Capacity:45 Source:Batt
EOF
for first in Maintenance "Notification Wake Back to"; do
    sed "1s/'Maintenance Sleep'/'$first Sleep'/" "$CASE_OUT/log.cut" > "$CASE_OUT/log.out"
    out=$(slg screen_sleeplog <<< $'1\n\n0\n')
    check "begins with $first: said" eval 'has "$out" "The log begins during a sleep"'
    check "begins with $first: no sleep from that line" eval '! has "$out" "03/03 01:00 →"'
    check "begins with $first: the later sleep listed" eval 'has "$out" "03/03 08:00 → 03/03 09:00"'
done
check "a restart since the last charge: ?" eval 'grep -A1 -F "03/03 08:00 → 03/03 09:00" <<< "$out" | grep -qF "? · short wakes: 0"'

# 3c. 14 sleeps: the newest 12 listed, the 2 older ones counted.
for h in 01 02 03 04 05 06 07 08 09 10 11 12 13 14; do
    printf "2031-03-07 %s:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'\n" "$h"
    printf '2031-03-07 %s:30:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 lid/UserActivity Assertion\n' "$h"
done > "$CASE_OUT/log.out"
TIMEFORMAT='%U %S'
{ time out=$(slg screen_sleeplog <<< $'1\n\n0\n'); } 2> "$CASE_OUT/cpu.14"   # for 4b
check "14 sleeps: 12 listed" eq "$(grep -c ' → ../.. ..:..  ' <<< "$out")" 12
check "14 sleeps: the newest listed, the oldest two not" \
    eval 'has "$out" "07/03 14:00 → 07/03 14:30" && has "$out" "07/03 03:00 →" && ! has "$out" "07/03 02:00 →"'
check "14 sleeps: 2 more said" eval 'has "$out" "$(printf "$(txt K_slg_more)" 2)"'

# 3d. The log begins as a notification wakes the Mac for a moment: in a sleep
# as well. Then two sleeps with no wake line: the Mac lost power or crashed,
# and was used again before the next sleep. The first start shows as a new
# process number of powerd, the last one (the number may be the same again)
# only as kern.boottime.
date -j -f '%Y-%m-%d %H:%M:%S' '2031-05-07 08:00:00' +%s > "$CASE_OUT/boot"
fake sysctl '
[[ "$*" == "-n kern.boottime" ]] || exec /usr/sbin/sysctl "$@"
printf "{ sec = %s, usec = 123456 } (invented)\n" "$(cat "$CASE_OUT/boot")"'
cat > "$CASE_OUT/log.out" <<'EOF'
2031-05-04 23:59:56.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake to FullWake from Deep Idle [CDNVA] : due to Notification
2031-05-05 00:00:30.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Notification Wake Back to Sleep'
2031-05-05 07:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 lid/UserActivity Assertion
2031-05-05 22:59:00.000 Df powerd[55:a1] [com.apple.powerd:battery] Battery capacity change posted(0x8005a). Capacity:90 Source:Batt
2031-05-05 23:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Clamshell Sleep'
2031-05-06 01:00:00.000 Df powerd[55:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt wlan/
2031-05-06 08:01:00.000 Df powerd[71:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80050). Capacity:80 Source:Batt
2031-05-06 22:00:00.000 Df powerd[71:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Clamshell Sleep'
2031-05-06 23:00:00.000 Df powerd[71:a1] [com.apple.powerd:sleepWake] DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 wifibt wlan/
2031-05-07 08:01:00.000 Df powerd[71:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80028). Capacity:40 Source:Batt
2031-05-07 22:00:00.000 Df powerd[71:a1] [com.apple.powerd:sleepWake] Entering Sleep state due to 'Idle Sleep'
2031-05-08 07:00:00.000 Df powerd[71:a1] [com.apple.powerd:sleepWake] Wake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 lid/UserActivity Assertion
2031-05-08 07:01:00.000 Df powerd[71:a1] [com.apple.powerd:battery] Battery capacity change posted(0x80026). Capacity:38 Source:Batt
EOF
out=$(slg screen_sleeplog <<< $'1\n\n0\n')
check "begins with a full wake back to sleep: said" eval 'has "$out" "The log begins during a sleep"'
check "begins with a full wake back to sleep: no sleep from there" eval '! has "$out" "05/05 00:00 →"'
check "restarts, log: only the sleep that ended with a wake" \
    eq "$(grep ' → ../.. ..:..  ' <<< "$out")" "  07/05 22:00 → 08/05 07:00  9 h 0 min"
check "restarts, log: its own charge and wakes" eval 'has "$out" "40% → 38% · short wakes: 0"'
check "restarts, log: the two others counted" eval 'has "$out" "Sleeps that ended in a restart or power loss, not listed: 2."'
check "restarts, log: sleep data still from the first line" eval 'grep -qE "Sleep data from +04/05 23:59" <<< "$out"'

# 4. pmset -g log with sleeps (the form of a 2025 forum post): used alone.
# Then a night that a power loss ended (powerd writes a Start row each time
# it starts), and three nights on battery that end as the charger goes in,
# the last one a moment before the wake.
printf '%s\n' \
    "2031-03-04 22:00:05 -0700 Sleep               	Entering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:90%) 14 secs" \
    "2031-03-04 23:10:35 -0700 DarkWake            	DarkWake from Deep Idle [CDNP] : due to smc.70070000 wifibt SMC.OutboxNotEmpty/ Using BATT (Charge:89%) 5 secs" \
    "2031-03-04 23:10:35 -0700 WakeDetails         	DriverReason:smc.70070000 - DriverDetails:" \
    "DriverReason:wifibt - DriverDetails:" \
    "2031-03-04 23:10:53 -0700 Wake Requests       	[process=mDNSResponder request=Maintenance deltaSecs=6474]" \
    "2031-03-05 06:00:00 -0700 Wake                	Wake from Deep Idle [CDNVA] : due to EC.LidOpen/Lid Open Using BATT (Charge:85%)" \
    "2031-03-05 22:00:00 -0700 Sleep               	Entering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:70%) 14 secs" \
    "2031-03-06 01:00:00 -0700 DarkWake            	DarkWake from Deep Idle [CDNP] : due to smc.70070000 wifibt SMC.OutboxNotEmpty/ Using BATT (Charge:69%) 5 secs" \
    "2031-03-06 09:00:00 -0700 Start               	powerd process is started" \
    "2031-03-06 22:00:00 -0700 Sleep               	Entering Sleep state due to 'Idle Sleep':TCPKeepAlive=active Using Batt (Charge:40%) 14 secs" \
    "2031-03-07 07:00:00 -0700 Wake                	Wake from Deep Idle [CDNVA] : due to EC.LidOpen/Lid Open Using BATT (Charge:38%)" \
    "2031-03-07 22:00:00 -0700 Sleep               	Entering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:90%) 14 secs" \
    "2031-03-07 23:00:00 -0700 DarkWake            	DarkWake from Deep Idle [CDNP] : due to smc.70070000 wifibt SMC.OutboxNotEmpty/ Using BATT (Charge:88%) 5 secs" \
    "2031-03-08 06:00:00 -0700 Wake                	Wake from Deep Idle [CDNVA] : due to EC.LidOpen/Lid Open Using AC (Charge:86%)" \
    "2031-03-08 22:00:00 -0700 Sleep               	Entering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:80%) 14 secs" \
    "2031-03-09 06:00:00 -0700 Wake                	Wake from Deep Idle [CDNVA] : due to EC.LidOpen/Lid Open Using AC (Charge:75%)" \
    "2031-03-09 22:00:00 -0700 Sleep               	Entering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:60%) 14 secs" \
    "2031-03-10 06:00:00 -0700 DarkWake            	DarkWake from Deep Idle [CDN] : due to SMC.OutboxNotEmpty smc.70070000 smc.70200000 USB-C_plug/ Using AC (Charge:52%)" \
    "2031-03-10 06:00:05 -0700 Wake                	DarkWake to FullWake from Deep Idle [CDNVA] : due to UserActivity Assertion Using AC (Charge:52%)" > "$P.log"
: > "$CALLS"
out=$(slg screen_sleeplog <<< $'1\n\n0\n')
check "pmset: no log search" eval '! called "^log "'
check "pmset: source named" eval 'grep -qE "Source +pmset -g log" <<< "$out"'
check "pmset: 90% → 85%, 1 short wake" eval 'grep -A1 -F "04/03 22:00 → 05/03 06:00" <<< "$out" | grep -qF "90% → 85% · short wakes: 1 · mostly: Wi-Fi or Bluetooth"'
check "restart, pmset: that night is not joined to the next" \
    eq "$(grep -E '0[56]/03 22:00 →' <<< "$out")" "  06/03 22:00 → 07/03 07:00  9 h 0 min"
check "restart, pmset: the next night's own charge" eval 'grep -A1 -F "06/03 22:00 → 07/03 07:00" <<< "$out" | grep -qF "40% → 38% · short wakes: 0"'
check "restart, pmset: counted" eval 'has "$out" "Sleeps that ended in a restart or power loss, not listed: 1."'
check "charger in at the wake: the level then, not an earlier one" eval 'grep -A1 -F "07/03 22:00 → 08/03 06:00" <<< "$out" | grep -qF "90% → 86%, then on the adapter"'
check "charger in at the wake, no reading before it: the level then" eval 'grep -A1 -F "08/03 22:00 → 09/03 06:00" <<< "$out" | grep -qF "80% → 75%, then on the adapter"'
check "charger in just before the wake: the level then" eval 'grep -A1 -F "09/03 22:00 → 10/03 06:00" <<< "$out" | grep -qF "60% → 52%, then on the adapter"'
check "pmset: no claim of how long it keeps lines" eval '! (tr "\n" " " <<< "$out" | tr -s " " | grep -qF "only for a few days")'

# 4b. 100 nights of 100 short wakes, 10,200 lines: the CPU time stays near
# that of the 28 lines of 3c, on a slow or busy runner too.
awk 'BEGIN {
    for (m = 1; m <= 4; m++) for (d = 1; d <= 25; d++) {
        printf "2031-%02d-%02d 22:00:00 -0700 Sleep               \tEntering Sleep state due to \047Clamshell Sleep\047:TCPKeepAlive=active Using Batt (Charge:90%%) 14 secs\n", m, d
        for (i = 0; i < 100; i++) printf "2031-%02d-%02d %02d:%02d:00 -0700 DarkWake            \tDarkWake from Deep Idle [CDNP] : due to smc.70070000 wifibt SMC.OutboxNotEmpty/ Using BATT (Charge:%d%%) 5 secs\n", m, d + 1, i / 20, i % 20 * 3, 90 - i / 10
        printf "2031-%02d-%02d 07:00:00 -0700 Wake                \tWake from Deep Idle [CDNVA] : due to EC.LidOpen/Lid Open Using BATT (Charge:79%%)\n", m, d + 1
    }
}' > "$P.log"
{ time out=$(slg screen_sleeplog <<< $'1\n\n0\n'); } 2> "$CASE_OUT/cpu.10200"
check "10,200 lines: under 4 times the CPU time of 28 lines ($(cat "$CASE_OUT/cpu.10200"), $(cat "$CASE_OUT/cpu.14"))" \
    awk 'NR == 1 { long = $1 + $2 } NR == 2 { exit !(long > 0 && long < 4 * ($1 + $2)) }' "$CASE_OUT/cpu.10200" "$CASE_OUT/cpu.14"
check "10,200 lines: every sleep and wake counted" eval 'has "$out" "Older sleeps, not listed: 88." && has "$out" "90% → 79% · short wakes: 100 · mostly: Wi-Fi or Bluetooth"'

# 5. Nothing understood anywhere, and a failing log.
printf 'Error - no messages found in PM ASL data store at: /var/log/powermanagement\n' > "$P.log"
printf 'Timestamp               Ty Process[PID:TID]\n2031-03-06 01:00:00 something else\n' > "$CASE_OUT/log.out"
out=$(slg screen_sleeplog <<< $'1\n\n0\n')
check "nothing understood: says so" eval 'has "$out" "No sleep or wake line that macopt understands"'
check "nothing understood: lists nothing" eq "$(grep -c ' → ../.. ..:..  ' <<< "$out")" 0
# pmset -g log fails first: only log's error belongs on the card.
printf 'pmset: PM store unreadable (invented)\n' > "$P.log"; printf 1 > "$P.logrc"
printf 'log: Could not open the log store (invented)\n' > "$CASE_OUT/log.out"; printf 64 > "$CASE_OUT/log.rc"
out=$(slg screen_sleeplog <<< $'1\n\n0\n')
check "log fails: the card says failed" eval 'has "$out" "$(txt K_failed)"'
check "log fails: with its message" eval 'has "$out" "Could not open the log store"'
check "log fails: not pmset's message" eval '! grep -A20 -F "$(txt K_failed)" <<< "$out" | grep -qF "PM store unreadable"'
check "log fails: History has rc 64" eq "$(last_rc K_it_sleeplog)" 64
rm -f "${CASE_OUT:?}/log.rc" "${CASE_OUT:?}/pmset.logrc"

# 6. The wake reasons this feature added, and the ones before stay first.
check "AOP: always-on sensors" eq "$(app 'wake_explain "AOP.OutboxNotEmpty spu_queue_overflow_ep44/"' < /dev/null)" K_wk_aop
check "lid before UserActivity" eq "$(app 'wake_explain "smc.70070000 lid/UserActivity Assertion"' < /dev/null)" K_wk_lid
check "rtc before the sensor" eq "$(app 'wake_explain "nub-spmi0.0x02 rtc spu_queue_overflow_ep44/Maintenance"' < /dev/null)" K_wk_timer
check "Notification" eq "$(app 'wake_explain Notification' < /dev/null)" K_wk_notif
