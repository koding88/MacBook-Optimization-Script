# kind: read
# Security, on fake commands (tests/fake.sh) and files inside this case's
# folder. Touch ID for sudo has a case of its own (touchid).
# Security status: the startup security level is judged in every language; a
# managed Mac is told that the update rows are its own settings only; the
# advice names a switch this macOS has.
# MDM check: only a block of the enrollment servers in /etc/hosts counts, not
# one of the server for software updates.
# Login and background items: a job that runs as root while a user account can
# change its program is marked and explained; one on a disk that is not
# connected is not called gone; a file that is no plist is counted; and the
# green line says no more than what was checked.
# Reset an app's privacy: apps in subfolders are in the list; for Full Disk
# Access, which macOS never asks for, nothing says that the app will ask.

. tests/fake.sh
SEC="CUR_G=3; CUR_ITEM=K_it_secstat"
says() { tr '\n' ' ' <<< "$out" | tr -s ' ' | grep -qF -- "$1"; }   # $out, also over a line break

# ---- Security status
# system_profiler gives the startup security level from $CASE_OUT/boot, in the
# language of the Mac, and macOS's table of translations is one of ours: one
# file for all languages, or one for each.
fake fdesetup 'echo "FileVault is On."'
fake spctl 'echo "assessments enabled"'
fake csrutil 'echo "System Integrity Protection status: enabled."'
fake system_profiler '
[[ "$*" == "-json SPiBridgeDataType" ]] || exit 0
printf "{\n  \"SPiBridgeDataType\" : [\n    {\n      \"ibridge_secure_boot\" : \"%s\"\n    }\n  ]\n}\n" "$(cat "$CASE_OUT/boot")"'
T="$CASE_OUT/tables"
mkdir -p "$T/one" "$T/each/fr.lproj"
printf '<plist version="1.0"><dict><key>fr</key><dict><key>Full Security</key><string>Tout</string><key>Reduced Security</key><string>Moins &#233;lev&#233;</string></dict></dict></plist>\n' \
    | plutil -convert binary1 -o "$T/one/Localizable.loctable" -
printf '"Full Security" = "Tout";\n"Reduced Security" = "Moins élevé";\n' > "$T/each/fr.lproj/Localizable.strings"
echo "Moins élevé" > "$CASE_OUT/boot"
# And the table of the macOS this runs on, when it has one.
export FR
FR=$(plutil -extract 'fr.Reduced Security' xml1 -o - \
    /System/Library/SystemProfiler/SPiBridgeReporter.spreporter/Contents/Resources/Localizable.loctable 2>/dev/null \
    | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p')
out=$(app "$SEC; C_GREEN=g: C_YELLOW=y: C_MUTED=m:; echo \"macOS: \$(sec_boot_key \"\$FR\")\"
    SEC_BOOT_DIR='$T/one'; sec_read; sec_draw; echo \"= \$(sec_boot_key Tout), \$(sec_boot_key Autre)\"
    SEC_BOOT_DIR='$T/each'; echo \"= \$(sec_boot_key 'Moins élevé')\"" < /dev/null)
check "status: a lowered startup security is yellow in any language" says "y:● Moins élevé"
check "status: and has its advice" says "Startup security is not at Full Security"
check "status: the level's English name from the table" eq "$(sed -n 's/^= //p' <<< "$out")" "Full Security, 
Reduced Security"
if [[ -n "$FR" ]]; then
    check "status: the same from macOS's own table" says "macOS: Reduced Security"
else
    echo "     skip macOS's own table: not found here, so the level stays grey in other languages"
fi

# The update rows come from this Mac's own settings. A managed Mac (enrolled,
# or a profile that sets software update) may follow another policy: said on
# this screen and in Quick check (the rows without "full"), and only there.
# Checking for updates is off at first: macOS 15 has no such switch any more.
fake profiles 'printf "Enrolled via DEP: No\nMDM enrollment: %s\n" "$(cat "$CASE_OUT/mdm")"'
mkdir -p "$CASE_OUT/mp"
echo No > "$CASE_OUT/mdm"
P="$CASE_OUT/part"
managed=$(app "$SEC; PLAT_OS=1400; SEC_MANAGED_PREFS='$CASE_OUT/mp'
    sec_read; echo \"\${SEC_MANAGED:-}\"; SEC_AU_AutomaticCheckEnabled=0
    sec_draw > '$P.14'; PLAT_OS=1500; { sec_draw; sec_rows; } > '$P.15'
    echo 'Yes (User Approved)' > '$CASE_OUT/mdm'
    sec_read; echo \"\${SEC_MANAGED:-}\"; sec_draw > '$P.status'; sec_rows > '$P.quick'
    echo No > '$CASE_OUT/mdm'; : > '$CASE_OUT/mp/com.apple.SoftwareUpdate.plist'
    sec_read; echo \"\${SEC_MANAGED:-}\"; PLAT_OS=2700; sec_draw > '$P.27'" < /dev/null)
told() { grep -c "This Mac is managed" "$P.$1"; }
check "status: managed when enrolled, or when a profile sets the updates" eq "$(tr '\n' ' ' <<< "$managed")" "0 1 1 "
check "status: a managed Mac is told so, once on each screen" eq "$(told 15) $(told status) $(told quick)" "0 1 1"
check "status: not on macOS 27, whose own note says it" eq "$(told 27)" 0
out=$(cat "$P.14")
check "status: macOS 14 has the switch \"Check for updates\"" says 'Turn on "Check for updates"'
out=$(cat "$P.15")
check "status: macOS 15 has not" eval '! says "\"Check for updates\"" && says "\"Download new updates when available\""'

# ---- MDM check. /etc/hosts is $CASE_OUT/hosts here.
printf '%s\n' '127.0.0.1 localhost' '0.0.0.0 mesu.apple.com swscan.apple.com' '0.0.0.0 gdmf.apple.com' > "$CASE_OUT/hosts"
out=$(app "$SEC; grep() { if [[ \"\${*: -1}\" == /etc/hosts ]]; then command grep \"\${@:1:\$#-1}\" '$CASE_OUT/hosts'; else command grep \"\$@\"; fi; }
    mdm_read; echo \"= \$MDM_HOSTS\"; mdm_draw
    echo '0.0.0.0 gdmf.apple.com iprofiles.apple.com' >> '$CASE_OUT/hosts'; mdm_read; echo \"= \$MDM_HOSTS\"" < /dev/null)
check "MDM: a blocked update server is no block of the enrollment" says "/etc/hosts No blocking lines"
check "MDM: a blocked enrollment server is" eq "$(sed -n 's/^= //p' <<< "$out" | tr '\n' ' ')" "0 1 "

# ---- Login and background items
LB="$CASE_OUT/lb"
mkdir -p "$LB/Library/LaunchDaemons" "$LB/Library/LaunchAgents" "$HOME/Library/LaunchAgents" \
    "$LB/root" "$LB/admin" "$LB/staff" "$LB/all" "$LB/user" "$LB/Users/me"
LB=$(cd "$LB" && pwd -P)               # as lb_way gives it: links followed
for f in root/tool admin/tool staff/tool all/tool user/tool Users/me/tool; do : > "$LB/$f"; done
ln -s ../user/tool "$LB/root/link"     # root's link to a user's program
ln -s ../root/tool "$LB/user/link"     # a user's link to root's program
ln -s /Volumes/NoSuchDisk/App.app "$LB/root/App.app"   # an app moved to a disk
ln -s ../root/App.app "$LB/user/App.app"

job() { # job <folder> <name> <program> [<more keys, as XML>] — a launchd plist
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>Label</key><string>com.example.%s</string><key>ProgramArguments</key><array><string>%s</string></array>%s</dict></plist>\n' \
        "$2" "$3" "${4:-}" > "$1/com.example.$2.plist"
}
D="$LB/Library/LaunchDaemons"
job "$D" root "$LB/root/tool"
job "$D" admin "$LB/admin/tool"
job "$D" staff "$LB/staff/tool"
job "$D" all "$LB/all/tool"
job "$LB/Library/LaunchAgents" user "$LB/user/tool" \
    '<key>LimitLoadToSessionType</key><array><string>Aqua</string><string>LoginWindow</string></array>'   # root there
job "$D" user-as-root "$LB/user/tool" '<key>UserName</key><string>root</string>'
job "$D" user-as-other "$LB/user/tool" '<key>UserName</key><string>nobody</string>'
job "$D" user-off "$LB/user/tool" '<key>Disabled</key><true/>'
job "$D" link-to-user "$LB/root/link"
job "$D" link-of-user "$LB/user/link"
job "$D" home "$LB/Users/me/tool"
job "$D" gone "$LB/root/none"
job "$D" disk /Volumes/NoSuchDisk/Tool.app/Contents/MacOS/Tool
job "$D" disk-by-link "$LB/user/App.app/Contents/MacOS/App"
job "$LB/Library/LaunchAgents" agent "$LB/user/tool"
job "$HOME/Library/LaunchAgents" own "$LB/user/tool"
echo "no plist" > "$HOME/Library/LaunchAgents/com.example.broken.plist"

# stat — owner, group and mode as lb_open asks for them: root's, 0 and 755 but
# for the paths in $LB/owners ("<owner> <group> <mode> <path>"). Every account
# is in the group staff (20), only some are in admin (80).
printf '%s\n' "501 20 755 $LB/user" "0 80 775 $LB/admin" "0 20 775 $LB/staff" "0 0 777 $LB/all" "0 20 755 $LB/root" > "$LB/owners"
fake stat '
[[ "$1 ${2:-}" == "-f %u %g %Lp" ]] || exec /usr/bin/stat "$@"
shift 2
printf "%s\n" "$@" | awk -v t="$CASE_OUT/lb/owners" "
    BEGIN { while ((getline l < t) > 0) { p = l; sub(/^[0-9]+ [0-9]+ [0-9]+ /, \"\", p); o[p] = substr(l, 1, length(l) - length(p) - 1) } }
    { print (\$0 in o) ? o[\$0] : \"0 0 755\" }"'
out=$(app "$SEC; LB_ROOT='$LB'; lb_read
    for (( i = 0; i < \${#LB_FILE[@]}; i++ )); do f=\${LB_FILE[i]##*/com.example.}; echo \"= \${LB_STATE[i]} \${f%.plist}\"; done
    lb_draw" < /dev/null)
/bin/rm -f "${CASE_OUT:?}/fake/stat"
is() { sed -n "s/^= $1 //p" <<< "$out" | LC_ALL=C sort | tr '\n' ' '; }
check "login items: root runs what a user account can change" eq "$(is open)" "all home link-of-user link-to-user staff user user-as-root "
check "login items: the rest is fine" eq "$(is ok)" "admin agent own root user-as-other "
check "login items: turned off, gone, no plist" eq "$(is off)$(is missing)$(is bad)" "user-off gone broken "
check "login items: its disk is not connected" eq "$(is away)" "disk disk-by-link "
check "login items: the row of a changeable program" says "a user account can change it: /"
check "login items: what to do about them" says "although a user account can change their program: 7."
check "login items: the row of the disk that is away" says "cannot check: its disk is not connected"
check "login items: only the gone one may be deleted" says "whose program no longer exists: 1."
check "login items: the file that is no plist is named" says "unreadable or not a valid plist: 1."

# Nothing to report: the green line says what was checked. The real stat. And
# (@@) with a file that is no plist and a job with control characters in its
# name and path: no green line at all, and none of those on the screen.
rm -f "${CASE_OUT:?}"/lb/Library/*/*.plist "${CASE_OUT:?}/home/Library/LaunchAgents/com.example.broken.plist"
job "$D" root /usr/bin/true
job "$D" disk /Volumes/NoSuchDisk/Tool.app/Contents/MacOS/Tool
out=$(app "$SEC; LB_ROOT='$LB'; lb_read; echo \"= \${LB_STATE[*]}\"; lb_draw
    lb_open '$LB/user/tool' && echo '= own file'
    echo @@; LB_DOM=(user user); LB_LABEL=('' \$'x\\033[2Jy'); LB_PROG=('' \$'/a\\033[2J/b'); LB_FILE=(x.plist y.plist); LB_STATE=(bad ok); lb_draw" < /dev/null)
bad="${out#*@@}"; out="${out%%@@*}"
check "login items: macOS's own program is fine, one's own file is not" eq "$(sed -n 's/^= //p' <<< "$out" | tr '\n' ' ')" "away ok ok own file "
check "login items: the green line names the check" says "✓ None of the jobs checked is missing its program"
check "login items: and no more than that" eval '! says "a user account can change"'
check "login items: no green line next to an unreadable file" eval '! grep -q "✓" <<< "$bad"'
check "login items: no control characters from a job file" eval '! LC_ALL=C grep -q "[[:cntrl:]]" <<< "$bad"'

# ---- Reset an app's privacy
A="$CASE_OUT/apps"
bundle() { # bundle <path of the .app> [<bundle ID>]
    mkdir -p "$1/Contents"
    [[ -z "${2:-}" ]] || printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>%s</string></dict></plist>\n' "$2" > "$1/Contents/Info.plist"
}
bundle "$A/Top.app" com.example.top
bundle "$A/Top.app/Contents/Helper.app" com.example.top.helper           # part of Top, not an app of its own
bundle "$A/Utilities/Tool.app" com.example.tool
bundle "$A/Utilities/Broken.app"
bundle "$A/Suite 2025/Suite 2025.app" com.example.suite
bundle "$A/Vendor/Suite 2024/Suite 2024.app" com.example.suite           # the same ID: one row
bundle "$HOME/Applications/Vendor/Mine 2025/Mine.app" com.example.mine   # as deep as the list goes
mkdir -p "$CASE_OUT/sysapps"
TC="CUR_G=3; CUR_ITEM=K_it_tcc; TC_APPS_DIR='$A'; TC_SYS_DIR='$CASE_OUT/sysapps'"
out=$(app "$TC; tc_apps_read; printf '%s\n' \"\${TC_ID[@]}\"; echo \"not listed: \$TC_SKIP\"" < /dev/null)
check "reset: apps in subfolders are listed, one row per ID" eq "$(LC_ALL=C sort <<< "$out")" "com.example.mine
com.example.suite
com.example.tool
com.example.top
not listed: 1"

# Full Disk Access (6), every permission (8) and, as before, Camera (4): what
# is said once the permission is picked, before the y and in the result.
fake tccutil 'echo "Successfully reset $2 approval status for $3"'
app "$TC; tc_apps_read; for k in 6 8 4; do tc_app 0 > '$P.reset'\$k; done" \
    <<< $'6\ny\n\n0\n8\ny\n\n0\n4\ny\n\n0'
reset() { out=$(sed -n '/Bundle ID/,$p' "$P.reset$1" | sed 's/│//g'); }
pane="System Settings › Privacy & Security › Full Disk Access"
reset 6
check "reset: Full Disk Access is reset" called '^tccutil reset SystemPolicyAllFiles com\.example\.'
check "reset: no promise that the app asks for Full Disk Access" eval '! says "ask again" && ! says "asks again"'
done_="${out#*Type y}"; out="${out%%Type y*}"
check "reset: where to turn it on again is said before the y" says "$pane"
out="$done_"
check "reset: and in the result" says "$pane"
reset 8
done_="${out#*Type y}"; out="${out%%Type y*}"
check "reset: every permission is asked for again, but this one" says "except Full Disk Access"
out="$done_"
check "reset: the same in the result" says "except Full Disk Access"
reset 4
check "reset: Camera is asked for again as before" eval 'says "will ask again the next time" && ! says "Full Disk Access"'
