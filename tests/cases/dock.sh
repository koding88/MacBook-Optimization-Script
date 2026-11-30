# kind: write
# Interface › Dock: apply recommended, read every key back, put back; then
# set one row and put it back by typing its number again. Each change
# restarts the Dock. A show and hide time already faster than macopt's is
# left alone.

rd() { defaults read "$1" "$2" 2>/dev/null || printf absent; }
# same <got> <want> — equal; numbers compare as numbers
same() {
    [[ "$1" == "$2" ]] && return 0
    [[ "$1" =~ ^[0-9.]+$ && "$2" =~ ^[0-9.]+$ ]] \
        && awk -v a="$1" -v b="$2" 'BEGIN { exit !(a - b < 1e-9 && b - a < 1e-9) }' && return 0
    printf '     got "%s", want "%s"\n' "$1" "$2"
    return 1
}
# good <type> <wanted> <value> — as good as wanted; a duration at or under it is
good() {
    [[ "$3" == "$2" ]] && return 0
    [[ "$1" == float && "$3" =~ ^[0-9.]+$ ]] && awk -v a="$3" -v b="$2" 'BEGIN { exit !(a - b < 1e-9) }'
}
row() { IFS='|' read -r D K T WANT REC <<< "${ROWS[$1]}"; }
at_start() { printf '%s' "${START[$1]}"; }
after_rec() { # what "recommended" leaves: never a slower duration
    row "$1"
    if [[ "$REC" == 1 ]] && ! good "$T" "$WANT" "${START[$1]}"; then printf '%s' "$WANT"; else at_start "$1"; fi
}
after_pick() { # the picked row: set, or put back to the default when already ✓
    row "$1"
    if (( $1 != PICK )); then at_start "$1"
    elif good "$T" "$WANT" "${START[$1]}"; then printf absent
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

# Screen order (tweak.sh, part dock). rec 1: recommended.
ROWS=(
    "com.apple.dock|autohide|bool|1|0"
    "com.apple.dock|autohide-delay|float|0|1"
    "com.apple.dock|autohide-time-modifier|float|0.15|1"
    "com.apple.dock|mineffect|string|scale|1"
    "com.apple.dock|launchanim|bool|0|1"
    "com.apple.dock|show-recents|bool|0|0"
)
# A show and hide time faster than macopt's 0.15: "recommended" must leave
# it alone (never slower), so it is the start value from here on.
orig_mod=$(rd com.apple.dock autohide-time-modifier)
defaults write com.apple.dock autohide-time-modifier -float 0.1
START=()
for i in "${!ROWS[@]}"; do
    row "$i"
    START[i]=$(rd "$D" "$K")
    printf '     start %s %s = %s\n' "$D" "$K" "${START[i]}"
done
need=0
for i in "${!ROWS[@]}"; do
    row "$i"
    [[ "$REC" == 1 ]] && ! good "$T" "$WANT" "${START[i]}" && need=$(( need + 1 ))
done
check "some recommended row to change" eq "$(( need > 0 ))" 1

dock=$(pgrep -x Dock | head -1)
check "apply recommended" drive en 78 <<'EOF'
timeout 30
key 6
key 2
key r
expect Done
key
home
key q
EOF
read_back "recommended" after_rec
check "history: apply rc 0" eq "$(last_rc K_it_dock)" 0
check "Dock restarted" running Dock "$dock"
check "faster show and hide time kept" same "$(rd com.apple.dock autohide-time-modifier)" 0.1

dock=$(pgrep -x Dock | head -1)
check "put back" drive zh 50 <<'EOF'
timeout 30
key 6
key 2
key u
expect 完成
key
home
key q
EOF
read_back "put back" at_start
check "history: put back rc 0" eq "$(last_rc K_it_dock)" 0
check "Dock restarted" running Dock "$dock"

PICK=5   # row 6: Recent apps in the Dock
dock=$(pgrep -x Dock | head -1)
check "row 6: set" drive vi 50 <<'EOF'
timeout 30
key 6
key 2
key 6
expect Hoàn tất
key
home
key q
EOF
read_back "row 6 set" after_pick
check "history: row rc 0" eq "$(last_rc K_it_dock)" 0
check "Dock restarted" running Dock "$dock"

dock=$(pgrep -x Dock | head -1)
check "row 6: put back by typing the ✓ row" drive en 78 <<'EOF'
timeout 30
key 6
key 2
key 6
expect Done
key
home
key q
EOF
read_back "row 6 put back" at_start
check "history: row put back rc 0" eq "$(last_rc K_it_dock)" 0
check "Dock restarted" running Dock "$dock"

if [[ "$orig_mod" == absent ]]; then
    defaults delete com.apple.dock autohide-time-modifier
else
    defaults write com.apple.dock autohide-time-modifier -float "$orig_mod"
fi
check "show and hide time as before the case" same "$(rd com.apple.dock autohide-time-modifier)" "$orig_mod"
