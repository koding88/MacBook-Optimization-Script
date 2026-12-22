# kind: read
# Network group on fakes: networkQuality's summary in each form macOS prints it.

. tests/fake.sh

net() { app "CUR_G=2; $1"; }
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
