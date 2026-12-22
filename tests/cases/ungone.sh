# kind: read
# Cleanup › Uninstall an app fully › An app already deleted, on fake
# LaunchServices (appids.js), lsappinfo, launchctl and Finder (tests/fake.sh)
# in a home folder whose name has a space, an apostrophe, Vietnamese and
# Chinese. Opening the screen asks nothing. Listed: only bundle IDs in
# ~/Library that no app (LaunchServices, or an .app three folders deep, same
# ID, one under it or one it sits under), running app, launchd job, job file
# in ~/Library/LaunchAgents, system job or helper in /Library has, and never
# through a link;
# never Apple's, app groups, local or printing IDs, names that are not
# shaped like one (two parts, a digit first, _, accented letters, ½).
# The files are the ID's own, never the containers, a folder named after
# the app, a Library folder itself or "remove by hand" advice; nothing is
# picked until typed; the warning comes before the question; a "no" moves
# nothing. Right before the move an app installed or
# started since, or anything macopt cannot read, stops it. The end is about
# an installed app, alone and next to another edition of it.

. tests/fake.sh
H="$HOME/Ngô's 文件 x"
L="$H/Library"
A="$CASE_OUT/Apps"
UUID=00000000-1111-2222-3333-444444444444
LIB="$CASE_OUT/Lib"
un() { app "HOME=\"$H\"; CF_APPS_DIR=\"$A\"; CF_LIB_DIR=\"$LIB\"; CUR_G=4; CUR_ITEM=K_it_uninstall; $1"; }
txt() { app "t $1" < /dev/null; }
# has <screen> <text> — the text is on the screen, wrapped or not
has() { grep -qF -- "$(tr -s ' \n' '  ' <<< "$2")" <<< "$(tr -s ' \n' '  ' <<< "$1")"; }
pf() { app "printf \"\$(t $1)\" \"$2\"" < /dev/null; }

# osascript: appids.js answers the IDs listed in ls.apps (any case), nothing
# at all with ls.empty, fails with osa.fail; Finder moves paths into the
# Trash (one folder each: several have the same name), or refuses like
# macOS without Automation access (finder.rc).
fake osascript '
if [[ "${1:-}" == -l ]]; then
    [[ -f "$CASE_OUT/osa.fail" ]] && { echo "execution error: -1728" >&2; exit 1; }
    shift 3
    [[ -f "$CASE_OUT/ls.empty" ]] && exit 0
    for id in "$@"; do grep -Fxiq -- "$id" "$CASE_OUT/ls.apps" 2>/dev/null && echo "$id"; done
    exit 0
fi
[[ -f "$CASE_OUT/finder.rc" ]] && { echo "execution error: Not authorized to send Apple events to Finder. (-1743)"; exit 1; }
n=0
for a in "$@"; do
    [[ "$a" == "$CASE_OUT"/* ]] || continue
    n=$(( n + 1 )); mkdir -p "$HOME/.Trash/$n" && mv "$a" "$HOME/.Trash/$n/"
done
exit 0'
# lsappinfo list: the bundle IDs in lsapp.run; fails with lsapp.fail
fake lsappinfo '
[[ -f "$CASE_OUT/lsapp.fail" ]] && exit 1
while IFS= read -r id; do printf " 1) \"App\" ASN:0x0-0x1: \n    bundleID=\"%s\"\n" "$id"; done < "$CASE_OUT/lsapp.run"'
# launchctl list: the labels in jobs; fails with jobs.fail
fake launchctl '
[[ "${1:-}" == list ]] || exit 1
[[ -f "$CASE_OUT/jobs.fail" ]] && exit 1
printf "PID\tStatus\tLabel\n"
while IFS= read -r l; do printf -- "-\t0\t%s\n" "$l"; done < "$CASE_OUT/jobs"'

mk_app() { # mk_app <path> <bundle id>
    mkdir -p "$1/Contents"
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        "<plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>$2</string></dict></plist>" \
        > "$1/Contents/Info.plist"
}
f() { mkdir -p "${1%/*}" && printf x > "$1"; }

GONE=(
    "$L/Application Support/com.example.gone/data.db"
    "$L/Caches/com.example.gone/cache.bin"
    "$L/Preferences/com.example.gone.plist"
    "$L/Preferences/ByHost/com.example.gone.$UUID.plist"
    "$L/Saved Application State/com.example.gone.savedState/window.data"
    "$L/HTTPStorages/com.example.gone/store"
    "$L/WebKit/com.example.gone/db"
    "$L/Cookies/com.example.gone.binarycookies"
)
KEEP=(
    "$L/Containers/com.example.gone/Data/x"
    "$L/Group Containers/ABCDE12345.com.example.gone/x"
    "$L/Application Support/Gone App/x"
    "$L/Preferences/ByHost/com.example.gone.helper.$UUID.plist"
    "$L/Logs/Other/x"
    "$LIB/Application Support/Other/x"
)

seed() {
    rm -rf "${CASE_OUT:?}/home/Ngô's 文件 x" "${CASE_OUT:?}/"{Apps,Lib}
    mkdir -p "$L"
    local p
    for p in "${GONE[@]}" "${KEEP[@]}"; do f "$p"; done
    # Never listed: Apple's, app groups, local, printing, names that are not IDs
    f "$L/Preferences/com.apple.Safari.plist"
    f "$L/Application Support/group.com.example.shared/x"
    f "$L/Caches/systemgroup.com.example.sys/x"
    f "$L/Preferences/local.example.thing.plist"
    f "$L/Preferences/org.cups.PrintingPrefs.plist"
    f "$L/Application Support/Tên app 文件/x"
    f "$L/Caches/nodot/x"
    f "$L/Preferences/com.example.bad name.plist"
    f "$L/Preferences/com.example..dots.plist"
    f "$L/Preferences/.GlobalPreferences.plist"
    f "$L/Application Support/settings.json"
    f "$L/Caches/1234.cache.log"
    f "$L/Caches/com.under_score.app/x"
    f "$L/Caches/cóm.example.accent/x"
    f "$L/Caches/com.example½.app/x"
    f "$L/HTTPStorages/com.twoparts"
    f "$L/HTTPStorages/com.example.cookiefile.binarycookies"
    # Used: LaunchServices, an .app (top and nested), running, a launchd job
    f "$L/Caches/com.example.lsknown/x"
    f "$L/Caches/net.kept.main/x"
    f "$L/Caches/net.kept.main.helper/x"
    f "$L/Preferences/com.example.Running.plist"
    f "$L/Caches/com.example.running.agent/x"
    f "$L/Application Support/com.example.job/x"
    f "$L/Caches/org.nested.app/x"
    f "$L/Caches/com.example.daemon/x"
    f "$L/Caches/com.example.helpertool.agent/x"
    # System job and helper file names in capitals: the IDs in ~/Library are lower case
    f "$LIB/LaunchDaemons/com.Example.Daemon.plist"
    f "$LIB/PrivilegedHelperTools/com.Example.HelperTool"
    f "$L/Caches/com.example.sysagent/x"
    f "$LIB/LaunchAgents/com.example.sysagent.plist"
    # Used: a job file of the user that launchctl does not list (switched off)
    f "$L/Caches/com.example.useragent/x"
    f "$L/LaunchAgents/com.example.useragent.plist"
    # Not an ID of its own: a link in Caches to a folder elsewhere
    mkdir -p "$CASE_OUT/elsewhere/linked"
    ln -s "$CASE_OUT/elsewhere/linked" "$L/Caches/com.example.linkonly"
    # Listed: one in two folders under two spellings; one sharing its first two parts with an app here
    f "$L/Caches/Com.Example.Dup/x"
    f "$L/Preferences/com.example.dup.plist"
    f "$L/Caches/org.vendor.other/x"
    f "$L/Cookies/com.example.cookieonly.binarycookies"
    mk_app "$A/Kept.app" net.kept.main
    mk_app "$A/Vendor/Suite.app" org.vendor.suite
    mk_app "$A/Deep/Er/Nested.app" org.nested.app
    printf '%s\n' com.apple.finder com.example.lsknown > "$CASE_OUT/ls.apps"
    printf '%s\n' com.apple.finder com.example.running > "$CASE_OUT/lsapp.run"
    printf '%s\n' com.apple.Finder com.example.job.agent > "$CASE_OUT/jobs"
    rm -f "${CASE_OUT:?}/"{osa.fail,ls.empty,lsapp.fail,jobs.fail,finder.rc}
    : > "$CALLS"
}
scan() { un 'un_gone_scan; echo "rc=$?"; for i in "${!UN_G_ID[@]}"; do printf "%s|%s|%s\n" "${UN_G_ID[i]}" "${UN_G_W[i]}" "${UN_G_M[i]}"; done; printf "deny=%s\n" "${UN_G_DENY[*]-}"' < /dev/null; }
all_there() { local p; for p in "$@"; do [[ -e "$p" ]] || return 1; done; }
none_there() { local p; for p in "$@"; do [[ ! -e "$p" ]] || return 1; done; }

# ---- opening the screen
seed
out=$(un screen_uninstall <<< $'0\n')
check "screen offers: an app already deleted" eval 'has "$out" "$(txt K_un_o_gone)"'
check "opening it asks nothing" eval '! called "^(osascript|lsappinfo|launchctl)"'

# ---- the list
VENDOR=$(txt K_un_g_vendor)
want="rc=0
com.example.cookieonly|Cookies|
Com.Example.Dup|Caches, Preferences|
com.example.gone|Application Support, Caches, Preferences, Saved Application State, HTTPStorages, WebKit, Cookies|
org.vendor.other|Caches|$VENDOR
deny="
check "listed: unused IDs only, with their folders" eq "$(scan)" "$want"
chmod 000 "$L/Cookies"
check "an unreadable folder is named, never empty" eval 'scan | grep -qx "deny=~/Library/Cookies"'
check "... and its IDs are not listed" eval '! scan | grep -q cookieonly'
chmod 755 "$L/Cookies"
check "LaunchServices is asked with the IDs, Finder first" called '^osascript -l JavaScript .*/appids\.js com\.apple\.finder '

# ---- whatever cannot be read stops the list
for x in osa.fail ls.empty lsapp.fail jobs.fail; do
    seed; : > "$CASE_OUT/$x"
    check "$x: refused, not listed" eq "$(scan | head -1)" "rc=1"
    out=$(un screen_uninstall <<< $'d\n\n0\n')
    check "$x: says it could not tell" eval 'has "$out" "$(txt K_un_g_unk)"'
done

# ---- nothing to list
seed
printf '%s\n' com.example.{cookieonly,dup,gone} org.vendor.other >> "$CASE_OUT/ls.apps"   # each an installed app's
out=$(un screen_uninstall <<< $'d\n\n0\n')
check "none: says so" eval 'has "$out" "$(txt K_un_g_none)"'

# ---- the files of one ID: a "no", Enter, then moved
seed
out=$(un screen_uninstall <<< $'d\n3\n\n0\n0\n')
check "Enter at the pick: nothing selected, nothing moved" eval 'all_there "${GONE[@]}" && ! called "^osascript -e"'
check "pick screen: no installed app found, another program may use it" eval 'has "$out" "$(txt K_un_g_pick)"'
rows=$(sed -nE 's/^ +[0-9]+  (.*)$/\1/p' <<< "$out" | grep -E '^(~/|…)')
check "eight rows, the ID's own" eq "$(grep -c . <<< "$rows")" 8
check "no container, no app-named folder, no folder itself" eval \
    '! grep -Eq "Containers|Gone App|helper|Library/(Application Support|Caches|Logs)/?$" <<< "$rows"'
check "no remove-by-hand advice" eval '! has "$out" "$(txt K_un_sys)"'
check "nothing under /Library to remove by hand" eq "$(un 'un_collect "" "" com.example.gone; printf "%s" "${UN_SYS[*]-}"' < /dev/null)" ""
out=$(un screen_uninstall <<< $'d\n3\na\nn\n\n0\n0\n')
check "warning before the question" eval 'has "$out" "$(txt K_un_g_warn)"'
check "a no moves nothing" eval 'all_there "${GONE[@]}" && ! called "^osascript -e"'
out=$(un screen_uninstall <<< $'d\n3\na\ny\n\n0\n0\n')
check "moved: every file of the ID" eval 'none_there "${GONE[@]}"'
check "kept: containers, app-named folder, another ID's ByHost" eval 'all_there "${KEEP[@]}"'
check "in the (fake) Trash" eval 'ls "$H"/.Trash/*/com.example.gone.plist > /dev/null'
check "History has the run, rc 0" eq "$(last_rc K_it_uninstall)" 0
check "the list no longer has it" eval '! scan | grep -q "^com.example.gone|"'

# ---- one ID in two spellings (Com.Example.Dup, com.example.dup): one row in
# the list, and both files. On a case-sensitive disk each spelling is a file
# of its own; played here by a un_try that sees only names written exactly so.
rows() { sed -nE 's/^ +[0-9]+  (.*)$/\1/p' <<< "$1" | grep -E '^(~/|…)' | tr '[:upper:]' '[:lower:]' | sort -u; }
two=$'~/library/caches/com.example.dup\n~/library/preferences/com.example.dup.plist'
out=$(un 'un_gone_scan; un_gone_id 1; echo "case-sensitive:"
    eval "$(declare -f un_try | sed "1s/un_try/un_try_any/")"
    un_try() { [[ -z "$(find "${1%/*}" -maxdepth 1 -name "${1##*/}" 2>/dev/null)" ]] || un_try_any "$@"; }
    un_gone_id 1' <<< $'0\na\ny\n\n')
one="${out%%case-sensitive:*}"
check "two spellings, this disk: two rows, none twice" eval \
    '[[ "$(rows "$one")" == "$two" && "$(grep -ciF com.example.dup <<< "$one")" == 3 ]]'
check "two spellings, case-sensitive disk: both listed" eq "$(rows "${out#*case-sensitive:}")" "$two"
check "two spellings, case-sensitive disk: both moved" none_there "$L/Caches/Com.Example.Dup" "$L/Preferences/com.example.dup.plist"

# ---- right before the move
recheck() { # recheck <what changes> — scan, change, then pick 3 and say y
    seed
    un "un_gone_scan; $1; un_gone_id 2" <<< $'a\ny\n\n'
}
now_used() { # now_used <label> <code>
    out=$(recheck "$2")
    check "now used ($1): stopped" eval 'has "$out" "$(pf K_un_g_now com.example.gone)" && all_there "${GONE[@]}" && ! called "^osascript -e"'
}
now_used "LaunchServices knows it" 'echo com.example.gone >> "$CASE_OUT/ls.apps"'
now_used "it runs" 'echo com.example.gone >> "$CASE_OUT/lsapp.run"'
now_used "a launchd job under it" 'echo com.example.gone.helper >> "$CASE_OUT/jobs"'
now_used "launchd lists it as an app" 'echo application.com.example.Gone.12345.67890 >> "$CASE_OUT/jobs"'
now_used "a job file of the user" 'mkdir -p "$HOME/Library/LaunchAgents"; : > "$HOME/Library/LaunchAgents/com.example.gone.plist"'
now_used "a system job" 'mkdir -p "$CF_LIB_DIR/LaunchDaemons"; : > "$CF_LIB_DIR/LaunchDaemons/com.example.gone.plist"'
now_used "a system agent, named in capitals" 'mkdir -p "$CF_LIB_DIR/LaunchAgents"; : > "$CF_LIB_DIR/LaunchAgents/com.Example.Gone.plist"'
now_used "an app two folders deep" 'mkdir -p "$CF_APPS_DIR/X/Gone.app/Contents"; printf "%s\n" "<plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>com.example.Gone</string></dict></plist>" > "$CF_APPS_DIR/X/Gone.app/Contents/Info.plist"'
for x in osa.fail lsapp.fail jobs.fail; do
    out=$(recheck ": > \"\$CASE_OUT/$x\"")
    check "now unreadable ($x): stopped" eval 'has "$out" "$(txt K_un_g_unk)" && all_there "${GONE[@]}"'
done

# ---- Finder refuses
seed; : > "$CASE_OUT/finder.rc"
out=$(un screen_uninstall <<< $'d\n3\na\ny\n\n0\n0\n')
check "Finder refused: failed, nothing moved" eval 'has "$out" "$(txt K_failed)" && all_there "${GONE[@]}"'

# ---- an installed app: still the app, its name and its containers
seed
f "$L/Caches/Kept/x"
got=$(un 'un_apps_read; un_collect "${UN_P[0]}" "${UN_N[0]}" "${UN_ID[0]}"; printf "%s\n" "${CF_P[@]}"' < /dev/null)
check "installed app: the app first, name and id rows" eq "$got" "$A/Kept.app
$L/Caches/net.kept.main
$L/Caches/Kept"
mkdir -p "$L/Containers/net.kept.main"
check "installed app: its container is still listed" eval 'un '\''un_apps_read; un_collect "${UN_P[0]}" "${UN_N[0]}" "${UN_ID[0]}"; printf "%s\n" "${CF_P[@]}"'\'' < /dev/null | grep -qx "$L/Containers/net.kept.main"'

# ---- an installed app next to one whose name and ID extend its own
# (Kept and Kept Beta): that one running, with its helper, is not this app
# running; the folders named only after the app may be used by both.
mk_app "$A/Kept Beta.app" net.kept.main.beta
for d in "Application Support" Logs; do f "$L/$d/Kept/x"; done
printf '%s\n' net.kept.main.beta net.kept.main.helper > "$CASE_OUT/lsapp.run"
out=$(un 'un_apps_read; un_app 0' <<< $'\n')
check "installed app: its own helper runs, refused" eval 'has "$out" "$(pf K_un_runs Kept)" && [[ -e "$A/Kept.app" ]]'
printf '%s\n' net.kept.main.beta net.kept.main.beta.helper > "$CASE_OUT/lsapp.run"
out=$(un 'un_apps_read; un_app 0' <<< $'a\ny\n\n')
check "installed app: only the other app runs, moved" eval '[[ ! -e "$A/Kept.app" && -e "$A/Kept Beta.app" ]] && ! has "$out" "$(pf K_un_runs Kept)"'
m=$(pf K_un_maybe "Kept Beta")
check "installed app: its three name folders are marked, twice, and no other row" \
    eq "$(grep -A1 '/Kept$' <<< "$out" | grep -c "$m") $(grep -c "$m" <<< "$out")" "6 6"
