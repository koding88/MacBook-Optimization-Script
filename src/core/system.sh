# shellcheck shell=bash
# system.sh — read-only machine facts for the header. Never writes anything.

sys_model() {
    sysctl -n hw.model 2>/dev/null || printf 'Mac'
}

sys_chip() {
    local chip
    chip=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
    if [[ -z "$chip" ]]; then
        if [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" == "1" ]]; then
            chip="Apple Silicon"
        else
            chip="Unknown CPU"
        fi
    fi
    printf '%s' "$chip"
}

sys_memory_gb() {
    local bytes
    bytes=$(sysctl -n hw.memsize 2>/dev/null || echo 0)
    printf '%s' "$(( bytes / 1073741824 )) GB"
}

sys_os() {
    local name ver
    name=$(sw_vers -productName 2>/dev/null || echo macOS)
    ver=$(sw_vers -productVersion 2>/dev/null || echo "?")
    printf '%s %s' "$name" "$ver"
}

# Static facts never change while macopt runs, so read them once.
sys_machine_line() {
    if [[ -z "${SYS_MACHINE_CACHE:-}" ]]; then
        SYS_MACHINE_CACHE="$(sys_model) $G_SEP $(sys_chip) $G_SEP $(sys_memory_gb) $G_SEP $(sys_os)"
    fi
    printf '%s' "$SYS_MACHINE_CACHE"
}

# The sys_*_pct helpers print an integer 0–100, or nothing when unknown.

# Container-wide usage: on APFS the sealed root reports its own tiny "used",
# so derive it from total minus available instead.
sys_disk_pct() {
    local total avail
    read -r _ total _ avail _ <<< "$(df -k / 2>/dev/null | tail -1)"
    [[ "$total" =~ ^[0-9]+$ && "$avail" =~ ^[0-9]+$ ]] || return 0
    (( total > 0 )) || return 0
    printf '%s' "$(( (total - avail) * 100 / total ))"
}

# Activity Monitor's "Memory Used" as Stats computes it:
# app memory (anonymous − purgeable) + wired + compressed.
sys_mem_pct() {
    local total pct used
    total=$(sysctl -n hw.memsize 2>/dev/null)
    [[ "$total" =~ ^[0-9]+$ ]] && (( total > 0 )) || return 0
    used=$(vm_stat 2>/dev/null | awk '
        /page size of/              { gsub(/[^0-9]/, "", $8); ps = $8 }
        /^Anonymous pages/          { gsub(/\./, "", $3); an = $3 }
        /^Pages purgeable/          { gsub(/\./, "", $3); pu = $3 }
        /^Pages wired down/         { gsub(/\./, "", $4); w = $4 }
        /^Pages occupied by compressor/ { gsub(/\./, "", $5); c = $5 }
        END { if (ps && an != "") printf "%.0f", (an - pu + w + c) * ps }')
    [[ "$used" =~ ^[0-9]+$ ]] || return 0
    pct=$(( used * 100 / total ))
    (( pct > 100 )) && pct=100
    printf '%s' "$pct"
}

# Empty on Macs without a battery.
sys_batt_pct() {
    local line
    line=$(pmset -g batt 2>/dev/null | grep -E 'InternalBattery' | head -1)
    [[ "$line" =~ ([0-9]+)% ]] || return 0
    printf '%s' "${BASH_REMATCH[1]}"
}

# sys_uptime — "<days> <hours> <minutes>"; the UI formats it.
sys_uptime() {
    local boot now s d h m
    boot=$(sysctl -n kern.boottime 2>/dev/null)
    [[ "$boot" =~ sec\ =\ ([0-9]+) ]] || return 0
    now=$(date +%s)
    s=$(( now - ${BASH_REMATCH[1]} ))
    d=$(( s / 86400 )); h=$(( s % 86400 / 3600 )); m=$(( s % 3600 / 60 ))
    printf '%s %s %s' "$d" "$h" "$m"
}
