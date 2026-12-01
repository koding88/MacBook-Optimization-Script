# kind: write
# Quick optimize (key O): seed what the plan should find (in a fake home
# folder: a cache of an app that is not running, an old log, an old
# installer, Xcode DerivedData; for real: TCP delayed_ack 2 and a slow Dock
# autohide delay), run the whole plan with one y, and read each back. Then O
# has nothing left to do, and R puts the Dock, animations and firewall back.

F="$HOME/macopttest-qo"
C="$F/Library/Caches/com.example.macopttest.qo"
LOG="$F/Library/Logs/macopttest-old.log"
DMG="$F/Downloads/macopttest-old.dmg"
DD="$F/Library/Developer/Xcode/DerivedData/MacoptTest-qo"
TR="$HOME/.Trash"
FW=/usr/libexec/ApplicationFirewall/socketfilterfw
DATA=/System/Volumes/Data

scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }
has() { scr "$1" "$2" | grep -Eq "$3"; }
lacks() { ! has "$@"; }
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }
ago() { date -v-"$1"d +%Y%m%d%H%M; }
ack() { sysctl -n net.inet.tcp.delayed_ack 2>/dev/null; }
rd() { defaults read "$1" "$2" 2>/dev/null || printf absent; }
# the Interface recommended set (tweak.sh rows marked q)
rec_all() {
    local k
    for k in springboard-show-duration springboard-hide-duration autohide-delay \
        autohide-time-modifier mineffect launchanim; do
        printf '%s=%s\n' "$k" "$(rd com.apple.dock "$k")"
    done
    for k in NSAutomaticWindowAnimationsEnabled NSWindowResizeTime; do
        printf '%s=%s\n' "$k" "$(rd NSGlobalDomain "$k")"
    done
}
fw_all() {
    local o
    for o in --getglobalstate --getstealthmode --getblockall --getallowsigned; do
        "$FW" "$o" 2>&1
    done
}
fw_on() { "$FW" --getglobalstate 2>&1 | grep -q 'State = 1'; }
fw_basic() {
    fw_on && "$FW" --getblockall 2>&1 | grep -qi disabled \
        && "$FW" --getstealthmode 2>&1 | grep -qiE 'disabled|is off'
}
md() { mdutil -s "$1" 2>&1 | grep -q 'Indexing enabled' && printf on || printf off; }
empty() { [[ -d "$1" && -z "$(find "$1" -mindepth 1 2>/dev/null)" ]]; }

if [[ -e "$F" ]]; then
    skip "$F already exists on this runner"
fi
# The installer goes to the Trash through Finder (see tests/lib.sh).
need_finder_trash "Quick optimize"

# Each tool asked for its store must answer from the fake home folder.
unset HOMEBREW_CACHE GOMODCACHE GOPATH npm_config_cache NPM_CONFIG_CACHE XDG_CACHE_HOME XDG_DATA_HOME

ack0=$(ack); delay0=$(rd com.apple.dock autohide-delay); fw0=$(fw_all)
spot0="$(md /)"
qo_cleanup() {
    [[ "$(ack)" == "$ack0" ]] || sudo -n sysctl -w "net.inet.tcp.delayed_ack=$ack0" > /dev/null
    if [[ "$delay0" == absent ]]; then
        defaults delete com.apple.dock autohide-delay 2>/dev/null
    else
        defaults write com.apple.dock autohide-delay -float "$delay0"
    fi
    # Turned on by the plan where the runner had it off: back off.
    if [[ "$spot0" == off && "$(md /)" == on ]]; then
        sudo -n mdutil -i off / > /dev/null 2>&1
        [[ -d "$DATA" ]] && sudo -n mdutil -i off "$DATA" > /dev/null 2>&1
    fi
    rm -f "$TR"/macopttest-old*.dmg
    rm -rf "$F"
}
trap qo_cleanup EXIT

blob "$C/data.bin" 2
blob "$DD/Build/data.bin" 2
mkdir -p "${LOG%/*}" && dd if=/dev/zero of="$LOG" bs=1024 count=64 2>/dev/null
touch -t "$(ago 30)" "$LOG"
blob "$DMG" 1
touch -t "$(ago 40)" "$DMG"
check "delayed_ack 2" sudo -n sysctl -w net.inet.tcp.delayed_ack=2
defaults write com.apple.dock autohide-delay -float 1
rec1=$(rec_all)
fw_on && fw_was=on || fw_was=off
printf '     start: Spotlight %s, firewall %s, delayed_ack %s\n' "$spot0" "$fw_was" "$ack0"

# 1. The plan, then y.
HOME="$F" check "plan and run" drive en 78 <<'EOF'
timeout 300
key o
expect Caches of apps not running
expect Logs older than 7 days
expect Developer caches
expect Installers older than 30 days
expect TCP delayed_ack: 2 → 3
expect Faster Dock and animations
key y
timeout 900
expect (Every picked step is done|did not work|Left alone)
key
key q
EOF
if [[ "$spot0" == on ]]; then
    check "every step done" has en 78 'Every picked step is done'
fi
if [[ "$fw_was" == off ]]; then
    check "firewall in the plan" has en 78 'Turn the firewall on'
    check "firewall on, Basic preset" fw_basic
    check "history: firewall rc 0" eq "$(last_rc K_it_fw)" 0
fi
check "cache emptied, folder kept" empty "$C"
check "old log gone" test ! -e "$LOG"
check "DerivedData emptied" empty "${DD%/*}"
check "installer moved" test ! -e "$DMG"
check "installer in the Trash" test -e "$TR/macopttest-old.dmg"
check "delayed_ack 3" eq "$(ack)" 3
check "Dock autohide delay 0" eq "$(rd com.apple.dock autohide-delay)" 0
check "history: caches rc 0" eq "$(last_rc K_it_cache)" 0
check "history: logs rc 0" eq "$(last_rc K_it_logs)" 0
check "history: developer caches rc 0" eq "$(last_rc K_it_devcache)" 0
check "history: installers rc 0" eq "$(last_rc K_it_junk)" 0
check "history: TCP rc 0" eq "$(last_rc K_it_tcp)" 0
check "history: Dock rc 0" eq "$(last_rc K_it_dock)" 0

# 2. Again: nothing of that is left to do.
HOME="$F" check "again" drive vi 50 <<'EOF'
timeout 300
key o
expect (Không có gì cần làm|Gõ số của một bước)
key 0
home
key q
EOF
for s in 'Cache của app không chạy' 'Log cũ hơn 7 ngày' 'Cache công cụ lập trình' \
    'File cài cũ hơn 30 ngày' 'Bật tường lửa' 'Dock và hiệu ứng nhanh hơn' 'delayed_ack'; do
    check "again: no \"$s\"" lacks vi 50 "$s"
done
[[ "$spot0" == on ]] && check "again: nothing to do" has vi 50 'Không có gì cần làm'

# 3. Put back what macopt keeps: the recommended set and the firewall.
HOME="$F" check "put back" drive zh 50 <<'EOF'
timeout 300
key r
expect 全部恢复
key y
expect 列表中的所有项目都已恢复原状
key
key q
EOF
check "recommended set back" eq "$(rec_all)" "$rec1"
check "firewall back" eq "$(fw_all)" "$fw0"
