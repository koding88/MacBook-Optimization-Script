# kind: write
# Security › Firewall: the Public Wi-Fi preset (on + stealth), one switch
# (allow signed apps off, which asks first), then undo. Read back with
# socketfilterfw itself.

FW=/usr/libexec/ApplicationFirewall/socketfilterfw

fw_all() { # every switch as socketfilterfw prints it
    local o
    for o in --getglobalstate --getstealthmode --getblockall --getallowsigned; do
        "$FW" "$o" 2>&1
    done
}
fw_global() { "$FW" --getglobalstate 2>&1 | grep -q 'State = 1'; }
fw_stealth() { "$FW" --getstealthmode 2>&1 | grep -qiE 'enabled|is on'; }
fw_signedapp_off() { "$FW" --getallowsigned 2>&1 | grep -i downloaded | grep -qi disabled; }

before=$(fw_all)
printf '     start:\n%s\n' "$before" | sed 's/^/     /'

check "public preset" drive en 78 <<'EOF'
key 4
key 2
key 2
expect Done
key
home
key q
EOF
check "firewall on" fw_global
check "stealth on" fw_stealth
check "history: preset rc 0" eq "$(last_rc K_it_fw)" 0

check "signed apps off" drive zh 50 <<'EOF'
key 4
key 2
key 9
key y
expect 完成
key
home
key q
EOF
check "downloaded signed software off" fw_signedapp_off
check "history: switch rc 0" eq "$(last_rc K_it_fw)" 0

check "undo" drive vi 50 <<'EOF'
key 4
key 2
key 10
expect Hoàn tất
key
home
key q
EOF
check "back as it was" eq "$(fw_all)" "$before"
check "history: undo rc 0" eq "$(last_rc K_it_fw)" 0
