# shellcheck shell=bash
# security.sh — Security group, read-only parts. No sudo.

# ---------------------------------------------------------------- shared
# Screens that judge something collect advice while drawing rows, then print
# it under "What to do".
ADV=()
adv() { ADV[${#ADV[@]}]="$1|$2"; }   # adv <colour> <text>

adv_draw() {
    local a
    (( ${ADV_OFF:-0} == 1 )) && return 0   # the report lists advice once
    section "$(t K_adv)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( ${#ADV[@]} == 0 )); then
        ok "$(t K_adv_none)"
        return 0
    fi
    for a in "${ADV[@]}"; do
        finding "${a%%|*}" "${a#*|}"
    done
}

st() { printf '%s%s%s %s' "$1" "$G_DOT" "$C_RESET" "$2"; }   # st <colour> <text>

# view_static <collect fn> <draw fn> — collect (with a note while it runs),
# draw once, wait for Enter.
view_static() {
    if (( UI_COLOR == 1 )); then
        act_open ""
        printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
    fi
    "$1"
    act_open ""
    "$2"
    pause "$(t K_press_enter)"
}

# ---------------------------------------------------------------- status rows
# sec_rows [full] — the short set is reused by the quick check.
sec_rows() {
    local full="${1:-}" d v

    case "$SEC_FV" in
        on)  mon_row "$(t K_sec_fv)" "$(st "$C_GREEN" "$(t K_st_on)")" ;;
        off) mon_row "$(t K_sec_fv)" "$(st "$C_YELLOW" "$(t K_st_off)")"
             adv "$C_YELLOW" "$(t K_fix_fv)" ;;
        *)   mon_row "$(t K_sec_fv)" "$(st "$C_MUTED" "$(t K_st_unknown)")" ;;
    esac

    case "$SEC_FW" in
        1) mon_row "$(t K_sec_fw)" "$(st "$C_GREEN" "$(t K_st_on)")" ;;
        2) mon_row "$(t K_sec_fw)" "$(st "$C_GREEN" "$(t K_sec_fw_all)")" ;;
        0) mon_row "$(t K_sec_fw)" "$(st "$C_YELLOW" "$(t K_st_off)")"
           adv "$C_YELLOW" "$(t K_fix_fw)" ;;
        *) mon_row "$(t K_sec_fw)" "$(st "$C_MUTED" "$(t K_st_unknown)")" ;;
    esac
    if [[ -n "$full" && -n "$SEC_STEALTH" ]]; then
        [[ "$SEC_STEALTH" == on ]] && v="$(t K_st_on)" || v="$(t K_st_off)"
        mon_row "$(t K_sec_stealth)" "$v"
    fi

    case "$SEC_GK" in
        on)  mon_row "$(t K_sec_gk)" "$(st "$C_GREEN" "$(t K_st_on)")" ;;
        off) mon_row "$(t K_sec_gk)" "$(st "$C_RED" "$(t K_st_off)")"
             adv "$C_RED" "$(t K_fix_gk)" ;;
        *)   mon_row "$(t K_sec_gk)" "$(st "$C_MUTED" "$(t K_st_unknown)")" ;;
    esac
    case "$SEC_SIP" in
        on)  mon_row "$(t K_sec_sip)" "$(st "$C_GREEN" "$(t K_st_on)")" ;;
        off) mon_row "$(t K_sec_sip)" "$(st "$C_RED" "$(t K_st_off)")"
             adv "$C_RED" "$(t K_fix_sip)" ;;
        *)   mon_row "$(t K_sec_sip)" "$(st "$C_MUTED" "$(t K_st_unknown)")" ;;
    esac

    if [[ -n "$full" ]]; then
        if [[ -n "$SEC_XP_VER" && "$SEC_XP_DATE" =~ ^[0-9]+$ ]]; then
            d=$(days_since "$SEC_XP_DATE")
            v="$SEC_XP_VER $G_SEP $(printf "$(t K_ago)" "$(fmt_day "$SEC_XP_DATE")" "$d")"
            if (( d > 90 )); then
                mon_row "$(t K_sec_xp)" "$(st "$C_YELLOW" "$v")"
            else
                mon_row "$(t K_sec_xp)" "$(st "$C_GREEN" "$v")"
            fi
        else
            mon_row "$(t K_sec_xp)" "${SEC_XP_VER:-$(t K_st_unknown)}"
        fi
    fi

    # Unset keys mean the macOS default, which is on.
    if [[ "$SEC_AU_ConfigDataInstall" == 0 || "$SEC_AU_CriticalUpdateInstall" == 0 ]]; then
        mon_row "$(t K_sec_data)" "$(st "$C_YELLOW" "$(t K_st_off)")"
        adv "$C_YELLOW" "$(t K_fix_data)"
    else
        mon_row "$(t K_sec_data)" "$(st "$C_GREEN" "$(t K_st_auto)")"
    fi

    if [[ -n "$full" ]]; then
        if [[ "$SEC_AU_AutomaticCheckEnabled" == 0 ]]; then
            mon_row "$(t K_sec_check)" "$(st "$C_YELLOW" "$(t K_st_off)")"
            adv "$C_YELLOW" "$(t K_fix_check)"
        else
            mon_row "$(t K_sec_check)" "$(st "$C_GREEN" "$(t K_st_on)")"
        fi
        case "$SEC_ALOCK" in
            on)  mon_row "$(t K_sec_alock)" "$(t K_st_on)" ;;
            off) mon_row "$(t K_sec_alock)" "$(t K_st_off)" ;;
        esac
    fi
    return 0
}

sec_draw() {
    ADV=()
    sec_rows full
    printf '\n'
    note "$(t K_sec_todo)"
    adv_draw
}

screen_secstat() { view_static sec_read sec_draw; }
