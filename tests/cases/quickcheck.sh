# kind: read
# Overview › Quick check, Used Mac check and Time Machine, on fake tmutil,
# defaults, plutil and df (tests/fake.sh): a backup disk without one finished
# backup gets advice on both screens, never "Nothing needs attention", but not
# while a backup runs. Settings that were read are not called unreadable when
# the second read is refused; an answer without any is not called "no backup".
# 10-14 % free disk space is told in words, not by a colour alone; the battery
# row says that it is the maximum capacity; used and free percent add up to
# 100 wherever they are shown, while Quick check judges the exact share. Used
# Mac check: media errors of the SSD are readable at 50 columns.

. tests/fake.sh

# Colours as markers, so a row's colour can be read: <g>reen <y>ellow <r>ed <m>uted.
COL='C_GREEN="<g>"; C_YELLOW="<y>"; C_RED="<r>"; C_MUTED="<m>"; C_RESET=""'
has() { grep -qF -- "$2" <<< "$1"; }

# One folder per state: dest and status as tmutil prints them, xml the
# settings as `defaults export` gives them. plutil gives the same, or is
# refused (a terminal without Full Disk Access) when there is a file "refused".
fake tmutil '
d="$CASE_OUT/tm/$TMS"
case "$1" in
    destinationinfo) cat "$d/dest" ;;
    status) cat "$d/status" ;;
    listlocalsnapshots) echo "Snapshots for disk /:" ;;
    *) exit 1 ;;
esac'
fake defaults '[[ "$1" == export ]] && cat "$CASE_OUT/tm/$TMS/xml"'
fake plutil '
[[ -f "$CASE_OUT/tm/$TMS/refused" ]] && { echo "Operation not permitted" >&2; exit 1; }
cat "$CASE_OUT/tm/$TMS/xml"'

# state <name> <the disk's SnapshotDates> [refused] [part done of a running backup]
state() {
    local d="$CASE_OUT/tm/$1" run=0
    mkdir -p "$d"
    [[ -n "${3:-}" ]] && : > "$d/refused"
    [[ -n "${4:-}" ]] && run=1
    printf '%s\n' '====================================================' 'Name          : Backup One' \
        'Kind          : Local' 'ID            : 00000000-0000-0000-0000-000000000001' > "$d/dest"
    printf 'Backup session status:\n{\n    Percent = "%s";\n    Running = %s;\n}\n' "${4:--1}" "$run" > "$d/status"
    cat > "$d/xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>AutoBackup</key>
	<true/>
	<key>Destinations</key>
	<array>
		<dict>
			<key>DestinationID</key>
			<string>00000000-0000-0000-0000-000000000001</string>
$2
		</dict>
	</array>
	<key>LastConfigurationTraceDate</key>
	<date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
</dict>
</plist>
XML
}
state new ""
state noaccess "" refused
state running "" refused 0.25
state emptied "			<key>SnapshotDates</key>
			<array/>
			<key>TraceDate</key>
			<date>2026-01-01T00:00:00Z</date>"
state fresh "			<key>SnapshotDates</key>
			<array>
				<date>$(date -u -v-1H +%Y-%m-%dT%H:%M:%SZ)</date>
			</array>"
state hidden "" refused
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict/>\n</plist>\n' > "$CASE_OUT/tm/hidden/xml"

# Every other source of Quick check as on a healthy Mac.
OK='DISK_FREE=500000000000; DISK_TOTAL=1000000000000; DISK_SMART=Verified; DISK_FS=APFS; MEM_PRESSURE=1; PLAT_BATT=0; THERM_OK=1
    therm_rows() { :; }; sys_uptime() { echo 1 0 0; }; ui_uptime() { echo 1d; }; sec_rows() { :; }; CUR_G=0'
: > "$CASE_OUT/root/tm.plist"
all=$(app "$COL; $OK; note() { :; }; TM_PLIST='$CASE_OUT/root/tm.plist'
    for TMS in new noaccess running emptied fresh hidden; do
        export TMS; tm_read
        echo \"== \$TMS\"; tm_draw
        [[ \$TMS != new ]] || { echo '== quick'; qc_draw; }
    done; echo '== end'" < /dev/null)
# part <name> — what $all holds under "== <name>"
part() { sed -n "/^== $1\$/,/^== /p" <<< "$all"; }
NEVER="no finished backup is recorded"
for s in new quick noaccess emptied; do
    out=$(part $s)
    check "$s: no finished backup is yellow" eval 'grep -qE "Last backup +<y>. Not found" <<< "$out"'
    check "$s: and says what to do" eval 'tr "\n" " " <<< "$out" | tr -s " " | grep -qF "$NEVER" && ! has "$out" "Nothing needs attention"'
done
out=$(part noaccess)
check "noaccess: what was read stays, with no false reason" eval 'grep -qE "Automatic +On" <<< "$out" && ! has "$out" "Needs Full Disk Access"'
out=$(part running)
check "first backup running: said, no advice" eval 'has "$out" "Backing up · 25%" && grep -qE "Last backup +<m>. Not found" <<< "$out" && has "$out" "Nothing needs attention"'
check "first backup running: no false reason either" eval '! has "$out" "Needs Full Disk Access"'
out=$(part fresh)
check "a backup an hour ago: green, nothing to do" eval 'grep -qE "Last backup +<g>. " <<< "$out" && has "$out" "Nothing needs attention"'
out=$(part hidden)
check "no settings came: needs Full Disk Access" eval 'grep -qE "Last backup +<y>. Needs Full Disk Access" <<< "$out" && ! has "$out" "$NEVER"'

# ---- the rest of Quick check, then a disk and memory 41.5 % used, 58.5 %
# free: 42 and 58 on every screen, not 41 or 59
fake df 'printf "Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/disk1s1 1000000 9000 585000 2%% /\n"'
all=$(app "$COL; $OK; tm_last_row() { :; }; spa_purg() { :; }
    echo '== battery'; PLAT_BATT=1; BATT_HEALTH=82; BATT_COND=Normal; BATT_CYCLES=278; DISK_FREE=120000000000; qc_draw
    echo '== 96'; BATT_HEALTH=79; DISK_FREE=96000000000; qc_draw
    echo '== 150'; PLAT_BATT=0; DISK_FREE=150000000000; qc_draw
    mem_read() { MEM_USED=415; MEM_TOTAL=1000; SWAP_TOTAL=''; }
    echo '== header'; echo \"\$(sys_disk_pct)% \$(sys_mem_pct)%\"; disk_read; mem_read
    echo '== quick'; PLAT_BATT=1; BATT_COND='Service Recommended'; qc_draw; echo '== monitoring'; mon_disk_draw; mon_mem_draw; echo '== disk usage'; spa_disk_rows; echo '== end'" < /dev/null)
check "battery: the row says maximum capacity, worn or not" \
    eval '[[ $(grep -cE "^  <m>Maximum capacity +(<g>. 82% . Normal|<y>. 79% . (Normal|Service Recommended)) . 278 cycles$" <<< "$all") == 3 ]]'
out=$(part battery)
check "12 % free: yellow, and told in words" eval 'grep -qE "Free space +<y>. 120\.0 GB \(12%\)$" <<< "$out" && has "$out" "The disk is getting full (120.0 GB free)" && ! has "$out" "Nothing needs attention"'
out=$(part 96)
check "9.6 % free: shown as 10 %, still red and almost full" eval 'grep -qE "Free space +<r>. 96\.0 GB \(10%\)$" <<< "$out" && has "$out" "almost full (96.0 GB free)"'
out=$(part 150)
check "15 % free: green, nothing to do" eval 'grep -qE "Free space +<g>. 150\.0 GB \(15%\)$" <<< "$out" && has "$out" "Nothing needs attention"'
check "used 41.5 %: 42 in the header, disk and memory" eval 'has "$(part header)" "42% 42%"'
check "used 41.5 %: 42 in Monitoring, Disk and Memory" eval '[[ $(part monitoring | grep -cE "Used .* 42%") == 2 ]]'
check "used 41.5 %: 42 in Cleanup, Disk usage" eval 'part "disk usage" | grep -E "Used " | grep -qF "(42%)"'
check "free 58.5 %: Quick check shows the other 58" eval 'has "$(part quick)" "599.0 MB (58%)"'

# ---- Used Mac check: the row that says why the SSD is red, from its counters
fake osascript 'printf "critical_warning=0\nspare=100\nspare_threshold=99\npercent_used=3\ndata_units_read=1\ndata_units_written=1\npower_cycles=9\npower_on_hours=9\nunsafe_shutdowns=0\nmedia_errors=%s\n" "$ERRORS"'
fake diskutil '[[ "$1" == info ]] && printf "   SMART Status:              Verified\n   Solid State:               Yes\n"'
fake ioreg 'echo "    \"product-name\" = <\"Mac\">"'
all=$(app "$COL; CUR_G=0; PLAT_BATT=0; mdm_has_trace() { return 1; }; smart_helper() { return 1; }; note() { :; }; adv_draw() { :; }
    UM_SETUP=''; SEC_ALOCK=off; SEC_SIP=on; MDM_ENROLLED=no; MDM_DEP=no; MDM_HOSTS=0
    BA_CYC=''; BA_START=''; BA_SER_Y=''; BA_QMAX_CYC=''; um_model_read
    for v in 'en 50 4321' 'vi 50 4321' 'zh 50 4321' 'en 78 0'; do
        echo \"== \$v\"; read -r l COLUMNS ERRORS <<< \"\$v\"; export ERRORS
        theme_width; i18n_load \$l; smart_read; um_draw
    done; echo '== end'" < /dev/null)
check "4321 media errors: a row of their own, whole at 50 columns, in every language" eval '
    [[ $(for l in en vi zh; do part "$l 50 4321"; done | grep -cE "^  <m>(Media errors|Lỗi media|介质错误) +<r>. 4321$") == 3 ]]'
out=$(part "en 50 4321")
check "4321 media errors: said once, beside the wear" eval '[[ $(grep -v "^==" <<< "$out" | grep -c 4321) == 1 ]] && grep -qE "<r>. 3% worn . spare 100%$" <<< "$out"'
out=$(part "en 78 0")
check "no media errors: one green row, as before" eval 'has "$out" "<g>● 3% worn · spare 100% · 0 media errors" && ! has "$out" "Media errors"'

check "nothing but reads" eval '! grep -vE "^(tmutil (destinationinfo|status|listlocalsnapshots /)|defaults export [^ ]+ -|plutil -convert xml1 -o - [^ ]+|df -k [^ ]+|sysctl -n [^ ]+|osascript -l JavaScript [^ ]+/nvme_smart\.js disk0|diskutil (info|list) .+|ioreg -p IODeviceTree .+)$" "$CALLS"'
