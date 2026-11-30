# kind: write
# Network › Renew DHCP lease on the port in use: macOS reports a new lease,
# and the network comes back (address, default route, HTTPS to github.com).
# Risky on a runner: losing the network loses the job, so it waits up to a
# minute for the network to come back before the next case.

# dh_ports — the DHCP ports in the screen's order (src/core/netsec.sh dh_read)
dh_ports() {
    networksetup -listallhardwareports 2>/dev/null | sed -n 's/^Device: //p' | while read -r dev; do
        [[ "$dev" =~ ^[a-z]+[0-9]+$ ]] || continue
        [[ -n "$(ipconfig getoption "$dev" server_identifier 2>/dev/null)" ]] && printf '%s\n' "$dev"
    done
}

lease() { ipconfig getsummary "$1" 2>/dev/null | awk -F' : ' '/LeaseStartTime/ { print $2; exit }'; }

online() { # online <dev> — up to 60 s for an address and an answer from github.com
    local i
    for (( i = 0; i < 30; i++ )); do
        [[ -n "$(ipconfig getifaddr "$1" 2>/dev/null)" ]] \
            && curl -sfI -m 5 -o /dev/null https://github.com && return 0
        sleep 2
    done
    return 1
}

dev=$(route -n get default 2>/dev/null | awk '/interface:/ { print $2; exit }')
n=$(dh_ports | grep -nx "$dev" | cut -d: -f1)
if [[ -z "$dev" || -z "$n" ]]; then
    skip "the port in use (${dev:-none}) holds no DHCP lease"
fi
ip=$(ipconfig getifaddr "$dev")
old=$(lease "$dev")
printf '     %s (item %s): %s, lease from %s\n' "$dev" "$n" "$ip" "${old:-?}"

check "renew" drive en 78 <<EOF
key 3
key 4
expect \($dev\)
key $n
expect Done
key
home
key q
EOF
check "history: rc 0" eq "$(last_rc K_it_dhcp)" 0
check "online again" online "$dev"
new=$(lease "$dev")
printf '     %s: %s, lease from %s\n' "$dev" "$(ipconfig getifaddr "$dev")" "${new:-?}"
[[ -n "$old" ]] && check "new lease" eval '[[ -n "$new" && "$new" != "$old" ]]'
check "same port in use" eq "$(route -n get default 2>/dev/null | awk '/interface:/ { print $2; exit }')" "$dev"

check "list again" drive zh 50 <<EOF
key 3
key 4
expect \($dev\)
key 0
home
key q
EOF
