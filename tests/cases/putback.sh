# kind: read
# Put everything back (key R) for the kinds of change the write cases do not
# take through it, on fake commands (tests/fake.sh): Energy mode, sleep and
# wake settings (pmset), Hard drive protection, the charge limit service on
# Intel (BCLM), Touch ID for sudo, the open files daemon and its limits, a
# HiDPI file, an animation switch, a typing switch, two window switches, a
# menu bar spacing switch (per host, put back on 15 where the row is greyed)
# and a build folder left out of Time Machine. Each comes back, is read back
# and recorded; a new resolution is only named; then nothing is left to put
# back. A Touch ID rule macopt did not write is named, not passed over; with
# admin rights refused, only the steps that need them are left out; TRIM, of
# which there is no record, is named on Intel.

. tests/fake.sh
R="$CASE_OUT/root"
mkdir -p "$R/pam.d" "$R/LaunchDaemons" "$R/PrivilegedHelperTools" "$R/Overrides/DisplayVendorID-610" \
    "$R/Overrides/DisplayVendorID-611"
LABEL=com.github.koding88.macopt

# What macopt changed, and the originals it kept.
# pmset_now <mode> <hibernatemode> <standby> <autopoweroff> <sms> <womp on
# battery> <womp on adapter> <powernap on battery> <tcpkeepalive on adapter>
# (powernap on the adapter and tcpkeepalive on battery stay 1)
pmset_now() {
    printf '%s:\n powermode            %s\n hibernatemode        %s\n standby              %s\n autopoweroff         %s\n sms                  %s\n womp                 %s\n powernap             %s\n tcpkeepalive         %s\n' \
        "Battery Power" "$1" "$2" "$3" "$4" "$5" "$6" "$8" 1
    printf '%s:\n powermode            %s\n hibernatemode        %s\n standby              %s\n autopoweroff         %s\n sms                  %s\n womp                 %s\n powernap             %s\n tcpkeepalive         %s\n' \
        "AC Power" "$1" "$2" "$3" "$4" "$5" "$7" 1 "$9"
}
# Wake settings: womp was off on battery and on with the adapter; macopt
# swapped both, so a write for both sources at once (-a) cannot put it back.
# It also turned powernap off on battery and tcpkeepalive on with the adapter
# (one source each, kept only for that source).
pmset_now 1 0 0 0 1 1 0 0 1 > "$CASE_OUT/pmset.custom"
before=$(pmset_now 0 3 1 1 0 0 1 1 0)
echo 'BCLM ui8 80' > "$CASE_OUT/smc"
: > "$R/LaunchDaemons/$LABEL.charge.plist"; : > "$R/PrivilegedHelperTools/$LABEL.charge.js"
printf '%s\n' '# sudo' 'auth       include        sudo_local' 'account    required       pam_permit.so' > "$R/pam.d/sudo"
printf '%s\n' '# sudo_local' 'auth       sufficient     pam_tid.so' > "$R/pam.d/sudo_local"
: > "$R/pam_tid.so.2"
app 'mf_plist_ours' < /dev/null > "$R/LaunchDaemons/$LABEL.maxfiles.plist"
echo '65536 200000' > "$CASE_OUT/maxfiles"
HD="$R/Overrides/DisplayVendorID-610/DisplayProductID-a050"
cat > "$HD" <<'EOP'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>DisplayProductName</key>
    <string>macopt HiDPI</string>
</dict>
</plist>
EOP
: > "$R/Overrides/DisplayVendorID-610/DisplayProductID-b000"   # another display's, not macopt's
cp "$HD" "$R/Overrides/DisplayVendorID-611/DisplayProductID-a050"   # alone in a folder macopt made
mkdir -p "$CASE_OUT/defaults/com.apple.universalaccess"
printf 1 > "$CASE_OUT/defaults/com.apple.universalaccess/reduceMotion"
mkdir -p "$CASE_OUT/defaults/NSGlobalDomain" "$CASE_OUT/defaults/com.apple.dock" "$CASE_OUT/defaults/com.apple.WindowManager"
printf 0 > "$CASE_OUT/defaults/NSGlobalDomain/NSAutomaticQuoteSubstitutionEnabled"
printf 0 > "$CASE_OUT/defaults/com.apple.dock/mru-spaces"
printf 0 > "$CASE_OUT/defaults/com.apple.WindowManager/EnableTiledWindowMargins"
mkdir -p "$CASE_OUT/defaults/host:NSGlobalDomain"
printf 8 > "$CASE_OUT/defaults/host:NSGlobalDomain/NSStatusItemSpacing"
for s in b c; do
    printf 'pm.%s.mode\t0\npm.%s.hibernatemode\t3\npm.%s.standby\t1\npm.%s.autopoweroff\t1\n' "$s" "$s" "$s" "$s"
done > "$MACOPT_STATE_DIR/saved.tsv"
printf 'pm.b.womp\t0\npm.c.womp\t1\npm.b.powernap\t1\npm.c.tcpkeepalive\t0\n' >> "$MACOPT_STATE_DIR/saved.tsv"
printf '%s\t%s\n' sms.value 0 chg.BCLM 100 tid.created 1 mf.rt.soft 10240 mf.rt.hard 30720 \
    hidpi.610.a050 dir hidpi.611.a050 dir tw.ua.reduceMotion 0 tw.g.NSAutomaticQuoteSubstitutionEnabled absent \
    tw.dock.mru-spaces 1 tw.wm.EnableTiledWindowMargins absent tw.host.NSStatusItemSpacing 12 \
    res.1 1920x1080 >> "$MACOPT_STATE_DIR/saved.tsv"
chmod 600 "$MACOPT_STATE_DIR/saved.tsv"
# A build folder macopt left out of Time Machine (fake tmutil and xattr).
TX="$HOME/dev/web/node_modules"
mkdir -p "$TX" && touch "$TX/.fake-tm-excluded"
TX=$(cd -P "$TX" && pwd -P)
printf '%s\t%s\n' "$(stat -f '%d:%i' "$TX")" "$TX" > "$MACOPT_STATE_DIR/tm-excluded.txt"

ra() { app "PLAT_ARCH=intel; PLAT_OS=1500; screen_restore_all; echo \"RA_RC=\$RA_RC\""; }
ra_rc() { awk -F '\t' -v k="$1" '$2 == k && $3 == "K_act_ra" { rc = $4 } END { print rc }' \
    "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null; }

out=$(ra <<< $'y\n\n')
check "listed and done (RA_RC 0)" eval 'grep -q "RA_RC=0$" <<< "$out"'
check "Time Machine: listed by what it puts back, under its item" eval 'grep -A1 -F "Cleanup › Trash, large and old files" <<< "$out" | grep -qxF "    $(app "t K_jk_tx_ra" < /dev/null)"'
for it in K_it_pmode K_it_sleep K_it_chglim K_it_sms K_it_wakeset K_it_touchid K_jk_tx_ra K_it_maxfiles K_it_hidpi K_it_anim K_it_finder K_it_windows; do
    check "history: $it put back, rc 0" eq "$(ra_rc "$it")" 0
done
check "pmset: energy mode, sleep, sms, womp, powernap and tcpkeepalive per source as they were" eq "$(cat "$CASE_OUT/pmset.custom")" "$before"
check "charge limit: BCLM back to 100" eq "$(cat "$CASE_OUT/smc")" "BCLM ui8 100"
check "charge limit: service files gone" \
    eval '[[ ! -e "$R/LaunchDaemons/$LABEL.charge.plist" && ! -e "$R/PrivilegedHelperTools/$LABEL.charge.js" ]]'
check "Touch ID: the sudo_local macopt made is gone" eval '[[ ! -e "$R/pam.d/sudo_local" ]]'
check "open files: macopt's daemon gone" eval '[[ ! -e "$R/LaunchDaemons/$LABEL.maxfiles.plist" ]]'
check "open files: limits as they were" eq "$(cat "$CASE_OUT/maxfiles")" "10240 30720"
check "HiDPI: macopt's file gone, the other display's kept" \
    eval '[[ ! -e "$HD" && -e "$R/Overrides/DisplayVendorID-610/DisplayProductID-b000" ]]'
check "HiDPI: a folder macopt made, left empty, gone" eval '[[ ! -e "$R/Overrides/DisplayVendorID-611" ]]'
check "Time Machine: macopt's mark and its record gone" \
    eval '[[ ! -e "$TX/.fake-tm-excluded" && ! -e "$MACOPT_STATE_DIR/tm-excluded.txt" ]]'
check "animation switch as it was" eq "$(cat "$CASE_OUT/defaults/com.apple.universalaccess/reduceMotion")" 0
check "typing switch: key deleted again" eval '[[ ! -e "$CASE_OUT/defaults/NSGlobalDomain/NSAutomaticQuoteSubstitutionEnabled" ]]'
check "Spaces order as it was" eq "$(cat "$CASE_OUT/defaults/com.apple.dock/mru-spaces")" 1
check "tiling margins: key deleted again" eval '[[ ! -e "$CASE_OUT/defaults/com.apple.WindowManager/EnableTiledWindowMargins" ]]'
check "menu bar spacing: 12 back, per host" eq "$(cat "$CASE_OUT/defaults/host:NSGlobalDomain/NSStatusItemSpacing")" 12
check "menu bar spacing: written with -currentHost" called '^defaults -currentHost write NSGlobalDomain NSStatusItemSpacing -int 12$'
check "the new resolution only named" eval 'grep -q "resolution is not done here" <<< "$out"'
check "only the resolution is still kept" eq "$(cut -f1 "$MACOPT_STATE_DIR/saved.tsv")" res.1
check "sudo refused nothing" eval '! called "fake sudo: refused"'

txt() { app "t $1" < /dev/null; }
# has <output> <text> — the text, however the screen wrapped it
has() { tr '\n' ' ' <<< "$1" | tr -d '│' | tr -s ' ' | grep -qF -- "$2"; }
S="$MACOPT_STATE_DIR/saved.tsv"
none=$(txt K_ra_none)
out=$(ra <<< $'\n')
check "a resolution still kept: named, not called nothing to put back" eval '! has "$out" "$none" && has "$out" "resolution is not done here"'
: > "$S"
out=$(app 'screen_restore_all; echo "RA_RC=$RA_RC"' <<< $'\n')
check "then nothing left" eval 'has "$out" "$none" && has "$out" "RA_RC=0"'
check "TRIM not named on Apple silicon" eval '! has "$out" "trimforce"'

# A Touch ID rule macopt did not write (tid.created kept): named, never
# "nothing to put back", alone or next to a step that worked.
printf '%s\n' '# sudo_local' 'auth       sufficient     pam_tid.so' 'auth       required       pam_tid.so' > "$R/pam.d/sudo_local"
printf 'tid.created\t1\n' > "$S"
out=$(ra <<< $'\n')
check "a foreign Touch ID rule: named, not called nothing to put back, RA_RC 1" \
    eval 'has "$out" "a Touch ID rule macopt did not write" && ! has "$out" "$none" && has "$out" "RA_RC=1"'
printf 0 > "$CASE_OUT/defaults/com.apple.dock/mru-spaces"
printf 'tid.created\t1\ntw.dock.mru-spaces\t1\n' > "$S"
out=$(ra <<< $'y\n\n'); end=${out##*╭}
check "a foreign Touch ID rule next to a step that worked: named at the end too, not Done, RA_RC 1" \
    eval 'eq "$(cat "$CASE_OUT/defaults/com.apple.dock/mru-spaces")" 1 && has "$end" "a Touch ID rule macopt did not write" && ! has "$end" "$(txt K_done)" && has "$end" "RA_RC=1"'

# Admin rights refused (a standard account, a wrong password): what needs
# none goes back, the rest is named, kept, and not in History.
fake sudo 'echo "someone is not in the sudoers file." >&2; exit 1'
printf 0 > "$CASE_OUT/defaults/com.apple.dock/mru-spaces"
printf 'sms.value\t0\ntw.dock.mru-spaces\t1\n' > "$S"
rm -f "$MACOPT_STATE_DIR/history.tsv"
pmset_now 0 3 1 1 1 0 1 1 0 > "$CASE_OUT/pmset.custom"
before=$(cat "$CASE_OUT/pmset.custom"); : > "$CALLS"
sms="Power & battery › Hard drive protection"; win="Interface › Windows, Mission Control"
out=$(ra <<< $'y\n\n')
list=${out%%"$(txt K_confirm)"*}; end=${out##*╭}
check "no admin rights: said before the question which step needs them" \
    eval '[[ "$list" == *"$win"*"$(txt K_ra_admin)"*"$sms"* ]]'
check "no admin rights: the Spaces order is back all the same" \
    eq "$(cat "$CASE_OUT/defaults/com.apple.dock/mru-spaces") $(ra_rc K_it_windows)" "1 0"
check "no admin rights: the step that needs them did not run, nor asked again" \
    eval 'eq "$(cat "$CASE_OUT/pmset.custom") $(grep -c "^sudo -v" "$CALLS")" "$before 1" && [[ -z "$(last_rc K_it_sms)" ]] && grep -q "^sms.value" "$S"'
check "no admin rights: the summary names it once, RA_RC 1" \
    eval 'eq "$(grep -cF "$sms" <<< "$end")" 1 && has "$end" "$(txt K_ra_noadmin) $sms" && has "$end" "RA_RC=1"'
printf 'sms.value\t0\n' > "$S"
out=$(ra <<< $'y\n\n')
check "no admin rights and no other step: stops, RA_RC 2" \
    eval 'has "$out" "$(txt K_auth_fail)" && has "$out" "RA_RC=2" && [[ -z "$(last_rc K_it_sms)" ]]'

# TRIM leaves no record: named on Intel, where macopt can turn it on.
check "TRIM named on Intel" has "$out" "sudo trimforce disable"
