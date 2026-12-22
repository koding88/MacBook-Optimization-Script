# kind: write
# Quick optimize (key O). In a fake home folder: a cache of an installed app
# that is not running, caches with an unknown owner and of a command-line
# tool, old and young logs and installers, Xcode DerivedData; for real: TCP
# delayed_ack 2, Spotlight indexing off and a slow Dock autohide delay. The
# plan runs with one y and Developer caches left out; each step is read back.
# Then O offers Developer caches and an old installer that is touched before
# y (it stays); then nothing is left, and R puts back the settings Quick
# optimize changed, Spotlight included. After that O offers them again, until
# delayed_ack is set on its own screen. The logs step also deletes the
# runner's own system logs older than 7 days (/var/log,
# /Library/Logs/DiagnosticReports).

F="$HOME/macopttest-qo"
L="$F/Library"
ID=com.example.macopttest.qo
APP="$F/Applications/MacoptTestQo.app"
C="$L/Caches/$ID"
CU="$L/Caches/com.example.macopttest.noapp"
CP="$L/Caches/pip"
DD="$L/Developer/Xcode/DerivedData"
TR="$HOME/.Trash"
FW=/usr/libexec/ApplicationFirewall/socketfilterfw
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
DATA=/System/Volumes/Data

scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }
has() { scr "$1" "$2" | grep -Eq "$3"; }
lacks() { ! has "$@"; }
row_no() { scr "$1" "$2" | sed -nE "s#^ +([0-9]+) +$3.*#\1#p" | head -n 1; }
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }
ago() { date -v-"$1"d +%Y%m%d%H%M; }
ack() { sysctl -n net.inet.tcp.delayed_ack 2>/dev/null; }
md() { mdutil -s "$1" 2>&1 | grep -q 'Indexing enabled' && printf on || printf off; }
md_is() { # md_is <on|off> — the startup disk reads so within a few seconds
    local i
    for (( i = 0; i < 10; i++ )); do
        [[ "$(md /)" == "$1" ]] && return 0
        sleep 1
    done
    return 1
}
md_vol() { # md_vol <path> <on|off> — one volume, written only when it reads otherwise
    [[ "$(md "$1")" == "$2" ]] || sudo -n mdutil -i "$2" "$1" > /dev/null 2>&1
}
md_set() { # md_set <on|off> — the startup disk and its Data volume
    sudo -n mdutil -i "$1" / > /dev/null 2>&1
    [[ -d "$DATA" ]] && sudo -n mdutil -i "$1" "$DATA" > /dev/null 2>&1
    md_is "$1"
}
# last_act <item key> — the action of its last row in the history
last_act() { awk -F '\t' -v k="$1" '$2 == k { a = $3 } END { print a }' "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null; }
empty() { [[ -d "$1" && -z "$(find "$1" -mindepth 1 2>/dev/null)" ]]; }
untouched() { [[ "$(find "$1" -type f | wc -l | tr -d ' ')" == "$2" ]]; }

# The Interface recommended set (tweak.sh rows marked q): domain key type
REC=(
    "com.apple.dock springboard-show-duration float"
    "com.apple.dock springboard-hide-duration float"
    "com.apple.dock autohide-delay float"
    "com.apple.dock autohide-time-modifier float"
    "com.apple.dock mineffect string"
    "com.apple.dock launchanim bool"
    "NSGlobalDomain NSAutomaticWindowAnimationsEnabled bool"
    "NSGlobalDomain NSWindowResizeTime float"
)
rec_all() {
    local r d k
    for r in "${REC[@]}"; do
        read -r d k _ <<< "$r"
        printf '%s=%s\n' "$k" "$(defaults read "$d" "$k" 2>/dev/null || printf absent)"
    done
}
rec_put() { # rec_put <rec_all output> — every key as it was
    local r d k ty v line
    for r in "${REC[@]}"; do
        read -r d k ty <<< "$r"
        line=$(printf '%s\n' "$1" | grep "^$k=")
        v="${line#*=}"
        if [[ "$v" == absent ]]; then
            defaults delete "$d" "$k" 2>/dev/null
        else
            [[ "$ty" == bool ]] && { [[ "$v" == 1 ]] && v=true || v=false; }
            defaults write "$d" "$k" -"$ty" "$v"
        fi
    done
}

fw_all() {
    local o
    for o in --getglobalstate --getstealthmode --getblockall --getallowsigned; do
        "$FW" "$o" 2>&1
    done
}
fw_on() { "$FW" --getglobalstate 2>&1 | grep -q 'State = [12]'; }
fw_basic() {
    "$FW" --getglobalstate 2>&1 | grep -q 'State = 1' \
        && "$FW" --getblockall 2>&1 | grep -qi disabled \
        && "$FW" --getstealthmode 2>&1 | grep -qiE 'disabled|is off'
}
# fw_vals — "global stealth block signed signedapp", on or off each
fw_vals() {
    local g s b si sa a
    fw_on && g=on || g=off
    "$FW" --getstealthmode 2>&1 | grep -qiE 'enabled|is on' && s=on || s=off
    "$FW" --getblockall 2>&1 | grep -qi disabled && b=off || b=on
    a=$("$FW" --getallowsigned 2>&1)
    printf '%s\n' "$a" | grep -i built-in | grep -qi enabled && si=on || si=off
    printf '%s\n' "$a" | grep -i downloaded | grep -qi enabled && sa=on || sa=off
    printf '%s %s %s %s %s' "$g" "$s" "$b" "$si" "$sa"
}
fw_put() { # fw_put <fw_vals output>
    local g s b si sa
    read -r g s b si sa <<< "$1"
    {
        [[ "$g" == on ]] && sudo -n "$FW" --setglobalstate on
        sudo -n "$FW" --setblockall "$b"
        sudo -n "$FW" --setstealthmode "$s"
        sudo -n "$FW" --setallowsigned "$si"
        sudo -n "$FW" --setallowsignedapp "$sa"
        [[ "$g" == off ]] && sudo -n "$FW" --setglobalstate off
    } > /dev/null 2>&1
}

if [[ -e "$F" ]]; then
    skip "$F already exists on this runner"
fi
if grep -Eq '^[[:space:]]*net\.inet\.tcp\.delayed_ack' /etc/sysctl.conf 2>/dev/null; then
    skip "/etc/sysctl.conf sets delayed_ack here: Quick optimize leaves it out"
fi
# The installers go to the Trash through Finder (see tests/lib.sh).
need_finder_trash "Quick optimize"

# Each tool asked for its store must answer from the fake home folder.
unset HOMEBREW_CACHE GOMODCACHE GOPATH npm_config_cache NPM_CONFIG_CACHE XDG_CACHE_HOME XDG_DATA_HOME

ack0=$(ack); rec0=$(rec_all); fw0=$(fw_all); fwv0=$(fw_vals); spot0=$(md /)
spotd0=""; [[ -d "$DATA" ]] && spotd0=$(md "$DATA")
# From here on, the runner's settings go back however the case stops (a
# failed step, Ctrl-C, a job timeout).
qo_restore() {
    [[ "$(ack)" == "$ack0" ]] || sudo -n sysctl -w "net.inet.tcp.delayed_ack=$ack0" > /dev/null
    if [[ "$(rec_all)" != "$rec0" ]]; then
        rec_put "$rec0"
        killall Dock 2>/dev/null
    fi
    [[ "$(fw_all)" == "$fw0" ]] || fw_put "$fwv0"
    md_vol / "$spot0"
    [[ -n "$spotd0" ]] && md_vol "$DATA" "$spotd0"
    return 0
}
trap qo_restore EXIT
trap 'exit 130' INT TERM HUP
qo_cleanup() {
    qo_restore
    [[ -d "$APP" ]] && "$LSREG" -u "$APP" > /dev/null 2>&1
    rm -f "$TR"/macopttest-qo-*.dmg
    rm -rf "$F"
}
trap qo_cleanup EXIT

# An installed app that is not running: a bundle LaunchServices knows.
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleExecutable</key><string>MacoptTestQo</string>
<key>CFBundleName</key><string>MacoptTestQo</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
EOF
printf '#!/bin/sh\nexit 0\n' > "$APP/Contents/MacOS/MacoptTestQo"
chmod +x "$APP/Contents/MacOS/MacoptTestQo"
"$LSREG" -f "$APP"
check "fake app known to LaunchServices" eq "$(osascript -l JavaScript src/jxa/appids.js "$ID" 2>/dev/null)" "$ID"

blob "$C/data.bin" 2
blob "$CU/data.bin" 2
blob "$CP/data.bin" 2
blob "$DD/MacoptTest-qo/Build/data.bin" 2
blob "$L/Logs/macopttest-qo-old.log" 1;   touch -t "$(ago 30)" "$L/Logs/macopttest-qo-old.log"
blob "$L/Logs/macopttest-qo-young.log" 1
blob "$F/Downloads/macopttest-qo-old.dmg" 1;   touch -t "$(ago 40)" "$F/Downloads/macopttest-qo-old.dmg"
blob "$F/Downloads/macopttest-qo-young.dmg" 1; touch -t "$(ago 5)" "$F/Downloads/macopttest-qo-young.dmg"
xattr -w com.apple.quarantine '0081;00000000;Browser;' "$F"/Downloads/macopttest-qo-{old,young}.dmg   # both downloaded
check "the mark of a download reads back as it was written" \
    eq "$(xattr -p com.apple.quarantine "$F/Downloads/macopttest-qo-old.dmg")" '0081;00000000;Browser;'
check "delayed_ack 2" sudo -n sysctl -w net.inet.tcp.delayed_ack=2
defaults write com.apple.dock autohide-delay -float 1
rec1=$(rec_all)
# Spotlight off with no history: the plan offers it, R turns it off again.
[[ "$spot0" == on ]] && md_set off
spot_test=0
[[ "$(md /)" == off ]] && spot_test=1
(( spot_test == 1 )) || printf '     skip Spotlight: indexing could not be turned off here\n'
fw_on && fw_was=on || fw_was=off
printf '     start: Spotlight %s, firewall %s, delayed_ack %s\n' "$spot0" "$fw_was" "$ack0"

# 1. The plan, read only: which number Developer caches has.
HOME="$F" check "plan" drive en 78 <<'EOF'
timeout 300
key o
expect Caches of apps not running
expect Logs older than 7 days
expect Developer caches
expect Old installers \(30\+ days\) to the Trash
expect TCP delayed_ack back to 3
expect Faster Dock and animations
key 0
home
key q
EOF
check "plan: the installed app's cache" has en 78 "^ +$ID · "
check "plan: unknown owner left out" lacks en 78 'macopttest\.noapp'
check "plan: command-line tool left out" lacks en 78 '^ +pip · '
check "plan: young installer left out" lacks en 78 'macopttest-qo-young'
check "plan: DerivedData" has en 78 '^ +Xcode DerivedData · '
dev=$(row_no en 78 '✓ Developer caches')
printf '     Developer caches: step %s\n' "$dev"
check "Developer caches numbered" test -n "$dev"
(( spot_test == 1 )) && check "plan: Spotlight" has en 78 'Spotlight indexing back on'
check "plan: no note about choices" lacks en 78 'Left out, because you set it'
check "plan: says before y what goes for good" has en 78 'Deleted for good once you type y: app caches, old logs'

# 2. Everything but Developer caches, with one y.
if [[ -n "$dev" ]]; then
    HOME="$F" check "run without Developer caches" drive en 78 <<EOF
timeout 300
key o
expect Developer caches
key $dev
expect ✗ Developer caches
key y
timeout 900
expect (Every picked step is done|did not work|left alone|Left alone)
key
key q
EOF
fi
[[ "$spot0" == on ]] && check "every step done" has en 78 'Every picked step is done'
if [[ "$fw_was" == off ]]; then
    check "firewall in the plan" has en 78 'Turn the firewall on'
    check "firewall on, Basic preset" fw_basic
    check "history: firewall rc 0" eq "$(last_rc K_it_fw)" 0
fi
check "app cache emptied, folder kept" empty "$C"
check "unknown owner's cache kept" untouched "$CU" 1
check "command-line tool's cache kept" untouched "$CP" 1
check "old log gone" test ! -e "$L/Logs/macopttest-qo-old.log"
check "young log kept" test -f "$L/Logs/macopttest-qo-young.log"
check "old installer moved" test ! -e "$F/Downloads/macopttest-qo-old.dmg"
check "old installer in the Trash" test -e "$TR/macopttest-qo-old.dmg"
check "young installer kept" test -f "$F/Downloads/macopttest-qo-young.dmg"
check "left out: DerivedData kept" untouched "$DD" 1
check "left out: no Developer caches run" eq "$(last_rc K_it_devcache)" ""
check "delayed_ack 3" eq "$(ack)" 3
kept() { awk -F '\t' -v k="$1" '$1 == k { print $2 }' "$MACOPT_STATE_DIR/saved.tsv"; }
check "delayed_ack 2 kept for undo" eq "$(kept tcp.delayed_ack)" 2
check "kept for this boot only" eq "$(kept tcp.boot)" "$(sysctl -n kern.bootsessionuuid)"
check "Dock autohide delay 0" eq "$(defaults read com.apple.dock autohide-delay)" 0
check "history: caches rc 0" eq "$(last_rc K_it_cache)" 0
check "history: logs rc 0" eq "$(last_rc K_it_logs)" 0
check "history: installers rc 0" eq "$(last_rc K_it_junk)" 0
check "history: TCP rc 0" eq "$(last_rc K_it_tcp)" 0
check "history: Dock rc 0" eq "$(last_rc K_it_dock)" 0
check "history: marked as Quick optimize" eq "$(last_act K_it_tcp) $(last_act K_it_dock)" "K_act_qo K_act_qo"
if (( spot_test == 1 )); then
    check "Spotlight on" md_is on
    check "Spotlight off kept for undo" eq "$(kept spl.root)" off
    check "history: Spotlight by Quick optimize rc 0" eq "$(last_act K_it_spot) $(last_rc K_it_spot)" "K_act_qo 0"
fi

# 3. Again: Developer caches, and an old installer that is touched between
# the plan and y: it is checked again and stays.
blob "$F/Downloads/macopttest-qo-touch.dmg" 1; touch -t "$(ago 40)" "$F/Downloads/macopttest-qo-touch.dmg"
xattr -w com.apple.quarantine '0081;00000000;Browser;' "$F/Downloads/macopttest-qo-touch.dmg"
HOME="$F" check "again" drive vi 50 <<EOF
timeout 300
key o
expect Cache công cụ lập trình
expect File cài cũ hơn 30 ngày
run touch "$F/Downloads/macopttest-qo-touch.dmg"
key y
timeout 600
expect (Mọi bước đã chọn đều đã xong|không thành công|để nguyên|Để nguyên)
key
key q
EOF
for s in 'Cache của app không chạy' 'Log cũ hơn 7 ngày' \
    'Bật tường lửa' 'Dock và hiệu ứng nhanh hơn' 'delayed_ack'; do
    check "again: no \"$s\"" lacks vi 50 "$s"
done
check "touched installer stays" test -f "$F/Downloads/macopttest-qo-touch.dmg"
check "touched installer not in the Trash" test ! -e "$TR/macopttest-qo-touch.dmg"
check "touched installer: listed as left alone" has vi 50 'Để nguyên:'
check "touched installer: not done" lacks vi 50 'Mọi bước đã chọn đều đã xong'
check "DerivedData emptied" empty "$DD"
check "history: Developer caches rc 0" eq "$(last_rc K_it_devcache)" 0

# 4. Nothing left to do; then R puts back what Quick optimize kept.
HOME="$F" check "nothing left, put back" drive zh 50 <<'EOF'
timeout 300
key o
expect (无需操作|输入步骤编号)
key 0
home
key r
expect 全部恢复
key y
expect 列表中的所有项目都已恢复原状
key
key q
EOF
[[ "$spot0" == on ]] && check "nothing to do" has zh 50 '无需操作'
check "recommended set back" eq "$(rec_all)" "$rec1"
check "firewall back" eq "$(fw_all)" "$fw0"
check "delayed_ack back to 2" eq "$(ack)" 2
check "history: TCP by Put back rc 0" eq "$(last_act K_it_tcp) $(last_rc K_it_tcp)" "K_act_ra 0"
if (( spot_test == 1 )); then
    check "Spotlight off again (spl_undo)" md_is off
    check "history: Spotlight by Put back rc 0" eq "$(last_act K_it_spot) $(last_rc K_it_spot)" "K_act_ra 0"
fi

# 5. Changes by O and R are not the user's choices: offered again.
HOME="$F" check "offered again" drive en 50 <<'EOF'
timeout 300
key o
expect TCP delayed_ack back to 3
key 0
home
key q
EOF
check "again: no note about choices" lacks en 50 'Left out, because you set it'
(( spot_test == 1 )) && check "again: Spotlight offered" has en 50 'Spotlight indexing back on'

# 6. delayed_ack 0 set on its own screen (for SMB): left out, with the note.
HOME="$F" check "set on its screen, then O" drive en 50 <<'EOF'
timeout 300
key 3
key 6
key 1
expect Type y then Enter
key y
expect Done
key
home
key o
expect Left out, because you set it
key 0
home
key q
EOF
check "delayed_ack 0 (set on its screen)" eq "$(ack)" 0
check "history: TCP Apply rc 0" eq "$(last_act K_it_tcp) $(last_rc K_it_tcp)" "K_act_apply 0"
# A plan row: "  <n>  ✓ <label>" (the note names the item, not the step).
check "TCP step left out" eq "$(scr en 50 | sed -n '/<<key o>>/,$p' | grep -cE '^ +[0-9]+ +(✓|✗) TCP delayed_ack back to 3')" 0
