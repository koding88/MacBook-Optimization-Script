# shellcheck shell=bash
# smc.sh — read-only SMC values through src/jxa/smc.js (no root, no writes).
# Research and the local test: docs/research/verification/aldente_tgpro.md §1.

SMC_JS="$MACOPT_ROOT/src/jxa/smc.js"
SENS_LAST=""   # "KEY VALUE TIME …": the last good temperature per sensor
SENS_HOLD=30   # seconds it may stand in for a bad reading

# smc_read KEY... — fills SMC_OUT with "KEY TYPE VALUE" lines; keys that do not
# exist on this Mac are simply missing.
smc_read() {
    SMC_OUT=$(osascript -l JavaScript "$SMC_JS" read "$@" 2>/dev/null)
    return 0
}

# smc_get KEY — the value from the last smc_read, or nothing
smc_get() {
    awk -v k="$1" '$1 == k { print $3; exit }' <<< "$SMC_OUT"
}

# ---------------------------------------------------------------- sensors
# Which temperature key is which, per chip family, in display order. Names
# and keys follow Stats (MIT, Modules/Sensors/values.swift); TB0T is added
# because this Mac family reports it next to TB1T/TB2T. A key not in the
# table is not shown: its meaning is unknown. Groups: s super cores, p
# performance cores, e efficiency cores, c CPU and k its cores (Intel),
# g GPU, m memory, b battery, a airflow, d SSD, w Wi-Fi.
sensor_table() { # sensor_table <family> <variant>
    local k g
    case "$1" in
        m1) printf 'e %s\n' Tp09 Tp0T; printf 'p %s\n' Tp01 Tp05 Tp0D Tp0H Tp0L Tp0P Tp0X Tp0b
            printf 'g %s\n' Tg05 Tg0D Tg0L Tg0T; printf 'm %s\n' Tm02 Tm06 Tm08 Tm09 ;;
        m2) printf 'p %s\n' Tp01 Tp05 Tp09 Tp0D Tp0X Tp0b Tp0f Tp0j; printf 'e %s\n' Tp1h Tp1t Tp1p Tp1l
            printf 'g %s\n' Tg0f Tg0j ;;
        m3) printf 'p %s\n' Tf04 Tf09 Tf0A Tf0B Tf0D Tf0E Tf44 Tf49 Tf4A Tf4B Tf4D Tf4E
            printf 'e %s\n' Te05 Te0L Te0P Te0S
            printf 'g %s\n' Tf14 Tf18 Tf19 Tf1A Tf24 Tf28 Tf29 Tf2A ;;
        m4) printf 'p %s\n' Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e; printf 'e %s\n' Te05 Te0S Te09 Te0H
            if [[ "$2" == base ]]; then printf 'g %s\n' Tg0G Tg0H; else printf 'g %s\n' Tg1U Tg1k; fi
            printf 'g %s\n' Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k; printf 'm %s\n' Tm0p Tm1p Tm2p ;;
        m5) printf 's %s\n' Tp00 Tp04 Tp08 Tp0C Tp0G Tp0K
            printf 'p %s\n' Tp0O Tp0R Tp0U Tp0X Tp0a Tp0d Tp0g Tp0j Tp0m Tp0p Tp0u Tp0y
            printf 'g %s\n' Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g ;;
        m6) printf 's %s\n' Tp0j Tp0g Tp09 Tp07; printf 'p %s\n' Tp0m Tp0L Tp0I Tp0d Tp0E Tp0G Tp0b Tp05
            printf 'e %s\n' Te07 Te08 Te09 Te0c Te0h Te0i
            printf 'g %s\n' Tg1e Tg0d Tg0c Tg0b Tg1c Tg1d Tg07 Tg1f Tg09 Tg0a Tg1g Tg1h ;;
        intel)
            printf 'c %s\n' TC0P TC0D TC0E TC0F TCAD
            for k in 0 1 2 3 4 5 6 7 8 9; do printf 'k %s\n' "TC${k}c" "TC${k}C"; done
            printf 'g %s\n' TCGC TG0D TGDD TG0P
            printf 'b %s\n' TB0T TB1T TB2T; printf 'w %s\n' TW0P
            return 0 ;;
    esac
    printf 'b %s\n' TB0T TB1T TB2T
    printf 'a %s\n' TaLP TaRF
    printf 'd %s\n' TH0x
    printf 'w %s\n' TW0P
}

# sensor_family — PLAT-style family for sensor_table: "m2 pro", "intel"
sensor_family() {
    local name
    [[ "$PLAT_ARCH" == intel ]] && { printf 'intel base'; return 0; }
    name=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
    if [[ "$name" =~ M([0-9]+)(\ (Pro|Max|Ultra))? ]]; then
        printf 'm%s %s' "${BASH_REMATCH[1]}" "$(printf '%s' "${BASH_REMATCH[3]:-base}" | tr '[:upper:]' '[:lower:]')"
    fi
}

# sensors_read — SENS_G[] group letters in display order, SENS_V[] their
# values ("54.1 - 55.0 …"). On Apple silicon a sensor can read a fixed 6.7 or
# 4.6 for a few seconds and then a real value again (LOCAL, M2 Pro 13.2): a
# reading outside 10–130 °C is replaced by the last good one (SENS_LAST) when
# that is at most SENS_HOLD seconds old, or "-", so groups stay on screen
# instead of coming and going. By the clock (SECONDS), not by refreshes: the
# Mac may have slept in between. FAN_AC[] FAN_MN[] FAN_MX[] per fan (whole rpm).
# One osascript call per refresh.
sensors_read() {
    local fam var table g v i n keys=""
    SENS_G=(); SENS_V=(); FAN_AC=(); FAN_MN=(); FAN_MX=()
    read -r fam var <<< "$(sensor_family)"
    [[ -n "$fam" ]] || return 0
    table=$(sensor_table "$fam" "$var")
    while read -r _ v; do keys+=" $v"; done <<< "$table"
    # shellcheck disable=SC2086
    smc_read $keys FNum F0Ac F0Mn F0Mx F1Ac F1Mn F1Mx F2Ac F2Mn F2Mx F3Ac F3Mn F3Mx

    while read -r g v; do
        [[ -n "$v" ]] || continue
        SENS_G[${#SENS_G[@]}]="$g"; SENS_V[${#SENS_V[@]}]="$v"
    done < <(awk -v last="$SENS_LAST" -v since=$(( SECONDS - SENS_HOLD )) 'BEGIN {
            k = split(last, a, " "); for (i = 1; i + 2 <= k; i += 3) if (a[i + 2] >= since) prev[a[i]] = a[i + 1] }
        NR == FNR { if ($3 ~ /^[0-9.]+$/ && $3 >= 10 && $3 <= 130) t[$1] = $3
                    else t[$1] = ($1 in prev) ? prev[$1] : "-"
                    next }
        ($2 in t) { if (!($1 in vals)) order[++n] = $1; vals[$1] = vals[$1] " " t[$2] }
        END { for (i = 1; i <= n; i++) print order[i], substr(vals[order[i]], 2) }' \
        <(printf '%s\n' "$SMC_OUT") <(printf '%s\n' "$table"))
    # A good reading takes the place of the stored one, with the time now.
    SENS_LAST=$(awk -v last="$SENS_LAST" -v now="$SECONDS" 'BEGIN {
            k = split(last, a, " "); for (i = 1; i + 2 <= k; i += 3) { v[a[i]] = a[i + 1]; at[a[i]] = a[i + 2] } }
        $1 ~ /^T/ && $3 ~ /^[0-9.]+$/ && $3 >= 10 && $3 <= 130 { v[$1] = $3; at[$1] = now }
        END { for (x in v) printf "%s %s %d ", x, v[x], at[x] }' <<< "$SMC_OUT")

    n=$(smc_get FNum)
    [[ "$n" =~ ^[0-9]+$ ]] || return 0
    (( n > 4 )) && n=4
    for (( i = 0; i < n; i++ )); do
        FAN_AC[i]=$(smc_rpm "F${i}Ac"); FAN_MN[i]=$(smc_rpm "F${i}Mn"); FAN_MX[i]=$(smc_rpm "F${i}Mx")
    done
    return 0
}

# smc_rpm KEY — a fan speed from the last smc_read as a whole number, or nothing
smc_rpm() {
    awk -v k="$1" '$1 == k { if ($3 ~ /^[0-9]+(\.[0-9]+)?$/) printf "%.0f", $3; exit }' <<< "$SMC_OUT"
}
