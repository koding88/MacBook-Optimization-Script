# kind: write
# Troubleshooting › Open file limit. 1: raise it, read back launchd and the
# kernel, check the daemon file and that launchd runs it; undo removes it.
# 2: a foreign daemon of the simple shape that lowers the limit is replaced,
# and undo writes it back with the same values.
#
# launchctl takes no "unlimited" for maxfiles, so with launchd's hard limit
# unlimited at the start (the runners) undo cannot set the old limits again
# before a restart; macopt says so (K_mf_later) and keeps them saved. The
# case checks that promise rather than values only a restart brings back.

LBL=com.github.koding88.macopt.maxfiles
DIR=/Library/LaunchDaemons
OURS="$DIR/$LBL.plist"
FOREIGN="$DIR/limit.maxfiles.plist"

lim() { launchctl limit maxfiles | awk '$1 == "maxfiles" { print $2, $3 }'; }
kern() { printf '%s %s' "$(sysctl -n kern.maxfilesperproc)" "$(sysctl -n kern.maxfiles)"; }
num() { [[ "$1" =~ ^[0-9]+$ ]] && printf '%s' "$1" || printf 0; }
max() { local m=0 v; for v in "$@"; do (( v > m )) && m=$v; done; printf '%s' "$m"; }
pb() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>&1; }
owner() { stat -f '%Su:%Sg %Lp' "$1" 2>&1; }
loaded() { sudo -n launchctl print "system/$1" > /dev/null 2>&1; }
unloaded() { # unloaded <label> — within 5 s
    local i
    for i in 1 2 3 4 5; do loaded "$1" || return 0; sleep 1; done
    return 1
}
absent() { [[ ! -e "$1" ]]; }
last_exit() { # last_exit <label> — the job's last exit code, once it has run (8 s)
    local i c
    for i in 1 2 3 4 5 6 7 8; do
        c=$(sudo -n launchctl print "system/$1" 2>/dev/null | sed -n 's/.*last exit code = \([0-9][0-9]*\).*/\1/p' | head -1)
        [[ -n "$c" ]] && { printf '%s' "$c"; return 0; }
        sleep 1
    done
    printf 'none'
}

# The limits macopt must reach: never below the XNU default for this RAM
# (bsd_scale_setup, macOS 12+), the values in use, 65536 per process, or
# twice that in total.
xnu_default() {
    local mem gib=1073741824 scale
    mem=$(sysctl -n hw.memsize)
    if (( mem < 3 * gib )); then scale=0
    elif (( mem < 8 * gib )); then scale=2
    else scale=$(( mem / (4 * gib) )); (( scale > 16 )) && scale=16
    fi
    DM=30720; DP=10240
    (( scale > 2 )) && { DM=$(( 30720 * scale )); DP=$(( DM / 2 )); }
}

for f in "$OURS" "$FOREIGN"; do
    if [[ -e "$f" ]]; then printf '     %s exists already\n' "$f"; check "clean start" false; return 0; fi
done
printf '     other files that set maxfiles: %s\n' "$(grep -l -s maxfiles "$DIR"/*.plist | tr '\n' ' ')"

read -r soft0 hard0 <<< "$(lim)"
read -r kp0 km0 <<< "$(kern)"
xnu_default
S=$(max 65536 "$DP" "$kp0" "$(num "$soft0")")
H=$(max $(( 2 * S )) "$DM" "$km0" "$(num "$hard0")")
printf '     start: launchd %s %s, kernel %s %s; XNU default %s %s; want %s %s\n' \
    "$soft0" "$hard0" "$kp0" "$km0" "$DP" "$DM" "$S" "$H"

# ---------------------------------------------------------------- 1: raise, undo
check "apply" drive en 78 <<'EOF'
key 8
key 8
key 1
key y
expect Done
key
home
key q
EOF
check "history: apply rc 0" eq "$(last_rc K_it_maxfiles)" 0
check "launchd limit" eq "$(lim)" "$S $H"
check "kernel limits" eq "$(kern)" "$S $H"
check "daemon root:wheel 644" eq "$(owner "$OURS")" "root:wheel 644"
check "daemon lints" plutil -lint -s "$OURS"
check "daemon label" eq "$(pb "$OURS" Label)" "$LBL"
check "daemon runs /bin/sh" eq "$(pb "$OURS" ProgramArguments:0)" /bin/sh
check "daemon runs at load" eq "$(pb "$OURS" RunAtLoad)" true
# What happens at startup: launchd loads the file and runs it once. It
# raises to the same values, so the limits must not move.
check "launchd loads the daemon" sudo -n launchctl bootstrap system "$OURS"
check "daemon exited 0" eq "$(last_exit "$LBL")" 0
sudo -n launchctl print "system/$LBL" 2>&1 | grep -E 'state =|last exit code|runs =' | sed 's/^[[:space:]]*/     /'
check "limits unchanged by the daemon" eq "$(lim) / $(kern)" "$S $H / $S $H"
sudo -n launchctl bootout "system/$LBL" 2>/dev/null
check "unloaded again" unloaded "$LBL"

check "undo" drive vi 50 <<'EOF'
key 8
key 8
key 2
expect Hoàn tất
key
home
key q
EOF
check "history: undo rc 0" eq "$(last_rc K_it_maxfiles)" 0
check "daemon removed" absent "$OURS"
check "daemon not loaded" unloaded "$LBL"
if [[ "$hard0" =~ ^[0-9]+$ ]]; then
    check "launchd limit back" eq "$(lim)" "$soft0 $hard0"
    check "kernel limits back" eq "$(kern)" "$kp0 $km0"
else
    check "said a restart brings it back" grep -aq 'Các file đã được trả lại' \
        <(sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$CASE_OUT/drive2.vi.50.log")
    check "limits kept until a restart" eq "$(lim) / $(kern)" "$S $H / $S $H"
fi

# ---------------------------------------------------------------- 2: replace a foreign file
FS=1024 FH=2048
seed_foreign() {
    local tmp="$CASE_OUT/limit.maxfiles.plist"
    cat > "$tmp" <<EOP
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>limit.maxfiles</string>
    <key>ProgramArguments</key>
    <array>
        <string>launchctl</string>
        <string>limit</string>
        <string>maxfiles</string>
        <string>$FS</string>
        <string>$FH</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>ServiceIPC</key>
    <false/>
</dict>
</plist>
EOP
    sudo -n install -o root -g wheel -m 644 "$tmp" "$FOREIGN"
}
foreign_args() { local i; for i in 0 1 2 3 4; do pb "$FOREIGN" "ProgramArguments:$i"; done | tr '\n' ' '; }

# Only the file: it is never loaded, so the limits in use stay up.
check "seed a lowering limit.maxfiles.plist" seed_foreign
read -r soft1 hard1 <<< "$(lim)"

check "apply over the foreign file" drive zh 78 <<'EOF'
key 8
key 8
expect limit\.maxfiles\.plist
key 1
key y
expect 完成
key
home
key q
EOF
check "history: apply rc 0" eq "$(last_rc K_it_maxfiles)" 0
check "foreign file removed" absent "$FOREIGN"
check "macopt's daemon in place" eq "$(pb "$OURS" Label)" "$LBL"
check "limits still raised" eq "$(lim) / $(kern)" "$S $H / $S $H"

check "undo puts the foreign file back" drive en 50 <<'EOF'
key 8
key 8
key 2
expect Done
key
home
key q
EOF
check "history: undo rc 0" eq "$(last_rc K_it_maxfiles)" 0
check "daemon removed" absent "$OURS"
check "foreign file back, root:wheel 644" eq "$(owner "$FOREIGN")" "root:wheel 644"
check "foreign file lints" plutil -lint -s "$FOREIGN"
check "same label" eq "$(pb "$FOREIGN" Label)" limit.maxfiles
check "same command and values" eq "$(foreign_args)" "launchctl limit maxfiles $FS $FH "
check "runs at load" eq "$(pb "$FOREIGN" RunAtLoad)" true
check "limits in use not lowered" eq "$(lim)" "$soft1 $hard1"

# Leave the runner as it was: no lowering file.
sudo -n rm -f "$FOREIGN"
