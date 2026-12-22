# kind: read
# An undo record is kept when a read fails once, on fake commands: the
# delayed_ack record when only the boot time can be read (the UUID read
# failed), and the .DS_Store record when the write went through but the
# check could not read the value back, also after an Undo that cannot read
# it either. A firewall switch that cannot be read right before its change is
# not changed. Also: trunc_text never gives a row wider than asked, an emoji
# with its variation selector included.
. tests/fake.sh

# trunc_text: U+FE0F widens the ❤ before it; both go rather than overflow.
out=$(app 'for w in 2 3 4 6; do s=$(trunc_text "$w" "❤️x"); printf "%s:%s " "$w" "$(disp_width "$s")"; s=$(trunc_text "$w" "AA❤️xyz"); printf "%s:%s " "$w" "$(disp_width "$s")"; done' < /dev/null)
printf '     widths %s\n' "$out"
fits() { local p; for p in $out; do (( ${p#*:} <= ${p%%:*} )) || return 1; done; }
check "trunc_text: never wider than the width" fits

# delayed_ack: the UUID read fails (uuid.fail), the boot time still reads.
cp "$FAKE/sysctl" "$FAKE/sysctl.base"
fake sysctl '
case "${*: -1}" in
    kern.bootsessionuuid) [[ -f "$CASE_OUT/uuid.fail" ]] && exit 1
                          cat "$CASE_OUT/uuid" ;;
    kern.boottime) echo "{ sec = 1700000000, usec = 0 } Tue Nov 14 22:13:20 2023" ;;
    *) exec "$FAKE/sysctl.base" "$@" ;;
esac'
U=00000000-1111-2222-3333-444444444444
printf '%s\n' "$U" > "$CASE_OUT/uuid"
app "saved_set tcp.delayed_ack 2 && saved_set tcp.boot $U" < /dev/null
: > "$CASE_OUT/uuid.fail"
check "delayed_ack: kept when only the boot time reads" eq "$(app 'tcp_kept; echo $?' < /dev/null)" 0
check "delayed_ack: the record still there" eq "$(app 'saved_get tcp.delayed_ack' < /dev/null)" 2
rm -f "${CASE_OUT:?}/uuid.fail"
printf '%s\n' 99999999-1111-2222-3333-444444444444 > "$CASE_OUT/uuid"
check "delayed_ack: another boot's UUID still drops it" eq "$(app 'tcp_kept; echo $?' < /dev/null)" 1
check "delayed_ack: and the record is gone" eq "$(app 'saved_get tcp.delayed_ack || echo none' < /dev/null)" none
# A record with no tcp.boot at all goes, even while only the boot time reads.
app "saved_set tcp.delayed_ack 2" < /dev/null
: > "$CASE_OUT/uuid.fail"
check "delayed_ack: no boot kept, dropped" eq "$(app 'tcp_kept; echo $?' < /dev/null)" 1
rm -f "${CASE_OUT:?}/uuid.fail"

# .DS_Store: the write works, every read after it fails (ds.noread).
cp "$FAKE/defaults" "$FAKE/defaults.base"
fake defaults '
[[ "${1:-}" == read && -f "$CASE_OUT/ds.noread" ]] && exit 1
[[ "${1:-}" == write ]] && : > "$CASE_OUT/ds.noread"
exec "$FAKE/defaults.base" "$@"'
out=$(app 'CUR_G=4; CUR_ITEM=K_it_ds; ds_apply' <<< $'y\n\n')
check ".DS_Store: the write went through" called '^defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true'
check ".DS_Store: the check could not read it (failed)" eq "$(last_rc K_it_ds)" 1
check ".DS_Store: the undo record kept" eq "$(app 'saved_get ds.network' < /dev/null)" absent
# Reads still fail: the value is unknown, not "never set".
ds() { app "CUR_G=4; CUR_ITEM=K_it_ds; $1"; }
rec() { cat "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null; }
: > "$CALLS"
out=$(ds screen_dsstore <<< $'1\n\n2\n\n0\n')
check ".DS_Store, unreadable: the screen says unknown" eval 'grep -qE "Right now +Unknown" <<< "$out" && ! grep -q "Written everywhere" <<< "$out"'
check ".DS_Store, unreadable: Apply says why and writes nothing" eval 'grep -q "Could not read the current setting" <<< "$out" && ! called "^defaults write"'
check ".DS_Store, unreadable: Undo is no success" eq "$(last_rc K_it_ds)" 1
check ".DS_Store, unreadable: the undo record kept" eq "$(rec)" $'ds.network\tabsent'
rm -f "${CASE_OUT:?}/ds.noread"
check ".DS_Store, readable again: Undo works, the record goes" eq "$(ds 'ds_undo > /dev/null; ds_current' <<< $'\n') $(last_rc K_it_ds) $(rec)" "absent 0 "
# A refused write still leaves nothing to undo.
rm -f "${CASE_OUT:?}/ds.noread" "${CASE_OUT:?}/state/saved.tsv"
fake defaults '
[[ "${1:-}" == write ]] && exit 1
exec "$FAKE/defaults.base" "$@"'
out=$(app 'CUR_G=4; CUR_ITEM=K_it_ds; ds_apply' <<< $'y\n\n')
check ".DS_Store: a refused write keeps no record" eq "$(app 'saved_get ds.network || echo none' < /dev/null)" none

# Firewall: the value read after the password is the one kept for undo. When
# that read fails (it works once here), the switch is left as it is.
fake socketfilterfw '
case "$1" in
    --getglobalstate) echo "Firewall is enabled. (State = 1)" ;;
    --getstealthmode) rm "${CASE_OUT:?}/fw.once" 2>/dev/null && echo "Firewall stealth mode is on" ;;
esac'
: > "$CASE_OUT/fw.once"
out=$(app 'FW_BIN="$FAKE/socketfilterfw"; CUR_G=3; CUR_ITEM=K_it_fw; fw_read; fw_toggle stealth' <<< '')
check "firewall, unreadable after the password: not changed" eval '[[ ! -e "$CASE_OUT/fw.once" ]] && ! called "setstealthmode"'
check "firewall, unreadable after the password: says so" eval 'grep -qF "The current value of \"Stealth mode\" could not be read" <<< "$out"'
