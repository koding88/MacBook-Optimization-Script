# kind: write
# Interface › Liquid Glass (macOS 26+): set the experimental DisableSolarium
# flag, read it back, put it back. Before 26 the menu row is greyed.

gl_val() { defaults read -g com.apple.SwiftUI.DisableSolarium 2>/dev/null || printf absent; }

major=$(sw_vers -productVersion | cut -d. -f1)
if (( major < 26 )); then
    check "greyed before macOS 26" drive en 78 <<'EOF'
timeout 30
key 6
key 3
expect Liquid Glass: Needs macOS 26\+
home
key q
EOF
    printf 'skip DisableSolarium: macOS %s, the item needs 26+ (min:2600 in src/menu.sh)\n' "$(sw_vers -productVersion)"
    exit $(( FAILS > 0 ))
fi

before=$(gl_val)
check "starts not set" eq "$before" absent

check "set" drive en 78 <<'EOF'
timeout 30
key 6
key 3
expect DisableSolarium flag: Default
key 2
key y
expect Done
key
home
key q
EOF
check "written" eq "$(gl_val)" 1
check "history: set rc 0" eq "$(last_rc K_it_glass)" 0

check "put back" drive zh 50 <<'EOF'
timeout 30
key 6
key 3
expect DisableSolarium 标志：开
key 2
expect 完成
key
home
key q
EOF
check "back as it was" eq "$(gl_val)" "$before"
check "history: put back rc 0" eq "$(last_rc K_it_glass)" 0
