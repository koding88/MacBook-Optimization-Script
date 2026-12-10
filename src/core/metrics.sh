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
    CPU_TOPO=""
    n=$(sysctl -n hw.nperflevels 2>/dev/null)
    if [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 2 )); then
        for (( i = 0; i < n; i++ )); do
            name=$(sysctl -n "hw.perflevel$i.name" 2>/dev/null)
            cores=$(sysctl -n "hw.perflevel$i.physicalcpu" 2>/dev/null)
            CPU_TOPO+="${CPU_TOPO:+ + }$cores $name"
        done
    else
        printf -v CPU_TOPO "$(t K_cpu_threads)" \
            "$(sysctl -n hw.physicalcpu 2>/dev/null)" "$CPU_NCPU"
    fi
}

# top_read <cpu|power> — two top samples one second apart; the first one is not
# reliable. Sets CPU_USER CPU_SYS CPU_BUSY CPU_LOAD and TOP_PCT[] TOP_CMD[]: the
# 5 processes highest in that column, not counting top itself.
top_read() {
    local col="$1" out line i=0 in_procs=0 pid name pids=""
    local -a top_pid=()
    out=$(top -l 2 -n 6 -s 1 -o "$col" -stats "pid,$col,command" 2>/dev/null)
    CPU_USER=""; CPU_SYS=""; CPU_BUSY=""; CPU_LOAD=""
    TOP_PCT=(); TOP_CMD=()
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
                [[ "$line" =~ ^\ *([0-9]+)\ +([0-9.]+)\ +(.+[^ ]) ]] || continue
                # top lists itself; it is the sampler, not the load.
                [[ "${BASH_REMATCH[3]}" == top ]] && continue
                (( i < 5 )) || continue
                top_pid[i]="${BASH_REMATCH[1]}"
                TOP_PCT[i]="${BASH_REMATCH[2]}"
                TOP_CMD[i]="${BASH_REMATCH[3]}"
                i=$(( i + 1 )) ;;
        esac
    done <<< "$out"

    # top cuts names at 16 characters; ps knows the full executable path.
    (( ${#top_pid[@]} > 0 )) || return 0
    for pid in "${top_pid[@]}"; do pids+="${pids:+,}$pid"; done
    while read -r pid name; do
        [[ -n "$name" ]] || continue
        for (( i = 0; i < ${#top_pid[@]}; i++ )); do
            [[ "${top_pid[i]}" == "$pid" ]] && TOP_CMD[i]="${name##*/}"
        done
    done < <(ps -o pid=,comm= -p "$pids" 2>/dev/null)
}

cpu_read() { cpu_static; top_read cpu; }

# ---------------------------------------------------------------- GPU
# One row per accelerator: model, cores (Apple silicon), busy %, memory in use.
# Intel names the busy key "GPU Activity(%)" on some GPUs and can pass 100.
gpu_read() {
    local i=0 m c u mem
    GPU_MODEL=(); GPU_CORES=(); GPU_BUSY=(); GPU_MEM=()
    # "|" separated: with a whitespace IFS, empty fields would collapse.
    while IFS='|' read -r m c u mem; do
        [[ "$u" =~ ^[0-9]+$ ]] && (( u > 100 )) && u=100
        GPU_MODEL[i]="$m"; GPU_CORES[i]="$c"; GPU_BUSY[i]="$u"; GPU_MEM[i]="$mem"
        i=$(( i + 1 ))
    done < <(ioreg -rc IOAccelerator -d1 2>/dev/null | awk '
        function flush() { if (seen) printf "%s|%s|%s|%s\n", m, c, u, mem; seen=1; m="";c="";u="";mem="" }
        /^\+-o/ { flush() }
        /"model" = / { s=$0; sub(/.*"model" = /, "", s); gsub(/[<>"|]/, "", s); m=s }
        /"gpu-core-count" = / { s=$0; sub(/.*= /, "", s); c=s }
        /"Device Utilization %"=/ { s=$0; sub(/.*"Device Utilization %"=/, "", s); sub(/[^0-9].*/, "", s); u=s }
        /"GPU Activity\(%\)"=/ { if (u == "") { s=$0; sub(/.*"GPU Activity\(%\)"=/, "", s); sub(/[^0-9].*/, "", s); u=s } }
        /"In use system memory"=/ { s=$0; sub(/.*"In use system memory"=/, "", s); sub(/[^0-9].*/, "", s); mem=s }
        END { flush() }')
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
    [[ "$NET_SSID" == *redacted* ]] && NET_SSID=""
    net_bytes
}

# net_bytes — NET_RX NET_TX: the byte counters of NET_IF (empty when gone)
net_bytes() {
    # Count from the end: a VPN (utun) has no Address column.
    read -r NET_RX NET_TX <<< "$(netstat -ibn -I "$NET_IF" 2>/dev/null \
        | awk '$3 ~ /^<Link#/ { print $(NF-4), $(NF-1); exit }')"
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
