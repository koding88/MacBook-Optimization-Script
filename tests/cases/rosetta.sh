# kind: read
# Overview › Intel-only apps (Rosetta readiness): apps, plug-ins and the
# programs in /usr/local/bin with Intel code only, read with the real `file`
# from tiny Mach-O headers made here; what Apple says per macOS; the install
# offer, its grey-outs, and the install itself on a fake softwareupdate
# (the read-back decides, not the exit code). Research:
# docs/research/verification/rosetta_readiness.md.

. tests/fake.sh

R="$CASE_OUT/root"
# mach <file> intel|arm|uni|i386 — the first bytes `file` reads
mach() {
    mkdir -p "${1%/*}" || exit 1
    case "$2" in
        intel) printf '\xcf\xfa\xed\xfe\x07\x00\x00\x01\x03\x00\x00\x00\x02\x00\x00\x00' > "$1" ;;
        arm)   printf '\xcf\xfa\xed\xfe\x0c\x00\x00\x01\x00\x00\x00\x00\x02\x00\x00\x00' > "$1" ;;
        uni)   printf '\xca\xfe\xba\xbe\x00\x00\x00\x02\x01\x00\x00\x07\x00\x00\x00\x03\x00\x00\x10\x00\x00\x00\x00\x20\x00\x00\x00\x0c\x01\x00\x00\x0c\x00\x00\x00\x00\x00\x00\x20\x00\x00\x00\x00\x20\x00\x00\x00\x0c' > "$1" ;;
        i386)  printf '\xce\xfa\xed\xfe\x07\x00\x00\x00\x03\x00\x00\x00\x02\x00\x00\x00' > "$1" ;;
    esac
    printf '%032d' 0 >> "$1"
    chmod 755 "$1"
}
# bundle <path> <kind> — Contents/Info.plist naming Contents/MacOS/<exe>
bundle() {
    local exe="bin $2"
    mkdir -p "$1/Contents" || exit 1
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>%s</string></dict></plist>\n' \
        "$exe" > "$1/Contents/Info.plist"
    mach "$1/Contents/MacOS/$exe" "$2"
}
odd="Đàn 'Piano' 钢琴"
bundle "$R/Applications/Old Tool.app" intel
bundle "$R/Applications/Both.app" uni
bundle "$R/Applications/Native.app" arm
bundle "$HOME/Applications/$odd.app" intel
bundle "$R/Applications/Ancient.app" i386
bundle "$R/Library/Audio/Plug-Ins/Components/$odd.component" intel
bundle "$R/Library/Audio/Plug-Ins/VST3/Both.vst3" uni
bundle "$HOME/Library/QuickLook/Native.qlgenerator" arm
mkdir -p "$R/Library/Spotlight/Empty.mdimporter"          # no program: not counted
mach "$R/usr/local/bin/old tool" intel
mach "$R/usr/local/Cellar/brewed/1.0/bin/brewed" intel  # Homebrew (Intel) links into its Cellar
ln -s ../Cellar/brewed/1.0/bin/brewed "$R/usr/local/bin/brewed"
mach "$R/usr/local/bin/native" arm
printf '#!/bin/sh\n' > "$R/usr/local/bin/script"; chmod 755 "$R/usr/local/bin/script"
ln -s ../nowhere "$R/usr/local/bin/dangling"
mach "$R/usr/local/bin/notexec" intel; chmod 644 "$R/usr/local/bin/notexec"

ia() { app "CUR_G=0; CUR_ITEM=K_it_intelapps; $1"; }
txt() { app "t $1" < /dev/null; }
has() { grep -qF -- "$2" <<< "$1"; }

# ---- the scan
out=$(ia 'ia_collect; printf "%s|" "${#APP_INTEL[@]}" "${#APP_OLD[@]}" "$APP_UNI" "$APP_ARM" \
    "${#PLUG_INTEL[@]}" "$PLUG_N" "${#TOOL_INTEL[@]}" "$TOOL_N" "${#SCAN_DENIED[@]}" "$SCAN_CUT"' < /dev/null)
check "counts: apps 2 Intel 1 old 1 uni 1 arm; plug-ins 1 of 3; tools 2 of 3" \
    eq "$out" "2|1|1|1|1|3|2|3|0|0|"
tools=$(ia 'ia_collect; printf "%s\n" "${TOOL_INTEL[@]##*/}"' < /dev/null | sort | tr '\n' ' ')
check "a link into the Cellar is followed" eq "$tools" "brewed old tool "
check "plug-in with an odd name found" \
    eq "$(ia 'ia_collect; printf "%s" "${PLUG_INTEL[0]##*/}"' < /dev/null)" "$odd.component"

# ---- the diagnostic report: report_body itself, the parts that read this
# Mac's other settings stubbed out
out=$(ia 'qc_collect() { :; }; qc_draw() { :; }; sec_draw() { :; }; tm_draw() { :; }; mem_read() { :; }
    mon_mem_draw() { :; }; mon_disk_draw() { :; }; mon_batt_draw() { :; }; sys_machine_line() { :; }
    report_body' < /dev/null 2>&1)
check "report: the plug-in and tool lists, no install row" \
    eval 'has "$out" "$(txt K_ia_plug_list)" && has "$out" "$(txt K_ia_tool_list)" && has "$out" brewed && ! has "$out" "$(txt K_ia_inst)"'

# ---- the screen, Rosetta missing, macOS 26.4: the offer, nothing run on Enter
: > "$CALLS"
out=$(ia 'PLAT_OS=2604; screen_intelapps' <<< $'\n')
check "lists the Intel app, plug-in and tool" eval 'has "$out" "$odd" && has "$out" "Old Tool" && has "$out" brewed'
check "says Rosetta is not installed" eval 'has "$out" "$(txt K_ia_ros_no)"'
check "26.4 note" eval 'has "$out" "$(txt K_ia_m_264 | cut -c1-40)"'
check "no all-clear" eval '! has "$out" "$(txt K_ia_none)"'
check "install offered" eval 'has "$out" "$(txt K_ia_inst)  $(txt K_ia_inst_d)"'
check "opening it ran nothing as root" eval '! called "^(sudo|softwareupdate)"'

# ---- what Apple says, per macOS
check "milestone per macOS: 26.3 26.4 27 28" \
    eq "$(ia 'for PLAT_OS in 2603 2604 2700 2800; do ia_when | cut -c1-12; printf "|"; done' < /dev/null)" \
    "$(for k in K_ia_m_old K_ia_m_264 K_ia_m_27 K_ia_m_28; do txt $k | cut -c1-12; printf '|'; done)"

# ---- grey-outs: macOS 28, nothing that needs it, already installed; 1 does nothing
: > "$CALLS"
out=$(ia 'PLAT_OS=2800; screen_intelapps' <<< $'1\n')
check "28: install greyed with the reason" eval 'has "$out" "$(txt K_ia_inst)  macOS 27"'
check "28: typing 1 ran nothing" eval '! called "^(sudo|softwareupdate)"'
out=$(ia 'PLAT_OS=2604; ia_collect; APP_INTEL=(); PLUG_INTEL=(); TOOL_INTEL=(); act_open ""; ia_offer' < /dev/null)
check "nothing needs it: greyed" eval 'has "$out" "$(txt K_ia_inst_none)"'
mkdir -p "${R}/oah"; : > "$R/oah/libRosettaRuntime"
out=$(ia 'screen_intelapps' <<< $'\n')
check "installed: no install row" eval '! has "$out" "$(txt K_ia_inst)" && has "$out" "$(txt K_ia_ros_yes)"'
rm -f "${CASE_OUT:?}/root/oah/libRosettaRuntime"

# ---- install: the user says no
fake softwareupdate 'mkdir -p "$CASE_OUT/root/oah" && : > "$CASE_OUT/root/oah/libRosettaRuntime"'
: > "$CALLS"
out=$(ia 'screen_intelapps' <<< $'1\nn\n\n\n')
check "no: warning shown before the question" eval 'has "$out" "$(txt K_ia_inst_warn | cut -c1-30)"'
check "no: the command is shown" eval 'has "$out" "sudo softwareupdate --install-rosetta"'
prev=$(awk -v a="$(txt K_ia_inst_need)" -v b="$(txt K_ia_inst_cmd)" 'index($0, b) { f = 0 } f; index($0, a) { f = 1 }' <<< "$out")
check "no: the preview lists what needs Rosetta" \
    eval 'has "$prev" "Old Tool" && has "$prev" "$odd" && has "$prev" brewed && has "$prev" "old tool"'
check "no: nothing ran" eval '! called "^softwareupdate"'
check "no: no History line" eq "$(last_rc K_it_intelapps)" ""

# ---- install: yes, and the file is there afterwards
: > "$CALLS"
out=$(ia 'screen_intelapps' <<< $'1\ny\n\n\n')
check "yes: sudo -n softwareupdate with the license flag" \
    called '^sudo -n softwareupdate --install-rosetta --agree-to-license$'
check "yes: softwareupdate ran only through sudo -n" \
    eq "$(grep -c '^softwareupdate ' "$CALLS")|$(grep -c '^sudo -n softwareupdate ' "$CALLS")" "1|1"
check "yes: History rc 0, as Install" \
    eq "$(awk -F '\t' '$2 == "K_it_intelapps" { a = $3 "/" $4 } END { print a }' "$MACOPT_STATE_DIR/history.tsv")" "K_act_install/0"
check "yes: read back as installed" eval 'has "$out" "$(txt K_ia_ros_yes)"'
check "no refused sudo" eval '! called "fake sudo: refused"'
rm -f "${CASE_OUT:?}/root/oah/libRosettaRuntime"

# ---- install: exit 0 but nothing installed -> failed; exit 1 -> failed
fake softwareupdate 'exit 0'
ia 'screen_intelapps' <<< $'1\ny\n\n\n' > /dev/null
check "exit 0 without Rosetta: History rc 1" eq "$(last_rc K_it_intelapps)" 1
fake softwareupdate 'echo "Installing Rosetta 2 failed"; exit 1'
out=$(ia 'screen_intelapps' <<< $'1\ny\n\n\n')
check "exit 1: History rc 1, its message on the card" \
    eval '[[ "$(last_rc K_it_intelapps)" == 1 ]] && has "$out" "Installing Rosetta 2 failed"'

# ---- no admin rights: nothing runs
fake sudo 'exit 1'
: > "$CALLS"
out=$(ia 'screen_intelapps' <<< $'1\ny\n\n\n')
check "no admin rights: said, softwareupdate not run" \
    eval 'has "$out" "$(txt K_auth_fail)" && ! called "^softwareupdate"'

# ---- a folder that cannot be read: said, and no all-clear
rm -rf "${CASE_OUT:?}/root/Applications" "${CASE_OUT:?}/home/Applications" "${CASE_OUT:?}/root/Library/Audio" \
    "${CASE_OUT:?}/home/Library/QuickLook" "${CASE_OUT:?}/root/usr/local/bin"/*
mkdir -p "$HOME/Library/Audio/Plug-Ins/VST"; chmod 000 "$HOME/Library/Audio/Plug-Ins/VST"
out=$(ia 'screen_intelapps' <<< $'\n')
chmod 755 "$HOME/Library/Audio/Plug-Ins/VST"
check "unreadable folder named" eval 'has "$out" "~/Library/Audio/Plug-Ins/VST"'
check "unreadable folder: no all-clear" eval '! has "$out" "$(txt K_ia_none)"'
out=$(ia 'screen_intelapps' <<< $'\n')
check "all readable and nothing found: all-clear" eval 'has "$out" "$(txt K_ia_none)"'

# ---- a folder above one it looks for cannot be searched: not "missing"
chmod 000 "$HOME/Library/Audio"
out=$(ia 'screen_intelapps' <<< $'\n')
chmod 755 "$HOME/Library/Audio"
check "unsearchable parent: the folder is named, no all-clear" \
    eval 'has "$out" "~/Library/Audio/Plug-Ins/Components" && ! has "$out" "$(txt K_ia_none)"'

# ---- more entries than SCAN_MAX, none of them Intel: said, no all-clear
for i in 1 2 3 4; do mach "$R/usr/local/bin/arm$i" arm; done
out=$(ia 'SCAN_MAX=3; screen_intelapps' <<< $'\n')
check "cut: said, and no all-clear" \
    eval 'has "$out" "$(txt K_ia_cut | cut -c1-20)" && ! has "$out" "$(txt K_ia_none)"'

# ---- `file` prints nothing (it failed) for an app's, a plug-in's and a
# tool's program: each one counted, said, no all-clear
rm -f "${CASE_OUT:?}/root/usr/local/bin"/*
bundle "$R/Applications/Mute.app" arm
bundle "$R/Library/Audio/Plug-Ins/Components/Mute.component" arm
mach "$R/usr/local/bin/mute" arm
fake file 'exit 1'
check "file failed: the app, the plug-in and the tool counted" \
    eq "$(ia 'ia_collect; printf "%s" "$SCAN_NOREAD"' < /dev/null)" 3
out=$(ia 'screen_intelapps' <<< $'\n')
rm -f "${CASE_OUT:?}/fake/file"
check "file failed: said, and no all-clear" \
    eval 'has "$out" "$(txt K_ia_noread | cut -c1-20)" && ! has "$out" "$(txt K_ia_none)"'
rm -rf "${CASE_OUT:?}/root/Applications/Mute.app" "${CASE_OUT:?}/root/Library/Audio" "${CASE_OUT:?}/root/usr/local/bin/mute"

# ---- links and a maker's sub-folder: a linked plug-in folder, a linked
# bundle, VST3/<maker>/x.vst3
rm -rf "${CASE_OUT:?}/home/Library/Audio"
bundle "$CASE_OUT/ext/VST3/Linked.vst3" intel
mkdir -p "$HOME/Library/Audio/Plug-Ins" "$R/Library/Audio/Plug-Ins/VST"
ln -s "$CASE_OUT/ext/VST3" "$HOME/Library/Audio/Plug-Ins/VST3"
bundle "$CASE_OUT/ext/Single.vst" intel
ln -s "$CASE_OUT/ext/Single.vst" "$R/Library/Audio/Plug-Ins/VST/Single.vst"
bundle "$R/Library/Audio/Plug-Ins/VST3/Maker/Deep.vst3" intel
out=$(ia 'ia_collect; printf "%s\n" "${PLUG_INTEL[@]##*/}" | sort | tr "\n" " "; printf "|%s|%s" "$PLUG_N" "${#SCAN_DENIED[@]}"' < /dev/null)
check "linked folder, linked bundle, maker's folder: all found" \
    eq "$out" "Deep.vst3 Linked.vst3 Single.vst |3|0"
rm -rf "${CASE_OUT:?}/home/Library/Audio" "${CASE_OUT:?}/root/Library/Audio" "${CASE_OUT:?}/ext"

# ---- /usr/local/bin that is itself a link; an app folder that cannot be read
rm -rf "${CASE_OUT:?}/root/usr/local/bin"
mach "$CASE_OUT/ext/bin/linked tool" intel
ln -s "$CASE_OUT/ext/bin" "$R/usr/local/bin"
check "a linked /usr/local/bin is read" \
    eq "$(ia 'ia_collect; printf "%s" "${TOOL_INTEL[*]##*/}"' < /dev/null)" "linked tool"
rm -rf "${CASE_OUT:?}/root/usr/local/bin" "${CASE_OUT:?}/ext"
mkdir -p "$R/Applications"; chmod 000 "$R/Applications"
out=$(ia 'ia_collect; printf "%s\n" "${SCAN_DENIED[@]}"' < /dev/null)
chmod 755 "$R/Applications"
check "an unreadable app folder is named" eq "$out" "$R/Applications"

# ---- app folders: a linked app, a linked ~/Applications, an app three
# sub-folders down, a folder linked twice (its app counts once), links in a
# loop, a link whose target is gone (nothing is behind it)
E="$CASE_OUT/ext"
bundle "$E/Linked.app" intel; ln -s "$E/Linked.app" "$R/Applications/Linked.app"
bundle "$E/home/Home.app" intel; ln -s "$E/home" "$HOME/Applications"
bundle "$E/Suite/Suite.app" intel; ln -s "$E/Suite" "$R/Applications/Suite"; ln -s "$E/Suite" "$R/Applications/Again"
bundle "$R/Applications/a/b/c/Deep.app" intel
ln -s ../Applications "$R/Applications/loop"; ln -s self "$R/Applications/self"
ln -s ../gone "$R/Applications/Gone.app"
# names <path...> — their last parts, sorted, then "|"; unread: what the scan
# could not read. W: wide, so that no long path is split when it is drawn.
names='W=400; names() { (( $# == 0 )) || printf "%s\n" "${@##*/}" | LC_ALL=C sort | tr "\n" " "; printf "|"; }
    unread() { names ${SCAN_DENIED[@]+"${SCAN_DENIED[@]}"}; printf "%s\n" "$SCAN_NOREAD"; }'
check "apps: links followed, three sub-folders down, each once" \
    eq "$(ia "$names"'; ia_collect; names ${APP_INTEL[@]+"${APP_INTEL[@]}"}; unread' < /dev/null)" \
    "Deep.app Home.app Linked.app Suite.app ||0"

# ---- everything the user cannot read, or whose disk is not attached, counts
# as not checked: each kind once
rm -rf "${CASE_OUT:?}/root/Applications" "${CASE_OUT:?}/home/Applications" "${CASE_OUT:?}/ext"
mkdir -p "$HOME/Library/Audio/Plug-Ins"
bundle "$R/Applications/Locked.app" intel; chmod 311 "$R/Applications/Locked.app/Contents/MacOS/bin intel"
mach "$R/usr/local/bin/locked" intel; chmod 311 "$R/usr/local/bin/locked"
bundle "$R/Applications/Plist.app" intel; chmod 000 "$R/Applications/Plist.app/Contents/Info.plist"
bundle "$R/Applications/Shut.app" intel
bundle "$R/Applications/Maker/Inside.app" intel
bundle "$R/Library/Audio/Plug-Ins/VST3/Shut.vst3" intel
bundle "$R/Library/Audio/Plug-Ins/VST3/Plist.vst3" intel; chmod 000 "$R/Library/Audio/Plug-Ins/VST3/Plist.vst3/Contents/Info.plist"
rm -rf "${CASE_OUT:?}/root/usr/local/Cellar"; ln -s ../Cellar/away/1.0/bin/away "$R/usr/local/bin/away"
for p in "$R/Applications/Away" "$HOME/Library/Audio/Plug-Ins/VST" \
    "$R/Library/Audio/Plug-Ins/VST3/Away.vst3" "$R/usr/local/Cellar"; do
    ln -s /Volumes/macopt-no-such-disk/x "$p"
done
shut=("$R/Applications/Shut.app/Contents" "$R/Applications/Maker" "$R/Library/Audio/Plug-Ins/VST3/Shut.vst3/Contents/MacOS")
chmod 000 "${shut[@]}"
out=$(ia "$names"'; ia_collect; unread; ia_draw' < /dev/null)
chmod 755 "${shut[@]}" "$R/usr/local/bin/locked" \
    "$R/Library/Audio/Plug-Ins/VST3/Plist.vst3/Contents/Info.plist"   # CI cannot upload what it cannot read
check "not checked: folders, bundles and links to a missing disk named, 2 programs counted" \
    eq "$(head -1 <<< "$out")" "Away Away.vst3 Maker Plist.app Plist.vst3 Shut.app Shut.vst3 VST away |2"
check "not checked: no all-clear" eval 'has "$out" "/Applications/Maker" && ! has "$out" "$(txt K_ia_none)"'

# ---- the Electron scan reads the app folders the same way, and does not keep
# what the Intel apps' scan left behind
rm -rf "${CASE_OUT:?}/root/Applications"
elapp() { # elapp <app> <text in its framework>
    mkdir -p "$1/Contents/Frameworks/Electron Framework.framework" "$R/Applications"
    printf '%s\n' "$2" > "$1/Contents/Frameworks/Electron Framework.framework/Electron Framework"
}
el() { app "CUR_G=7; $names; "'SCAN_DENIED=(old); SCAN_NOREAD=9; el_scan "$IA_ROOT/Applications"; '"$1" < /dev/null; }
elapp "$E/Laggy.app" _cornerMask; ln -s "$E/Laggy.app" "$R/Applications/Laggy.app"
elapp "$R/Applications/Fine.app" x
check "Electron: a linked app is found" \
    eq "$(el 'printf "%s, %s fine|" "${EL_BAD[*]:-}" "$EL_FIXED"; unread')" "Laggy|, 1 fine||0"
rm -f "${CASE_OUT:?}/root/Applications/Laggy.app"
elapp "$R/Applications/Shut.app" _cornerMask; chmod 000 "$R/Applications/Shut.app/Contents"
chmod 000 "$R/Applications/Fine.app/Contents/Frameworks/Electron Framework.framework/Electron Framework"
out=$(el 'printf "%s fine|" "$EL_FIXED"; unread; el_draw')
chmod 755 "$R/Applications/Shut.app/Contents"
check "Electron: an app and a framework that cannot be read are not called fine" \
    eval 'eq "$(head -1 <<< "$out")" "0 fine|Shut.app |1" && has "$out" "/Applications/Shut.app" && ! has "$out" "✓"'
rm -rf "${CASE_OUT:?}/root/Applications" "${CASE_OUT:?}/ext"
