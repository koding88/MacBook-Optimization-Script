# kind: read
# Security › Touch ID for sudo, on fake commands and a fake /etc/pam.d
# (tests/fake.sh): turn it on (sudo_local made from the template, read
# back, one sudo through the new rules) and off (the file macopt made goes);
# a sudo test that fails puts it back; a sudo_local of the user's keeps its
# own lines; macOS 13's /etc/pam.d/sudo gets the line and loses it again;
# the guard refuses a file it would break, and a rule macopt does not manage
# is left alone. Every line that is not about pam_tid stays as it was.

. tests/fake.sh
PAM="$CASE_OUT/root/pam.d"
mkdir -p "$PAM" && : > "$CASE_OUT/root/pam_tid.so.2"
fake bioutil 'echo "Biometrics for user: 1 fingerprint"'

SUDO14='# sudo: auth account password session
auth       include        sudo_local
auth       sufficient     pam_smartcard.so
auth       required       pam_opendirectory.so
account    required       pam_permit.so
password   required       pam_deny.so
session    required       pam_permit.so'
SUDO13='# sudo: auth account password session
auth       sufficient     pam_smartcard.so
auth       required       pam_opendirectory.so
account    required       pam_permit.so
password   required       pam_deny.so
session    required       pam_permit.so'
TPL='# sudo_local: local config file which survives system update and is included for sudo
# uncomment following line to enable Touch ID for sudo
#auth       sufficient     pam_tid.so'
ON='auth       sufficient     pam_tid.so'

tid() { app "CUR_G=3; CUR_ITEM=K_it_touchid; $1"; }
saved() { awk -F '\t' -v k="$1" '$1 == k { print $2 }' "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null; }
rest() { grep -v pam_tid "$1" 2>/dev/null; }   # the lines that must never change
on_lines() { grep -c "^$ON\$" "$1" 2>/dev/null; }
reset() { rm -rf "$PAM" "$MACOPT_STATE_DIR" "$CASE_OUT/sudo-k.rc"; mkdir -p "$PAM" "$MACOPT_STATE_DIR"; : > "$CALLS"; }

# 1. macOS 14+, no sudo_local yet: on, then off.
reset
printf '%s\n' "$SUDO14" > "$PAM/sudo"; printf '%s\n' "$TPL" > "$PAM/sudo_local.template"
out=$(tid tid_enable <<< $'y\n\n')
check "on: rc 0" eq "$(last_rc K_it_touchid)" 0
check "on: sudo_local holds the rule once" eq "$(on_lines "$PAM/sudo_local")" 1
check "on: sudo_local mode 444" eq "$(stat -f %Lp "$PAM/sudo_local")" 444
check "on: the template's other lines unchanged" eq "$(rest "$PAM/sudo_local")" "$(rest "$PAM/sudo_local.template")"
check "on: /etc/pam.d/sudo untouched" eq "$(cat "$PAM/sudo")" "$SUDO14"
check "on: macopt made the file (tid.created 1)" eq "$(saved tid.created)" 1
check "on: one sudo through the new rules (sudo -k)" called '^sudo -k '
check "on: read back as on" eval 'tid "tid_read; echo \$TID_ON\$TID_ODD" < /dev/null | grep -qx 10'
out=$(tid tid_disable <<< $'\n')
check "off: rc 0" eq "$(last_rc K_it_touchid)" 0
check "off: the file macopt made is gone" eval '[[ ! -e "$PAM/sudo_local" ]]'
check "off: nothing kept" eq "$(saved tid.created)" ""
check "off: /etc/pam.d/sudo untouched" eq "$(cat "$PAM/sudo")" "$SUDO14"

# 2. The sudo test fails (Touch ID refused): the rule comes out again.
reset
printf '%s\n' "$SUDO14" > "$PAM/sudo"; printf '%s\n' "$TPL" > "$PAM/sudo_local.template"
echo 1 > "$CASE_OUT/sudo-k.rc"
out=$(tid tid_enable <<< $'y\n\n')
check "failed test: rc not 0" eval '[[ "$(last_rc K_it_touchid)" != 0 ]]'
check "failed test: said so" eval 'grep -qF "$(app "t K_tid_e_test" < /dev/null)" <<< "$out"'
check "failed test: sudo_local gone again" eval '[[ ! -e "$PAM/sudo_local" ]]'
check "failed test: nothing kept" eq "$(saved tid.created)" ""
rm -f "$CASE_OUT/sudo-k.rc"

# 3. The user's own sudo_local: their lines stay, the file stays.
reset
printf '%s\n' "$SUDO14" > "$PAM/sudo"
mine="$TPL
auth       optional       /opt/homebrew/lib/pam/pam_reattach.so"
printf '%s\n' "$mine" > "$PAM/sudo_local"
out=$(tid tid_enable <<< $'y\n\n')
check "theirs, on: rc 0" eq "$(last_rc K_it_touchid)" 0
check "theirs, on: the rule once" eq "$(on_lines "$PAM/sudo_local")" 1
check "theirs, on: their lines kept" eq "$(rest "$PAM/sudo_local")" "$(grep -v pam_tid <<< "$mine")"
check "theirs, on: tid.created 0" eq "$(saved tid.created)" 0
out=$(tid tid_disable <<< $'\n')
check "theirs, off: rc 0" eq "$(last_rc K_it_touchid)" 0
check "theirs, off: back to the file they had" eq "$(cat "$PAM/sudo_local")" "$mine"

# 4. macOS 13 and earlier: the line goes into /etc/pam.d/sudo, before the
# first rule, and comes out again.
reset
printf '%s\n' "$SUDO13" > "$PAM/sudo"; chmod 644 "$PAM/sudo"   # not 444: kept, not reset
out=$(tid tid_enable <<< $'y\n\n')
check "13, on: rc 0" eq "$(last_rc K_it_touchid)" 0
check "13, on: first rule is pam_tid" eq "$(grep -v '^#' "$PAM/sudo" | head -1)" "$ON"
check "13, on: other lines unchanged" eq "$(rest "$PAM/sudo")" "$SUDO13"
check "13, on: mode kept" eq "$(stat -f %Lp "$PAM/sudo")" 644
check "13, on: no sudo_local made" eval '[[ ! -e "$PAM/sudo_local" ]]'
out=$(tid tid_disable <<< $'\n')
check "13, off: rc 0" eq "$(last_rc K_it_touchid)" 0
check "13, off: the file as it was" eq "$(cat "$PAM/sudo")" "$SUDO13"

# 5. The guard: a /etc/pam.d/sudo without its account rules is not written.
reset
bad=$(grep -v '^account' <<< "$SUDO13")
printf '%s\n' "$bad" > "$PAM/sudo"
out=$(tid tid_enable <<< $'y\n\n')
check "guard: rc not 0" eval '[[ "$(last_rc K_it_touchid)" != 0 ]]'
check "guard: file untouched" eq "$(cat "$PAM/sudo")" "$bad"

# 6. An active pam_tid rule macopt does not manage: both choices are off,
# and nothing is written.
reset
odd="$(printf '%s\n' "$SUDO14" | sed '2a\
auth       required       pam_tid.so')"
printf '%s\n' "$odd" > "$PAM/sudo"; printf '%s\n' "$TPL" > "$PAM/sudo_local.template"
out=$(tid screen_touchid <<< $'1\n2\n0\n')
check "not macopt's: said so" eval 'grep -qF "$(app "t K_tid_odd_short" < /dev/null)" <<< "$out"'
check "not macopt's: nothing written" eval '[[ "$(cat "$PAM/sudo")" == "$odd" && ! -e "$PAM/sudo_local" ]]'
check "not macopt's: no sudo run" eval '! called "^sudo -n /bin/sh"'
