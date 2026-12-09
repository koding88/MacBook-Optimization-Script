# shellcheck shell=bash
# power.sh — Power & battery group, read-only parts. No sudo.

# ---------------------------------------------------------------- battery
pw_batt_collect() { batt_read; flow_read; chg_read; chg_svc_read; }

# chg_above_note — above macopt's limit the battery waits: nothing drains it
# while plugged in (by decision: no discharge), so say so.
chg_above_note() {
    local pct
    (( CHG_SVC == 1 )) && [[ "$CHG_SVC_LIMIT" =~ ^[0-9]+$ ]] || return 0
    pct=$(sys_batt_pct)
    [[ "$pct" =~ ^[0-9]+$ ]] && (( pct > CHG_SVC_LIMIT )) || return 0
    finding "$C_BLUE" "$(printf "$(t K_cl_above)" "$pct" "$CHG_SVC_LIMIT")"
}

pw_batt_draw() {
    local v by

    mon_batt_rows
    [[ -n "$FL_HW" ]] && mon_row "$(t K_pw_hw)" "$FL_HW%"

    section "$(t K_pw_flow)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( FL_EXT == 1 )); then
        v="${FL_ADAPTER_W:+$FL_ADAPTER_W W}"
        [[ -n "$FL_IN_W" ]] && v+="${v:+ $G_SEP }$(printf "$(t K_pw_in)" "$FL_IN_W")"
        mon_row "$(t K_pw_adapter)" "${v:-$(t K_st_on)}"
    else
        mon_row "$(t K_pw_adapter)" "${C_MUTED}$(t K_pw_unplugged)${C_RESET}"
    fi
    [[ -n "$FL_LOAD_W" ]] && mon_row "$(t K_pw_load)" "$FL_LOAD_W W"
    if [[ -n "$FL_BATT_W" ]]; then
        case "$FL_BATT_W" in
            0.0|-0.0)    v="0 W" ;;
            -*)          v="$FL_BATT_W W $G_SEP $(t K_pw_out)" ;;
            *)           v="+$FL_BATT_W W $G_SEP $(t K_pw_into)" ;;
        esac
        mon_row "$(t K_pw_battery)" "$v"
    fi
    # macopt's own pause explains itself below; other codes are shown in hex,
    # the way they are built (one bit per reason).
    if (( FL_EXT == 1 && FL_CHG == 0 && FL_NCR != 0 )) && ! (( CHG_SVC == 1 && CHG_BLOCKED == 1 )); then
        v="$FL_NCR"
        (( ${#v} <= 18 )) && v=$(printf '0x%x' "$FL_NCR")
        mon_row "$(t K_pw_ncr)" "${C_MUTED}$(printf "$(t K_pw_ncr_v)" "$v")${C_RESET}"
    fi

    section "$(t K_pw_limit)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( CHG_SVC == 1 )) && [[ "$CHG_BY" != native ]]; then
        mon_row "$(t K_pw_limit_row)" "${CHG_SVC_LIMIT:-?}% ${C_MUTED}(macopt)${C_RESET}"
    elif [[ "$CHG_LIMIT" == "?" ]]; then
        mon_row "$(t K_pw_limit_row)" "${C_MUTED}$(t K_st_unknown)${C_RESET}"
    elif [[ -n "$CHG_LIMIT" ]]; then
        case "$CHG_BY" in
            native) by="$(t K_pw_by_native)" ;;
            bclm)   by="BCLM" ;;
            chwa)   by="bclm" ;;
        esac
        mon_row "$(t K_pw_limit_row)" "$CHG_LIMIT% ${C_MUTED}($by)${C_RESET}"
    else
        mon_row "$(t K_pw_limit_row)" "$(t K_pw_limit_none)"
    fi
    if (( CHG_BLOCKED == 1 )) && [[ "$CHG_BY" != native ]]; then
        # Paused, and nothing left to resume it below the limit: not green.
        if (( CHG_SVC == 1 )) && [[ "$CHG_SVC_STATE" == off || "$CHG_SVC_STATE" == fail ]]; then
            mon_row "$(t K_pw_charging)" "$(st "$C_YELLOW" "$(t K_cl_stuck)")"
        elif (( CHG_SVC == 1 )); then
            mon_row "$(t K_pw_charging)" "$(st "$C_GREEN" "$(t K_cl_paused)")"
        else
            mon_row "$(t K_pw_charging)" "$(st "$C_YELLOW" "$(t K_pw_blocked)")"
        fi
    fi
    # Upgraded to 26.4+ with macopt's service still there: two limiters.
    (( CHG_SVC == 1 && PLAT_OS >= 2604 )) && [[ "$PLAT_ARCH" == as ]] && finding "$C_YELLOW" "$(t K_cl_native_svc_b)"
    (( CHG_NOAC == 1 )) && mon_row "$(t K_pw_input)" "$(st "$C_YELLOW" "$(t K_pw_noac)")"
    # ACLC is read even without a cable; its meaning then is not known.
    (( FL_EXT == 1 )) && case "$CHG_LED" in
        green)  mon_row "MagSafe" "$(st "$C_GREEN" "$(t K_pw_led_green)")" ;;
        orange) mon_row "MagSafe" "$(st "$C_YELLOW" "$(t K_pw_led_orange)")" ;;
    esac
    chg_above_note
    printf '\n'
    note "$(t K_pw_obc)"
    note "$(t K_bat_note)"
}

screen_batt() { mon_live pw_batt_collect pw_batt_draw 3; }

# ---------------------------------------------------------------- why it stays awake
aw_collect() { aw_read; top_read power; }

# aw_line <index> — one assertion: the process, how long, and why
aw_line() {
    local i="$1" why
    case "${AW_PROC[i]}" in
        coreaudiod) why="$(t K_aw_audio)${AW_FOR[i]:+ ($(printf "$(t K_aw_for)" "${AW_FOR[i]}"))}" ;;
        sharingd)   why="$(t K_aw_handoff)" ;;
        *)          why="${AW_WHAT[i]}" ;;
    esac
    printf '  %s%s%s %s%s%s  %s\n' "$C_YELLOW" "$G_DOT" "$C_RESET" \
        "$C_BOLD" "$(trunc_text "$(( W - 16 ))" "${AW_PROC[i]}")" "$C_RESET" "${AW_DUR[i]}"
    printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$why")" "$C_RESET"
}

aw_draw() {
    local i n key kind

    for kind in sys disp; do
        section "$(t "K_aw_$kind")" "${C_HUE[CUR_G]}"
        printf '\n'
        n=0
        for (( i = 0; i < ${#AW_PROC[@]}; i++ )); do
            [[ "${AW_KIND[i]}" == "$kind" ]] || continue
            aw_line "$i"
            n=$(( n + 1 ))
        done
        (( n == 0 )) && ok "$(t K_aw_none)"
    done

    section "$(t K_aw_wake)" "${C_HUE[CUR_G]}"
    printf '\n'
    [[ -n "$SLEEP_AT" ]] && mon_row "$(t K_aw_slept)" "$(date -r "$SLEEP_AT" '+%d/%m %H:%M')"
    [[ -n "$WAKE_AT" ]] && mon_row "$(t K_aw_woke)" "$(date -r "$WAKE_AT" '+%d/%m %H:%M')"
    if [[ -n "$WAKE_REASON" ]]; then
        key=$(wake_explain "$WAKE_REASON")
        mon_row "$(t K_aw_reason)" "${key:+$(t "$key") }${C_MUTED}($WAKE_REASON)${C_RESET}"
    fi

    section "$(t K_aw_power)" "${C_HUE[CUR_G]}"
    printf '\n'
    for (( i = 0; i < ${#TOP_PCT[@]}; i++ )); do
        printf '  %s%6s%s  %s\n' "$C_BOLD" "${TOP_PCT[i]}" "$C_RESET" \
            "$(trunc_text "$(( W - 12 ))" "${TOP_CMD[i]}")"
    done
    printf '\n'
    note "$(t K_aw_note)"
}

screen_awake() { view_static aw_collect aw_draw; }

# ---------------------------------------------------------------- SMC / NVRAM guide
# Apple 102605 (SMC) and 102603 (startup keys). Only prints; changes nothing.
smc_collect() { sec_read; }

smc_draw() {
    local laptop=0
    (( PLAT_BATT == 1 )) && laptop=1

    if [[ "$PLAT_ARCH" == as ]]; then
        mon_row "$(t K_smc_type)" "$(t K_smc_t_as)"
        printf '\n'
        note "$(t K_smc_as)"
    elif (( SEC_T2 == 1 )); then
        mon_row "$(t K_smc_type)" "$(t K_smc_t_t2)"
        printf '\n'
        if (( laptop == 1 )); then
            note "$(t K_smc_t2_1)"
            note "$(t K_smc_t2_2)"
        else
            note "$(t K_smc_desk)"
        fi
    else
        mon_row "$(t K_smc_type)" "$(t K_smc_t_old)"
        printf '\n'
        if (( laptop == 1 )); then
            note "$(t K_smc_old)"
        else
            note "$(t K_smc_desk)"
        fi
    fi

    section "NVRAM" "${C_HUE[CUR_G]}"
    printf '\n'
    if [[ "$PLAT_ARCH" == as ]]; then
        note "$(t K_nvram_as)"
    else
        note "$(t K_nvram_intel)"
    fi
    printf '\n'
    note "$(t K_smc_when)"
}

screen_smc() { view_static smc_collect smc_draw; }
