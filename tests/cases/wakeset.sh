# kind: read
# Power › Wake settings, on a fake pmset (tests/fake.sh): opening the screen
# changes nothing; each setting is written for one power source only (-b or
# -c, never -a) and read back, its original kept for that source alone; a
# warning and a question come before turning off womp, tcpkeepalive or
# ttyskeepawake, and "no" changes nothing; a failed save writes nothing; a
# failed or unseen write keeps no record; Undo puts both sources back; a
# value macopt does not know is neither offered nor written back; Energy
# mode › Reset forgets the records and turns sleep back on; uninstall.sh
# names them; refused admin rights and a pmset that cannot be read change
# nothing and drop nothing; Undo keeps the record of a battery pmset does not
# list; Sleep mode, Energy mode and Hard drive protection leave the settings of
# a UPS alone.

. tests/fake.sh
P="$CASE_OUT/pmset"
ws() { app "CUR_G=1; CUR_ITEM=K_it_wakeset; $1"; }
txt() { app "t $1" < /dev/null; }
has() { grep -qF -- "$2" <<< "$1"; }
S="$MACOPT_STATE_DIR/saved.tsv"
keys() { cut -f1 "$S" 2>/dev/null | tr '\n' ' '; }
# sec <Battery|AC> — that section of the fake pmset's settings
sec() { awk -v s="$1 Power:" '/^[^ ]/ { in_s = ($0 == s) } in_s' "$P.custom"; }

# The stock fake pmset, plus `restoredefaults` (lowpowermode 0 everywhere),
# a write that fails (pmset.fail) or is accepted but changes nothing
# (pmset.noop).
mv "$FAKE/pmset" "$FAKE/pmset-stock"
fake pmset '
case "${1:-}" in
    restoredefaults) exec "$FAKE/pmset-stock" -a lowpowermode 0 ;;
    -a|-b|-c)
        [[ -f "$CASE_OUT/pmset.fail" ]] && { echo "pmset: write refused"; exit 1; }
        [[ -f "$CASE_OUT/pmset.noop" ]] && exit 0 ;;
esac
exec "$FAKE/pmset-stock" "$@"'
fake sleep 'exec /bin/sleep 0.01'   # nothing here takes time to wait for

# As on a MacBook with Apple silicon (womp differs by power source; no
# proximitywake).
mac() {
    printf 'Battery Power:\n lowpowermode         0\n ttyskeepawake        1\n powernap             0\n womp                 0\n networkoversleep     0\n tcpkeepalive         1\n'
    printf 'AC Power:\n lowpowermode         0\n ttyskeepawake        1\n powernap             0\n womp                 1\n networkoversleep     0\n tcpkeepalive         1\n'
}
mac > "$P.custom"
orig=$(cat "$P.custom")

# 1. Opening: values per power source, the absent key greyed, nothing written.
: > "$CALLS"
out=$(ws screen_wakeset <<< $'0\n')
check "open: womp per power source" eval 'grep -qE "womp +On battery: Off · On adapter: On$" <<< "$out"'
check "open: tcpkeepalive the same on both" eval 'grep -qE "tcpkeepalive +On$" <<< "$out"'
check "open: proximitywake greyed, not listed" \
    eval 'grep -qxF "   5   $(txt K_ws_proximitywake)  $(txt K_ws_absent)" <<< "$out"'
check "open: networkoversleep is not offered" eval '! grep -q networkoversleep <<< "$out"'
check "open: Undo greyed" eval 'grep -qE "^ +6 +$(txt K_ds_opt_undo)" <<< "$out"'
check "open: points to Sleep history" eval 'has "$out" "Power & battery › Sleep history"'
check "open: no sudo, no write" eval '! called "^sudo|^pmset -[abc]|restoredefaults"'
out=$(ws 'ws_key womp' <<< $'0\n')
check "womp: preview per source" eval 'has "$out" "On battery: Off → On" && has "$out" "On adapter: On → Off"'

# 2. Battery womp on: no question, -b only, the adapter untouched, the
# battery's original kept alone, read back, History.
ac=$(sec AC)
: > "$CALLS"
out=$(ws 'ws_key womp' <<< $'1\n\n0\n')
check "on: pmset -b womp 1" called '^sudo -n pmset -b womp 1$'
check "on: never -a, never -c" eval '! called "^pmset -[ac]"'
check "on: no question asked" eval '! has "$out" "$(txt K_confirm)"'
check "on: battery now 1" eval 'sec Battery | grep -qE "^ womp +1$"'
check "on: adapter section unchanged" eq "$(sec AC)" "$ac"
check "on: only the battery's original kept" eq "$(keys)" "pm.b.womp "
check "on: kept value 0" eq "$(cat "$S")" $'pm.b.womp\t0'
check "on: History apply rc 0" eq "$(last_rc K_it_wakeset)" 0

# 3. Adapter womp off: warning and question first; no changes nothing.
: > "$CALLS"
out=$(ws 'ws_apply womp c 0' <<< $'n\n\n')
check "womp off: warns first" eval 'has "$out" "Wake-on-LAN" && has "$out" "$(txt K_confirm)"'
check "womp off, no: nothing written" eval '! called "pmset -[abc]"'
check "womp off, no: no sudo asked" eval '! called "^sudo"'
check "womp off, no: no new record" eq "$(keys)" "pm.b.womp "
check "womp off, no: no History line" eq "$(grep -c . "$MACOPT_STATE_DIR/history.tsv")" 1
out=$(ws 'ws_apply womp c 0' <<< $'y\n\n')
check "womp off, yes: pmset -c womp 0" called '^sudo -n pmset -c womp 0$'
check "womp off, yes: both originals kept" eq "$(keys)" "pm.b.womp pm.c.womp "

# 4. The other warnings; powernap off asks nothing.
out=$(ws 'ws_apply tcpkeepalive b 0' <<< $'n\n\n')
check "tcpkeepalive off: Find My warning" eval 'has "$out" "Find My Mac" && has "$out" "$(txt K_cancelled)"'
out=$(ws 'ws_apply ttyskeepawake c 0' <<< $'n\n\n')
check "ttyskeepawake off: SSH warning" eval 'has "$out" "Off: an open SSH or terminal session" && has "$out" "$(txt K_cancelled)"'
: > "$CALLS"
out=$(ws 'ws_apply powernap b 0' <<< $'\n')
check "powernap already off: nothing to do" eval 'has "$out" "$(txt K_ds_already)" && ! called "pmset -[abc]"'

# 5. Undo: both sources back as they were, nothing kept, History.
: > "$CALLS"
out=$(ws screen_wakeset <<< $'6\n\n0\n')
check "undo: pmset as it was" eq "$(cat "$P.custom")" "$orig"
check "undo: per source" eval 'called "^pmset -b womp 0$" && called "^pmset -c womp 1$" && ! called "^pmset -a"'
check "undo: nothing kept" eq "$(keys)" ""
check "undo: History undo rc 0" eq "$(awk -F '\t' '$3 == "K_act_undo" { rc = $4 } END { print rc }' "$MACOPT_STATE_DIR/history.tsv")" 0

# 6. The save fails: nothing is written.
: > "$S"; chmod 000 "$S"; : > "$CALLS"
out=$(ws 'ws_apply powernap b 1' <<< $'\n' 2> /dev/null)
chmod 600 "$S"
check "save fails: no pmset write" eval '! called "pmset -[abc]"'
check "save fails: Failed, History rc 1" eq "$(last_rc K_it_wakeset)" 1
check "save fails: unchanged" eq "$(cat "$P.custom")" "$orig"

# 7. The write fails, or is not seen on reading back: no record stays.
touch "$P.fail"
out=$(ws 'ws_apply powernap b 1' <<< $'\n')
rm -f "${CASE_OUT:?}/pmset.fail"
check "write fails: Failed with pmset's message" eval 'has "$out" "write refused" && [[ "$(last_rc K_it_wakeset)" == 1 ]]'
check "write fails: no record kept" eq "$(keys)" ""
touch "$P.noop"
out=$(ws 'ws_apply powernap c 1' <<< $'\n')
rm -f "${CASE_OUT:?}/pmset.noop"
check "unseen write: Failed" eq "$(last_rc K_it_wakeset)" 1
check "unseen write: no record kept" eq "$(keys)" ""
printf 'pm.c.powernap\t0\n' > "$S"
touch "$P.fail"
ws 'ws_apply powernap c 1' <<< $'\n' > /dev/null
rm -f "${CASE_OUT:?}/pmset.fail"
check "write fails: a record from before stays" eq "$(keys)" "pm.c.powernap "
: > "$S"

# 8. A value macopt does not know: not offered, never written back.
sed 's/^ powernap             0$/ powernap             2/' "$P.custom" > "$P.x" && mv "$P.x" "$P.custom"
: > "$CALLS"
out=$(ws 'ws_key powernap' <<< $'1\n2\n0\n')
check "odd value: greyed with the value" eval 'grep -qE "^ +1 +On battery +value 2, unknown$" <<< "$out"'
check "odd value: nothing written" eval '! called "pmset -[abc]"'
mac > "$P.custom"
printf 'pm.b.womp\t2\n' > "$S"
out=$(ws screen_wakeset <<< $'6\n\n0\n')
check "odd saved value: refused, nothing written" \
    eval 'has "$out" "$(txt K_saved_bad)" && ! called "pmset -[abc]" && [[ "$(last_rc K_it_wakeset)" == 1 ]]'
: > "$S"

# 9. A desktop (adapter only), an Intel Mac on 10.15 with proximitywake,
# and a pmset that lists nothing.
printf 'AC Power:\n womp                 1\n powernap             1\n' > "$P.custom"
: > "$CALLS"
out=$(ws 'ws_key womp' <<< $'1\n0\n')
check "desktop: battery greyed" eval 'grep -qE "^ +1 +On battery +not listed$" <<< "$out"'
check "desktop: adapter offered" eval 'has "$out" "On adapter: On → Off"'
check "desktop: choosing the battery does nothing" eval '! called "pmset -[abc]"'
printf 'Battery Power:\n proximitywake        1\nAC Power:\n proximitywake        1\n' > "$P.custom"
out=$(ws 'PLAT_ARCH=intel; PLAT_OS=1015; screen_wakeset' <<< $'5\n1\n\n0\n0\n')
check "Intel 10.15: proximitywake offered and written" called '^sudo -n pmset -b proximitywake 0$'
check "Intel 10.15: womp greyed" eval 'grep -qxF "   1   $(txt K_ws_womp)  not listed" <<< "$out"'
printf 'Battery Power:\n womp                 2\nAC Power:\n womp                 1\n proximitywake        1\n' > "$P.custom"
out=$(ws screen_wakeset <<< $'0\n')
check "one source: the other says not listed" \
    eval 'grep -qE "proximitywake +On battery: not listed · On adapter: On$" <<< "$out"'
check "odd value: shown as it is" \
    eval 'grep -qE "womp +On battery: value 2, unknown · On adapter: On$" <<< "$out"'
: > "$P.custom"; : > "$CALLS"
out=$(ws screen_wakeset <<< $'1\n0\n')
check "nothing listed: says so" eval 'has "$out" "$(txt K_ws_noread)"'
check "nothing listed: nothing written" eval '! called "pmset -[abc]"'
: > "$S"

# 10. A state folder with a space, an apostrophe, Vietnamese and Chinese.
mac > "$P.custom"
odd="$CASE_OUT/it's Thư mục 目录"
mkdir -p "$odd"
MACOPT_STATE_DIR="$odd" app "CUR_G=1; CUR_ITEM=K_it_wakeset; ws_apply tcpkeepalive b 0; screen_wakeset" <<< $'y\n\n6\n\n0\n' > /dev/null
check "odd state folder: written, then put back" eq "$(cat "$P.custom")" "$orig"
check "odd state folder: History apply and undo" eq "$(cut -f3,4 "$odd/history.tsv" | tr '\t\n' ': ')" "K_act_apply:0 K_act_undo:0 "

# 11. Energy mode › Reset forgets the five records.
for s in b c; do
    printf 'pm.%s.womp\t1\npm.%s.powernap\t0\npm.%s.tcpkeepalive\t1\npm.%s.ttyskeepawake\t1\npm.%s.proximitywake\t1\n' "$s" "$s" "$s" "$s" "$s"
done > "$S"
printf 'tw.ua.reduceMotion\t0\n' >> "$S"
ws pm_reset <<< $'y\n\n' > /dev/null
check "reset: restoredefaults ran" called '^sudo -n pmset restoredefaults$'
check "reset: wake records gone, others kept" eq "$(keys)" "tw.ua.reduceMotion "
# restoredefaults leaves sleep turned off for the whole system as it is: the
# reset turns it back on, and does not say "all" when it still is off. A
# Keep awake of this macopt (one whose stop failed) holds it no more.
printf 'System-wide power settings:\n SleepDisabled\t\t1\n' > "$P.live"
touch "$P.noop"
out=$(ws pm_reset <<< $'y\n\n')
rm -f "${CASE_OUT:?}/pmset.noop"
check "reset, sleep stays off: not called done" \
    eval '[[ "$(last_rc K_it_wakeset)" == 1 ]] && ! has "$out" "All power settings are back"'
out=$(ws 'CAFF_LID=1; pm_reset; echo "held $CAFF_LID"' <<< $'y\n\n')
check "reset, sleep was off: on again" eq "$(awk '$1 == "SleepDisabled" { print $2 }' "$P.live")" 0
check "reset, sleep on again: done, and not held" eval 'has "$out" "All power settings are back" && has "$out" "held 0"'
rm -f "${CASE_OUT:?}/pmset.live"

# 12. uninstall.sh names them (its inventory, read from saved.tsv): each of
# the five keys as Wake settings, never as Energy mode; mode as Energy mode.
printf 'pm.b.womp\t0\npm.b.powernap\t1\npm.c.tcpkeepalive\t1\npm.c.ttyskeepawake\t1\npm.b.proximitywake\t1\n' > "$S"
sed -n '/^add() /p; /^inventory() {/,/^}/p' uninstall.sh > "$CASE_OUT/inv.sh"
inv() { STATE_DIR="$MACOPT_STATE_DIR" /bin/bash -c '. "$1"; inventory; printf "%s\n" "${left[@]}"; echo "fixable=$fixable"' inv "$CASE_OUT/inv.sh"; }
out=$(inv)
check "uninstall: Wake settings named once" eq "$(grep -c '^Power & battery › Wake settings$' <<< "$out")" 1
check "uninstall: no wake key named Energy mode" eval '! grep -q "^Power & battery › Energy mode$" <<< "$out"'
check "uninstall: all five counted" eval 'grep -q "^fixable=5$" <<< "$out"'
printf 'pm.b.mode\t0\n' >> "$S"
out=$(inv)
check "uninstall: Energy mode still its own" eval 'grep -q "^Power & battery › Energy mode$" <<< "$out"'
check "uninstall: no key left unnamed" eval '! grep -q "(saved value)" <<< "$out"'

# 13. Admin rights refused: nothing saved, written or recorded.
mac > "$P.custom"; : > "$S"; : > "$CALLS"
n=$(grep -c . "$MACOPT_STATE_DIR/history.tsv")
mv "$FAKE/sudo" "$FAKE/sudo-stock"
fake sudo 'exit 1'
out=$(ws 'ws_apply powernap b 1' <<< $'\n')
mv "$FAKE/sudo-stock" "$FAKE/sudo"
check "no admin: says so" eval 'has "$out" "$(txt K_auth_fail)"'
check "no admin: nothing written or kept" eval '! called "pmset -[abc]" && [[ -z "$(keys)" ]]'
check "no admin: no History line" eq "$(grep -c . "$MACOPT_STATE_DIR/history.tsv")" "$n"

# 14. pmset fails to read: said, nothing offered.
fake pmset 'echo "pmset: failed" >&2; exit 1'
out=$(ws screen_wakeset <<< $'2\n0\n')
check "pmset fails: says so, all greyed" \
    eval 'has "$out" "$(txt K_ws_noread)" && grep -qxF "   2   $(txt K_ws_powernap)  $(txt K_ws_absent)" <<< "$out"'
check "pmset fails: nothing written" eval '! called "pmset -[abc]"'
printf 'pm.c.womp\t1\n' > "$S"
out=$(ws screen_wakeset <<< $'6\n\n0\n')
check "pmset fails: Undo fails and keeps the record" \
    eval '[[ "$(last_rc K_it_wakeset)" == 1 && "$(keys)" == "pm.c.womp " ]]'

: > "$CALLS"
ws 'sl_apply hibernate' <<< $'y\n\n' > /dev/null
check "pmset fails: Sleep mode writes nothing" eval '! called "pmset -[abc]"'

# Undo records and a read that fails once (pmset works again here).
fake pmset 'exec "$FAKE/pmset-stock" "$@"'
# a) The value to change cannot be read: no write without an undo record.
rm -f "${CASE_OUT:?}/state/saved.tsv" "${CASE_OUT:?}/pmset.fail" "${CASE_OUT:?}/pmset.noop"; mac | grep -v "^ womp" > "$P.custom"
: > "$CALLS"
out=$(ws 'ws_apply womp b 1' <<< $'y\n\n')
check "unread value: nothing written" eval '! called "^sudo -n pmset -b womp"'
check "unread value: History apply failed" eq "$(last_rc K_it_wakeset)" 1
# b) Undo writes back, then pmset reads nothing: the records stay.
mac > "$P.custom"; printf 'pm.b.womp\t1\n' > "$S"
mv "$FAKE/pmset" "$FAKE/pmset-ws"
fake pmset '
[[ "${1:-}" == -b ]] && : > "$CASE_OUT/pmset.blind"
[[ "${1:-} ${2:-}" == "-g custom" && -f "$CASE_OUT/pmset.blind" ]] && exit 0
exec "$FAKE/pmset-ws" "$@"'
check "blind read after Undo: not called done, nor \"not listed\"" eq "$(ws 'pm_read; pm_restore womp; echo $?' < /dev/null)" 1
check "blind read after Undo: the record kept" eq "$(cat "$S")" $'pm.b.womp\t1'
mv "$FAKE/pmset-ws" "$FAKE/pmset"; rm -f "${CASE_OUT:?}/pmset.blind"
# c) pmset lists no battery now (one that is out or not recognized): what is
# kept for it is neither written nor lost.
mac | sed '/^AC Power/,$!d' > "$P.custom"; printf 'pm.b.womp\t1\npm.c.womp\t0\n' > "$S"
out=$(ws 'pm_undo_run womp' <<< $'\n')
check "Undo without the battery: not called done, says why" \
    eval '[[ "$(last_rc K_it_wakeset)" == 1 ]] && has "$out" "On battery: not listed"'
check "Undo without the battery: its record kept" has "$(cat "$S")" $'pm.b.womp\t1'
check "Undo without the battery: the adapter put back" has "$(sec AC | grep womp)" 0

# 15. A UPS attached to a laptop. macopt neither shows nor keeps its settings,
# so it does not change them (pmset -a would).
ups() { # ups <powermode> <sms> <hibernatemode> — for battery and adapter; the UPS has 0 0 3
    printf '%s Power:\n powermode            %s\n sms                  %s\n hibernatemode        %s\n' \
        Battery "$1" "$2" "$3" AC "$1" "$2" "$3" UPS 0 0 3
}
ups 0 0 3 > "$P.custom"; rm -f "${CASE_OUT:?}/state/saved.tsv"
ws 'sl_apply hibernate; sms_on; pm_mode_apply 1' <<< $'y\n\n\n\n' > /dev/null
check "UPS attached: written for battery and adapter only" eq "$(cat "$P.custom")" "$(ups 1 1 25)"
ws 'pm_mode_apply 2; pm_undo_run hibernatemode' <<< $'\n\n' > /dev/null
check "UPS attached: High Power and Put back too" eq "$(cat "$P.custom")" "$(ups 2 1 3)"
