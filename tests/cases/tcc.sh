# kind: write
# Security › Privacy reset: Terminal's Camera choice (tccutil reset Camera
# com.apple.Terminal). A Camera row for Terminal is put into the user's
# TCC.db first, so the reset has something to remove. Nothing to undo.
# Terminal is not what runs the job, so nothing depends on it.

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

# tcc_seed — one allowed Camera row for Terminal. The columns of "access"
# differ between macOS versions, so the row copies an existing row's shape
# and overrides only what identifies it (client_type 0: a bundle ID;
# auth_value 2: allowed). An empty table gets the overrides and, for NOT NULL
# columns without a default, 0.
tcc_seed() {
    local name type notnull dflt cols="" vals="" v n sql
    n=$(sqlite3 "$TCC_DB" 'select count(*) from access' 2>&1) || { printf '     %s\n' "$n"; return 1; }
    while IFS='|' read -r name type notnull dflt; do
        case "$name" in
            service)       v="'kTCCServiceCamera'" ;;
            client)        v="'com.apple.Terminal'" ;;
            client_type)   v=0 ;;
            auth_value)    v=2 ;;
            csreq)         v=NULL ;;
            last_modified) v="cast(strftime('%s','now') as integer)" ;;
            *)
                if (( n > 0 )); then
                    v="\"$name\""
                elif [[ "$notnull" == 1 && -z "$dflt" ]]; then
                    [[ "$type" == *INT* ]] && v=0 || v="''"
                else
                    continue
                fi ;;
        esac
        cols+="${cols:+, }\"$name\""
        vals+="${vals:+, }$v"
    done < <(sqlite3 "$TCC_DB" "select name, upper(type), \"notnull\", coalesce(dflt_value, '') from pragma_table_info('access')")
    [[ -n "$cols" ]] || return 1
    sql="insert or replace into access ($cols) select $vals"
    (( n > 0 )) && sql+=" from access limit 1"
    printf '     %s\n' "$sql"
    sqlite3 "$TCC_DB" "$sql" 2>&1 | sed 's/^/     /'
    [[ "$(tcc_rows)" =~ ^[1-9] ]]
}

seeded=0
if tcc_seed; then
    seeded=1
else
    printf '     skip seeding: no Camera row for Terminal could be put into %s\n' "$TCC_DB"
fi
before=$(tcc_rows) || before=""
printf '     Camera rows for Terminal before: %s\n' "${before:-unreadable}"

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
    printf '     Camera rows for Terminal after: %s\n' "${rows:-unreadable}"
    if (( seeded == 1 )); then
        check "seeded row seen before" test "${before:-0}" -ge 1
        check "no Camera row for Terminal left" eq "$rows" 0
    else
        printf '     skip row check: nothing was seeded; rc and history only\n'
    fi
fi
