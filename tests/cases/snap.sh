# kind: write
# Cleanup › Snapshots, iPhone backups. Make a local Time Machine snapshot
# (tmutil) and a fake device backup, check the screen lists them as tmutil
# and the backup's Info.plist say, remove both (the snapshot with the
# screen's own Delete all local snapshots when the runner had none before),
# check the screen no longer does.

BK="$HOME/Library/Application Support/MobileSync/Backup"
DEV="$BK/00000000-MACOPTTEST"
WHEN=2026-11-14T03:23:45Z

tm_list() { tmutil listlocalsnapshots / 2>/dev/null | grep '^com\.apple\.TimeMachine\.' | sort; }

# 1. A local snapshot. tmutil prints the new one's date; the list says its name.
tm_before=$(tm_list)
printf '     snapshots before: %s\n' "$(printf '%s' "$tm_before" | grep -c .)"
for how in "" "sudo -n"; do
    out=$($how tmutil localsnapshot 2>&1)
    printf '     %stmutil localsnapshot: %s\n' "${how:+$how }" "$(printf '%s' "$out" | tr '\n' ' ')"
    tm_new=$(comm -13 <(printf '%s\n' "$tm_before") <(tm_list) | head -n 1)
    [[ -n "$tm_new" ]] && break
done
tm_show=""
if [[ "$tm_new" =~ ^com\.apple\.TimeMachine\.([0-9]{4}-[0-9]{2}-[0-9]{2})-([0-9]{2})([0-9]{2})[0-9]{2}(\.local)?$ ]]; then
    tm_show="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}:${BASH_REMATCH[3]}"
fi
printf '     new snapshot: %s (shown as "%s")\n' "${tm_new:-none}" "$tm_show"
if [[ -z "$tm_new" ]]; then
    # The runner's tmutil refuses (output above): the list part cannot be
    # tested here; the screen is still checked against tmutil's empty list.
    printf '     skip part: tmutil cannot make a local snapshot on this runner\n'
    printf '     destinationinfo: %s\n' "$(tmutil destinationinfo 2>&1 | tr '\n' ' ')"
else
    check "snapshot name readable" test -n "$tm_show"
fi

# 2. A device backup with a name and a date.
bk_show=""
mk_ms=0; mk_bk=0
[[ -e "${BK%/*}" ]] || mk_ms=1
[[ -e "$BK" ]] || mk_bk=1
if mkdir -p "$DEV" 2>/dev/null && ls "$BK" > /dev/null 2>&1; then
    epoch=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$WHEN" +%s)
    bk_show=$(date -j -r "$epoch" '+%Y-%m-%d %H:%M')
    cat > "$DEV/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Device Name</key><string>macopttest iPhone</string>
<key>Last Backup Date</key><date>$WHEN</date>
</dict></plist>
EOF
    dd if=/dev/zero of="$DEV/data.bin" bs=1048576 count=2 2>/dev/null
else
    printf '     skip backup: %s cannot be written or read here\n' "$BK"
fi

steps="key 5
key 7
expect Time Machine local snapshots"
[[ -n "$tm_show" ]] && steps+=$'\n'"expect ● $tm_show"
[[ -n "$bk_show" ]] && steps+=$'\n'"expect macopttest iPhone +[0-9.]+ MB · $bk_show"
check "listed" drive en 78 <<EOF
$steps
key
home
key q
EOF

# 3. Remove both; the screen follows, in Chinese at 50 columns.
if [[ -n "$tm_new" && -z "$tm_before" ]]; then
    # Every local snapshot is this case's own: the screen deletes them all,
    # as the user first and with sudo only when they are still there.
    check "deleted through the screen" drive en 78 <<EOF
key 5
key 7
expect Delete all local snapshots
key 1
expect This cannot be undone
key y
expect Done
key
home
key q
EOF
    if grep -aqF 'Deleting them with admin rights' "$CASE_OUT/drive$DRIVE_N.en.78.log"; then
        printf '     tmutil deletelocalsnapshots / needed sudo on this runner\n'
    else
        printf '     tmutil deletelocalsnapshots / worked as the user on this runner\n'
    fi
    # The screen failed: still remove this case's own snapshot.
    if tm_list | grep -qxF "$tm_new"; then
        d="${tm_new#com.apple.TimeMachine.}"
        sudo -n tmutil deletelocalsnapshots "${d%.local}" > /dev/null 2>&1
    fi
elif [[ -n "$tm_new" ]]; then
    d="${tm_new#com.apple.TimeMachine.}"
    sudo -n tmutil deletelocalsnapshots "${d%.local}" > /dev/null 2>&1
fi
check "snapshot deleted (tmutil)" eq "$(tm_list)" "$tm_before"
rm -rf "$DEV"
(( mk_bk == 1 )) && rm -rf "$BK"
(( mk_ms == 1 )) && rm -rf "${BK%/*}"

steps="key 5
key 7
expect 时间机器本地快照"
[[ -z "$tm_before" ]] && steps+=$'\n'"expect 启动磁盘上没有。"
[[ -n "$bk_show" && $mk_bk == 1 ]] && steps+=$'\n'"expect 此 Mac 上没有设备备份。"
check "gone" drive zh 50 <<EOF
$steps
key
home
key q
EOF
