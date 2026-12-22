# kind: read
# Overview › Quick check and Time Machine, on fake tmutil, defaults and plutil
# (tests/fake.sh): a backup disk without one finished backup gets advice on
# both screens, never "Nothing needs attention", but not while a backup runs.
# Settings that were read are not called unreadable when the second read is
# refused; an answer without any is not called "no backup".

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
OK='DISK_FREE=500000000000; DISK_TOTAL=1000000000000; DISK_SMART=Verified; MEM_PRESSURE=1; PLAT_BATT=0; THERM_OK=1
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

check "nothing but reads" eval '! grep -vE "^(tmutil (destinationinfo|status|listlocalsnapshots /)|defaults export [^ ]+ -|plutil -convert xml1 -o - [^ ]+)$" "$CALLS"'
