# kind: write
# Interface › Windows, Mission Control: no row is recommended, so the
# screen has no r line. Set "Rearrange Spaces by recent use" by its number
# (the Dock restarts) and put it back by typing it again (with u when it
# started as wanted: typing a row as wanted sets the macOS default, and a
# second typing would keep a record); on macOS 15 and later set "Tiled
# windows have margins" and put it back with u. Every key of the screen is
# read back after each step: the others never move.

rd() { defaults read "$1" "$2" 2>/dev/null || printf absent; }
same() {
    [[ "$1" == "$2" ]] && return 0
    printf '     got "%s", want "%s"\n' "$1" "$2"
    return 1
}
row() { IFS='|' read -r D K T WANT <<< "${ROWS[$1]}"; }
at_start() { printf '%s' "${START[$1]}"; }
after_pick() { # the picked row: set, or put back to the default when already as wanted
    row "$1"
    if (( $1 != PICK )); then at_start "$1"
    elif [[ "${START[$1]}" == "$WANT" ]]; then printf absent
    else printf '%s' "$WANT"
    fi
}
read_back() { # read_back <what> <expected value fn>
    local i
    for i in "${!ROWS[@]}"; do
        row "$i"
        check "$1: $K" same "$(rd "$D" "$K")" "$($2 "$i")"
    done
}
running() { # running <process> [old pid] — running, under a new pid when given
    local i p=""
    for (( i = 0; i < 30; i++ )); do
        p=$(pgrep -x "$1" | head -1)
        [[ -n "$p" && "$p" != "${2:-}" ]] && return 0
        sleep 0.5
    done
    printf '     %s pid "%s" (before "%s")\n' "$1" "$p" "${2:-}"
    return 1
}

# Screen order (tweak.sh, part windows).
ROWS=(
    "com.apple.WindowManager|EnableTilingByEdgeDrag|bool|0"
    "com.apple.WindowManager|EnableTopTilingByEdgeDrag|bool|0"
    "com.apple.WindowManager|EnableTilingOptionAccelerator|bool|0"
    "com.apple.WindowManager|EnableTiledWindowMargins|bool|0"
    "com.apple.dock|expose-group-apps|bool|1"
    "com.apple.dock|mru-spaces|bool|0"
)
START=()
for i in "${!ROWS[@]}"; do
    row "$i"
    START[i]=$(rd "$D" "$K")
    printf '     start %s %s = %s\n' "$D" "$K" "${START[i]}"
done
os=$(sw_vers -productVersion | awk -F. '{ printf "%d%02d", $1, $2 }')

PICK=5   # row 6: Rearrange Spaces by recent use
dock=$(pgrep -x Dock | head -1)
check "row 6: set" drive en 78 <<'EOF'
timeout 30
key 6
key 5
key 6
expect Done
key
home
key q
EOF
read_back "row 6 set" after_pick
check "history: row rc 0" eq "$(last_rc K_it_windows)" 0
check "Dock restarted" running Dock "$dock"

again=6
[[ "${START[5]}" == 0 ]] && again=u
dock=$(pgrep -x Dock | head -1)
check "row 6: put back ($again)" drive vi 50 <<EOF
timeout 30
key 6
key 5
key $again
expect Hoàn tất
key
home
key q
EOF
read_back "row 6 put back" at_start
check "history: put back rc 0" eq "$(last_rc K_it_windows)" 0
check "Dock restarted" running Dock "$dock"

if (( os < 1500 )); then
    printf '     macOS %s: no window tiling, rows 1 to 4 are greyed\n' "$os"
else
    PICK=3   # row 4: Tiled windows have margins
    check "row 4: set" drive zh 50 <<'EOF'
timeout 30
key 6
key 5
key 4
expect 完成
key
home
key q
EOF
    read_back "row 4 set" after_pick
    check "history: row 4 rc 0" eq "$(last_rc K_it_windows)" 0

    check "u: put back" drive en 50 <<'EOF'
timeout 30
key 6
key 5
key u
expect Done
key
home
key q
EOF
    read_back "u put back" at_start
    check "history: u rc 0" eq "$(last_rc K_it_windows)" 0
fi
check "nothing kept" eval '! grep -q "^tw\." "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null'
