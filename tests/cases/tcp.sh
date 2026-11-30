# kind: write
# Network › TCP settings: delayed_ack 0 (for SMB/NAS), read back with sysctl,
# then back to 3 through the TUI.

ack() { sysctl -n net.inet.tcp.delayed_ack 2>/dev/null; }

before=$(ack)
check "starts at the macOS default" eq "$before" 3

check "apply delayed_ack 0" drive en 78 <<'EOF'
key 3
key 6
key 1
expect Type y then Enter
key y
expect Done
key
home
key q
EOF
check "delayed_ack 0" eq "$(ack)" 0
check "history: apply rc 0" eq "$(last_rc K_it_tcp)" 0

check "back to 3" drive zh 50 <<'EOF'
key 3
key 6
key 2
expect 完成
key
home
key q
EOF
check "back as it was" eq "$(ack)" "$before"
check "history: back rc 0" eq "$(last_rc K_it_tcp)" 0
[[ "$(ack)" == "$before" ]] || sudo -n sysctl -w "net.inet.tcp.delayed_ack=$before" > /dev/null
