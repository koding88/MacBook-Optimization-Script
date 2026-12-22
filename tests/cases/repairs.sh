# kind: read
# Fix & repair › Repair home permissions, TRIM and Run periodic scripts, on
# fake commands (tests/fake.sh), in a fake home folder: the home folder's
# permissions saved first, the reset tried as the user and again with sudo,
# and what changed shown; a SATA drive without TRIM read from system
# profiler's XML, trimforce run after both questions, and a no to its own
# questions shown as cancelled; periodic run, and confirmed only by logs
# written after it. Then parts of Laggy Electron apps, Crashes and kernel
# panics, Restart a stuck service and Open file limit, each said where it
# starts.

. tests/fake.sh

# ---- Repair home permissions
for d in Desktop Documents Downloads Library Public; do mkdir -p "$HOME/$d"; done
chmod 755 "$HOME/Desktop" "$HOME/Documents"
# diskutil resetUserPermissions / <uid>: the standard folders go to 700. It
# fails once while $CASE_OUT/diskutil.fail exists.
fake diskutil '
[[ "${1:-} ${2:-} ${3:-}" == "resetUserPermissions / $(id -u)" ]] || exit 2
if [[ -f "$CASE_OUT/diskutil.fail" ]]; then rm -f "${CASE_OUT:?}/diskutil.fail"; exit 69; fi
chmod 700 "$HOME/Desktop" "$HOME/Documents"'
hp() { app "CUR_G=7; CUR_ITEM=K_it_homeperm; $1"; }
mode() { stat -f %Lp "$HOME/$1"; }

out=$(hp hp_run <<< $'y\nreset\n')
check "wrong word: cancelled" eval 'grep -q "Cancelled" <<< "$out"'
check "wrong word: diskutil not run" eval '! called "^diskutil"'
check "wrong word: nothing changed" eq "$(mode Desktop)" 755

out=$(hp hp_run <<< $'y\nRESET\n\n')
check "run: rc 0" eq "$(last_rc K_it_homeperm)" 0
check "run: as the user first" called "^diskutil resetUserPermissions / $(id -u)\$"
check "run: no sudo needed" eval '! called "^sudo -n diskutil"'
check "run: Desktop 700" eq "$(mode Desktop)" 700
check "run: what changed is shown" eval 'grep -q "Desktop .*drwxr-xr-x.* → drwx------" <<< "$out"'
snap=$(ls "$MACOPT_STATE_DIR"/home-permissions-*.txt 2>/dev/null | head -1)
check "run: the permissions before were saved" eval '[[ -n "$snap" ]] && grep -q Desktop "$snap"'
check "run: saved mode 600" eq "$(stat -f %Lp "$snap")" 600

chmod 755 "$HOME/Desktop"; : > "$CALLS"; touch "$CASE_OUT/diskutil.fail"
out=$(hp hp_run <<< $'y\nRESET\ny\n\n')
check "retry: offered after exit 69" eval 'grep -q "exit code 69" <<< "$out"'
check "retry: with sudo" called "^sudo -n diskutil resetUserPermissions / $(id -u)\$"
check "retry: rc 0" eq "$(last_rc K_it_homeperm)" 0
check "retry: Desktop 700" eq "$(mode Desktop)" 700

: > "$CALLS"; touch "$CASE_OUT/diskutil.fail"
out=$(hp hp_run <<< $'y\nRESET\nn\n\n')
check "no retry: the failure is recorded" eq "$(last_rc K_it_homeperm)" 69
check "no retry: no sudo" eval '! called "^sudo -n diskutil"'
out=$(hp hp_run <<< $'y\nRESET\n\n')
check "nothing to change: says so" eval 'grep -q "Nothing changed at this level" <<< "$out"'
# The snapshot cannot be written: the reset does not run (root can write it).
if (( EUID != 0 )); then
    trap 'chmod 700 "$MACOPT_STATE_DIR" 2>/dev/null' EXIT
    chmod 500 "$MACOPT_STATE_DIR"; : > "$CALLS"
    out=$(hp hp_run <<< $'y\nRESET\n\n')
    chmod 700 "$MACOPT_STATE_DIR"
    check "no snapshot: diskutil not run" eval '! called "diskutil"'
fi

# ---- TRIM: one controller, a SATA SSD without TRIM, a hard drive.
cat > "$CASE_OUT/sata.xml" <<'EOX'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<array>
<dict>
	<key>_items</key>
	<array>
		<dict>
			<key>_name</key>
			<string>Intel 7 Series Chipset</string>
			<key>_items</key>
			<array>
				<dict>
					<key>_name</key>
					<string>Samsung SSD 860 EVO 500GB</string>
					<key>device_model</key>
					<string>Samsung SSD 860 EVO 500GB</string>
					<key>spsata_medium_type</key>
					<string>Solid State</string>
					<key>spsata_trim_support</key>
					<string>No</string>
				</dict>
				<dict>
					<key>_name</key>
					<string>ST1000LM024 HN-M101MBB</string>
					<key>spsata_medium_type</key>
					<string>Rotational</string>
					<key>spsata_trim_support</key>
					<string>No</string>
				</dict>
			</array>
		</dict>
	</array>
</dict>
</array>
</plist>
EOX
fake system_profiler '[[ "$*" == "-xml SPSerialATADataType" ]] && cat "$CASE_OUT/sata.xml"'
# trimforce asks twice; anything but y, the end of its input too, is a no, and
# it exits 0 then as well. After two yes it sets an NVRAM variable.
fake trimforce '
for q in "Are you sure you wish to proceed" "Is this OK"; do
    printf "%s (y/N)? " "$q"; read -r a
    [[ "$a" == [yY]* ]] || { echo "Canceling operation."; exit 0; }
done
nvram EnableTRIM=%01'
trim() { app "PLAT_ARCH=intel; CUR_G=7; CUR_ITEM=K_it_trim; $1"; }
check "TRIM: the drives as read" eq "$(trim 'tr_read; printf "%s\n" "${TR_DRIVES[@]}"' < /dev/null)" \
    $'Samsung SSD 860 EVO 500GB|Solid State|No\nST1000LM024 HN-M101MBB|Rotational|No'
out=$(trim screen_trim <<< $'0\n')
check "TRIM: the SSD needs it" eval 'grep -q "Samsung SSD 860.* SSD · TRIM Off$" <<< "$out"'
check "TRIM: the hard drive does not" eval 'grep -q "ST1000LM024.* HDD$" <<< "$out"'
check "TRIM: option 1 offered" eval 'grep -q "\[1\]  Turn on TRIM" <<< "$out"'
: > "$CALLS"
out=$(trim screen_trim <<< $'1\ny\nn\n\n0\n')
check "TRIM: no to the second question: not run" eval '! called "^trimforce"'
# No to trimforce's second question, then Ctrl-D at its first one.
out=$(trim screen_trim <<< $'1\ny\ny\ny\nn\n\n1\ny\ny')
check "TRIM: no or Ctrl-D to trimforce: it ran twice" eq "$(grep -c '^trimforce enable' "$CALLS")" 2
check "TRIM: no or Ctrl-D to trimforce: cancelled" eq "$(grep -c "Cancelled" <<< "$out")" 2
check "TRIM: no or Ctrl-D to trimforce: no result kept" eq "$(last_rc K_it_trim)" ""
out=$(trim screen_trim <<< $'1\ny\ny\ny\ny\n\n0\n')
check "TRIM: both answered: trimforce enable with sudo" called "^sudo -n trimforce enable\$"
check "TRIM: rc 0" eq "$(last_rc K_it_trim)" 0

# ---- periodic: each log must be newer than before the run.
PD="$CASE_OUT/root/log"
mkdir -p "$PD"
for p in daily weekly monthly; do : > "$PD/$p.out"; touch -t 202001010000 "$PD/$p.out"; done
fake periodic 'for p in "$@"; do touch "$CASE_OUT/root/log/$p.out"; done'
pd() { app "PLAT_OS=1400; CUR_G=7; CUR_ITEM=K_it_periodic; $1"; }
out=$(pd screen_periodic <<< $'1\ny\n\n0\n')
check "periodic: with sudo, all three" called "^sudo -n periodic daily weekly monthly\$"
check "periodic: rc 0" eq "$(last_rc K_it_periodic)" 0
for p in daily weekly monthly; do touch -t 202001010000 "$PD/$p.out"; done
fake periodic 'touch "$CASE_OUT/root/log/daily.out"'
out=$(pd screen_periodic <<< $'1\ny\n\n0\n')
check "periodic: a log not written: rc not 0" eval '[[ "$(last_rc K_it_periodic)" != 0 ]]'
# The card cuts the long path: the whole line is in the step's log.
check "periodic: names the log" grep -q "/weekly.out was not written" "$TMPDIR/task.log"

# ---- Laggy Electron apps: one app whose Electron still has the old code.
EF="$CASE_OUT/home/Applications/Example.app/Contents/Frameworks/Electron Framework.framework"
mkdir -p "$EF/Resources"; printf 'x _cornerMask x' > "$EF/Electron Framework"
/usr/libexec/PlistBuddy -c 'Add :CFBundleVersion string 37.2.0' "$EF/Resources/Info.plist" > /dev/null
out=$(app 'el_scan "$HOME/Applications"; PLAT_OS=2601; el_draw; echo "== 26.2"; PLAT_OS=2602; el_draw' < /dev/null)
check "Electron: the app is listed on 26.1 and 26.2" eq "$(grep -c "Example .*Electron 37.2.0" <<< "$out")" 2
names_262() { tr '\n' ' ' | tr -s ' ' | grep -c 'macOS 26\.2'; }
check "Electron: the fix reported for 26.2 is told from 26.2 on" \
    eq "$(names_262 <<< "${out%%== 26.2*}") $(names_262 <<< "${out#*== 26.2}")" "0 1"

# ---- Crashes and kernel panics: a panic's line is its reason, quoted or not,
# from the text report (Intel) and from the JSON one, where quotes and slashes
# are escaped and \n ends the line. One has a control character and a byte that
# is not UTF-8. This Mac's own reports are left out.
CR="$CASE_OUT/home/Library/Logs/DiagnosticReports"; mkdir -p "$CR"
printf '*** Panic Report ***\n%s\nBacktrace (CPU 0), Frame : Return Address\n' \
    'panic(cpu 0 caller 0xffffff8012345678): "zalloc: zone map exhausted"@/xnu/osfmk/kern/zalloc.c:3627' \
    > "$CR/Kernel_2026-01-02-030405_Mac.panic"
printf '*** Panic Report ***\npanic(cpu 3 caller 0xffffff8012345678): Kernel trap\001\377 at 0xffffff80, type 14=page fault\n' \
    > "$CR/Kernel_2026-01-03-030405_Mac.panic"
cat > "$CR/panic-full-2026-01-04-030405.0002.ips" <<'EOR'
{"bug_type":"210","timestamp":"2026-01-04 03:04:05.00 +0000","os_version":"macOS 26.4 (25E123)"}
{"build":"macOS 26.4 (25E123)","panicString":"panic(cpu 2 caller 0xfffffe0012345678): \"ExampleDriver: no answer from \/dev\/example\" @Driver.cpp:12\nDebugger message: panic\nMemory ID: 0x1\n","product":"Mac0,0"}
EOR
out=$(app 'S=/Library/Logs/DiagnosticReports; find() { command find "${@/#$S//dev/null}"; }
    cr_read; cr_draw' < /dev/null)
check "panics: each line shows the reason" \
    eq "$(LC_ALL=C sed -n 's/^    [0-9/]* [0-9:]*  //p' <<< "$out" | LC_ALL=C sort)" \
    '"ExampleDriver: no answer from /dev/example" @Driver.cpp:12
"zalloc: zone map exhausted"@/xnu/osfmk/kern/zalloc.c:3627
'$'Kernel trap\377 at 0xffffff80, type 14=page fault'

# One JSON line of 50 KB with no \n after the reason: no more of it is taken
# than a screen can show (drawing it all took seconds).
{ printf '{"bug_type":"210"}\n{"panicString":"panic(cpu 0 caller 0x1): ExampleKext'; awk 'BEGIN { for (i = 0; i < 25000; i++) printf " x" }'; printf '"}\n'; } \
    > "$CR/panic-full-2026-01-05-030405.0002.ips"
out=$(app 'cr_read; for l in "${CR_PANIC[@]}"; do [[ "$l" == *ExampleKext* ]] && echo "${#l}"; done' < /dev/null)
check "panics: a reason with no end is cut" eval '[[ "$out" =~ ^[0-9]+$ ]] && (( out < 400 )) || { echo "$out"; false; }'

# ---- Restart a stuck service › Finder: it asks first, because a copy, a move
# or an Empty Trash running in Finder ends with it. "Finder" is a number in a
# file: pgrep prints it, pkill puts another one there, as launchd would. It is
# relaunched while each question waits (112, 113): the last one is stopped.
QUICK='sleep() { command sleep 0.02; }; '   # no real waits in the code run
echo 111 > "$CASE_OUT/finder"
: > "$CALLS"
out=$(app "$QUICK"'pgrep() { cat "$CASE_OUT/finder"; }
    pkill() { echo "pkill $*" >> "$CALLS"; echo 222 > "$CASE_OUT/finder"; }
    rs_alive() { [[ "$(cat "$CASE_OUT/finder")" == "$1" ]]; }
    finding() { echo "$(( $(pgrep) + 1 ))" > "$CASE_OUT/finder"; }
    CUR_G=7; CUR_ITEM=K_it_restart; screen_restart' <<< $'2\n\n\n2\ny\n\n0\n')
check "Finder: not a y: cancelled" eq "$(grep -c "Cancelled" <<< "$out")" 1
check "Finder: only the y stops it" eq "$(grep -c "^pkill -U $(id -u) -x Finder\$" "$CALLS")" 1
check "Finder: y: it is back" eval 'grep -q "PID 113, now 222" <<< "$out"'
check "Finder: y: rc 0" eq "$(last_rc K_it_restart)" 0

# ---- Open file limit. With 8 GB of RAM macOS's own values are the ones the
# fake launchctl and sysctl start with. Here a write as root is a plain one,
# and a note is one long line (wrapping them is what a screen's time goes to).
mkdir -p "$CASE_OUT/root/LaunchDaemons"
mf() { app "$QUICK"'sysctl() { [[ "$*" == "-n hw.memsize" ]] && { echo 8589934592; return; }; command sysctl "$@"; }
    chg_root_dir() { :; }; root_put() { printf "%s\n" "$2" > "$1"; }; note() { printf "%s\n" "$1"; }
    CUR_G=7; CUR_ITEM=K_it_maxfiles; '"$1"; }
part() { awk -v n="$1" '/== / { i++ } i == n' <<< "$out"; }   # from the n-th "== " on
own() { part "$1" | grep -c "macOS's own values"; }
out=$(mf 'screen_maxfiles
    echo "== set by hand"; echo "65536 200000" > "$CASE_OUT/maxfiles"; screen_maxfiles; rm "${CASE_OUT:?}/maxfiles"
    echo "== a file that cannot be read"; f="$MF_DAEMONS/com.example.limits.plist"
    echo maxfiles > "$f"; chmod 000 "$f"; screen_maxfiles
    rm -f "${CASE_OUT:?}/root/LaunchDaemons/com.example.limits.plist"
    echo > "$MF_SYSCTL"; chmod 000 "$MF_SYSCTL" "$MF_DAEMONS"; mf_scan; echo "unread: $MF_UNREAD"
    chmod 755 "$MF_DAEMONS"; rm -f "${CASE_OUT:?}/root/sysctl.conf"
    echo "== raised and undone"; mf_apply; mf_undo; screen_maxfiles' <<< $'0\n0\n0\ny\n\n\n0\n')
check "file limit: untouched: macOS's own values" eq "$(own 0)" 1
check "file limit: set by hand: not macOS's own" eq "$(own 1)" 0
check "file limit: a file that cannot be read is named" eval 'part 2 | grep -q "com.example.limits.plist .*could not be read"'
check "file limit: the folder and sysctl.conf count too" eval 'part 2 | grep -q "unread: LaunchDaemons, sysctl.conf\$"'
check "file limit: with an unread file: not macOS's own" eq "$(own 2)" 0
check "file limit: undone: not macOS's own" eq "$(own 3)" 0
check "file limit: undone: the card and the screen say until a restart" eq "$(part 3 | grep -c "The files are back")" 2

# What macopt kept for undo is there, its startup file is not (a raise that
# stopped halfway, or deleted by hand): it does not say that it cannot tell.
# And its own file, when that cannot be read, is not called somebody else's.
out=$(mf 'saved_set mf.rt.hard 4096; saved_set mf.rt.soft 512; mf_forget rt.boot; echo "== "; screen_maxfiles
    echo "== "; echo x > "$MF_DAEMONS/$MF_LABEL.plist"; chmod 000 "$MF_DAEMONS/$MF_LABEL.plist"; screen_maxfiles
    rm -f "${CASE_OUT:?}/root/LaunchDaemons/$MF_LABEL.plist"; mf_forget rt.soft rt.hard' <<< $'0\n0\n')
check "file limit: kept for undo, no startup file: says it was macopt" \
    eval 'part 1 | grep -q "its startup daemon is not there" && ! part 1 | grep -q "cannot tell where they come from"'
check "file limit: macopt's own file unread: named as that, no reason made up" \
    eval 'part 2 | grep -q "macopt.maxfiles.plist .*could not be read" && ! part 2 | grep -q "is not the file macopt writes"'
check "file limit: macopt's own file unread: only undo is offered" \
    eq "$(part 2 | grep -c "^ *1  .*could not be read") $(part 2 | grep -c "^ *\[2\]  Put back")" "1 1"

# A step that fails before anything changed leaves nothing to undo. What an
# earlier run kept stays, and so does the record of a file that is gone, even
# when its removal ended with an error.
rm -f "${CASE_OUT:?}/maxfiles"
out=$(mf 'root_put() { return 1; }; f="$MF_DAEMONS/com.example.limits.plist"
    try() { mf_default; mf_now; mf_scan; mf_target; mf_apply; echo "== "; grep "^mf" "$STATE_SAVED"; }
    mf_forget rt.soft rt.hard rt.boot; try
    mf_plist_simple com.example.limits launchctl 1024 2048 > "$f"
    saved_set mf.rt.hard 4096; saved_set mf.rt.soft 512; saved_set mf.rt.boot "$(mf_boot)"
    (mf_rm() { return 1; }; try)
    mf_rm() { rm -f "${CASE_OUT:?}/root/LaunchDaemons/$1"; return 1; }; try' <<< $'y\n\ny\n\ny\n\n')
check "file limit: nothing changed: nothing to undo" eq "$(part 1 | grep "^mf")" ""
check "file limit: nothing changed: only what an earlier run kept stays" eq "$(part 2 | grep "^mf")" \
    $'mf.rt.hard\t4096\nmf.rt.soft\t512\nmf.rt.boot\t00000000-1111-2222-3333-444444444444'
check "file limit: a file that is gone: its record stays" eq "$(part 3 | grep -c "^mf")" 7
check "file limit: another failure: not put down to SIP" eq "$(grep -c "System Integrity Protection" <<< "$out")" 0

# The file that lowers the limit changes while the question waits: what was
# shown is not what would go, so nothing goes.
rm -f "${CASE_OUT:?}/maxfiles"
out=$(mf 'f="$MF_DAEMONS/com.example.limits.plist"; mf_plist_simple com.example.limits launchctl 1024 2048 > "$f"
    mf_forget rt.soft rt.hard rt.boot f.name f.label f.soft f.hard f.prog
    ui_confirm() { mf_plist_simple com.example.limits launchctl 1025 2048 > "$f"; }
    mf_default; mf_now; mf_scan; mf_target; mf_apply; echo "== "; grep "^mf" "$STATE_SAVED"; grep -c 1025 "$f"' <<< $'\n')
check "file limit: changed before the y: said, and left alone" \
    eval '[[ "$out" == *"com.example.limits.plist changed since the scan"* && "$(part 1 | sed 1d)" == 1 ]]'
rm -f "${CASE_OUT:?}/root/LaunchDaemons/com.example.limits.plist"

# macOS refuses to set the limit (launchctl's own words, too long for the
# card): said in full, and what the daemon does at the next start.
out=$(mf 'sudo() { [[ "$*" == *" limit maxfiles "* ]] || { command sudo "$@"; return; }
        echo "Could not set resource limits: 150: Operation not permitted while System Integrity Protection is engaged"
        return 150; }
    mf_default; mf_now; mf_scan; mf_target; mf_apply' <<< $'y\n\n')
check "file limit: refused by macOS: why, and what the daemon does" \
    eval 'grep -q "because System Integrity Protection (SIP) is on.*tries again at every start" <<< "$out"'
check "file limit: refused by macOS: recorded as failed" eq "$(last_rc K_it_maxfiles)" 150
