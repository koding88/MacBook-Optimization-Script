# kind: write
# Network › Flush DNS cache: both steps succeed, names still resolve, and
# the DNS servers of every service and of the resolver stay as they were.
# The screen offers no DNS servers to pick, so none are written.

# dns_conf — networksetup's servers per service, then the resolver's
dns_conf() {
    local svc
    while IFS= read -r svc; do
        printf '%s: %s\n' "$svc" "$(networksetup -getdnsservers "$svc" 2>/dev/null | tr '\n' ' ')"
    done < <(networksetup -listallnetworkservices 2>/dev/null | sed -e 1d -e 's/^\*//')
    scutil --dns 2>/dev/null | awk '/^resolver #/ { r = $2 } /nameserver\[/ { print "resolver " r ": " $3 }'
}

resolves() { [[ -n "$(dscacheutil -q host -a name github.com 2>/dev/null | grep -E '^ip(v6)?_address')" ]]; }

before=$(dns_conf)
printf '%s\n' "$before" | sed 's/^/     /'
check "resolves before" resolves

check "flush" drive en 78 <<'EOF'
key 3
key 2
expect DNS cache cleared
key
home
key q
EOF
check "history: rc 0" eq "$(last_rc K_it_dns)" 0
check "resolves after" resolves
check "servers unchanged" eq "$(dns_conf)" "$before"

check "flush again" drive vi 50 <<'EOF'
key 3
key 2
expect Hoàn tất
key
home
key q
EOF
check "history: rc 0" eq "$(last_rc K_it_dns)" 0
check "resolves after" resolves
check "servers unchanged" eq "$(dns_conf)" "$before"
