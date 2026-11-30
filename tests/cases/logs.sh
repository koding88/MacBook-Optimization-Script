# kind: write
# Cleanup › Old logs: seed old and new log files, delete through the TUI, and
# check that only old files with a log or crash-report name went. The user
# areas run in a fake home folder, so the runner's own logs are not counted;
# the system area (sudo find in /var/log and /Library/Logs/DiagnosticReports)
# is the real one, with seeded files.

F="$HOME/macopttest-home"
UL="$F/Library/Logs"
DR="$UL/DiagnosticReports"
SL=/private/var/log
SD=/Library/Logs/DiagnosticReports
OLD=$(date -v-30d +%Y%m%d%H%M)

# seed <file> <old|new> [sudo]
seed() {
    local s=""
    [[ "${3:-}" == sudo ]] && s="sudo -n"
    $s mkdir -p "${1%/*}" && $s dd if=/dev/zero of="$1" bs=1024 count=64 2>/dev/null || return 1
    [[ "$2" == old ]] && $s touch -t "$OLD" "$1"
    return 0
}

if [[ -e "$F" ]]; then
    printf 'skip %s already exists on this runner\n' "$F"
    exit 0
fi

# user area: 2 to go
seed "$UL/macopttest-old.log" old
seed "$UL/MacoptTest/old.log.gz" old
seed "$UL/MacoptTest/new.log" new
seed "$UL/macopttest-old.txt" old
# crash reports: 1 to go
seed "$DR/MacoptTest-2026-01-01-000000.ips" old
seed "$DR/panic-full-macopttest.ips" old
seed "$DR/MacoptTest-new.crash" new
seed "$DR/macopttest-old.log" old
# system area
seed "$SL/macopttest-old.log" old sudo
seed "$SL/macopttest-new.log" new sudo
seed "$SD/MacoptTest-old.ips" old sudo
seed "$SD/panic-macopttest.ips" old sudo

# 1. User logs and crash reports, in English.
HOME="$F" check "user areas" drive en 78 <<'EOF'
key 5
key 4
expect User logs +2 files
expect Crash reports +1 files
key 1 2
expect Will be deleted for good
expect Type y
key y
expect Done
key
expect User logs +nothing older than 7 days
expect Crash reports +nothing older than 7 days
home
key q
EOF
check "user: old .log gone" test ! -e "$UL/macopttest-old.log"
check "user: old .gz gone" test ! -e "$UL/MacoptTest/old.log.gz"
check "user: new .log kept" test -f "$UL/MacoptTest/new.log"
check "user: old .txt kept" test -f "$UL/macopttest-old.txt"
check "user: folders kept" test -d "$UL/MacoptTest"
check "crash: old .ips gone" test ! -e "$DR/MacoptTest-2026-01-01-000000.ips"
check "crash: old panic kept" test -f "$DR/panic-full-macopttest.ips"
check "crash: new .crash kept" test -f "$DR/MacoptTest-new.crash"
check "crash: old .log in DiagnosticReports kept" test -f "$DR/macopttest-old.log"
check "history: user areas rc 0" eq "$(last_rc K_it_logs)" 0

# 2. System logs, in Vietnamese at 50 columns.
HOME="$F" check "system area" drive vi 50 <<'EOF'
key 5
key 4
key 3
expect Log hệ thống
key y
expect Hoàn tất
key
home
key q
EOF
check "system: old .log gone" test ! -e "$SL/macopttest-old.log"
check "system: new .log kept" test -f "$SL/macopttest-new.log"
check "system: old .ips gone" test ! -e "$SD/MacoptTest-old.ips"
check "system: old panic kept" test -f "$SD/panic-macopttest.ips"
check "history: system area rc 0" eq "$(last_rc K_it_logs)" 0

sudo -n rm -f "$SL/macopttest-old.log" "$SL/macopttest-new.log" "$SD/MacoptTest-old.ips" "$SD/panic-macopttest.ips"
rm -rf "$F"
