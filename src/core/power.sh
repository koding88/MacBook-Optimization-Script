# shellcheck shell=bash
# power.sh — read-only collectors for the Power & battery group. No sudo.
# Sources: research_notes/Xác minh trực tuyến/aldente_tgpro.md (battery fields,
# SMC charge keys) and new_features_pain_points.md §1 (sleep).

# ---------------------------------------------------------------- power flow
# io_top <ioreg text> <key> — a top-level value ("Voltage" = 12648 → 12648)
# printf |, not <<<: bash 3.2 writes here-strings to a temp file, and the
# battery text holds its serial number.
io_top() { printf '%s\n' "$1" | awk -v k="\"$2\"" '$1 == k && $2 == "=" { print $3; exit }'; }

# io_sub <ioreg text> <dict> <key> — a value inside a one-line dict
io_sub() {
    awk -v d="\"$2\"" -v k="\"$3\"=" '$1 == d && $2 == "=" {
        i = index($0, k); if (!i) exit
        s = substr($0, i + length(k)); sub(/[,}].*/, "", s); print s; exit }' <(printf '%s\n' "$1")
}

# flow_read — FL_EXT (1 on power), FL_CHG (1 charging), FL_HW (% from the raw
# capacity, what the battery itself reports), FL_BATT_W (signed: + charging,
# − discharging), FL_ADAPTER_W (rating), FL_IN_W / FL_LOAD_W (Apple silicon
# telemetry, empty elsewhere), FL_NCR (NotChargingReason, 0 = none).
# Never reads BatteryData: it holds the battery serial number.
flow_read() {
    local io v a cur max
    io=$(ioreg -rn AppleSmartBattery -w0 2>/dev/null | sed 's/^[ |+-]*//')
    FL_EXT=0; FL_CHG=0
    [[ "$(io_top "$io" ExternalConnected)" == Yes ]] && FL_EXT=1
    [[ "$(io_top "$io" IsCharging)" == Yes ]] && FL_CHG=1

    cur=$(io_top "$io" AppleRawCurrentCapacity); max=$(io_top "$io" AppleRawMaxCapacity)
    if [[ -z "$cur" ]]; then   # Intel: these are mAh
        cur=$(io_top "$io" CurrentCapacity); max=$(io_top "$io" MaxCapacity)
    fi
    FL_HW=""
    [[ "$cur" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ ]] && (( max > 0 )) && FL_HW=$(( (cur * 100 + max / 2) / max ))
    (( ${FL_HW:-0} > 100 )) && FL_HW=100

    # Amperage is a 64-bit unsigned field; bash arithmetic gives it its sign.
    v=$(io_top "$io" Voltage); a=$(io_top "$io" Amperage)
    FL_BATT_W=""
    if [[ "$v" =~ ^[0-9]+$ && "$a" =~ ^[0-9]+$ ]]; then
        a=$(( a ))
        FL_BATT_W=$(awk -v v="$v" -v a="$a" 'BEGIN { printf "%.1f", v * a / 1000000 }')
    fi

    FL_ADAPTER_W=$(io_sub "$io" AdapterDetails Watts)
    [[ "$FL_ADAPTER_W" =~ ^[0-9]+$ ]] || FL_ADAPTER_W=""
    FL_IN_W=""; FL_LOAD_W=""
    v=$(io_sub "$io" PowerTelemetryData SystemPowerIn)
    [[ "$v" =~ ^[0-9]+$ ]] && FL_IN_W=$(awk -v m="$v" 'BEGIN { printf "%.1f", m / 1000 }')
    v=$(io_sub "$io" PowerTelemetryData SystemLoad)
    [[ "$v" =~ ^[0-9]+$ ]] && FL_LOAD_W=$(awk -v m="$v" 'BEGIN { printf "%.1f", m / 1000 }')
    FL_NCR=$(io_sub "$io" ChargerData NotChargingReason)
    [[ "$FL_NCR" =~ ^[0-9]+$ ]] || FL_NCR=0
    return 0
}

# ---------------------------------------------------------------- charge limit
# CHG_LIMIT     a limit below 100 that is set, empty, or "?" when macOS has a
#               battlimit report we could not read
# CHG_BY        native (macOS Charge Limit, 26.4+) | bclm (Intel BCLM) |
#               chwa (the 80 % flag bclm sets on Apple silicon)
# CHG_BLOCKED   1 when charging is switched off in the SMC (CH0B/CH0C/CHTE),
#               which is what AlDente-style tools do on Apple silicon
# CHG_NOAC      1 when the adapter input is switched off (CHIE), what those
#               tools use on firmware where the CH0B/CHTE keys are gone
# CHG_LED       green | orange | "" (MagSafe light: ACLC 3 / 4)
chg_read() {
    local out v
    CHG_LIMIT=""; CHG_BY=""; CHG_BLOCKED=0; CHG_NOAC=0; CHG_LED=""

    # Exists from macOS 26.4 (FACT for 27, aldente_tgpro §2.3); "unhandled
    # argument" before. The field name comes from battery PR #480, so an
    # answer we cannot parse is "unknown", never "no limit".
    # Charge Limit exists only on Apple silicon (Apple 102338); Intel uses BCLM.
    if [[ "$PLAT_ARCH" == as ]] && out=$(pmset -g battlimit 2>/dev/null); then
        if [[ "$out" =~ chargeSocLimitSoc[^0-9]*([0-9]+) ]]; then
            (( 10#${BASH_REMATCH[1]} < 100 )) && { CHG_LIMIT="${BASH_REMATCH[1]}"; CHG_BY=native; }
        elif [[ "$out" != *nhandled* ]]; then
            CHG_LIMIT="?"
        fi
    fi

    smc_read CH0B CH0C CHTE CHIE CHWA BCLM ACLC
    v=$(smc_get BCLM)
    if [[ -z "$CHG_LIMIT" && "$v" =~ ^[0-9]+$ ]] && (( v > 0 && v < 100 )); then
        CHG_LIMIT="$v"; CHG_BY=bclm
    fi
    if [[ -z "$CHG_LIMIT" && "$(smc_get CHWA)" == 01 ]]; then
        CHG_LIMIT=80; CHG_BY=chwa
    fi
    v="$(smc_get CH0B)$(smc_get CH0C)"
    [[ -n "${v//0/}" ]] && CHG_BLOCKED=1
    v=$(smc_get CHTE)
    [[ "$v" =~ ^[0-9]+$ ]] && (( v != 0 )) && CHG_BLOCKED=1
    v=$(smc_get CHIE)
    [[ -n "${v//0/}" ]] && CHG_NOAC=1
    case "$(smc_get ACLC)" in
        3) CHG_LED=green ;;
        4) CHG_LED=orange ;;
    esac
    return 0
}

# ---------------------------------------------------------------- sleep
# aw_read — what keeps the Mac (or its display) awake, from `pmset -g
# assertions` (no sudo). AW_KIND[] sys|disp, AW_PROC[], AW_DUR[], AW_WHAT[],
# AW_FOR[] (the app coreaudiod holds it for, when named). powerd's own
# "display is on" assertion and UserIsActive are normal and left out.
aw_read() {
    local line kind proc dur what n pid name kept=0
    AW_KIND=(); AW_PROC=(); AW_DUR=(); AW_WHAT=(); AW_FOR=()
    while IFS= read -r line; do
        if [[ "$line" =~ ^[[:space:]]*pid\ [0-9]+\((.+)\):\ \[[^]]*\]\ ([0-9:]+)\ ([A-Za-z]+)\ named:\ \"(.*)\" ]]; then
            proc="${BASH_REMATCH[1]}"; dur="${BASH_REMATCH[2]}"
            kind="${BASH_REMATCH[3]}"; what="${BASH_REMATCH[4]}"
            case "$kind" in
                PreventUserIdleSystemSleep|PreventSystemSleep|NoIdleSleepAssertion) kind=sys ;;
                PreventUserIdleDisplaySleep|NoDisplaySleepAssertion)                kind=disp ;;
                *) kind="" ;;
            esac
            [[ "$proc" == powerd && "$what" == *"display is on"* ]] && kind=""
            kept=0
            [[ -n "$kind" ]] || continue
            kept=1
            n=${#AW_PROC[@]}
            AW_KIND[n]="$kind"; AW_PROC[n]="$proc"; AW_DUR[n]="$dur"
            AW_WHAT[n]="$what"; AW_FOR[n]=""
        elif [[ "$line" =~ Created\ for\ PID:\ ([0-9]+) ]] && (( kept == 1 )); then
            pid="${BASH_REMATCH[1]}"
            name=$(ps -o comm= -p "$pid" 2>/dev/null)
            AW_FOR[${#AW_PROC[@]} - 1]="${name##*/}"
        fi
    done < <(pmset -g assertions 2>/dev/null)

    # The last wake, straight from the kernel (no log search).
    WAKE_REASON=$(sysctl -n kern.wakereason 2>/dev/null)
    WAKE_AT=""; SLEEP_AT=""
    # 0 means it has not happened since startup.
    [[ "$(sysctl -n kern.waketime 2>/dev/null)" =~ \{\ sec\ =\ ([0-9]+), ]] \
        && (( 10#${BASH_REMATCH[1]} > 0 )) && WAKE_AT="${BASH_REMATCH[1]}"
    [[ "$(sysctl -n kern.sleeptime 2>/dev/null)" =~ \{\ sec\ =\ ([0-9]+), ]] \
        && (( 10#${BASH_REMATCH[1]} > 0 )) && SLEEP_AT="${BASH_REMATCH[1]}"
    return 0
}

# wake_explain <reason> — an i18n key for the usual wake sources, or nothing.
# Matched by the words in the kernel string; not every code is documented.
wake_explain() {
    case "$1" in
        *[Ll]id*)                                printf K_wk_lid ;;
        *USB-C_plug*)                            printf K_wk_usbc ;;
        *AC*[Aa]ttach*|*ACAttach*)               printf K_wk_power ;;
        *[Pp][Ww][Rr][Bb]*|*[Bb]utton*)          printf K_wk_button ;;
        *wifi*|*[Ww]i[Ff]i*|*[Bb]luetooth*)       printf K_wk_net ;;
        *[Rr][Tt][Cc]*|*[Mm]aintenance*)         printf K_wk_timer ;;
        *[Kk]eyboard*|*HID*|*[Tt]rackpad*)       printf K_wk_input ;;
    esac
}
