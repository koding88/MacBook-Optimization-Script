# kind: read
# Power › Charge limit and Energy mode, on fake commands (tests/fake.sh):
# which way a limit is set on each chip, macOS and firmware (chg_route);
# both items greyed out with the right reason on a Mac without a battery
# or Low Power Mode; the screen per route; Energy mode set to Low, read
# back and undone through a fake pmset.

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
