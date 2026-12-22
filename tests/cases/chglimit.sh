# kind: read
# Power › Charge limit and Energy mode, on fake commands (tests/fake.sh):
# which way a limit is set on each chip, macOS and firmware (chg_route);
# both items greyed out with the right reason on a Mac without a battery
# or Low Power Mode; the screen per route; a limit that is changed, with the
# service's own script on a fake SMC; Energy mode set to Low, read back and
# undone through a fake pmset.

. tests/fake.sh

route() { app "PLAT_ARCH=$1; PLAT_OS=$2; SMC_OUT='$3'; chg_route; printf '%s' \"\$CHG_ROUTE\"" < /dev/null; }
check "Apple silicon 26.4: macOS's own limit" eq "$(route as 2604 '')" native
check "Apple silicon 27: macOS's own limit" eq "$(route as 2700 'CHTE ui32 0')" native
check "Apple silicon 26.3, CHTE: the service" eq "$(route as 2603 'CHTE ui32 0')" service
check "Apple silicon 15, CH0B: the service" eq "$(route as 1500 'CH0B hex_ 00')" service
check "Apple silicon 15, no key: none" eq "$(route as 1500 '')" nokeys
check "Intel with BCLM: the service" eq "$(route intel 1500 'BCLM ui8 100')" service
check "Intel without BCLM: none" eq "$(route intel 1500 '')" nokeys
check "Intel never takes the Apple silicon keys" eq "$(route intel 1500 'CHTE ui32 0')" nokeys
check "Intel 26.4 with BCLM: the service" eq "$(route intel 2604 'BCLM ui8 100')" service
check "Intel 26.4 without BCLM: none" eq "$(route intel 2604 '')" nokeys

# What macOS 27 answers for its own limit (battery PR #480).
own=$(app 'PLAT_ARCH=as; PLAT_OS=2700; pmset() { echo "$answer"; }
    for answer in "No battery level limits set" "manualChargeLimit, chargeSocLimitSoc = 80" "Limits moved"; do
        chg_read; printf "[%s] " "$CHG_LIMIT$CHG_BY"
    done' < /dev/null)
check "macOS 27: no limit set, 80, another answer" eq "$own" "[] [80native] [?] "

# The menu: an item's number is its place in group 2 (src/menu.sh).
pos() { grep -E '^ *"2\|' src/menu.sh | grep -n "|$1|" | cut -d: -f1; }
CL=$(pos K_it_chglim); PM=$(pos K_it_pmode)
msg() { app "$1; menu_prepare; MENU_AT=2; menu_dispatch $2; printf '%s' \"\$MENU_MSG\"" < /dev/null; }
check "no battery: Charge limit greyed, says why" eq "$(msg 'PLAT_BATT=0' "$CL")" "Charge limit: No battery"
check "battery: Charge limit opens" eq "$(msg 'PLAT_BATT=1; screen_chglimit() { echo opened; }' "$CL")" opened
printf 'AC Power:\n sleep                1\n' > "$CASE_OUT/pmset.custom"
check "no Low Power Mode: Energy mode greyed" \
    eq "$(msg 'unset PLAT_LPM' "$PM")" "Energy mode: This Mac has no Low Power Mode"
check "macOS 11: Energy mode needs 12" eq "$(msg 'unset PLAT_LPM; PLAT_OS=1100' "$PM")" "Energy mode: Needs macOS 12+"

# The screen per route: what option 1 offers.
: > "$CASE_OUT/smc"
out=$(app 'PLAT_ARCH=as; PLAT_OS=1500; CUR_G=1; CUR_ITEM=K_it_chglim; screen_chglimit' <<< $'0\n')
check "no key: option 1 off, says why" eval 'grep -q "the firmware has no switch for it" <<< "$out"'
echo 'BCLM ui8 100' > "$CASE_OUT/smc"
out=$(app 'PLAT_ARCH=intel; PLAT_OS=1500; CUR_G=1; CUR_ITEM=K_it_chglim; screen_chglimit' <<< $'0\n')
check "Intel with BCLM: option 1 offered" eval 'grep -q "\\[1\\]  Set or change the limit" <<< "$out"'
check "Intel with BCLM: the Intel note" eval 'grep -q "holds the limit (BCLM)" <<< "$out"'
out=$(app 'PLAT_ARCH=as; PLAT_OS=2604; CUR_G=1; CUR_ITEM=K_it_chglim; screen_chglimit' <<< $'0\n')
check "26.4: points to System Settings" eval 'grep -q "its own Charge Limit" <<< "$out"'
check "the screens wrote nothing" eval '! called "^(sudo|launchctl|nvram|defaults) "'

# A limit that is changed. launchd is a flag here (the last exit code of the
# job), and loading the job runs the installed script's own tick once, as
# RunAtLoad does; only the SMC and the battery level come from files. A
# limit listed in chg.bad fails that run.
cat > "$CASE_OUT/files.js" <<'EOF'
var SMC, PCT;
function smc() { return ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(SMC, 4, null)); }
function readKey(conn, k) {
    var m = smc().match(new RegExp('^' + k + ' (\\S+) (\\d+)$', 'm')), n;
    if (!m) return null;
    n = Number(m[2]);
    return m[1] === 'ui32' ? [n >>> 24, (n >>> 16) & 255, (n >>> 8) & 255, n & 255] : [n];
}
function writeKey(conn, k, b) {
    var n = b.reduce(function (a, x) { return a * 256 + x; }, 0);
    $(smc().replace(new RegExp('^(' + k + ' \\S+) \\d+$', 'm'), '$1 ' + n))
        .writeToFileAtomicallyEncodingError(SMC, true, 4, null);
}
function battery() { return PCT; }
function run(argv) {
    SMC = argv[0]; PCT = Number(argv[1]);
    return argv[2] === 'tick' ? tick(null, percent(argv[3], 50, 100)) : normal(null, argv[3], argv[4]);
}
EOF
fake osascript '
case " $* " in
    *" read "*) rm "${CASE_OUT:?}/blind" 2>/dev/null && exit 1   # the next read fails
       cat "$CASE_OUT/smc" ;;
    *) js="$3"; shift 3; cat "$js" "$CASE_OUT/files.js" > "$CASE_OUT/run.js"
       exec /usr/bin/osascript -l JavaScript "$CASE_OUT/run.js" "$CASE_OUT/smc" "$(cat "$CASE_OUT/pct")" "$@" ;;
esac'
fake launchctl '
arg() { /usr/libexec/PlistBuddy -c "Print :ProgramArguments:$1" "$p"; }
p="${3:-}"; job="$CASE_OUT/job"
case "$1" in
    bootstrap)
        [[ -f "$job" ]] && { echo "Bootstrap failed: 5: Input/output error"; exit 5; }
        if grep -qx "$(arg 5)" "$CASE_OUT/chg.bad"; then echo 1 > "$job"; exit 0; fi
        osascript -l JavaScript "$(arg 3)" "$(arg 4)" "$(arg 5)" > /dev/null; echo "$?" > "$job" ;;
    bootout) [[ -f "$job" ]] || exit 3; rm -f "${CASE_OUT:?}/job" ;;
    print) [[ -f "$job" ]] || exit 113; printf "\tlast exit code = %s\n" "$(cat "$job")" ;;
esac'
fake install 'src="${*: -2:1}"; [[ "${*: -1}" == "$CASE_OUT"/* ]] && exec cp "$src" "${*: -1}"; exit 97'
fake stat '
case "$2" in
    "%u %Lp") echo "0 755" ;;
    "%u %g %Lp") echo "0 0 644" ;;
    *) exec /usr/bin/stat "$@" ;;
esac'
fake ioreg 'printf "  \"CurrentCapacity\" = %s\n" "$(cat "$CASE_OUT/pct")"'
fake sleep 'exec /bin/sleep 0.01'   # nothing here takes time to wait for

# change <arch> <limit set before, or ""> <new limit> — on a Mac whose SMC,
# battery level and failing limits are in files; what it printed is in $out,
# and now() says how the Mac was left.
R="$CASE_OUT/root"
change() {
    rm -rf "${CASE_OUT:?}/root" "${CASE_OUT:?}/job"
    mkdir -p "$R/LaunchDaemons" "$R/PrivilegedHelperTools"
    out=$(app "PLAT_ARCH=$1; CUR_G=1; CUR_ITEM=K_it_chglim; old='$2'
        if [[ -n \"\$old\" ]]; then chg_plist \"\$old\" > \"\$CHG_PLIST\"; cp \"\$CHG_JS_SRC\" \"\$CHG_JS\"; echo 0 > \"\$CASE_OUT/job\"; fi
        chg_svc_read; chg_install $3" <<< '')
}
now() {
    local p="$R/LaunchDaemons/com.github.koding88.macopt.charge.plist" l=none
    [[ -f "$p" ]] && l=$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:5' "$p")
    printf '%s, job %s, %s' "$l" "$(cat "$CASE_OUT/job" 2>/dev/null || echo none)" "$(tr '\n' ' ' < "$CASE_OUT/smc")"
}
kept() { grep '^chg\.' "$MACOPT_STATE_DIR/saved.tsv" | tr '\t\n' '= '; }

# Intel: 80% works and 100 is kept for undo; a new limit of 70 does not.
echo 78 > "$CASE_OUT/pct"; echo 70 > "$CASE_OUT/chg.bad"
echo 'BCLM ui8 80' > "$CASE_OUT/smc"
printf 'chg.BCLM\t100\n' > "$MACOPT_STATE_DIR/saved.tsv"
change intel 80 70
check "a new limit fails: recorded as failed" eq "$(last_rc K_it_chglim)" 1
check "a new limit fails: the earlier one works again" eq "$(now)" "80, job 0, BCLM ui8 80 "
check "a new limit fails: the card says so" eval 'grep -q "earlier limit of 80% is active again" <<< "$out"'
check "a new limit fails: undo still knows the original" eq "$(kept)" "chg.BCLM=100 "
echo 80 >> "$CASE_OUT/chg.bad"
change intel 80 70
check "the earlier one fails too: nothing left" eq "$(now)" "none, job none, BCLM ui8 100 "
check "the earlier one fails too: the card says so" \
    eval 'grep -q "earlier limit of 80% is gone: the battery charges to 100%" <<< "$out"'
check "the earlier one fails too: nothing to undo" eq "$(kept)" ""
change intel "" 70
check "no earlier limit, the first fails: nothing left" eq "$(now)" "none, job none, BCLM ui8 100 "
check "no earlier limit: none is mentioned" eval 'grep -q "Did not work" <<< "$out" && ! grep -q "earlier limit" <<< "$out"'

# macopt's service is there and nothing is kept (another account set the limit,
# or macopt's folder was removed): that limit is macopt's own, not the value
# from before it, so undo charges to 100. And a value that cannot be read is
# not replaced.
S="$MACOPT_STATE_DIR/saved.tsv"; : > "$S"
printf 'BCLM ui8 60\nBFCL ui8 55\n' > "$CASE_OUT/smc"
change intel 60 90
check "macopt's own limit is not kept as the one from before it" eq "$(now)$(kept)" "90, job 0, BCLM ui8 90 BFCL ui8 85 "
app 'PLAT_ARCH=intel; CUR_G=1; CUR_ITEM=K_it_chglim; ra_chg' <<< '' > /dev/null
check "... and undo charges to 100" eq "$(now)" "none, job none, BCLM ui8 100 BFCL ui8 95 "
: > "$S"; touch "$CASE_OUT/blind"
change intel "" 90
check "BCLM cannot be read before the change: no limit set" eq "$(now) $(last_rc K_it_chglim)" "none, job none, BCLM ui8 100 BFCL ui8 95  1"
check "BCLM cannot be read before the change: says so" eval 'grep -qF "Could not read the current setting, so nothing was changed." <<< "$out"'

# Apple silicon, charging paused (CHTE 01000000) by the limit of 80: a higher
# limit starts from charging, or the 5% gap would hold the battery at 80.
rm -f "${CASE_OUT:?}/state/saved.tsv"
echo 70 > "$CASE_OUT/chg.bad"
paused='CHTE ui32 16777216'; charging='CHTE ui32 0'
echo 80 > "$CASE_OUT/pct"; echo "$paused" > "$CASE_OUT/smc"
change as 80 83
check "raised by 3: charging goes on" eq "$(now)" "83, job 0, $charging "
echo "$paused" > "$CASE_OUT/smc"
change as "" 83
check "the first limit, charging left paused by another tool: goes on" eq "$(now)" "83, job 0, $charging "
echo 90 > "$CASE_OUT/pct"; echo "$paused" > "$CASE_OUT/smc"
change as 80 85
check "raised, battery above it: still paused" eq "$(now)" "85, job 0, $paused "
echo 78 > "$CASE_OUT/pct"; echo "$paused" > "$CASE_OUT/smc"
change as 80 70
check "a lower limit fails: charging goes on to the earlier one" eq "$(now)" "80, job 0, $charging "

# Optimized Battery Charging came with macOS 11: the Battery screen of 10.15
# sends nobody looking for it.
out=$(app 'PLAT_ARCH=intel; PLAT_OS=1015; CUR_G=1; BATT_SP_DONE=1; BATT_HEALTH=""; BATT_COND=""
    pw_batt_collect; pw_batt_draw; echo "=== 11"; PLAT_OS=1100; pw_batt_draw' < /dev/null)
check "Battery, 10.15: no Optimized Battery Charging" eval '! grep -q "Optimized" <<< "${out%%=== 11*}"'
check "Battery, 11: its note" eval 'grep -q "Optimized" <<< "${out#*=== 11}"'

# Energy mode: Low, read back, then undo.
printf 'Battery Power:\n lowpowermode         0\n sleep                1\nAC Power:\n lowpowermode         0\n sleep                1\n' \
    > "$CASE_OUT/pmset.custom"
before=$(cat "$CASE_OUT/pmset.custom")
pm() { app "CUR_G=1; CUR_ITEM=K_it_pmode; $1"; }
out=$(pm screen_pmode <<< $'1\n\n0\n')
check "low: rc 0" eq "$(last_rc K_it_pmode)" 0
check "low: written on both power sources" eq "$(grep -c 'lowpowermode *1$' "$CASE_OUT/pmset.custom")" 2
check "low: High Power Mode greyed, says why" eval 'grep -q "this Mac has no High Power Mode" <<< "$out"'
check "low: the old values kept" eq "$(grep -c $'^pm\\.[bc]\\.mode\t0$' "$MACOPT_STATE_DIR/saved.tsv")" 2
out=$(pm screen_pmode <<< $'4\n\n0\n')
check "undo: rc 0" eq "$(last_rc K_it_pmode)" 0
check "undo: back as it was" eq "$(cat "$CASE_OUT/pmset.custom")" "$before"
check "undo: nothing kept" eval '! grep -q "^pm\." "$MACOPT_STATE_DIR/saved.tsv"'
