# kind: write
# Interface › Finder, screenshots, keys: apply recommended, read every key
# back, put back (Finder restarts); then set one screenshot row and put it
# back by typing its number again (SystemUIServer restarts). A key repeat
# already faster than macopt's shows as done and is left alone.

rd() { defaults read "$1" "$2" 2>/dev/null || printf absent; }
# same <got> <want> — equal; numbers compare as numbers
same() {
    [[ "$1" == "$2" ]] && return 0
    [[ "$1" =~ ^[0-9.]+$ && "$2" =~ ^[0-9.]+$ ]] \
        && awk -v a="$1" -v b="$2" 'BEGIN { exit !(a - b < 1e-9 && b - a < 1e-9) }' && return 0
    printf '     got "%s", want "%s"\n' "$1" "$2"
    return 1
}
# good <type> <wanted> <value> — as good as wanted; a duration (float or
# int) at or under it counts
good() {
    [[ "$3" == "$2" ]] && return 0
    [[ ( "$1" == float || "$1" == int ) && "$3" =~ ^[0-9.]+$ ]] && awk -v a="$3" -v b="$2" 'BEGIN { exit !(a - b < 1e-9) }'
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

# Screen order (tweak.sh, parts finder shot kb text). rec 1: recommended.
ROWS=(
    "NSGlobalDomain|AppleShowAllExtensions|bool|1|1"
    "com.apple.finder|FXEnableExtensionChangeWarning|bool|0|0"
    "com.apple.finder|ShowPathbar|bool|1|1"
    "com.apple.finder|ShowStatusBar|bool|1|1"
    "com.apple.finder|_FXSortFoldersFirst|bool|1|1"
    "com.apple.finder|FXDefaultSearchScope|string|SCcf|1"
    "com.apple.finder|AppleShowAllFiles|bool|1|0"
    "com.apple.screencapture|disable-shadow|bool|1|0"
    "com.apple.screencapture|show-thumbnail|bool|0|0"
    "com.apple.screencapture|type|string|jpg|0"
    "NSGlobalDomain|KeyRepeat|int|2|0"
    "NSGlobalDomain|InitialKeyRepeat|int|15|0"
    "NSGlobalDomain|ApplePressAndHoldEnabled|bool|0|0"
    "NSGlobalDomain|NSAutomaticQuoteSubstitutionEnabled|bool|0|0"
    "NSGlobalDomain|NSAutomaticDashSubstitutionEnabled|bool|0|0"
    "NSGlobalDomain|NSAutomaticSpellingCorrectionEnabled|bool|0|0"
    "NSGlobalDomain|NSAutomaticCapitalizationEnabled|bool|0|0"
    "NSGlobalDomain|NSAutomaticPeriodSubstitutionEnabled|bool|0|0"
)
# KeyRepeat 1 is faster than macopt's 2: the start value from here on.
orig_kr=$(rd NSGlobalDomain KeyRepeat)
defaults write -g KeyRepeat -int 1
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

finder=$(pgrep -x Finder | head -1)
printf '     Finder pid "%s", SystemUIServer pid "%s"\n' "$finder" "$(pgrep -x SystemUIServer | head -1)"
check "apply recommended" drive en 78 <<'EOF'
timeout 30
key 6
key 4
expect Key repeat \(lower is faster\) +✓ 1
key r
expect Done
key
home
key q
EOF
read_back "recommended" after_rec
check "history: apply rc 0" eq "$(last_rc K_it_finder)" 0
check "Finder restarted" running Finder "$finder"
check "faster key repeat kept" eq "$(rd NSGlobalDomain KeyRepeat)" 1

finder=$(pgrep -x Finder | head -1)
check "put back" drive vi 50 <<'EOF'
timeout 30
key 6
key 4
key u
expect Hoàn tất
key
home
key q
EOF
read_back "put back" at_start
check "history: put back rc 0" eq "$(last_rc K_it_finder)" 0
check "Finder restarted" running Finder "$finder"

PICK=8   # row 9: Thumbnail after a screenshot
ui=$(pgrep -x SystemUIServer | head -1)
check "row 9: set" drive en 50 <<'EOF'
timeout 30
key 6
key 4
key 9
expect Done
key
home
key q
EOF
read_back "row 9 set" after_pick
check "history: row rc 0" eq "$(last_rc K_it_finder)" 0
check "SystemUIServer restarted" running SystemUIServer "$ui"

ui=$(pgrep -x SystemUIServer | head -1)
check "row 9: put back by typing the ✓ row" drive zh 50 <<'EOF'
timeout 30
key 6
key 4
key 9
expect 完成
key
home
key q
EOF
read_back "row 9 put back" at_start
check "history: row put back rc 0" eq "$(last_rc K_it_finder)" 0
check "SystemUIServer restarted" running SystemUIServer "$ui"

# The faster key repeat is a ✓ row with nothing saved: typing it puts back
# the macOS default (the key is deleted, K_tw_how), and keeps 1 for undo.
check "row 11 (✓, nothing saved): typed" drive en 50 <<'EOF'
timeout 30
key 6
key 4
key 11
expect Done
key
home
key q
EOF
check "row 11: macOS default" eq "$(rd NSGlobalDomain KeyRepeat)" absent
check "history: row 11 rc 0" eq "$(last_rc K_it_finder)" 0

check "row 11: put back" drive zh 50 <<'EOF'
timeout 30
key 6
key 4
key u
expect 完成
key
home
key q
EOF
check "row 11: faster value back" eq "$(rd NSGlobalDomain KeyRepeat)" 1
check "history: put back rc 0" eq "$(last_rc K_it_finder)" 0

if [[ "$orig_kr" == absent ]]; then
    defaults delete -g KeyRepeat
else
    defaults write -g KeyRepeat -int "$orig_kr"
fi
check "KeyRepeat as before the case" eq "$(rd NSGlobalDomain KeyRepeat)" "$orig_kr"
