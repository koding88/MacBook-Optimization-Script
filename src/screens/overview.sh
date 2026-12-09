# shellcheck shell=bash
# overview.sh — Overview group: quick check, Time Machine, Intel-only apps,
# diagnostic report. Read-only; the report is the only file written.

REPORT=0   # 1 while the report is drawn: names of disks are left out

# ---------------------------------------------------------------- Time Machine
tm_last_row() {
    local d
    # tmutil answers without Full Disk Access; the date needs it only when
    # cfprefsd does not give the preferences either (see tm_read).
    if (( ${#TM_DEST[@]} == 0 )); then
        mon_row "$(t K_tm_last)" "$(st "$C_YELLOW" "$(t K_tm_none)")"
        adv "$C_YELLOW" "$(t K_fix_tm_none)"
    elif (( TM_FDA == 0 )); then
        mon_row "$(t K_tm_last)" "$(st "$C_YELLOW" "$(t K_tm_fda)")"
        adv "$C_YELLOW" "$(t K_fix_tm_fda)"
    elif [[ -n "$TM_LAST" ]]; then
        d=$(days_since "$TM_LAST")
        if (( d > 7 )); then
            mon_row "$(t K_tm_last)" "$(st "$C_YELLOW" "$(printf "$(t K_ago)" "$(fmt_day "$TM_LAST")" "$d")")"
            adv "$C_YELLOW" "$(printf "$(t K_fix_tm_old)" "$d")"
        else
            mon_row "$(t K_tm_last)" "$(st "$C_GREEN" "$(printf "$(t K_ago)" "$(fmt_day "$TM_LAST")" "$d")")"
        fi
    else
        mon_row "$(t K_tm_last)" "$(st "$C_MUTED" "$(t K_tm_never)")"
    fi
}

tm_draw() {
    local dest
    ADV=()
    for dest in ${TM_DEST[@]+"${TM_DEST[@]}"}; do
        if (( REPORT == 1 )) || [[ -z "${dest#*|}" ]]; then
            mon_row "$(t K_tm_dest)" "${dest%%|*}"
        else
            mon_row "$(t K_tm_dest)" "${dest#*|} ${C_MUTED}(${dest%%|*})${C_RESET}"
        fi
    done
    if (( ${#TM_DEST[@]} > 0 )); then
        case "$TM_AUTO" in
            1) mon_row "$(t K_tm_auto)" "$(t K_st_on)" ;;
            0) mon_row "$(t K_tm_auto)" "$(st "$C_YELLOW" "$(t K_st_off)")" ;;
        esac
        if (( TM_RUNNING == 1 )) && [[ -n "$TM_PCT" ]]; then
            mon_row "$(t K_tm_state)" "$(printf "$(t K_tm_running)" "$TM_PCT")"
        elif (( TM_RUNNING == 1 )); then
            mon_row "$(t K_tm_state)" "$(t K_tm_busy)"
        else
            mon_row "$(t K_tm_state)" "$(t K_tm_idle)"
        fi
    fi
    tm_last_row
    [[ "$TM_LOCAL" =~ ^[0-9]+$ ]] && mon_row "$(t K_tm_local)" "$TM_LOCAL"
    printf '\n'
    note "$(t K_tm_note)"
    adv_draw
}

screen_tm() { view_static tm_read tm_draw; }

# ---------------------------------------------------------------- quick check
qc_collect() {
    mem_read; disk_read; therm_read
    (( PLAT_BATT == 1 )) && batt_read
    sec_read; tm_read
    return 0
}

qc_draw() {
    local free_pct="" v d h m cond

    ADV=()
    section "$(t K_qc_hw)" "${C_HUE[CUR_G]}"
    printf '\n'

    [[ "$DISK_FREE" =~ ^[0-9]+$ ]] && (( DISK_TOTAL > 0 )) && free_pct=$(( DISK_FREE * 100 / DISK_TOTAL ))
    if [[ -n "$free_pct" ]]; then
        v="$(fmt_bytes "$DISK_FREE" 1000) ($free_pct%)"
        if (( free_pct < 10 )); then
            mon_row "$(t K_qc_disk)" "$(st "$C_RED" "$v")"
            adv "$C_RED" "$(printf "$(t K_slow_disk)" "$(fmt_bytes "$DISK_FREE" 1000)")"
        elif (( free_pct < 15 )); then
            mon_row "$(t K_qc_disk)" "$(st "$C_YELLOW" "$v")"
        else
            mon_row "$(t K_qc_disk)" "$(st "$C_GREEN" "$v")"
        fi
    fi

    case "$MEM_PRESSURE" in
        4) mon_row "$(t K_mem_pressure)" "$(st "$C_RED" "$(t K_press_4)")"
           adv "$C_RED" "$(t K_slow_mem)" ;;
        2) mon_row "$(t K_mem_pressure)" "$(st "$C_YELLOW" "$(t K_press_2)")"
           adv "$C_YELLOW" "$(t K_slow_mem)" ;;
        *) mon_row "$(t K_mem_pressure)" "$(st "$C_GREEN" "$(t K_press_1)")" ;;
    esac

    if (( PLAT_BATT == 1 )) && [[ -n "${BATT_HEALTH:-}" ]]; then
        cond="${BATT_COND:-}"
        [[ "$cond" == Normal ]] && cond="$(t K_bat_normal)"
        v="$BATT_HEALTH%${cond:+ $G_SEP $cond}${BATT_CYCLES:+ $G_SEP $(printf "$(t K_qc_cycles)" "$BATT_CYCLES")}"
        if [[ -n "${BATT_COND:-}" && "$BATT_COND" != Normal ]]; then
            mon_row "$(t K_qc_batt)" "$(st "$C_YELLOW" "$v")"
            adv "$C_YELLOW" "$(printf "$(t K_fix_cond)" "$BATT_COND")"
        elif (( BATT_HEALTH < 80 )); then
            mon_row "$(t K_qc_batt)" "$(st "$C_YELLOW" "$v")"
            adv "$C_YELLOW" "$(printf "$(t K_fix_batt)" "$BATT_HEALTH")"
        else
            mon_row "$(t K_qc_batt)" "$(st "$C_GREEN" "$v")"
        fi
    fi

    case "$DISK_SMART" in
        Verified) mon_row "SMART" "$(st "$C_GREEN" "$(t K_disk_ok)")" ;;
        Failing)  mon_row "SMART" "$(st "$C_RED" "$(t K_disk_failing)")"
                  adv "$C_RED" "$(t K_disk_failing)" ;;
        "")       ;;
        *)        mon_row "SMART" "$(st "$C_MUTED" "$DISK_SMART")" ;;
    esac

    if (( THERM_OK == 1 )); then
        mon_row "$(t K_th_state)" "$(st "$C_GREEN" "$(t K_th_ok)")"
    elif (( THERM_OK == 0 )); then
        mon_row "$(t K_th_state)" "$(st "$C_YELLOW" "$(t K_th_warn)")"
        adv "$C_YELLOW" "$(t K_slow_hot)"
    else
        mon_row "$(t K_th_state)" "$(st "$C_MUTED" "$(t K_th_unknown)")"
    fi

    read -r d h m <<< "$(sys_uptime)"
    if [[ "${d:-}" =~ ^[0-9]+$ ]]; then
        if (( d >= 14 )); then
            mon_row "$(t K_qc_up)" "$(st "$C_BLUE" "$(ui_uptime)")"
            adv "$C_BLUE" "$(printf "$(t K_slow_uptime)" "$d")"
        else
            mon_row "$(t K_qc_up)" "$(st "$C_GREEN" "$(ui_uptime)")"
        fi
    fi

    section "$(t K_qc_sec)" "${C_HUE[CUR_G]}"
    printf '\n'
    sec_rows

    section "$(t K_qc_backup)" "${C_HUE[CUR_G]}"
    printf '\n'
    tm_last_row

    adv_draw
}

screen_quick() { view_static qc_collect qc_draw; }

# ---------------------------------------------------------------- Intel-only apps
ia_collect() { apps_scan; }

ia_name() { local n="${1##*/}"; printf '%s' "${n%.app}"; }

ia_draw() {
    local app n_intel=${#APP_INTEL[@]}
    if rosetta_installed; then
        mon_row "Rosetta" "$(t K_ia_ros_yes)"
    else
        mon_row "Rosetta" "$(t K_ia_ros_no)"
    fi
    mon_row "$(t K_ia_uni)" "$APP_UNI"
    mon_row "$(t K_ia_arm)" "$APP_ARM"
    if (( n_intel > 0 )); then
        mon_row "$(t K_ia_intel)" "$(st "$C_YELLOW" "$n_intel")"
        section "$(t K_ia_list)" "${C_HUE[CUR_G]}"
        printf '\n'
        for app in "${APP_INTEL[@]}"; do
            printf '  %s%s%s %s\n' "$C_YELLOW" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$(ia_name "$app")")"
        done
    else
        mon_row "$(t K_ia_intel)" "$(st "$C_GREEN" 0)"
    fi
    if (( ${#APP_OLD[@]} > 0 )); then
        section "$(t K_ia_old)" "${C_HUE[CUR_G]}"
        printf '\n'
        for app in "${APP_OLD[@]}"; do
            printf '  %s%s%s %s\n' "$C_RED" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$(ia_name "$app")")"
        done
    fi
    printf '\n'
    (( n_intel == 0 && ${#APP_OLD[@]} == 0 )) && { ok "$(t K_ia_none)"; printf '\n'; }
    note "$(t K_ia_note)"
    note "$(t K_ia_scope)"
}

screen_intelapps() { view_static ia_collect ia_draw; }

# ---------------------------------------------------------------- report
# Plain text, built from the same draw functions with colours off. Only values
# macopt computed go in: no user or computer name, serial, network names or
# addresses, and no disk names.
report_body() {
    (
        COLUMNS=78; REPORT=1
        theme_init                     # stdout is a pipe here: no colours
        qc_collect
        printf '%s\n\n' "$(t K_rp_title)"
        mon_row "$(t K_rp_date)" "$(date '+%Y-%m-%d %H:%M')"
        mon_row "$(t K_rp_machine)" "$(sys_machine_line)"
        mon_row "macopt" "$MACOPT_VERSION"
        qc_draw
        ADV_OFF=1
        section "$(t K_it_secstat)"; printf '\n'; sec_draw
        section "$(t K_it_tm)"; printf '\n'; tm_draw
        mem_read
        section "$(t K_it_mem)"; printf '\n'; mon_mem_draw
        section "$(t K_it_disk)"; printf '\n'; mon_disk_draw
        if (( PLAT_BATT == 1 )); then
            section "$(t K_it_battm)"; printf '\n'; mon_batt_draw
        fi
        if [[ "$PLAT_ARCH" == as ]]; then
            apps_scan
            section "$(t K_it_intelapps)"; printf '\n'; ia_draw
        fi
    )
}

report_write() { report_body | file_write "$1"; }

screen_report() {
    local name rc file
    name="macopt-report-$(date +%Y%m%d-%H%M).txt"
    act_open "$(t K_rp_body)"

    # Writing to the Desktop can be refused (privacy settings); macopt's own
    # folder always works.
    file="$HOME/Desktop/$name"
    task_run "$(printf "$(t K_rp_write)" "$(tilde "$file")")" report_write "$file"
    rc=$?
    if (( rc != 0 )); then
        file="$STATE_DIR/$name"
        task_run "$(printf "$(t K_rp_write)" "$(tilde "$file")")" report_write "$file"
        rc=$?
    fi
    act_result "$rc" K_act_run "$(printf "$(t K_rp_ok)" "$(tilde "$file")")"
}
