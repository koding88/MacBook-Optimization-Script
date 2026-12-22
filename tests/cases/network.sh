# kind: read
# Network group on fakes: networkQuality's summary in each form macOS prints
# it, the Wi-Fi rows and their advice from wdutil's text, and the blackhole
# values that the firewall's stealth mode sets.

. tests/fake.sh

net() { app "CUR_G=2; $1"; }
bare() { net "note() { :; }; $1"; }   # without the notes: no check reads them, and wrapping them is slow
txt() { app "t $1" < /dev/null; }
has() { grep -qF -- "$2" <<< "$1"; }

# ---- networkQuality: "(189 RPM)" is macOS 13.2, "(… milliseconds | …)" 13.6,
# without the brackets 15.6; a time over 1000 ms is printed in seconds
nq() { # nq <file> <responsiveness> <idle latency>
    printf '==== SUMMARY ====\nUplink capacity: 13.780 Mbps\nDownlink capacity: 10.025 Mbps\nResponsiveness: %s\nIdle Latency: %s\n' \
        "$2" "$3" > "$CASE_OUT/$1"
}
nq nq1 "Low (189 RPM)" "1.284 seconds"
nq nq2 "Low (526.316 milliseconds | 114 RPM)" "16.583 milliseconds | 3618 RPM"
nq nq3 "Low (15.000 seconds | 4 RPM)" "28.938 milliseconds | 2142 RPM"
nq nq4 "High 53.144 milliseconds | 1129 RPM" "1.001 seconds | 59 RPM"
check "networkQuality: level, RPM and idle ms from each form, seconds too" \
    eq "$(net 'for i in 1 2 3 4; do nq_parse "$CASE_OUT/nq$i"; printf "%s %s %s|" "$NQ_LEVEL" "$NQ_RPM" "$NQ_IDLE"; done' < /dev/null)" \
    "Low 189 1284|Low 114 16|Low 4 28|High 1129 1001|"
fake networkQuality 'cat "$CASE_OUT/nq3"'
out=$(net 'screen_netq' <<< $'\n')
check "networkQuality: a line under 60 RPM shows its rating and the advice" \
    eval 'has "$out" "Low (4 RPM)" && has "$out" "$(txt K_nq_low | cut -c1-40)"'

# ---- Wi-Fi: the name macOS hides, what the noise and the security word mean
# The start of each text looked for (a line wraps at 78 columns).
eval "$(net 'for k in K_net_ssid_hidden K_st_unknown K_fix_wf_weak K_fix_wf_noise K_fix_wf_24 K_fix_wf_sec K_fix_wf_open K_fix_wf_unk; do
    printf "%s=%q\n" "$k" "$(t "$k" | cut -c1-40)"; done' < /dev/null)"
wf() { # wf <name> <security> <signal> <noise> <channel> — the screen's rows and advice
    printf 'WIFI\n    Power : On [On]\n    SSID : %s\n    RSSI : %s dBm\n    Noise : %s dBm\n    Security : %s\n    Channel : %s (80 MHz, Active)\n' \
        "$1" "$3" "$4" "$2" "$5" > "$CASE_OUT/wf"
    bare 'wf_parse "$CASE_OUT/wf"; wf_draw' < /dev/null
}
out=$(wf '<redacted>' 'WPA3 Personal' -80 -92 5g48)
check "Wi-Fi: a name macOS hides is said to be hidden, the other rows stay" \
    eval 'has "$out" "$K_net_ssid_hidden" && ! has "$out" redacted && has "$out" "WPA3 Personal" && has "$out" "channel 48"'
check "Wi-Fi: a weak signal in a quiet band is not interference" \
    eval 'has "$out" "$K_fix_wf_weak" && ! has "$out" "$K_fix_wf_noise" && ! has "$out" "$K_fix_wf_24" && ! has "$out" "5 GHz band"'
out=$(wf 'Caf'$'\033''e' None -70 -83 2g6)
check "Wi-Fi: noise over a fair signal is interference, 5 GHz is for 2.4 GHz only" \
    eval 'has "$out" "$K_fix_wf_noise" && ! has "$out" "$K_fix_wf_weak" && has "$out" "$K_fix_wf_24" && ! has "$out" "5 GHz band"'
check "Wi-Fi: no encryption reported is said so, not old encryption" \
    eval 'has "$out" "● None" && has "$out" "$K_fix_wf_open" && ! has "$out" "$K_fix_wf_sec"'
check "Wi-Fi: control characters in a name are not printed" eval 'has "$out" " Caf" && ! has "$out" $'"'\\033'"
out=$(wf Home '?' -80 -75 5g48; wf Home 'New Kind' -50 -90 5g48)
check "Wi-Fi: a security word macopt does not know is not called unsafe" \
    eval 'has "$out" "  $K_st_unknown" && has "$out" "  New Kind" && has "$out" "$K_fix_wf_unk" && ! has "$out" "$K_fix_wf_sec"'
check "Wi-Fi: a weak signal and high noise get both" eval 'has "$out" "$K_fix_wf_weak" && has "$out" "$K_fix_wf_noise"'
out=$(wf Home 'Dynamic WEP' -50 -90 5g48; wf Home 'WPA Personal' -50 -90 5g48)
check "Wi-Fi: WEP and WPA are old encryption" eq "$(grep -cF -- "$K_fix_wf_sec" <<< "$out")" 2
check "Wi-Fi: no network, which wdutil calls None, is not a network without encryption" \
    eq "$(wf None None 0 0 2g1 | tr -s ' ')" " Wi-Fi Not connected"

# ---- TCP settings: blackhole 2 (TCP) and 1 (UDP) come from stealth mode
fake sysctl 'cat "$CASE_OUT/tcp"'
fake socketfilterfw 'case "$1" in
    --getglobalstate) cat "$CASE_OUT/global" ;; --getstealthmode) cat "$CASE_OUT/stealth" ;; esac'
tcp() { # tcp <stealth mode's answer> <TCP> <UDP> [keys] [firewall 1|0] — both rows, each time the screen is drawn
    echo "$1" > "$CASE_OUT/stealth"; echo "Firewall is ... (State = ${5:-1})" > "$CASE_OUT/global"
    printf 'net.inet.%s\n' "tcp.delayed_ack: 3" "tcp.mssdflt: 512" "tcp.blackhole: $2" "udp.blackhole: $3" \
        "tcp.path_mtu_discovery: 1" "tcp.always_keepalive: 0" > "$CASE_OUT/tcp"
    bare 'FW_BIN="$FAKE/socketfilterfw"; screen_tcp' <<< "${4:-}0" \
        | sed -n 's/^ *blackhole (.*) *//p' | tr '\n' '|'
}
check "TCP: stealth mode on, blackhole 2 and 1 are expected" \
    eq "$(tcp 'Stealth mode enabled' 2 1 $'x\n')" "2 · stealth mode|1 · stealth mode|2 · stealth mode|1 · stealth mode|"
check "TCP: the firewall is read once for a visit" eq "$(grep -c -- --getstealthmode "$CALLS")" 1
check "TCP: stealth mode on, other values stay marked" \
    eq "$(tcp 'Stealth mode enabled' 1 2)" "● 1 · default 0|● 2 · default 0|"
check "TCP: stealth mode off or unknown, or the firewall off with that setting on: 2 and 1 stay marked" \
    eq "$(tcp 'Stealth mode disabled' 2 1)$(tcp '' 2 1)$(tcp 'Stealth mode enabled' 2 1 '' 0)" \
    "$(printf '● 2 · default 0|● 1 · default 0|%.0s' 1 2 3)"
