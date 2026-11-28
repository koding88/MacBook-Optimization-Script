# shellcheck shell=bash
# smc.sh — read-only SMC values through src/jxa/smc.js (no root, no writes).
# Research and the local test: research_notes/Xác minh trực tuyến/aldente_tgpro.md §1.

SMC_JS="$MACOPT_ROOT/src/jxa/smc.js"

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

# smc_temps — "KEY VALUE" for every temperature key with a plausible value
smc_temps() {
    osascript -l JavaScript "$SMC_JS" temps 2>/dev/null
}

# ---------------------------------------------------------------- sensors
# Which temperature key is which, per chip family, in display order. Names
# and keys follow Stats (MIT, Modules/Sensors/values.swift). A key not in the
# table is not shown: its meaning is unknown. Groups: s super cores, p
# performance cores, e efficiency cores, c CPU (Intel), g GPU, m memory,
# b battery, a airflow, d SSD, w Wi-Fi.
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
            for k in 0 1 2 3 4 5 6 7 8 9; do printf 'p %s\n' "TC${k}c" "TC${k}C"; done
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
# values ("54.1 55.0 …"); FAN_AC[] FAN_MN[] FAN_MX[] per fan (rpm).
sensors_read() {
    local fam var line g v i n
    SENS_G=(); SENS_V=(); FAN_AC=(); FAN_MN=(); FAN_MX=()
    read -r fam var <<< "$(sensor_family)"
    [[ -n "$fam" ]] || return 0
    while read -r g v; do
        [[ -n "$v" ]] || continue
        SENS_G[${#SENS_G[@]}]="$g"; SENS_V[${#SENS_V[@]}]="$v"
    done < <(awk 'NR == FNR { t[$1] = $2; next }
        ($2 in t) { if (!($1 in vals)) order[++n] = $1; vals[$1] = vals[$1] " " t[$2] }
        END { for (i = 1; i <= n; i++) print order[i], substr(vals[order[i]], 2) }' \
        <(smc_temps) <(sensor_table "$fam" "$var"))

    smc_read FNum
    n=$(smc_get FNum)
    [[ "$n" =~ ^[0-9]+$ ]] || return 0
    (( n > 4 )) && n=4
    for (( i = 0; i < n; i++ )); do
        smc_read "F${i}Ac" "F${i}Mn" "F${i}Mx"
        FAN_AC[i]=$(smc_get "F${i}Ac"); FAN_MN[i]=$(smc_get "F${i}Mn"); FAN_MX[i]=$(smc_get "F${i}Mx")
    done
    return 0
}
