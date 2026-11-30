# kind: write
# Security › Privacy reset: Terminal's Camera choice (tccutil reset Camera
# com.apple.Terminal). Nothing to undo; the reset must work and the screens
# must come back. Terminal is not what runs the job, so nothing depends on it.

check "list the apps" drive en 78 <<'EOF'
key 4
key 6
home
key q
EOF
# The number macopt gives Terminal in its list (it sorts by name).
n=$(sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$CASE_OUT/drive1.en.78.log" | tr '\r' '\n' \
    | sed -n 's/^ *\([0-9][0-9]*\)  Terminal  com\.apple\.Terminal *$/\1/p' | head -1)
check "Terminal is in the list" test -n "$n"

TCC_DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
tcc_rows() {
    sqlite3 "$TCC_DB" "select count(*) from access where service='kTCCServiceCamera' and client='com.apple.Terminal'" 2>/dev/null
}
printf '     Camera rows for Terminal before: %s\n' "$(tcc_rows || printf 'unreadable')"

if [[ -n "$n" ]]; then
    check "reset Camera for Terminal" drive vi 50 <<EOF
key 4
key 6
key $n
key 4
key y
expect Hoàn tất
key
home
key q
EOF
    check "history: reset rc 0" eq "$(last_rc K_it_tcc)" 0
    rows=$(tcc_rows) || rows=""
    if [[ "$rows" =~ ^[0-9]+$ ]]; then
        check "no Camera row for Terminal left" eq "$rows" 0
    else
        printf '     TCC.db not readable here; rc and history only\n'
    fi
fi
