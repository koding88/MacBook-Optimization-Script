# kind: write
# Cleanup › Spotlight: turn indexing off for the startup disk, read it back
# with mdutil, turn it back on, then rebuild the index.

DATA=/System/Volumes/Data

# md <path> — on, off or what mdutil said, for one volume
md() {
    local out
    out=$(mdutil -s "$1" 2>&1)
    case "$out" in
        *"Indexing enabled"*) printf on ;;
        *disabled*)           printf off ;;
        *)                    printf '%s' "$out" | tr '\n' ' ' ;;
    esac
}

# md_all <want> — / and the Data volume (when there is one) read <want>,
# within a few seconds (the status can lag a write)
md_all() {
    local i got
    for (( i = 0; i < 10; i++ )); do
        got="$(md /)"
        [[ -d "$DATA" ]] && got+=" $(md "$DATA")"
        [[ "$got" == "$1" || "$got" == "$1 $1" ]] && return 0
        sleep 1
    done
    printf '     mdutil: %s\n' "$got"
    return 1
}

printf '     before: / %s, Data %s\n' "$(md /)" "$( [[ -d "$DATA" ]] && md "$DATA")"
if ! md_all on; then
    printf 'skip Spotlight indexing is not on for the startup disk here\n'
    exit 0
fi

check "turn off" drive en 78 <<'EOF'
key 5
key 9
expect Startup disk
key 2
expect With indexing off
key y
expect Done
key
expect Indexing is off for the startup disk
home
key q
EOF
check "off (mdutil)" md_all off
check "history: off rc 0" eq "$(last_rc K_it_spot)" 0

check "turn on" drive vi 50 <<'EOF'
key 5
key 9
key 1
expect Hoàn tất
key
home
key q
EOF
check "on again (mdutil)" md_all on
check "history: on rc 0" eq "$(last_rc K_it_spot)" 0

check "rebuild" drive zh 50 <<'EOF'
key 5
key 9
key 3
expect 重建会清除索引
key y
expect 完成
key
home
key q
EOF
check "still on after the rebuild (mdutil)" md_all on
check "history: rebuild rc 0" eq "$(last_rc K_it_spot)" 0
