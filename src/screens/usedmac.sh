# shellcheck shell=bash
# usedmac.sh — "Used Mac check": hardware counters that are hard to fake, read
# without sudo, and flags to ask the seller about. Signals, never proof.
# Design and flags: docs/research/verification/used_mac_inspection.md §6.

# Thresholds (rules of thumb, easy to change)
UM_NEW_BATT_MONTHS=24      # F1 battery this much younger than the model
UM_OLD_BATT_MONTHS=6       # F2 battery older than the model by more than this
UM_SER_GAP_MONTHS=12       # F2 battery counter vs battery serial
UM_LOW_CYC=100             # F3 few cycles…
UM_LOW_HEALTH=85           # F3 …but this worn
UM_FDW_MANY=50             # F4 full-drive writes…
UM_FDW_FEW_CYC=50          # F4 …with this few cycles
UM_SETUP_GAP_MONTHS=3      # F6 setup this long after first use: erased

um_collect() {
    um_model_read
    smart_read
    sec_read
    mdm_read
    (( PLAT_BATT == 1 )) && batt_read
    # Also without a battery: it sets every BA_* (empty) the flags read.
    batt_age_read
    UM_SETUP=$(um_setup_date)
    return 0
}

um_month() { date -r "$1" '+%Y %m' 2>/dev/null | awk '{ print $1 * 12 + $2 }'; }   # epoch → months
um_my() { date -r "$1" '+%m/%Y' 2>/dev/null; }

# um_disk <solid state> <bytes> <model> — the title of one disk's part
um_disk() {
    local v=SSD
    [[ "$1" == No ]] && v="$(t K_stat_disk)"
    section "$v${3:+ $G_SEP $(cc_disp "$3")}${2:+ $G_SEP $(fmt_bytes "$2" 1000)}" "${C_HUE[CUR_G]}"
    printf '\n'
}

# um_smart <SMART status> <advice key> — its row; the advice when it fails
um_smart() {
    case "$1" in
        Verified) mon_row "SMART" "$(st "$C_GREEN" "$(t K_disk_ok)")" ;;
        Failing)  mon_row "SMART" "$(st "$C_RED" "$(t K_disk_failing)")"; adv "$C_RED" "$(t "$2")" ;;
        *)        mon_row "SMART" "${C_MUTED}${1:-$(t K_st_unknown)}${C_RESET}" ;;
    esac
}

um_draw() {
    local v tb fdw health="" model_lo="" model_hi="" start_m="" ser_m="" setup_m="" now_m newest gap=0
    local i solid status bytes model

    ADV=()
    now_m=$(um_month "$(date +%s)")
    # A name with only the year spans January to December.
    if [[ -n "$UM_YEAR" ]]; then
        model_lo=$(( UM_YEAR * 12 + ${UM_MONTH:-1} ))
        model_hi=$(( UM_YEAR * 12 + ${UM_MONTH:-12} ))
    fi

    # ---- the Mac
    section "$(t K_um_mac)" "${C_HUE[CUR_G]}"
    printf '\n'
    mon_row "$(t K_um_model)" "${UM_NAME:-$UM_ID}"
    mon_row "$(t K_um_id)" "$UM_ID $G_SEP $(sys_chip)"
    mon_row "macOS" "$(sw_vers -productVersion 2>/dev/null)"

    # ---- locks and management
    section "$(t K_um_locks)" "${C_HUE[CUR_G]}"
    printf '\n'
    case "$SEC_ALOCK" in
        on)  mon_row "$(t K_sec_alock)" "$(st "$C_RED" "$(t K_st_on)")"; adv "$C_RED" "$(t K_um_f9_lock)" ;;
        off) mon_row "$(t K_sec_alock)" "$(st "$C_GREEN" "$(t K_st_off)")" ;;
        *)   mon_row "$(t K_sec_alock)" "${C_MUTED}$(t K_um_na)${C_RESET}" ;;
    esac
    if [[ "$MDM_ENROLLED" == yes || "$MDM_DEP" == yes ]]; then
        mon_row "MDM / DEP" "$(st "$C_RED" "$(t K_yes)")"; adv "$C_RED" "$(t K_um_f9_mdm)"
    elif [[ "$MDM_ENROLLED" == no && "$MDM_DEP" == no ]]; then
        mon_row "MDM / DEP" "$(st "$C_GREEN" "$(t K_no)")"
    else
        mon_row "MDM / DEP" "${C_MUTED}$(t K_st_unknown)${C_RESET}"; gap=1
    fi
    # The same markers Security › MDM reads: assigned in Apple Business
    # Manager but not enrolled yet, or what bypass tools leave behind.
    if mdm_has_trace .cloudConfigHasActivationRecord || mdm_has_trace .cloudConfigRecordFound; then
        [[ "$MDM_DEP" == yes ]] || adv "$C_YELLOW" "$(t K_fix_mdm_record)"
    fi
    if (( MDM_HOSTS > 0 )) && [[ "$MDM_DEP" != yes ]] \
        && mdm_has_trace .cloudConfigRecordNotFound && mdm_has_trace .cloudConfigProfileInstalled; then
        adv "$C_YELLOW" "$(t K_fix_mdm_bypass)"
    fi
    if (( MDM_HOSTS > 0 )); then
        mon_row "/etc/hosts" "$(st "$C_YELLOW" "$(printf "$(t K_mdm_hosts_n)" "$MDM_HOSTS")")"
        adv "$C_YELLOW" "$(t K_um_f9_hosts)"
    fi
    case "$SEC_SIP" in
        off)    mon_row "SIP" "$(st "$C_YELLOW" "$(t K_st_off)")"; adv "$C_YELLOW" "$(t K_um_f9_sip)" ;;
        custom) mon_row "SIP" "$(st "$C_YELLOW" "$(t K_sec_sip_custom)")"; adv "$C_YELLOW" "$(t K_um_f9_sip_part)" ;;
        on)     mon_row "SIP" "$(st "$C_GREEN" "$(t K_st_on)")" ;;
    esac

    # ---- SSD, or the hard disk of a Mac without one
    um_disk "$SSD_SOLID" "$SSD_BYTES" "$SSD_MODEL"
    if (( SM_OK == 1 )); then
        [[ "$SSD_STATUS" == Failing ]] && um_smart Failing K_um_f7
        if (( SM_critical_warning != 0 || SM_media_errors > 0 || SM_percent_used >= 80 )) \
            || { [[ -n "$SM_spare_threshold" ]] && (( SM_spare < SM_spare_threshold )); }; then
            v=$(printf "$(t K_um_ssd_h)" "$SM_percent_used" "$SM_spare" "$SM_media_errors")
            # Media errors get a row of their own: the end of this one is cut
            # in a narrow window.
            (( SM_media_errors > 0 )) && v="${v% · *}"
            mon_row "$(t K_um_ssd_health)" "$(st "$C_RED" "$v")"
            (( SM_media_errors > 0 )) && mon_row "$(t K_um_ssd_err)" "$(st "$C_RED" "$SM_media_errors")"
            adv "$C_RED" "$(t K_um_f7)"
        else
            mon_row "$(t K_um_ssd_health)" "$(st "$C_GREEN" "$(printf "$(t K_um_ssd_h)" "$SM_percent_used" "$SM_spare" "$SM_media_errors")")"
        fi
        tb=$(fmt_bytes "$(awk -v u="$SM_data_units_written" 'BEGIN { printf "%.0f", u * 512000 }')" 1000)
        fdw=""
        [[ "$SSD_BYTES" =~ ^[0-9]+$ ]] && (( SSD_BYTES > 0 )) \
            && fdw=$(awk -v u="$SM_data_units_written" -v c="$SSD_BYTES" 'BEGIN { printf "%.0f", u * 512000 / c }')
        mon_row "$(t K_um_written)" "$tb${fdw:+ ${C_MUTED}($(printf "$(t K_um_fdw)" "$fdw"))${C_RESET}}"
        mon_row "$(t K_um_read)" "$(fmt_bytes "$(awk -v u="$SM_data_units_read" 'BEGIN { printf "%.0f", u * 512000 }')" 1000)"
        mon_row "$(t K_um_pc)" "$SM_power_cycles $G_SEP $(printf "$(t K_um_unsafe)" "$SM_unsafe_shutdowns")"
        mon_row "$(t K_um_poh)" "$SM_power_on_hours h ${C_MUTED}($(t K_um_poh_n))${C_RESET}"
    else
        v=K_um_f7; [[ "$SSD_SOLID" == No ]] && v=K_um_f7_disk
        um_smart "$SSD_STATUS" "$v"
        note "$(t K_um_nosmart)"
    fi
    mon_row "$(t K_um_via)" "${C_MUTED}$(t "K_um_via_${SM_VIA:-diskutil}")${C_RESET}"

    # ---- the other internal disks: only their status
    (( UM_DISK_GAP == 1 )) && gap=1
    for (( i = 1; i < ${#UM_DISKS[@]}; i++ )); do
        IFS='|' read -r v solid status bytes model <<< "${UM_DISKS[i]}"
        case "$status" in
            Verified|Failing) um_disk "$solid" "$bytes" "$model"; um_smart "$status" K_um_f7_disk ;;
            *)                gap=1 ;;
        esac
    done

    # ---- battery
    if (( PLAT_BATT == 1 )); then
        section "$(t K_qc_batt)" "${C_HUE[CUR_G]}"
        printf '\n'
        [[ "$BA_NOM" =~ ^[0-9]+$ && "$BA_DES" =~ ^[0-9]+$ ]] && (( BA_DES > 0 )) && health=$(( BA_NOM * 100 / BA_DES ))
        v="${BATT_COND:-?}"
        [[ "$v" == Normal ]] && v="$(t K_bat_normal)"
        if [[ -n "${BATT_COND:-}" && "$BATT_COND" != Normal ]] || [[ -n "$BA_PF" && "$BA_PF" != 0 ]]; then
            mon_row "$(t K_bat_cond)" "$(st "$C_YELLOW" "$v")"; adv "$C_YELLOW" "$(t K_um_f8)"
        elif [[ -z "${BATT_COND:-}" ]]; then
            mon_row "$(t K_bat_cond)" "${C_MUTED}$(t K_st_unknown)${C_RESET}"; gap=1
        else
            mon_row "$(t K_bat_cond)" "$(st "$C_GREEN" "$v")"
        fi
        [[ -n "${BATT_HEALTH:-}" ]] && mon_row "$(t K_bat_health)" "$BATT_HEALTH%${BA_NOM:+ ${C_MUTED}($BA_NOM / $BA_DES mAh)${C_RESET}}"
        [[ -n "$BA_CYC" ]] && mon_row "$(t K_bat_cycles)" "$BA_CYC${BATT_CYCLES_MAX:+ / $BATT_CYCLES_MAX}"
        [[ -n "$BA_START" ]] && start_m=$(um_month "$BA_START")
        if [[ -n "$BA_SER_Y" ]]; then
            ser_m=$(( BA_SER_Y * 12 + (BA_SER_W * 12 + 51) / 52 ))
            mon_row "$(t K_um_bser)" "$(printf "$(t K_um_week)" "$BA_SER_W" "$BA_SER_Y")"
        fi
    elif [[ "$UM_NAME $UM_ID" == *MacBook* ]]; then
        # Not a desktop. Apple silicon has the word in its name only, the last
        # Intel models in their identifier only.
        section "$(t K_qc_batt)" "${C_HUE[CUR_G]}"
        printf '\n'
        mon_row "$(t K_bat_cond)" "$(st "$C_YELLOW" "$(t K_um_nobatt)")"; adv "$C_YELLOW" "$(t K_um_f8_none)"
    fi

    # ---- timeline
    section "$(t K_um_time)" "${C_HUE[CUR_G]}"
    printf '\n'
    [[ -n "$UM_YEAR" ]] && mon_row "$(t K_um_t_model)" "$UM_YEAR"
    [[ -n "$start_m" ]] && mon_row "$(t K_um_t_batt)" "$(um_my "$BA_START")"
    if [[ "$UM_SETUP" =~ ^[0-9]+$ ]]; then
        setup_m=$(um_month "$UM_SETUP")
        mon_row "$(t K_um_t_setup)" "$(date -r "$UM_SETUP" '+%d/%m/%Y')"
    fi

    # ---- flags (each only when its inputs exist)
    v="${start_m:-$ser_m}"
    if [[ -n "$v" && -z "$model_lo" ]]; then
        adv "$C_BLUE" "$(t K_um_noyear)"
    elif [[ -n "$v" ]]; then
        (( v > model_hi + UM_NEW_BATT_MONTHS )) && adv "$C_BLUE" "$(t K_um_f1)"
        (( v < model_lo - UM_OLD_BATT_MONTHS )) && adv "$C_YELLOW" "$(t K_um_f2)"
    fi
    if [[ -n "$start_m" && -n "$ser_m" ]]; then
        v=$(( start_m - ser_m )); (( v < 0 )) && v=$(( -v ))
        (( v > UM_SER_GAP_MONTHS )) && adv "$C_YELLOW" "$(t K_um_f2)"
    fi
    [[ "$BA_CYC" =~ ^[0-9]+$ && "$BA_QMAX_CYC" =~ ^[0-9]+$ ]] && (( BA_CYC < BA_QMAX_CYC )) && adv "$C_YELLOW" "$(t K_um_f2)"
    if [[ "$BA_CYC" =~ ^[0-9]+$ ]]; then
        if [[ -n "$health" ]] && (( BA_CYC < UM_LOW_CYC && health < UM_LOW_HEALTH )); then
            adv "$C_YELLOW" "$(t K_um_f3)"
        elif [[ -n "$start_m" ]] && (( BA_CYC < 30 && now_m - start_m > 24 )); then
            adv "$C_YELLOW" "$(t K_um_f3b)"
        fi
    fi
    if [[ -n "${fdw:-}" && "$BA_CYC" =~ ^[0-9]+$ ]] && (( fdw >= UM_FDW_MANY && BA_CYC < UM_FDW_FEW_CYC )); then
        adv "$C_BLUE" "$(t K_um_f4)"
    fi
    if (( SM_OK == 1 )) && [[ -n "$start_m" ]] && (( now_m - start_m > 24 && SM_power_cycles < 50 )) \
        && awk -v u="$SM_data_units_written" 'BEGIN { exit !(u * 512000 < 1e12) }'; then
        adv "$C_BLUE" "$(t K_um_f5)"
    fi
    # Only with the battery's own start: a desktop bought new months after the
    # model came out would otherwise look erased.
    if [[ -n "$setup_m" && -n "$start_m" ]]; then
        newest="$start_m"
        [[ -n "$model_hi" ]] && (( model_hi > newest )) && newest=$model_hi
        (( setup_m > newest + UM_SETUP_GAP_MONTHS )) && adv "$C_BLUE" "$(t K_um_f6)"
    fi
    # F0: a check that could not run is not an all-clear. Activation Lock
    # counts on Apple silicon and T2 Macs: an Intel Mac without a T2 has none.
    if (( gap == 1 || SM_OK == 0 )) || [[ ( "$PLAT_ARCH" == as || "${SEC_T2:-0}" == 1 ) && -z "$SEC_ALOCK" ]] \
        || { (( PLAT_BATT == 1 )) && [[ -z "$start_m$ser_m" ]]; }; then
        adv "$C_BLUE" "$(t K_um_f0)"
    fi
    adv_dedupe

    adv_draw
    section "$(t K_um_todo)" "${C_HUE[CUR_G]}"
    printf '\n'
    if [[ "$PLAT_ARCH" == as ]]; then note "$(t K_um_diag_as)"; else note "$(t K_um_diag_intel)"; fi
    [[ "$PLAT_ARCH" == as ]] && (( PLAT_OS >= 2600 )) && note "$(t K_um_parts)"
    # System Settings lists it from macOS 14.1 on, first as "Coverage".
    if (( PLAT_OS >= 1401 )); then note "$(t K_um_cover)"; else note "$(t K_um_cover_web)"; fi
    note "$(t K_um_manual)"
    printf '\n'
    note "$(t K_um_disclaimer)"
}

# adv_dedupe — the same advice can come from several checks (F2)
adv_dedupe() {
    local a out=() seen=$'\n'
    for a in ${ADV[@]+"${ADV[@]}"}; do
        [[ "$seen" == *$'\n'"$a"$'\n'* ]] && continue
        seen+="$a"$'\n'
        out[${#out[@]}]="$a"
    done
    ADV=(${out[@]+"${out[@]}"})
}

screen_used() { view_static um_collect um_draw; }
