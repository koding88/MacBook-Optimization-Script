# kind: read
# Cleanup › Developer caches › Xcode extras, on fake commands and a fake home
# folder: old DeviceSupport and Archives go to the Trash only when picked and
# confirmed (a fake osascript stands for Finder and moves them into the fake
# home's .Trash), the 2 most recent DeviceSupport folders of each platform
# and every Archive are marked, links are never followed, a running Xcode
# stops the move, and Simulator runtimes are only listed (simctl is never
# asked to delete). The real Finder, xcrun and Xcode folders are never used.
. tests/fake.sh
# No real developer tool is asked anything: only the fakes and the system.
export PATH="$FAKE:/usr/bin:/bin:/usr/sbin:/sbin"

S="$CASE_OUT/st"
X="$HOME/Library/Developer/Xcode"
IOS="$X/iOS DeviceSupport"
WOS="$X/watchOS DeviceSupport"
AR="$X/Archives"
NAMED="Đức's 测试 Watch6,1 10.0 (21R356)"
ARV="$AR/2026-11-01/Ứng dụng 'Mẫu' 应用 1-11-26, 10.00.xcarchive"
ARO="$AR/2025-01-02/Other 2-1-25.xcarchive"
mkdir -p "$S"
export S

# The Trash as Finder would do it: the paths after "end run", into ~/.Trash.
# osa.deny: refused like -1743; osa.keep: a name it leaves where it is.
fake osascript '
[[ -f "$S/osa.deny" ]] && { echo "execution error: Not authorized to send Apple events to Finder. (-1743)" >&2; exit 1; }
seen=0
for a in "$@"; do
    if (( seen == 1 )); then
        [[ "$a" == "$CASE_OUT"/* ]] || { echo "fake osascript: outside $a" >&2; exit 9; }
        [[ -f "$S/osa.keep" && "$a" == *"$(cat "$S/osa.keep")"* ]] && continue
        mkdir -p "$HOME/.Trash" && mv "$a" "$HOME/.Trash/$RANDOM-${a##*/}" || exit 1
    fi
    [[ "$a" == "end run" ]] && seen=1
done
exit 0'
# Running apps: one bundle ID per line in apps; lsappinfo.fail: unreadable.
fake lsappinfo '
[[ -f "$S/lsappinfo.fail" ]] && exit 1
while IFS= read -r id; do printf "\"x\" ASN:0x0-0x1: (in front)\n    bundleID=\"%s\"\n" "$id"; done < "$S/apps"'
# Running processes: one name per line in procs (pgrep -x <name>).
fake pgrep 'for a in "$@"; do :; done; grep -qxF -- "$a" "$S/procs" 2>/dev/null'
fake xcode-select '[[ -f "$S/xsel" ]] || exit 2; cat "$S/xsel"'
fake xcrun '
case "$*" in
    "--find simctl") [[ -f "$S/simctl" ]] || { echo "xcrun: error: unable to find utility \"simctl\"" >&2; exit 72; }
                     echo /Applications/Xcode.app/Contents/Developer/usr/bin/simctl ;;
    "simctl runtime list") [[ -f "$S/rt.sleep" ]] && exec sleep 60
                          cat "$S/rt"; exit "$(cat "$S/rt.rc" 2>/dev/null || echo 0)" ;;
    *) exit 0 ;;
esac'

dir() { # dir <path> <KB> <touch time>
    mkdir -p "$1" && dd if=/dev/zero of="$1/blob" bs=1024 count="$2" 2>/dev/null && touch -t "$3" "$1"
}
seed() {
    rm -rf "${CASE_OUT:?}/home/Library" "${CASE_OUT:?}/home/.Trash" "${CASE_OUT:?}/elsewhere"
    dir "$IOS/15.0 (19A346)" 300 202001010000
    dir "$IOS/16.4 (20E247)" 200 202301010000
    dir "$IOS/17.0 (21A329)" 150 202401010000
    dir "$IOS/iPhone15,2 18.2 (22C152)" 100 202601010000
    : > "$IOS/.DS_Store"
    dir "$CASE_OUT/elsewhere/9.9 (LINKED)" 50 202601010000
    ln -s "$CASE_OUT/elsewhere/9.9 (LINKED)" "$IOS/9.9 (LINKED)"
    dir "$WOS/Watch6,1 9.0 (20R362)" 120 202201010000
    dir "$WOS/$NAMED" 110 202501010000
    dir "$WOS/Watch7,1 11.0 (22R349)" 90 202602010000
    dir "$ARV" 400 202611010000
    dir "$ARV/dSYMs/App.app.dSYM" 1 202611010000
    dir "$ARO" 250 202501020000
    dir "$CASE_OUT/elsewhere/2024/Linked.xcarchive" 60 202401010000
    ln -s "$CASE_OUT/elsewhere/2024" "$AR/2024-link"
    printf 'com.example.editor\n' > "$S/apps"
    : > "$S/procs"
    mkdir -p "$CASE_OUT/Xcode.app/Contents/Developer" "$CASE_OUT/CommandLineTools"
    printf '%s\n' "$CASE_OUT/Xcode.app/Contents/Developer" > "$S/xsel"
    : > "$S/simctl"
    printf '== Disk Images ==\n-- iOS --\niOS 18.2 (22C150) - 0A1B2C3D-0000-1111-2222-333344445555 (Ready)\n\tTotal Disk Images: 1 (8.1G)\n' > "$S/rt"
    rm -f "$S/rt.rc" "$S/rt.sleep" "$S/osa.deny" "$S/osa.keep" "$S/lsappinfo.fail"
    : > "$CALLS"
}
dev() { app "CUR_G=4; CUR_ITEM=K_it_devcache; $1"; }
txt() { app "t $1" < /dev/null; }
# no <title end> <screen> — the number of the list row whose title ends so
no() { sed -nE "s/^ +([0-9]+)  .*$1\$/\1/p" <<< "$2" | head -n 1; }
# detail <title end> <screen> — the line under that row
detail() { grep -A1 -E "^ +[0-9]+  .*$1\$" <<< "$2" | sed -n 2p; }
# flat <screen> — wrapped lines joined, so a long text can be looked for
flat() { tr '\n' ' ' <<< "$1" | tr -s ' '; }
hist_n() { grep -c . "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null || echo 0; }
trashed() { ls "$HOME/.Trash" 2>/dev/null | grep -cF -- "$1"; }
before() { # before <first text> <second text> <screen> — first shown first
    local a b
    a=$(grep -nF -- "$1" <<< "$3" | head -n 1 | cut -d: -f1)
    b=$(grep -nF -- "$2" <<< "$3" | tail -n 1 | cut -d: -f1)
    [[ -n "$a" && -n "$b" ]] && (( a < b ))
}

# 1. Developer caches offers x; opening it and the sub-screen moves nothing,
# asks Finder nothing and never asks simctl to list or delete.
seed
out=$(dev screen_devcache <<< $'x\n0\n0\n')
check "Developer caches: x Xcode extras offered" eval 'grep -qE "^ +\[?x\]? +Xcode extras  " <<< "$out"'
check "sub-screen: DeviceSupport, Archives, runtimes offered" \
    eval 'grep -qE "^ +\[?1\]? +Old DeviceSupport  " <<< "$out" && grep -qE "^ +\[?2\]? +Archives  " <<< "$out" && grep -qE "^ +\[?3\]? +Simulator runtimes  " <<< "$out"'
check "opening: nothing asked of Finder or simctl" eval '! called "^osascript" && ! called "^xcrun simctl"'
check "opening: says only the default folders are read" eval 'grep -qF "Archives kept elsewhere (Xcode › Settings › Locations) are not found" <<< "$(flat "$out")"'

# 2. The DeviceSupport list: links, files and nothing picked by default.
seed
out=$(dev screen_devcache <<< $'x\n1\n0\n0\n0\n')
check "DeviceSupport: 7 folders listed, the link and .DS_Store left out" \
    eval 'grep -qF "DeviceSupport: 7 ·" <<< "$out" && ! grep -qF "LINKED" <<< "$out" && ! grep -qF ".DS_Store" <<< "$out"'
check "DeviceSupport: a name with an apostrophe, Vietnamese and Chinese" eval 'grep -qF "$NAMED" <<< "$out"'
mark=$(txt K_dc_xe_ds_new)
for n in "iPhone15,2 18.2 \(22C152\)" "17\.0 \(21A329\)" "Watch7,1 11\.0 \(22R349\)" "21R356\)"; do
    check "marked, one of the 2 most recent: $n" eval 'detail "$n" "$out" | grep -qF "$mark"'
done
for n in "15\.0 \(19A346\)" "16\.4 \(20E247\)" "Watch6,1 9\.0 \(20R362\)"; do
    check "not marked, with its age: $n" eval 'detail "$n" "$out" | grep -q "days old" && ! detail "$n" "$out" | grep -qF "$mark"'
done
check "nothing moved by listing" eval '! called "^osascript" && [[ -d "$IOS/15.0 (19A346)" ]]'
n_old=$(no "15\.0 \(19A346\)" "$out"); n_new=$(no "18\.2 \(22C152\)" "$out"); n_vi=$(no "21R356\)" "$out")
printf '     numbers: old=%s new=%s named=%s\n' "$n_old" "$n_new" "$n_vi"

# 3. "n" moves nothing and leaves no History line.
seed
out=$(dev screen_devcache <<< "x"$'\n'"1"$'\n'"$n_old"$'\nn\n0\n0\n')
check "no: nothing moved" eval '! called "^osascript" && [[ -d "$IOS/15.0 (19A346)" ]]'
check "no: no History line" eq "$(last_rc K_it_devcache)" ""
check "no: an unmarked pick gets no device warning" eval '! grep -qF "may belong to a device" <<< "$out"'
check "no: the Trash and Put Back said before the question" \
    eval 'before "They go to the Trash" "$(txt K_confirm)" "$out"'

# 4. Yes: the picked ones, and only they, go to the Trash; a marked pick is
# warned about before the question.
seed
out=$(dev screen_devcache <<< "x"$'\n'"1"$'\n'"$n_old $n_new $n_vi"$'\ny\n\n0\n0\n')
check "yes: the device warning before the question" \
    eval 'before "may belong to a device" "$(txt K_confirm)" "$out" && grep -qF "$(txt K_dc_xe_ds_warn)" <<< "$(flat "$out")"'
check "yes: the three picked are in the Trash" \
    eval '(( $(trashed "15.0 (19A346)") == 1 && $(trashed "18.2 (22C152)") == 1 && $(trashed "$NAMED") == 1 ))'
check "yes: the others stay" eval '[[ -d "$IOS/16.4 (20E247)" && -d "$IOS/17.0 (21A329)" && -d "$WOS/Watch7,1 11.0 (22R349)" ]]'
check "yes: the link and its target untouched" eval '[[ -L "$IOS/9.9 (LINKED)" && -d "$CASE_OUT/elsewhere/9.9 (LINKED)" ]]'
check "yes: one Finder call" eq "$(grep -c '^osascript' "$CALLS")" 1
check "yes: card says the Trash and Put Back" eval 'grep -qF "In the Trash now: 3 picked" <<< "$out"'
check "yes: History rc 0" eq "$(last_rc K_it_devcache)" 0

# 5. Xcode running, or running apps unreadable: nothing moves.
for why in running unreadable; do
    seed; h0=$(hist_n)
    if [[ "$why" == running ]]; then printf 'com.apple.dt.Xcode\n' >> "$S/apps"; else : > "$S/lsappinfo.fail"; fi
    out=$(dev screen_devcache <<< "x"$'\n'"1"$'\n'"$n_old"$'\ny\n\n0\n0\n')
    check "Xcode $why: said, nothing moved, no Finder call" \
        eval 'grep -qF "$(txt K_dc_xe_busy)" <<< "$(flat "$out")" && ! called "^osascript" && [[ -d "$IOS/15.0 (19A346)" ]]'
    check "Xcode $why: no History line" eq "$(hist_n)" "$h0"
done
# A build or a test run without Xcode open: nothing moves either.
for p in xcodebuild xctest; do
    seed; h0=$(hist_n); printf '%s\n' "$p" > "$S/procs"
    out=$(dev screen_devcache <<< "x"$'\n'"1"$'\n'"$n_old"$'\ny\n\n0\n0\n')
    check "$p running: said, nothing moved, no Finder call" \
        eval 'grep -qF "$(txt K_dc_xe_busy)" <<< "$(flat "$out")" && ! called "^osascript" && [[ -d "$IOS/15.0 (19A346)" ]]'
    check "$p running: no History line" eq "$(hist_n)" "$h0"
done

# 6. Finder refused (-1743), or one folder left behind: said, not hidden.
seed; : > "$S/osa.deny"
out=$(dev screen_devcache <<< "x"$'\n'"1"$'\n'"$n_old"$'\ny\n\n0\n0\n')
check "-1743: Automation explained, History rc not 0" \
    eval 'grep -qF "System Settings › Privacy & Security › Automation" <<< "$out" && [[ "$(last_rc K_it_devcache)" != 0 && -n "$(last_rc K_it_devcache)" ]]'
seed; printf '15.0 (19A346)' > "$S/osa.keep"
out=$(dev screen_devcache <<< "x"$'\n'"1"$'\n'"$n_old $n_new"$'\ny\n\n0\n0\n')
check "one left behind: partial result said, History rc not 0" \
    eval 'grep -qF "1 of 2 picked moved to the Trash" <<< "$out" && [[ "$(last_rc K_it_devcache)" != 0 ]]'

# 7. Archives: only .xcarchive folders, every one marked (dSYMs only when
# its dSYMs folder holds some), the linked date folder left out, a red
# warning about dSYMs before the question.
seed
dir "$AR/2025-01-02/NotAnArchive" 30 202501020000
out=$(dev screen_devcache <<< $'x\n2\n0\n0\n0\n')
amark=$(txt K_dc_xe_ar_mark); anod=$(txt K_dc_xe_ar_nodsym)
check "Archives: 2 listed, the linked folder and a non-archive left out" \
    eval 'grep -qF "Archives: 2 ·" <<< "$out" && ! grep -qF "Linked.xcarchive" <<< "$out" && ! grep -qF "NotAnArchive" <<< "$out"'
check "Archives: every one marked, dSYMs only where there are some" \
    eval 'detail "10\.00\.xcarchive" "$out" | grep -qF "$amark" && detail "2-1-25\.xcarchive" "$out" | grep -qF "$anod"'
n_ar=$(no "10\.00\.xcarchive" "$out")
seed
out=$(dev 'C_RED=REDMARK; screen_devcache' <<< "x"$'\n'"2"$'\n'"$n_ar"$'\ny\n\n0\n0\n')
check "Archives: the dSYM warning before the question" \
    eval 'before "crash reports of these builds" "$(txt K_confirm)" "$out" && grep -qF "$(txt K_dc_xe_ar_warn)" <<< "$(flat "$out")"'
check "Archives: the picked one in the Trash, the other stays" \
    eval '(( $(trashed "10.00.xcarchive") == 1 )) && [[ -d "$ARO" && -d "$CASE_OUT/elsewhere/2024/Linked.xcarchive" ]]'
check "Archives: History rc 0" eq "$(last_rc K_it_devcache)" 0
check "Archives: the warning is red (a finding, not a note)" \
    eval 'grep -F "REDMARK" <<< "$out" | grep -qF "Once the Trash is emptied"'
seed
gdot=$(app 'printf %s "$G_DOT"' < /dev/null)
out=$(dev 'C_RED=; screen_devcache' <<< "x"$'\n'"2"$'\n'"$n_ar"$'\nn\n0\n0\n')
check "Archives: without colour the warning is still a finding" \
    eval 'grep -qF "  $gdot Once the Trash is emptied" <<< "$out"'

# 8. Runtimes: listed as simctl prints them; never deleted.
seed
out=$(dev screen_devcache <<< $'x\n3\n\n0\n0\n')
check "runtimes: listed" eval 'grep -qF "iOS 18.2 (22C150)" <<< "$out" && grep -qF "Total Disk Images: 1 (8.1G)" <<< "$out"'
check "runtimes: Xcode's Settings named, deleting not offered" \
    eval 'grep -qF "Remove one in Xcode › Settings › Components (Platforms in older Xcode)" <<< "$(flat "$out")" && grep -qF "removed there or with simctl can come back" <<< "$(flat "$out")"'
check "runtimes: simctl only asked to list" eval 'called "^xcrun simctl runtime list$" && ! called "simctl (runtime )?delete"'
seed; printf 1 > "$S/rt.rc"
out=$(dev screen_devcache <<< $'x\n3\n\n0\n0\n')
check "runtimes: list failed, said" eval 'grep -qF "$(txt K_dc_xe_rt_fail)" <<< "$(flat "$out")"'
seed; : > "$S/rt.sleep"
start=$SECONDS
out=$(dev 'DC_XE_RT_LIMIT=2; screen_devcache' <<< $'x\n3\n\n0\n0\n')
check "runtimes: simctl that hangs is stopped at the limit, said" \
    eval 'grep -qF "$(txt K_dc_xe_rt_fail)" <<< "$(flat "$out")" && (( SECONDS - start < 40 ))'
seed; : > "$S/rt"
out=$(dev screen_devcache <<< $'x\n3\n\n0\n0\n')
check "runtimes: none, said" eval 'grep -qF "$(txt K_dc_xe_rt_empty)" <<< "$(flat "$out")"'
seed; printf '== Disk Images ==\n\033[31mRED\033[0m \033]0;TITLE\007 iOS 18.2\n' > "$S/rt"
out=$(dev screen_devcache <<< $'x\n3\n\n0\n0\n')
check "runtimes: control characters from simctl never reach the terminal" \
    eval 'grep -qF "iOS 18.2" <<< "$out" && ! LC_ALL=C grep -q $'"'"'[\033\007]'"'"' <<< "$out"'

# 9. Greyed out, with the reason.
seed; rm -f "$S/simctl"; printf '%s\n' "$CASE_OUT/CommandLineTools" > "$S/xsel"
out=$(dev screen_devcache <<< $'x\n3\n0\n0\n')
check "Command Line Tools only: runtimes greyed, needs Xcode" \
    eval 'grep -qE "^ +3 +Simulator runtimes  needs Xcode" <<< "$out" && ! called "^xcrun simctl"'
seed; rm -rf "$IOS" "$WOS" "$AR"; ln -s "$CASE_OUT/elsewhere" "$AR"
out=$(dev screen_devcache <<< $'x\n1\n2\n0\n0\n')
check "no DeviceSupport folder: greyed, nothing here" eval 'grep -qE "^ +1 +Old DeviceSupport  nothing here" <<< "$out"'
check "Archives a link: greyed, not followed" eval 'grep -qE "^ +2 +Archives  a link, not followed" <<< "$out"'
check "greyed: typing their numbers opens nothing" eval '! grep -qF "One folder per OS version" <<< "$out" && ! called "^osascript"'
seed; rm -rf "$AR"; : > "$AR"
out=$(dev screen_devcache <<< $'x\n0\n0\n')
check "Archives a plain file: greyed, nothing here (not a link)" eval 'grep -qE "^ +2 +Archives  nothing here" <<< "$out"'
seed; rm -f "$S/xsel"
out=$(dev screen_devcache <<< $'x\n0\n0\n')
check "no developer folder: runtimes greyed, xcrun never run" \
    eval 'grep -qE "^ +3 +Simulator runtimes  needs Xcode" <<< "$out" && ! called "^xcrun"'
seed; rm -rf "${CASE_OUT:?}/home/Library"; printf '%s\n' "$CASE_OUT/CommandLineTools" > "$S/xsel"
out=$(dev screen_devcache <<< $'x\n0\n')
check "no Xcode folder, no Xcode: x greyed, nothing here" eval 'grep -qE "^ +x +Xcode extras  nothing here" <<< "$out"'
check "greyed x opens nothing" eval '! grep -qF "What Xcode keeps" <<< "$out"'

# 10. Unreadable and empty folders.
seed; chmod 000 "$WOS"
out=$(dev screen_devcache <<< $'x\n1\n0\n0\n0\n')
chmod 755 "$WOS"
check "unreadable watchOS folder: said, the iOS ones still listed" \
    eval 'grep -qF "Could not read ~/Library/Developer/Xcode/watchOS DeviceSupport" <<< "$(flat "$out")" && grep -qF "DeviceSupport: 4 ·" <<< "$out"'
seed; rm -rf "$IOS"/* "$WOS"
out=$(dev screen_devcache <<< $'x\n1\n\n0\n0\n')
check "empty DeviceSupport folder: nothing found" eval 'grep -qF "$(txt K_dc_xe_none)" <<< "$(flat "$out")" && ! called "^osascript"'

# 11. Every screen of the feature in three languages at 50 and 78 columns:
# no line too wide, no raw key.
for l in en vi zh; do
    for c in 50 78; do
        seed
        f="$CASE_OUT/screens.$l.$c"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" \
            <<< "x"$'\n'"1"$'\n'"$n_old $n_new"$'\nn\n'"2"$'\n'"$n_ar"$'\nn\n3\n\n0\n0\n' > "$f"
        seed; printf 'com.apple.dt.Xcode\n' >> "$S/apps"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" \
            <<< $'x\n1\n1\ny\n\n0\n0\n' >> "$f"
        seed; : > "$S/osa.deny"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" \
            <<< $'x\n2\n1\ny\n\n0\n0\n' >> "$f"
        seed; chmod 000 "$WOS"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" <<< $'x\n1\n0\n0\n0\n' >> "$f"
        chmod 755 "$WOS"
        seed; rm -rf "$IOS"/* "$WOS"; printf 1 > "$S/rt.rc"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" <<< $'x\n1\n\n3\n\n0\n0\n' >> "$f"
        seed; : > "$S/rt"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" <<< $'x\n3\n\n0\n0\n' >> "$f"
        seed; rm -rf "$IOS" "$WOS" "$AR"; ln -s "$CASE_OUT/elsewhere" "$AR"; rm -f "$S/simctl"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" <<< $'x\n0\n0\n' >> "$f"
        seed; rm -rf "$IOS" "$WOS"; ln -s "$CASE_OUT/elsewhere" "$IOS"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" <<< $'x\n0\n0\n' >> "$f"
        seed; rm -rf "${CASE_OUT:?}/home/Library"; printf '%s\n' "$CASE_OUT/CommandLineTools" > "$S/xsel"
        dev "COLUMNS=$c; theme_width; i18n_load $l; screen_devcache" <<< $'x\n0\n' >> "$f"
        check "$l at $c: no line too wide" eval 'python3 tools/width.py "$c" "$f" > "$f.width" || { grep OVER "$f.width" | head -3; false; }'
        check "$l at $c: no raw key" eval '! grep -qE "(^|[^A-Za-z0-9_])K_[a-z]+_[A-Za-z0-9_]+" "$f"'
        check "$l at $c: no option or its reason cut short" eval '! grep -qE "^ +\[?[x123]\]? .*…\$" "$f"'
    done
done
