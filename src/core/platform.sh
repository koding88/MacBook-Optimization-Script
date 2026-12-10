# shellcheck shell=bash
# platform.sh — what this Mac is, read once without sudo, and the rules that
# grey out menu items this Mac cannot run.

# PLAT_ARCH  as | intel   (hw.optional.arm64 stays 1 under Rosetta)
# PLAT_OS    major*100 + minor: 10.15 -> 1015, 13.2 -> 1302, 26.4 -> 2604
# PLAT_BATT  1 when there is an internal battery
plat_init() {
    local v major minor
    if [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" == "1" ]]; then
        PLAT_ARCH=as
    else
        PLAT_ARCH=intel
    fi

    v=$(sw_vers -productVersion 2>/dev/null)
    IFS=. read -r major minor _ <<< "$v"
    [[ "$major" =~ ^[0-9]+$ ]] || major=0
    [[ "$minor" =~ ^[0-9]+$ ]] || minor=0
    PLAT_OS=$(( 10#$major * 100 + 10#$minor ))

    PLAT_BATT=0
    pmset -g batt 2>/dev/null | grep -q InternalBattery && PLAT_BATT=1
    return 0
}

# plat_os_label <PLAT_OS-style number> — 1500 -> "15", 2604 -> "26.4"
plat_os_label() {
    local major=$(( $1 / 100 )) minor=$(( $1 % 100 ))
    if (( minor == 0 )); then
        printf '%s' "$major"
    else
        printf '%s.%s' "$major" "$minor"
    fi
}

# item_req <tokens> — 0 when this Mac can run the item. Otherwise REQ_WHY holds
# the reason shown in place of the description. Tokens are checked in order:
#   as | intel | batt     chip or hardware
#   min:1500              macOS 15.0 or later
#   upto:14               macOS 14.x or earlier
#   (min:1400 upto:14 together: one version, said as "macOS 14 only";
#   docs/research/verification/menubar_spacing.md)
#   cmd:<name>            the command exists
#   autoboot              a laptop: Intel 2016+, or Apple silicon on macOS 15+
#   lpm                   pmset has Low Power Mode (lowpowermode or powermode)
#   sms                   pmset knows the Sudden Motion Sensor (HDD laptops)
#   todo                  not built yet
item_req() {
    local tok n
    REQ_WHY=""
    for tok in $1; do
        case "$tok" in
            as)
                [[ "$PLAT_ARCH" == as ]] || { REQ_WHY="$(t K_why_as)"; return 1; } ;;
            intel)
                [[ "$PLAT_ARCH" == intel ]] || { REQ_WHY="$(t K_why_intel)"; return 1; } ;;
            batt)
                (( PLAT_BATT == 1 )) || { REQ_WHY="$(t K_why_batt)"; return 1; } ;;
            min:*)
                n="${tok#min:}"
                if (( PLAT_OS < n )); then
                    if (( n % 100 == 0 )) && [[ " $1 " == *" upto:$(( n / 100 )) "* ]]; then
                        printf -v REQ_WHY "$(t K_why_os_only)" "$(( n / 100 ))"
                    else
                        printf -v REQ_WHY "$(t K_why_os_min)" "$(plat_os_label "$n")"
                    fi
                    return 1
                fi ;;
            upto:*)
                n="${tok#upto:}"
                if (( PLAT_OS >= (n + 1) * 100 )); then
                    if [[ " $1 " == *" min:${n}00 "* ]]; then
                        printf -v REQ_WHY "$(t K_why_os_only)" "$n"
                    else
                        printf -v REQ_WHY "$(t K_why_os_max)" "$n"
                    fi
                    return 1
                fi ;;
            cmd:*)
                if ! command -v "${tok#cmd:}" >/dev/null 2>&1; then
                    printf -v REQ_WHY "$(t K_why_cmd)" "${tok#cmd:}"
                    return 1
                fi ;;
            autoboot)
                (( PLAT_BATT == 1 )) || { REQ_WHY="$(t K_why_batt)"; return 1; }
                if [[ "$PLAT_ARCH" == as ]]; then
                    if (( PLAT_OS < 1500 )); then
                        printf -v REQ_WHY "$(t K_why_os_min)" "15"
                        return 1
                    fi
                else
                    # The feature came with the 2016 MacBook Pro and the 2017 MacBook.
                    case "$(sysctl -n hw.model 2>/dev/null)" in
                        MacBookPro1[3-9],*|MacBookPro[2-9][0-9],*|MacBook10,*) ;;
                        *) REQ_WHY="$(t K_why_autoboot)"; return 1 ;;
                    esac
                fi ;;
            lpm)
                if [[ -z "${PLAT_LPM:-}" ]]; then
                    PLAT_LPM=0
                    pmset -g custom 2>/dev/null | grep -Eq '^[[:space:]]*(low)?powermode[[:space:]]' && PLAT_LPM=1
                fi
                if (( PLAT_LPM == 0 )); then
                    if (( PLAT_OS < 1200 )); then
                        printf -v REQ_WHY "$(t K_why_os_min)" "12"
                    else
                        REQ_WHY="$(t K_why_lpm)"
                    fi
                    return 1
                fi ;;
            sms)
                if [[ -z "${PLAT_SMS:-}" ]]; then
                    PLAT_SMS=0
                    pmset -g cap 2>/dev/null | grep -qw sms && PLAT_SMS=1
                fi
                (( PLAT_SMS == 1 )) || { REQ_WHY="$(t K_why_sms)"; return 1; } ;;
            todo)
                REQ_WHY="$(t K_why_todo)"; return 1 ;;
        esac
    done
    return 0
}
