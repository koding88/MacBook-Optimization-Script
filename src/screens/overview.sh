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
    elif (( TM_RUNNING == 1 )); then
        # The one running now may be the first.
        mon_row "$(t K_tm_last)" "$(st "$C_MUTED" "$(t K_tm_never)")"
    else
        mon_row "$(t K_tm_last)" "$(st "$C_YELLOW" "$(t K_tm_never)")"
        adv "$C_YELLOW" "$(t K_fix_tm_never)"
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
    local free_pct="" used v d h m cond

    ADV=()
    section "$(t K_qc_hw)" "${C_HUE[CUR_G]}"
    printf '\n'

    [[ "$DISK_FREE" =~ ^[0-9]+$ ]] && (( DISK_TOTAL > 0 )) && free_pct=$(( DISK_FREE * 100 / DISK_TOTAL ))
    if [[ -n "$free_pct" ]]; then
        # Shown: the rest of the rounded used share, as every other screen
        # shows it. Judged: the exact one.
        used=$(pct_of "$(( DISK_TOTAL - DISK_FREE ))" "$DISK_TOTAL")
        v="$(fmt_bytes "$DISK_FREE" 1000) ($(( 100 - used ))%)"
        if (( free_pct < 10 )); then
            mon_row "$(t K_qc_disk)" "$(st "$C_RED" "$v")"
            adv "$C_RED" "$(printf "$(t K_slow_disk)" "$(fmt_bytes "$DISK_FREE" 1000)")"
        elif (( free_pct < 15 )); then
            mon_row "$(t K_qc_disk)" "$(st "$C_YELLOW" "$v")"
            adv "$C_YELLOW" "$(printf "$(t K_fix_disk)" "$(fmt_bytes "$DISK_FREE" 1000)")"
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
            mon_row "$(t K_bat_health)" "$(st "$C_YELLOW" "$v")"
            adv "$C_YELLOW" "$(printf "$(t K_fix_cond)" "$BATT_COND")"
        elif (( BATT_HEALTH < 80 )); then
            mon_row "$(t K_bat_health)" "$(st "$C_YELLOW" "$v")"
            adv "$C_YELLOW" "$(printf "$(t K_fix_batt)" "$BATT_HEALTH")"
        else
            mon_row "$(t K_bat_health)" "$(st "$C_GREEN" "$v")"
        fi
    fi

    case "$DISK_SMART" in
        Verified) mon_row "SMART" "$(st "$C_GREEN" "$(t K_disk_ok)")" ;;
        Failing)  mon_row "SMART" "$(st "$C_RED" "$(t K_disk_failing)")"
                  adv "$C_RED" "$(t K_disk_failing)" ;;
        "")       ;;
        *)        mon_row "SMART" "$(st "$C_MUTED" "$DISK_SMART")" ;;
    esac

    therm_rows
    (( THERM_OK == 0 )) && adv "$C_YELLOW" "$(t K_slow_hot)"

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
# Rosetta readiness: apps, plug-ins and command-line programs with Intel code
# only, what Apple says about Rosetta on this macOS, and an offer to install
# Rosetta. Research: docs/research/verification/rosetta_readiness.md.
# IA_ROOT moves the system folders (the tests point it into their folder).
IA_ROOT=""

ia_collect() {
    SCAN_DENIED=(); SCAN_CUT=0; SCAN_NOREAD=0
    apps_scan "$IA_ROOT/Applications" "$HOME/Applications"
    plugins_scan "$IA_ROOT/Library/Audio/Plug-Ins/Components" "$IA_ROOT/Library/Audio/Plug-Ins/VST" \
        "$IA_ROOT/Library/Audio/Plug-Ins/VST3" "$HOME/Library/Audio/Plug-Ins/Components" \
        "$HOME/Library/Audio/Plug-Ins/VST" "$HOME/Library/Audio/Plug-Ins/VST3" \
        "$IA_ROOT/Library/QuickLook" "$HOME/Library/QuickLook" \
        "$IA_ROOT/Library/Spotlight" "$HOME/Library/Spotlight" \
        "$IA_ROOT/Library/PreferencePanes" "$HOME/Library/PreferencePanes"
    tools_scan "$IA_ROOT/usr/local/bin"
}

ia_name() { local n="${1##*/}"; printf '%s' "${n%.app}"; }

# ia_list <colour> <path...> — one name per line, made safe to print
ia_list() {
    local c="$1" p
    shift
    for p in "$@"; do
        printf '  %s%s%s %s\n' "$c" "$G_DOT" "$C_RESET" \
            "$(trunc_text "$(( W - 4 ))" "$(cc_disp "$(ia_name "$p")")")"
    done
}

# ia_need — how many items found need Rosetta
ia_need() { printf '%s' $(( ${#APP_INTEL[@]} + ${#PLUG_INTEL[@]} + ${#TOOL_INTEL[@]} )); }

# ia_scan_part — 0 when part of what was looked for could not be read
ia_scan_part() { (( ${#SCAN_DENIED[@]} > 0 || SCAN_CUT == 1 || SCAN_NOREAD > 0 )); }

# ia_unread — a finding for each thing the scan could not read; 1 when there is
# none. Laggy Electron apps (el_draw) shows them too.
ia_unread() {
    local d
    ia_scan_part || return 1
    for d in ${SCAN_DENIED[@]+"${SCAN_DENIED[@]}"}; do
        finding "$C_YELLOW" "$(printf "$(t K_ia_denied)" "$(cf_show "$d")")"
    done
    (( SCAN_CUT == 1 )) && finding "$C_YELLOW" "$(printf "$(t K_ia_cut)" "$SCAN_MAX")"
    (( SCAN_NOREAD > 0 )) && finding "$C_YELLOW" "$(printf "$(t K_ia_noread)" "$SCAN_NOREAD")"
    return 0
}

# ia_count <n> — the number: yellow when something needs Rosetta, green 0
# only when everything was read to the end
ia_count() {
    if (( $1 > 0 )); then st "$C_YELLOW" "$1"
    elif ia_scan_part; then st "$C_MUTED" 0
    else st "$C_GREEN" 0
    fi
}

# ia_when — what Apple says for this macOS (Apple 102527, 148830, developer
# news w5ngl9k2): 27 is the last release for every app, 26.4 warns, an
# upgrade to 27 before 27.2 may have removed Rosetta, 28 keeps it for games.
ia_when() {
    if (( PLAT_OS >= 2800 )); then t K_ia_m_28
    elif (( PLAT_OS >= 2700 )); then t K_ia_m_27
    elif (( PLAT_OS >= 2604 )); then t K_ia_m_264
    else t K_ia_m_old
    fi
}

ia_draw() {
    local said=0
    if rosetta_installed; then
        mon_row "Rosetta" "$(t K_ia_ros_yes)"
    else
        mon_row "Rosetta" "$(t K_ia_ros_no)"
    fi
    mon_row "$(t K_ia_uni)" "$APP_UNI"
    mon_row "$(t K_ia_arm)" "$APP_ARM"
    mon_row "$(t K_ia_intel)" "$(ia_count "${#APP_INTEL[@]}")"
    mon_row "$(t K_ia_plug)" "$(ia_count "${#PLUG_INTEL[@]}")"
    mon_row "$(t K_ia_tool)" "$(ia_count "${#TOOL_INTEL[@]}")"
    if (( ${#APP_INTEL[@]} > 0 )); then
        section "$(t K_ia_list)" "${C_HUE[CUR_G]}"; printf '\n'
        ia_list "$C_YELLOW" "${APP_INTEL[@]}"
    fi
    if (( ${#PLUG_INTEL[@]} > 0 )); then
        section "$(t K_ia_plug_list)" "${C_HUE[CUR_G]}"; printf '\n'
        ia_list "$C_YELLOW" "${PLUG_INTEL[@]}"
    fi
    if (( ${#TOOL_INTEL[@]} > 0 )); then
        section "$(t K_ia_tool_list)" "${C_HUE[CUR_G]}"; printf '\n'
        ia_list "$C_YELLOW" "${TOOL_INTEL[@]}"
    fi
    if (( ${#APP_OLD[@]} > 0 )); then
        section "$(t K_ia_old)" "${C_HUE[CUR_G]}"; printf '\n'
        ia_list "$C_RED" "${APP_OLD[@]}"
    fi
    printf '\n'
    if ia_unread; then
        said=1
    elif (( $(ia_need) == 0 && ${#APP_OLD[@]} == 0 )); then
        ok "$(t K_ia_none)"; said=1
    fi
    (( said == 1 )) && printf '\n'
    note "$(ia_when)"
    (( ${#PLUG_INTEL[@]} > 0 )) && note "$(t K_ia_plug_note)"
    note "$(t K_ia_note)"
    note "$(t K_ia_scope)"
}

# ia_offer — the install row under the list. 0 when it can be chosen; 1 when
# there is nothing to choose (Rosetta is there, or the row is greyed out).
ia_offer() {
    rosetta_installed && return 1
    printf '\n'
    if ! item_req "as upto:27 cmd:softwareupdate"; then
        ui_item_off 1 "$(t K_ia_inst)" "$REQ_WHY"
        return 1
    fi
    if (( $(ia_need) == 0 )); then
        ui_item_off 1 "$(t K_ia_inst)" "$(t K_ia_inst_none)"
        return 1
    fi
    ui_item 1 "$(t K_ia_inst)" "$(t K_ia_inst_d)"
    return 0
}

# ia_install — Rosetta cannot be removed again (Apple gives no way to), so
# the screen says so and shows the command before asking. The license is
# agreed to on the user's behalf: that is said too.
ia_install() {
    local rc
    act_open "$(t K_ia_inst_body)"
    section "$(t K_ia_inst_need)" "${C_HUE[CUR_G]}"; printf '\n'
    ia_list "$C_YELLOW" ${APP_INTEL[@]+"${APP_INTEL[@]}"} ${PLUG_INTEL[@]+"${PLUG_INTEL[@]}"} \
        ${TOOL_INTEL[@]+"${TOOL_INTEL[@]}"}
    printf '\n'
    note "$(t K_ia_inst_cmd)"
    printf '    %s\n      %s\n\n' "sudo softwareupdate --install-rosetta" "--agree-to-license"
    finding "$C_YELLOW" "$(t K_ia_inst_warn)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_ia_inst_run)" sudo -n softwareupdate --install-rosetta --agree-to-license
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" rosetta_installed || rc=1
    fi
    act_result "$rc" K_act_install "$(t K_ia_inst_ok)"
}

screen_intelapps() {
    while :; do
        if (( UI_COLOR == 1 )); then
            act_open ""
            printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
        fi
        ia_collect
        act_open ""
        ia_draw
        if ! ia_offer; then
            pause "$(t K_press_enter)"
            return 0
        fi
        printf '\n'
        mon_hint "$(t K_ia_hint)"
        printf '\n'
        ui_prompt
        case "$REPLY" in
            1) ia_install ;;
            q|Q|__quit__) ui_quit ;;
            *) return 0 ;;
        esac
    done
}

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
            ia_collect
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
    file=$(pf_free "$HOME/Desktop/$name")
    task_run "$(printf "$(t K_rp_write)" "$(tilde "$file")")" report_write "$file"
    rc=$?
    if (( rc != 0 )); then
        file=$(pf_free "$STATE_DIR/$name")
        task_run "$(printf "$(t K_rp_write)" "$(tilde "$file")")" report_write "$file"
        rc=$?
    fi
    act_result "$rc" K_act_run "$(printf "$(t K_rp_ok)" "$(tilde "$file")")"
}
