# shellcheck shell=bash
# metrics.sh — read-only collectors for the Monitoring screens. No sudo.
# Each *_read sets globals; screens draw from them. Sources and the Intel vs
# Apple silicon differences are in docs/research/chip-review/monitoring.md.

# fmt_bytes <bytes> [1000|1024] — "27.0 GB"; memory uses 1024, disks 1000
fmt_bytes() {
    awk -v b="$1" -v k="${2:-1024}" 'BEGIN {
        split("B KB MB GB TB", u, " "); i = 1
        while (b >= k && i < 5) { b /= k; i++ }
        printf (i == 1 ? "%d %s" : "%.1f %s"), b, u[i]
    }'
}

# ---------------------------------------------------------------- CPU
# Core tiers are labelled with the names sysctl gives, in order: M5 calls its
# tiers "Super" and "Performance", so "P/E" cannot be assumed.
cpu_static() {
    [[ -n "${CPU_NAME:-}" ]] && return 0
    local n i name cores
    CPU_NAME=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
    [[ -n "$CPU_NAME" ]] || CPU_NAME="$(sys_chip)"
    CPU_NCPU=$(sysctl -n hw.logicalcpu 2>/dev/null || echo 1)
    CPU_TOPO=""; CPU_PHYS=""
    n=$(sysctl -n hw.nperflevels 2>/dev/null)
    if [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 2 )); then
        for (( i = 0; i < n; i++ )); do
            name=$(sysctl -n "hw.perflevel$i.name" 2>/dev/null)
            cores=$(sysctl -n "hw.perflevel$i.physicalcpu" 2>/dev/null)
            CPU_TOPO+="${CPU_TOPO:+ + }$cores $name"
        done
    else
        # Only the number: the text is made as it is drawn, in the language then.
        CPU_PHYS=$(sysctl -n hw.physicalcpu 2>/dev/null)
    fi
}

# top_read <cpu|power|mem> — the processes highest in that column of top.
# cpu: two samples one second apart (the first one is not reliable); sets
# CPU_USER CPU_SYS CPU_BUSY CPU_LOAD and TOP_PCT[] TOP_CMD[]: the 5 processes
# highest, not counting top itself; TOP_PATH[] their programs, as far as ps
# knows them.
# power and mem: see top_apps.
top_read() {
    local col="$1" out line i=0 in_procs=0 pid name pids=""
    local -a top_pid=()
    if [[ "$col" != cpu ]]; then
        top_apps "$col"
        return 0
    fi
    out=$(top -l 2 -n 6 -s 1 -o "$col" -stats "pid,$col,command" 2>/dev/null)
    # top keeps 16 bytes of a name, which may end inside a letter. Such a row
    # is no text to bash, and no pattern matches it: read here as bytes.
    local LC_ALL=C
    CPU_USER=""; CPU_SYS=""; CPU_BUSY=""; CPU_LOAD=""
    TOP_PCT=(); TOP_CMD=(); TOP_PATH=()
    while IFS= read -r line; do
        case "$line" in
            "Load Avg:"*)
                CPU_LOAD="${line#Load Avg: }"; CPU_LOAD="${CPU_LOAD%% }"
                TOP_PCT=(); TOP_CMD=(); top_pid=(); i=0; in_procs=0 ;;
            "CPU usage:"*)
                [[ "$line" =~ ([0-9.]+)%\ user,\ ([0-9.]+)%\ sys,\ ([0-9.]+)%\ idle ]] || continue
                CPU_USER="${BASH_REMATCH[1]%.*}"
                CPU_SYS="${BASH_REMATCH[2]%.*}"
                CPU_BUSY=$(( 100 - ${BASH_REMATCH[3]%.*} ))
                (( CPU_BUSY < 0 )) && CPU_BUSY=0 ;;
            PID*) in_procs=1 ;;
            *)
                (( in_procs == 1 )) || continue
                [[ "$line" =~ ^\ *([0-9]+)\ +([0-9.]+)\ +(.*[^ ]) ]] || continue
                # top lists itself; it is the sampler, not the load.
                [[ "${BASH_REMATCH[3]}" == top ]] && continue
                (( i < 5 )) || continue
                top_pid[i]="${BASH_REMATCH[1]}"
                TOP_PCT[i]="${BASH_REMATCH[2]}"
                TOP_CMD[i]="${BASH_REMATCH[3]}"
                i=$(( i + 1 )) ;;
        esac
    done <<< "$out"

    # ps knows the whole name: the full path of the program.
    (( ${#top_pid[@]} > 0 )) || return 0
    for pid in "${top_pid[@]}"; do pids+="${pids:+,}$pid"; done
    while read -r pid name; do
        [[ -n "$name" ]] || continue
        for (( i = 0; i < ${#top_pid[@]}; i++ )); do
            [[ "${top_pid[i]}" == "$pid" ]] && { TOP_CMD[i]="${name##*/}"; TOP_PATH[i]="$name"; }
        done
    done < <(ps -o pid=,comm= -p "$pids" 2>/dev/null)
    # A name must not write control characters to the terminal: those of one
    # byte, then those of two (U+0080 to U+009F).
    for (( i = 0; i < ${#TOP_CMD[@]}; i++ )); do
        name="${TOP_CMD[i]//[[:cntrl:]]/?}"
        TOP_CMD[i]="${name//$'\302'[$'\200'-$'\237']/?}"
    done
}

cpu_read() { cpu_static; top_read cpu; }

# top_apps <power|mem> — the 5 apps highest in that column of top, each the
# sum over its processes. A process counts for the first "<name>.app" in its
# path (ps), so helpers inside the bundle add up with their app; processes
# outside a bundle add up by executable name (three "node" are one line,
# "node (3)"), not with the app that started them; a program named exactly
# like an app shares that app's line. Over every process top lists.
# power: top's power score (POWER: CPU time weighted with wakeups, not watts)
# and idle wakeups (IDLEW), both over one 2-second sample in delta mode:
# without -c d IDLEW is the total since the process started.
# mem: top's MEM (each process's memory footprint) in bytes, one sample.
# Sets TOP_PCT[] (the sum) TOP_WAKE[] (wakeups per second, power only)
# TOP_N[] (processes added up) TOP_CMD[], and TOP_OK: 1 when top gave the
# whole sample, 2 when it did but macopt understood none of its rows (a
# format it does not know: no list, said so), else 0 and no list. A row
# macopt does not understand is left out, never counted as 0.
# Research: docs/research/verification/top_processes.md.
TOP_OK=0; TOP_PCT=(); TOP_WAKE=(); TOP_N=(); TOP_CMD=()
top_apps() {
    local col="$1" out paths v w n name
    local -a args=(-l 1 -o mem -stats pid,mem,command)
    [[ "$col" == power ]] && args=(-l 2 -s 2 -c d -o power -stats pid,power,idlew,command)
    TOP_OK=0; TOP_PCT=(); TOP_WAKE=(); TOP_N=(); TOP_CMD=()
    out=$(top "${args[@]}" 2>/dev/null)
    paths=$(ps -axo pid=,comm= 2>/dev/null)
    while IFS=$'\t' read -r v w n name; do
        [[ "$v" == ok ]] && { TOP_OK=1; continue; }
        [[ "$v" == unread ]] && { TOP_OK=2; continue; }
        TOP_PCT+=("$v"); TOP_WAKE+=("$w"); TOP_N+=("$n"); TOP_CMD+=("$name")
    done < <(printf '%s\n' "$paths" '--top--' "$out" | LC_ALL=C awk -v col="$col" -v want="${args[1]}" '
        function app(c,   s) {
            s = c
            if (match(c, /\.app\//)) s = substr(c, 1, RSTART - 1)
            sub(/.*\//, "", s)
            if (s == "") s = c
            gsub(/[[:cntrl:]]|\302[\200-\237]/, "?", s)
            return s
        }
        $0 == "--top--" { t = 1; next }
        !t { c = $0; if (sub(/^ *[0-9]+ /, "", c)) path[$1] = c; next }
        /^PID/ { blocks++; next }
        blocks != want || $1 !~ /^[0-9]+$/ { next }
        {
            c = $0
            if (col == "power") {
                if ($2 !~ /^[0-9]+(\.[0-9]+)?$/ || $3 !~ /^[0-9]+[+-]?$/) next
                v = $2 + 0; w = $3 + 0
                sub(/^ *[^ ]+ +[^ ]+ +[^ ]+ +/, "", c)
            } else {
                if ($2 !~ /^[0-9]+(\.[0-9]+)?[BKMGT][+-]?$/) next
                u = $2; sub(/[+-]$/, "", u); x = substr(u, length(u), 1)
                v = substr(u, 1, length(u) - 1) * (x == "K" ? 1024 : x == "M" ? 1048576 : x == "G" ? 1073741824 : x == "T" ? 1099511627776 : 1)
                w = 0
                sub(/^ *[^ ]+ +[^ ]+ +/, "", c)
            }
            sub(/ +$/, "", c)
            rows++
            # top lists itself; it is the sampler, not the load.
            if (c == "top") next
            g = app(($1 in path) ? path[$1] : c)
            sum[g] += v; wk[g] += w; cnt[g]++
        }
        END {
            if (blocks != want) exit
            if (!rows) { print "unread"; exit }
            print "ok"
            for (k = 1; k <= 5; k++) {
                best = ""
                for (g in sum) if (!(g in done) && sum[g] > 0 && (best == "" || sum[g] > sum[best])) best = g
                if (best == "") break
                done[best] = 1
                if (col == "power") printf "%.1f\t%.1f\t%d\t%s\n", sum[best], wk[best] / 2, cnt[best], best
                else printf "%.0f\t-\t%d\t%s\n", sum[best], cnt[best], best
            }
        }')
    return 0
}

# ---------------------------------------------------------------- GPU
# One row per accelerator: model, cores (Apple silicon), busy %, memory in use.
# Intel names the busy key "GPU Activity(%)" on some GPUs and can pass 100.
# Only Apple's accelerators carry a model. For the others (Intel Macs) it is
# that of the PCI device whose ID the driver lists ("0x<device><vendor>"),
# each device for one GPU; when no ID fits, the maker, from the driver's class.
gpu_read() {
    local i=0 m c u mem k ids nameless=""
    GPU_MODEL=(); GPU_CORES=(); GPU_BUSY=(); GPU_MEM=()
    # "|" separated: with a whitespace IFS, empty fields would collapse.
    while IFS='|' read -r m c u mem k ids; do
        [[ "$u" =~ ^[0-9]+$ ]] && (( u > 100 )) && u=100
        GPU_MODEL[i]="$m"; GPU_CORES[i]="$c"; GPU_BUSY[i]="$u"; GPU_MEM[i]="$mem"
        [[ -n "$m" ]] || nameless+="$i|$k|$ids"$'\n'
        i=$(( i + 1 ))
    done < <(ioreg -rc IOAccelerator -d1 2>/dev/null | awk '
        function flush() { if (seen) printf "%s|%s|%s|%s|%s|%s\n", m, c, u, mem, k, ids; seen=1; m="";c="";u="";mem="";k="";ids="" }
        /^\+-o/ { flush(); s=$0; sub(/.*<class /, "", s); sub(/[,>].*/, "", s); k=s }
        /"IOPCI(Primary)?Match" = / { s=$0; sub(/.*= /, "", s); ids=ids tolower(s) }
        /"model" = / { s=$0; sub(/.*"model" = /, "", s); gsub(/[<>"|]/, "", s); m=s }
        /"gpu-core-count" = / { s=$0; sub(/.*= /, "", s); c=s }
        /"Device Utilization %"=/ { s=$0; sub(/.*"Device Utilization %"=/, "", s); sub(/[^0-9].*/, "", s); u=s }
        /"GPU Activity\(%\)"=/ { if (u == "") { s=$0; sub(/.*"GPU Activity\(%\)"=/, "", s); sub(/[^0-9].*/, "", s); u=s } }
        /"In use system memory"=/ { s=$0; sub(/.*"In use system memory"=/, "", s); sub(/[^0-9].*/, "", s); mem=s }
        END { flush() }')
    [[ -n "$nameless" ]] || return 0
    while IFS='|' read -r i m; do GPU_MODEL[i]="$m"; done < <(
        { printf '%s' "$nameless"; ioreg -rc IOPCIDevice -d1 2>/dev/null; } | awk -F'|' '
        # "<ef670000>", low byte first -> "67ef"
        function id(s) { sub(/.*</, "", s); return substr(s, 3, 2) substr(s, 1, 2) }
        /^[0-9]+\|/ { n++; at[n] = $1; k[n] = $2; ids[n] = $3; next }
        /^\+-o/ { p++ }
        /"device-id" = </ { dev[p] = id($0) }
        /"vendor-id" = </ { ven[p] = id($0) }
        /"model" = <"/ { s = $0; sub(/.*"model" = /, "", s); gsub(/[<>"|]/, "", s); model[p] = s }
        END {
            for (a = 1; a <= n; a++) {
                m = k[a] ~ /^(Intel|AppleIntel|Gen[0-9])/ ? "Intel" : k[a] ~ /^(AMD|ATI)/ ? "AMD" : k[a] ~ /^(NV|nv)/ ? "NVIDIA" : ""
                for (j = 1; j <= p; j++) if (model[j] != "" && index(ids[a], "0x" dev[j] ven[j])) { m = model[j]; model[j] = ""; break }
                print at[a] "|" m
            }
        }')
}

# ---------------------------------------------------------------- memory
# Activity Monitor's "Memory Used" as Stats computes it: app memory
# (anonymous − purgeable) + wired + compressed. Pressure: 1 normal, 2 warn,
# 4 critical (kern.memorystatus_vm_pressure_level).
mem_read() {
    local swap
    MEM_TOTAL=$(sysctl -n hw.memsize 2>/dev/null || echo 0)
    read -r MEM_APP MEM_WIRED MEM_COMP MEM_CACHED <<< "$(vm_stat 2>/dev/null | awk '
        /page size of/                  { gsub(/[^0-9]/, "", $8); ps = $8 }
        /^Anonymous pages/              { gsub(/\./, "", $3); an = $3 }
        /^Pages purgeable/              { gsub(/\./, "", $3); pu = $3 }
        /^Pages wired down/             { gsub(/\./, "", $4); w = $4 }
        /^Pages occupied by compressor/ { gsub(/\./, "", $5); c = $5 }
        /^File-backed pages/            { gsub(/\./, "", $3); fb = $3 }
        END { if (ps) printf "%.0f %.0f %.0f %.0f", (an - pu) * ps, w * ps, c * ps, (fb + pu) * ps }')"
    MEM_USED=""
    [[ "${MEM_APP:-}" =~ ^[0-9]+$ ]] && MEM_USED=$(( MEM_APP + MEM_WIRED + MEM_COMP ))
    MEM_PRESSURE=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null)
    swap=$(sysctl -n vm.swapusage 2>/dev/null)
    SWAP_TOTAL=""; SWAP_USED=""
    [[ "$swap" =~ total\ =\ ([0-9.]+)M.*used\ =\ ([0-9.]+)M ]] && {
        SWAP_TOTAL="${BASH_REMATCH[1]%.*}"; SWAP_USED="${BASH_REMATCH[2]%.*}"
    }
}

# ---------------------------------------------------------------- battery
# Health is the number System Settings shows ("Maximum Capacity"); when it is
# missing: Apple silicon NominalCharge ÷ Design, Intel MaxCapacity (mAh) ÷ Design.
# MaxCapacity on Apple silicon is a percentage, not mAh. The ioreg and
# system_profiler texts both hold the battery serial, so it is piped, never put in a here-string (bash 3.2
# writes those to a temp file).
batt_read() {
    local line io sp nom des max
    line=$(pmset -g batt 2>/dev/null | grep InternalBattery | head -1)
    BATT_PCT=""; BATT_STATE=""; BATT_LEFT=""
    [[ "$line" =~ ([0-9]+)%\;\ ([^;]+) ]] && { BATT_PCT="${BASH_REMATCH[1]}"; BATT_STATE="${BASH_REMATCH[2]}"; }
    [[ "$line" =~ ([0-9]+:[0-9]+)\ remaining ]] && BATT_LEFT="${BASH_REMATCH[1]}"
    [[ "$BATT_LEFT" == 0:00 ]] && BATT_LEFT=""
    BATT_AC=0
    pmset -g batt 2>/dev/null | head -1 | grep -q "AC Power" && BATT_AC=1

    io=$(batt_io -d1)
    BATT_CYCLES=$(awk -F' = ' '/"CycleCount" =/ { print $2; exit }' < <(printf '%s\n' "$io"))
    BATT_CYCLES_MAX=$(awk -F' = ' '/"DesignCycleCount9C" =/ { print $2; exit }' < <(printf '%s\n' "$io"))
    BATT_TEMP=$(awk -F' = ' '/"Temperature" =/ { printf "%.1f", $2 / 100; exit }' < <(printf '%s\n' "$io"))

    # Static while macopt runs, and system_profiler is the slow part.
    if [[ -z "${BATT_SP_DONE:-}" ]]; then
        BATT_SP_DONE=1
        sp=$(system_profiler SPPowerDataType 2>/dev/null)
        BATT_HEALTH=$(awk -F': ' '/Maximum Capacity:/ { gsub(/%/, "", $2); print $2; exit }' < <(printf '%s\n' "$sp"))
        BATT_COND=$(awk -F': ' '/Condition:/ { print $2; exit }' < <(printf '%s\n' "$sp"))
        if [[ -z "$BATT_HEALTH" ]]; then
            des=$(awk -F' = ' '/"DesignCapacity" =/ { print $2; exit }' < <(printf '%s\n' "$io"))
            nom=$(awk -F' = ' '/"NominalChargeCapacity" =/ { print $2; exit }' < <(printf '%s\n' "$io"))
            max=$(awk -F' = ' '/"MaxCapacity" =/ { print $2; exit }' < <(printf '%s\n' "$io"))
            [[ "$PLAT_ARCH" == intel ]] && nom="$max"
            [[ "$nom" =~ ^[0-9]+$ && "$des" =~ ^[0-9]+$ ]] && (( des > 0 )) \
                && BATT_HEALTH=$(( (nom * 100 + des / 2) / des ))
        fi
    fi
}

# ---------------------------------------------------------------- disk
# On APFS "/" is a small sealed snapshot; total − available is what the whole
# container uses. SMART is only Verified/Failing with stock tools.
disk_read() {
    local total avail
    read -r _ total _ avail _ <<< "$(df -k / 2>/dev/null | tail -1)"
    DISK_TOTAL=""; DISK_FREE=""; DISK_USED=""
    if [[ "$total" =~ ^[0-9]+$ && "$avail" =~ ^[0-9]+$ ]]; then
        DISK_TOTAL=$(( total * 1024 )); DISK_FREE=$(( avail * 1024 ))
        DISK_USED=$(( DISK_TOTAL - DISK_FREE ))
    fi
    if [[ -z "${DISK_SMART+x}" ]]; then
        local info
        info=$(diskutil info / 2>/dev/null)
        DISK_SMART=$(awk -F': *' '/SMART Status:/ { print $2; exit }' <<< "$info")
        DISK_FS=$(awk -F': *' '/File System Personality:/ { print $2; exit }' <<< "$info")
    fi
}

# ---------------------------------------------------------------- network
# The SSID is shown only when macOS still hands it out: from 15.6 it is
# "<redacted>" without Location permission, and it is then left out.
net_read() {
    local route
    route=$(route -n get default 2>/dev/null)
    NET_IF=$(awk '/interface:/ { print $2; exit }' <<< "$route")
    NET_GW=$(awk '/gateway:/ { print $2; exit }' <<< "$route")
    NET_IP=""; NET_PORT=""; NET_SSID=""; NET_RX=""; NET_TX=""
    [[ -n "$NET_IF" ]] || return 0
    NET_IP=$(ipconfig getifaddr "$NET_IF" 2>/dev/null)
    NET_PORT=$(networksetup -listallhardwareports 2>/dev/null \
        | awk -v d="$NET_IF" '/^Hardware Port:/ { p = substr($0, 16) } $0 == "Device: " d { print p; exit }')
    NET_SSID=$(ipconfig getsummary "$NET_IF" 2>/dev/null | awk -F' : ' '/^ *SSID :/ { print $2; exit }')
    # A name must not write control characters to the terminal. Not in awk:
    # up to macOS 11 it tests single bytes, and takes some of Đ or 文 for them.
    NET_SSID="${NET_SSID//[[:cntrl:]]/?}"
    [[ "$NET_SSID" == *redacted* ]] && NET_SSID=""
    net_bytes
}

# net_bytes — NET_RX NET_TX: the byte counters of NET_IF (empty when gone)
net_bytes() {
    # Count from the end: a VPN (utun) has no Address column.
    read -r NET_RX NET_TX <<< "$(netstat -ibn -I "$NET_IF" 2>/dev/null \
        | awk '$3 ~ /^<Link#/ { print $(NF-4), $(NF-1); exit }')"
}

# net_top_read — the 5 processes that moved the most bytes in one second:
# nettop prints a header and one line per process ("<name>.<pid>,<in>,<out>,")
# per sample; in delta mode the first block holds the totals since each
# process started and the second the bytes of the second between them.
# Fields are taken from the right: a name may hold dots and commas.
# Sets NTOP_IN[] NTOP_OUT[] (bytes) NTOP_CMD[], and NTOP_OK: 1 when the
# second block was read, 2 when it came but none of its rows could be read,
# else 0 and no list. Addresses are never asked for.
# Research: docs/research/verification/top_processes.md.
NTOP_OK=0; NTOP_IN=(); NTOP_OUT=(); NTOP_CMD=()
net_top_read() {
    local i o name
    NTOP_OK=0; NTOP_IN=(); NTOP_OUT=(); NTOP_CMD=()
    command -v nettop > /dev/null 2>&1 || return 0
    while IFS=$'\t' read -r i o name; do
        [[ "$i" == ok ]] && { NTOP_OK=1; continue; }
        [[ "$i" == unread ]] && { NTOP_OK=2; continue; }
        NTOP_IN+=("$i"); NTOP_OUT+=("$o"); NTOP_CMD+=("$name")
    done < <(nettop -P -L 2 -d -s 1 -n -x -J bytes_in,bytes_out 2>/dev/null | LC_ALL=C awk '
        $0 == ",bytes_in,bytes_out," { h++; next }
        h != 2 { next }
        {
            n = split($0, f, ",")
            if (n < 4 || f[n] != "" || f[n-1] !~ /^[0-9]+$/ || f[n-2] !~ /^[0-9]+$/) next
            name = substr($0, 1, length($0) - length(f[n-1]) - length(f[n-2]) - 3)
            rows++
            sub(/\.[0-9]+$/, "", name)
            gsub(/[[:cntrl:]]|\302[\200-\237]/, "?", name)
            if (name == "" || f[n-2] + f[n-1] == 0) next
            r++; in_[r] = f[n-2]; out[r] = f[n-1]; nm[r] = name
        }
        END {
            if (h < 2) exit
            if (!rows) { print "unread"; exit }
            print "ok"
            for (k = 1; k <= 5; k++) {
                best = 0
                for (j = 1; j <= r; j++) if (!(j in done) && (best == 0 || in_[j] + out[j] > in_[best] + out[best])) best = j
                if (best == 0) break
                done[best] = 1
                printf "%s\t%s\t%s\n", in_[best], out[best], nm[best]
            }
        }')
    return 0
}

# ---------------------------------------------------------------- thermal
# Intel reports a CPU speed limit (100 = full speed); Apple silicon only
# prints notes. Neither gives a CPU temperature without sudo.
# THERM_LIMIT: Intel speed limit or empty. THERM_OK: 1 when macOS reports
# full speed or warning level 0 (normal), 0 when it reports a limit or a
# higher level, 2 when it reports none ("No ... has been recorded", as on
# Apple silicon, or no output): unknown, not normal. THERM_PM keeps what
# pmset alone said; THERM_OK is then 0 also when the pressure level below
# is Heavy or higher.
therm_read() {
    local out lvl
    out=$(pmset -g therm 2>/dev/null)
    THERM_LIMIT=$(awk -F'= *' '/CPU_Speed_Limit/ { print $2 + 0; exit }' <<< "$out")
    THERM_OK=2
    if [[ -n "$THERM_LIMIT" ]]; then
        THERM_OK=0
        (( THERM_LIMIT >= 100 )) && THERM_OK=1
    else
        lvl=$(awk -F'= *' '/(Thermal|Performance) Warning Level =/ { seen = 1; if ($2 + 0 > m) m = $2 + 0 }
            END { if (seen) print m + 0 }' <<< "$out")
        if [[ -n "$lvl" ]]; then
            THERM_OK=0
            (( lvl == 0 )) && THERM_OK=1
        fi
    fi
    THERM_PM=$THERM_OK
    therm_press_read
    # Heavy (2) or higher: macOS says it is cutting performance for heat.
    # Nominal (0) never makes an unknown state normal: macOS reports 0 too
    # when it has no level.
    [[ "$THERM_PRESS" == [234] ]] && THERM_OK=0
    return 0
}

# therm_press_read — the thermal pressure level macOS posts for apps
# (kOSThermalNotificationPressureLevelName, libkern/OSThermalNotification.h:
# 0 Nominal, 1 Moderate, 2 Heavy, 3 Trapping, 4 Sleeping) and the thermal
# part of the System Load Advisory (pmset -g sysload: Great, OK, Bad;
# IOPMLib.h). Both without root. notifyutil -g prints 0 for a key nobody
# posts, so 0 is not proof of anything.
# Research: docs/research/verification/thermal_pressure.md.
# THERM_PRESS: 0-4, the digits of a level macopt does not know, or empty
# (no notifyutil, no answer, or not a number). THERM_PEAK: the highest
# level 0-4 read while macopt runs (collectors run in the main shell).
# THERM_LOAD: Great, OK, Bad or empty.
THERM_PEAK=""
therm_press_read() {
    local v=""
    if command -v notifyutil > /dev/null 2>&1; then
        v=$(notifyutil -g com.apple.system.thermalpressurelevel 2>/dev/null \
            | awk '$1 == "com.apple.system.thermalpressurelevel" { print $2; exit }')
    fi
    [[ "$v" =~ ^[0123456789]{1,3}$ ]] || v=""
    THERM_PRESS=$v
    if [[ "$v" == [01234] ]] && { [[ -z "$THERM_PEAK" ]] || (( v > THERM_PEAK )); }; then
        THERM_PEAK=$v
    fi
    THERM_LOAD=$(pmset -g sysload 2>/dev/null | awk -F'= *' '/^ *- thermal level =/ { print $2; exit }')
    [[ "$THERM_LOAD" == Great || "$THERM_LOAD" == OK || "$THERM_LOAD" == Bad ]] || THERM_LOAD=""
    return 0
}
