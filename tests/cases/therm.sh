# kind: read
# Monitoring › Temperature, Quick check and Mac slow or hot: the thermal
# pressure level macOS posts (notifyutil -g, no root) and the heat part of
# pmset -g sysload, on fake notifyutil and pmset. Nominal is never green and
# never an all-clear; Heavy or higher counts as slowed down by heat;
# Moderate is shown but is not a slowdown; a value macopt does not know is
# shown as such; the highest level seen survives the redraw, which runs in a
# subshell. Research: docs/research/verification/thermal_pressure.md.
# The sensors: how long an old temperature stands in, and what the cores of an
# Intel Mac are called.

. tests/fake.sh

# The level notifyutil prints comes from $CASE_OUT/press: absent = no output
# and exit 1 (as when the command is refused). $CASE_OUT/pre, when there, is
# printed first, as a line of another key.
fake notifyutil '
f="$CASE_OUT/press"
[[ "$1" == -g && -f "$f" ]] || exit 1
[[ -f "$CASE_OUT/pre" ]] && cat "$CASE_OUT/pre"
printf "%s %s\n" "$2" "$(cat "$f")"'
# pmset -g therm from $CASE_OUT/therm, -g sysload from $CASE_OUT/sysload.
fake pmset '
case "$1 $2" in
    "-g therm")   cat "$CASE_OUT/therm" 2>/dev/null ;;
    "-g sysload") cat "$CASE_OUT/sysload" 2>/dev/null ;;
    *) exit 1 ;;
esac'

AS_THERM='Note: No thermal warning level has been recorded
Note: No performance warning level has been recorded
Note: No CPU power status has been recorded'
printf '%s\n' "$AS_THERM" > "$CASE_OUT/therm"
printf '%s\n' '2026-01-01 10:00:00 +0000 ' '  combined level = OK' '  - user level = OK' \
    '  - battery level = Great' '  - thermal level = Great' > "$CASE_OUT/sysload"

# Colours as markers, so a row's colour can be read: <g>reen <y>ellow <r>ed <m>uted.
COL='C_GREEN="<g>"; C_YELLOW="<y>"; C_RED="<r>"; C_MUTED="<m>"; C_RESET=""'
# temp — the Temperature screen's rows (no sensors), drawn in a subshell as mon_live does
temp() { app "$COL; SENS_G=(); FAN_AC=(); BATT_TEMP=''; CUR_G=6; CUR_ITEM=K_it_therm; therm_read; ${1:-:}; printf '%s\n' \"\$(mon_therm_draw)\"; echo \"OK=\$THERM_OK\"" < /dev/null; }
level() { if [[ -n "$1" ]]; then printf '%s\n' "$1" > "$CASE_OUT/press"; else rm -f "${CASE_OUT:?}/press"; fi; }

level 0
out=$(temp)
check "Nominal: said as macOS's word, muted" eval 'grep -qE "Heat pressure +<m>. macOS reports Nominal$" <<< "$out"'
check "Nominal: nothing green" eval '! grep -q "<g>" <<< "$out"'
check "Nominal: state stays unknown (2)" eval 'grep -qx "OK=2" <<< "$out"'
check "Nominal: no 'no heat level' row as well" eval '! grep -qF "reports no heat level" <<< "$out"'
check "Nominal: the note says it proves nothing" eval 'grep -qF "does not prove" <<< "$out"'
check "advisory Great: no row (it proves nothing)" eval '! grep -qF "Heat advisory" <<< "$out"'
check "no peak row while all was Nominal" eval '! grep -qF "Peak this session" <<< "$out"'
check "notifyutil asked for the documented key" called '^notifyutil -g com\.apple\.system\.thermalpressurelevel$'

level 1
out=$(temp)
check "Moderate: yellow" eval 'grep -qE "Heat pressure +<y>. macOS reports Moderate" <<< "$out"'
check "Moderate: not a slowdown (2)" eval 'grep -qx "OK=2" <<< "$out"'

level 2
out=$(temp)
check "Heavy: yellow" eval 'grep -qE "Heat pressure +<y>. macOS reports Heavy" <<< "$out"'
check "Heavy: no peak row that repeats it" eval '! grep -qF "Peak this session" <<< "$out"'
check "Heavy: slowed down by heat (0)" eval 'grep -qx "OK=0" <<< "$out"'
level 3
out=$(temp)
check "Trapping: red, 0" eval 'grep -qE "Heat pressure +<r>. macOS reports Trapping" <<< "$out" && grep -qx "OK=0" <<< "$out"'
level 4
out=$(temp)
check "Sleeping: red, 0" eval 'grep -qE "Heat pressure +<r>. macOS reports Sleeping" <<< "$out" && grep -qx "OK=0" <<< "$out"'

level 7
out=$(temp)
check "unknown level 7: shown as unknown, muted" eval 'grep -qE "Heat pressure +<m>. level 7, unknown to macopt" <<< "$out"'
check "unknown level 7: no slowdown claimed" eval 'grep -qx "OK=2" <<< "$out"'
level 999
check "level 999: shown whole at 50 columns" eval 'app "COLUMNS=50; theme_width; therm_read; therm_rows" < /dev/null | grep -qE "Heat pressure +. level 999, unknown to macopt$"'
level 1000
check "four digits: not taken" eval 'temp | grep -qE "Heat +<m>. macOS reports no heat level"'
level abc
out=$(temp)
check "not a number: no pressure row" eval '! grep -qE "Heat pressure +<" <<< "$out"'
check "not a number: no heat level, muted" eval 'grep -qE "Heat +<m>. macOS reports no heat level" <<< "$out"'
level 0
printf '%s\n' 'com.apple.system.other 3' > "$CASE_OUT/pre"
out=$(temp)
rm -f "${CASE_OUT:?}/pre"
check "another key's line first: the level of the asked key" eval 'grep -qE "Heat pressure +<m>. macOS reports Nominal" <<< "$out" && grep -qx "OK=2" <<< "$out"'
level ""
out=$(temp)
check "notifyutil fails: no heat level, no note" eval 'grep -qF "reports no heat level" <<< "$out" && ! grep -qF "does not prove" <<< "$out"'

# The highest level read survives: collect reads 2 then 0, the draw runs in a subshell.
level 2
out=$(temp "printf '0\n' > '$CASE_OUT/press'; therm_read")
check "peak: now Nominal, Heavy seen before" eval 'grep -qE "Heat pressure +<m>. macOS reports Nominal" <<< "$out" && grep -qE "Peak this session +<y>. Heavy$" <<< "$out"'
level 2
out=$(temp "printf '7\n' > '$CASE_OUT/press'; therm_read")
check "peak: now a level macopt does not know, Heavy seen before" eval 'grep -qE "Peak this session +<y>. Heavy$" <<< "$out"'

# Advisory: OK or Bad is yellow; text macopt does not know is left out.
level 0
sed -i '' 's/thermal level = Great/thermal level = OK/' "$CASE_OUT/sysload"
check "advisory OK: yellow" eval 'temp | grep -qE "Heat advisory +<y>. OK$"'
sed -i '' 's/thermal level = OK/thermal level = Bad/' "$CASE_OUT/sysload"
check "advisory Bad: yellow" eval 'temp | grep -qE "Heat advisory +<y>. Bad"'
sed -i '' 's/thermal level = Bad/thermal level = Hot/' "$CASE_OUT/sysload"
out=$(temp)
check "advisory unknown word: no row" eval 'grep -qE "Heat pressure +<m>. macOS reports Nominal" <<< "$out" && ! grep -qE "Heat advisory +<" <<< "$out"'

# Intel: CPU_Speed_Limit stays the main source; the level is added when not Nominal.
printf '%s\n' 'CPU Power notify' '	CPU_Scheduler_Limit 	= 100' '	CPU_Available_CPUs 	= 8' '	CPU_Speed_Limit 	= 100' > "$CASE_OUT/therm"
level 0
out=$(temp "PLAT_ARCH=intel")
check "Intel 100 %, Nominal: green, no pressure row" eval 'grep -qE "Heat +<g>. No heat throttling" <<< "$out" && ! grep -qE "Heat pressure +<" <<< "$out" && ! grep -qF "does not prove" <<< "$out" && grep -qx "OK=1" <<< "$out"'
level 2
out=$(temp "PLAT_ARCH=intel")
check "Intel 100 %, Heavy: the level alone, no green, 0" eval '! grep -q "<g>" <<< "$out" && grep -qE "Heat pressure +<y>. macOS reports Heavy" <<< "$out" && grep -qx "OK=0" <<< "$out"'
sed -i '' 's/CPU_Speed_Limit 	= 100/CPU_Speed_Limit 	= 70/' "$CASE_OUT/therm"
level 0
check "Intel 70 %: limited, yellow" eval 'temp "PLAT_ARCH=intel" | grep -qE "Heat +<y>. CPU limited to 70% speed"'

# Quick check and Mac slow or hot follow THERM_OK.
printf '%s\n' "$AS_THERM" > "$CASE_OUT/therm"
# qc — the real Quick check (its advice included), its other sources stubbed
qc() { app "$COL; DISK_FREE=''; DISK_TOTAL=0; MEM_PRESSURE=1; PLAT_BATT=0; DISK_SMART=''; sys_uptime() { echo 1 0 0; }; ui_uptime() { echo 1d; }; sec_rows() { :; }; tm_last_row() { :; }; therm_read; qc_draw" < /dev/null; }
# slow — the real Mac slow or hot on one line, only kernel_task busy: cooling
# the Mac is one of its jobs, so heat is its reason only when macOS says so
slow() { app "therm_read; TOP_PCT=(60.0); TOP_CMD=(kernel_task); MEM_PRESSURE=1; DISK_FREE=''; DISK_TOTAL=0; sys_uptime() { echo 0 0 0; }; mon_slow_draw" < /dev/null | tr '\n' ' ' | tr -s ' '; }
level 0
out=$(qc)
check "Quick check Nominal: macOS's word, muted, no heat advice" eval 'grep -qE "Heat pressure +<m>. macOS reports Nominal$" <<< "$out" && ! grep -qF "slowed down by heat" <<< "$out"'
out=$(slow)
check "slow or hot Nominal: no heat finding" eval '! grep -qF "slowed down by heat" <<< "$out"'
check "slow or hot Nominal: kernel_task is not put down to heat" eval 'grep -qF "kernel_task 60.0% i The core of macOS" <<< "$out" && ! grep -qF "Not the cause" <<< "$out"'
level 1
out=$(slow)
check "slow or hot Moderate: no heat finding, nor for kernel_task" eval 'grep -qF "The core of macOS" <<< "$out" && ! grep -qF "slowed down by heat" <<< "$out"'
level 2
out=$(qc)
check "Quick check Heavy: yellow row and advice" eval 'grep -qE "Heat pressure +<y>. macOS reports Heavy" <<< "$out" && grep -qF "slowed down by heat" <<< "$out"'
out=$(slow)
check "slow or hot Heavy: heat finding" eval 'grep -qF "slowed down by heat" <<< "$out"'
check "slow or hot Heavy: kernel_task cools the Mac" eval 'grep -qF "kernel_task 60.0% i Not the cause: macOS takes CPU time away" <<< "$out"'

# ---- sensors, from the fake SMC reader (tests/fake.sh)
# The last good value stands in for a bad reading (6.7) for 30 seconds by the
# clock, which also runs while the Mac sleeps; not from an earlier visit.
printf 'Tp01 flt 91.2\nTp05 flt 90.1\n' > "$CASE_OUT/smc"
out=$(app "sensor_family() { printf 'm2 base'; }; sensors_read; echo \"\$SENS_V\"
    printf 'Tp01 flt 6.7\nTp05 flt 45.0\n' > '$CASE_OUT/smc'
    for i in 1 2; do SECONDS=\$(( SECONDS + 20 )); sensors_read; echo \"\$SENS_V\"; done
    mon_live() { echo \"kept [\$SENS_LAST]\"; MON_KEY=''; }; screen_mon_therm" < /dev/null)
check "bad reading: the last good one for 30 s, then none" eq "$(sed '$d' <<< "$out" | tr '\n' '|')" "91.2 90.1|91.2 45.0|- 45.0|"
check "screen opened again: nothing kept from before" eq "$(tail -1 <<< "$out")" "kept []"
# An Intel Mac has one kind of core.
printf 'TC0P sp78 48.0\nTC0c sp78 55.0\nTC1c sp78 57.0\n' > "$CASE_OUT/smc"
out=$(temp 'PLAT_ARCH=intel; sensors_read')
check "Intel: the cores are CPU cores, beside the CPU" eval 'grep -qE "CPU +48 .C$" <<< "$out" && grep -qE "CPU cores +max 57 .C . avg 56 .C$" <<< "$out" && ! grep -qF "Performance" <<< "$out"'

# Every row fits at 50 columns in the three languages, uncut.
for lang in en vi zh; do
    for lv in 0 2 7; do
        level "$lv"
        out=$(app "COLUMNS=50; theme_width; i18n_load $lang; SENS_G=(); FAN_AC=(); BATT_TEMP=''; CUR_G=6; therm_read; therm_read; mon_therm_draw" < /dev/null)
        printf '%s\n' "$out" > "$CASE_OUT/w.$lang.$lv"
        check "$lang level $lv: fits 50 columns" eval 'python3 tools/width.py 50 "$CASE_OUT/w.$lang.$lv" > /dev/null'
        check "$lang level $lv: no row cut" eval '! grep -qF "…" "$CASE_OUT/w.$lang.$lv"'
    done
done

check "nothing but reads" eval '! grep -vE "^(notifyutil -g |pmset -g (therm|sysload)$|osascript -l JavaScript [^ ]*/smc\.js read )" "$CALLS"'
