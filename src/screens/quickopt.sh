# shellcheck shell=bash
# quickopt.sh — Quick optimize (key O): look at the Mac, then a plan of only
# the steps it needs, each with what it would free. Every step starts picked
# (unlike Cleanup, where nothing is); a number leaves one out, y runs them.
# Each step is its own screen's function, with its read-back, its undo and
# the refusals it makes at run time (an app opened since the scan, Xcode
# running); the one y answers the confirmation each would ask for (ACT_AUTO).
# Author decision 30/11 in docs/research/feature-review.md (Tối ưu nhanh).

# The plan: QO_ID (step), QO_ON (1 picked), QO_SUDO (1 needs admin rights),
# QO_SIZE (what it frees, may be empty), QO_SUB (what it does)
qo_add() { # qo_add <step> <needs admin 0|1> <size> <detail>
    local i=${#QO_ID[@]}
    QO_ID[i]="$1"; QO_ON[i]=1; QO_SUDO[i]="$2"; QO_SIZE[i]="$3"; QO_SUB[i]="$4"
}

qo_name() {
    case "$1" in
        tweak) t K_qo_s_tweak ;;
        cache) t K_qo_s_cache ;;
        logs)  t K_qo_s_logs ;;
        fw)    t K_qo_s_fw ;;
        dev)   t K_qo_s_dev ;;
        inst)  t K_qo_s_inst ;;
        ui)    t K_qo_s_ui ;;
    esac
}

# ---------------------------------------------------------------- scan
# 1. Settings whose change only hurts: Spotlight indexing off on the startup
# disk, TCP delayed_ack other than macOS's 3, hard drive protection off.
qo_scan_tweak() {
    local what="" sep=" $G_SEP "
    QO_SPL=0; QO_TCP=0; QO_SMS=0
    if command -v mdutil > /dev/null 2>&1; then
        spl_read
        [[ "$SPL_ROOT" == off || "$SPL_DST" == off ]] && QO_SPL=1
    fi
    tcp_read
    [[ -n "${TCP_VAL[0]}" && "${TCP_VAL[0]}" != 3 ]] && QO_TCP=1
    if item_req sms; then
        pm_read
        [[ "$(pm_val "${PM_SECS%% *}" sms)" == 0 ]] && QO_SMS=1
    fi
    (( QO_SPL == 1 )) && what="$(t K_qo_t_spl)"
    (( QO_TCP == 1 )) && what+="${what:+$sep}$(printf "$(t K_qo_t_tcp)" "${TCP_VAL[0]}")"
    (( QO_SMS == 1 )) && what+="${what:+$sep}$(t K_qo_t_sms)"
    [[ -n "$what" ]] && qo_add tweak 1 "" "$what"
    return 0
}

# 2. App caches: the entries Cleanup › App caches offers (not macOS's, app
# not running) from 1 MB up, less those no app or tool owns: nothing can
# tell whether they are in use, so they are left to that screen.
qo_scan_cache() {
    local i kb=0
    cc_scan
    CC_SEL=()
    for i in ${CC_ORD[@]+"${CC_ORD[@]}"}; do
        [[ -z "${CC_S[i]}" && "${CC_K[i]}" =~ ^[0-9]+$ && -n "${CC_ID[i]}${CC_PR[i]}" ]] || continue
        (( CC_K[i] >= 1024 )) || continue
        CC_SEL[${#CC_SEL[@]}]=$i
        kb=$(( kb + CC_K[i] ))
    done
    (( ${#CC_SEL[@]} > 0 )) && qo_add cache 0 "$(cl_size "$kb")" "$(printf "$(t K_qo_cache)" "${#CC_SEL[@]}")"
    return 0
}

# 3. Logs older than 7 days. The system area can be measured only with admin
# rights already given; otherwise it is in the plan and sized after the
# password.
qo_scan_logs() {
    local a n=0 b=0 sudo=0 what="" size=""
    lg_scan
    QO_LG=()
    for a in 0 1 2; do
        if [[ -n "${LG_N[a]}" ]]; then
            (( LG_N[a] > 0 )) || continue
            n=$(( n + LG_N[a] )); b=$(( b + LG_B[a] ))
        fi
        QO_LG[${#QO_LG[@]}]=$a
        (( a == 2 )) && sudo=1
    done
    (( ${#QO_LG[@]} > 0 )) || return 0
    (( n > 0 )) && what="$(printf "$(t K_qo_files)" "$n")"
    [[ -z "${LG_N[2]}" ]] && what+="${what:+ $G_SEP }$(t K_qo_lg_sys)"
    (( b > 0 )) && size=$(fmt_bytes "$b" 1000)
    qo_add logs "$sudo" "$size" "$what"
}

# 4. The firewall, when it is off: the Basic preset of Security › Firewall.
qo_scan_fw() {
    fw_read || return 0
    [[ "$FW_global" == off ]] || return 0
    qo_add fw 1 "" "$(t K_st_off) → $(t K_fw_p_basic_d)"
}

# 5. Developer caches: the rows Cleanup › Developer caches offers, from 1 MB
# up. A store's whole size is the most it frees: some tools keep a part.
qo_scan_dev() {
    local i kb=0 names=""
    dc_read
    DC_SEL=()
    for (( i = 0; i < ${#DC_IDS[@]}; i++ )); do
        [[ -z "${DC_WHY[i]}" && "${DC_K[i]}" =~ ^[0-9]+$ ]] || continue
        (( DC_K[i] >= 1024 )) || continue
        DC_SEL[${#DC_SEL[@]}]=$i
        kb=$(( kb + DC_K[i] ))
        names+="${names:+$(t K_tw_list_sep)}$(dc_name "${DC_IDS[i]}")"
    done
    (( ${#DC_SEL[@]} > 0 )) && qo_add dev 0 "$(printf "$(t K_qo_upto)" "$(cl_size "$kb")")" "$names"
    return 0
}

# 6. Installers older than 30 days, as Cleanup › Trash, installers, builds
# lists them (attached images and open installers are left out there).
qo_scan_inst() {
    local k days names="" n=0
    jk_inst_scan
    QO_IN=()
    for (( k = 0; k < ${#CF_P[@]}; k++ )); do
        days=$(cf_days "$(stat -f %m "${CF_P[k]}" 2>/dev/null)")
        (( days > 30 )) || continue
        QO_IN[n]=$k
        (( n < 3 )) && names+="${names:+$(t K_tw_list_sep)}$(cf_show "${CF_P[k]##*/}")"
        n=$(( n + 1 ))
    done
    (( n > 0 )) || return 0
    (( n > 3 )) && names+="…"
    cf_sum "${QO_IN[@]}"
    qo_add inst 0 "$CF_SUM" "$(printf "$(t K_qo_files)" "$n") $G_SEP $names"
}

# 7. The Interface recommended set (TW_REC), only the switches that still
# need it, run per screen so each keeps its own history and undo.
qo_tw_item() {
    case "$1" in
        anim)  printf K_it_anim ;;
        dock)  printf K_it_dock ;;
        glass) printf K_it_glass ;;
        *)     printf K_it_finder ;;
    esac
}

qo_scan_ui() {
    local id it j names=""
    QO_TWI=(); QO_TWL=()
    for id in ${TW_REC[@]+"${TW_REC[@]}"}; do
        tw_needed "$id" || continue
        it=$(qo_tw_item "$TW_PART")
        for (( j = 0; j < ${#QO_TWI[@]}; j++ )); do
            [[ "${QO_TWI[j]}" == "$it" ]] && break
        done
        if (( j == ${#QO_TWI[@]} )); then
            QO_TWI[j]="$it"; QO_TWL[j]="$id"
        else
            QO_TWL[j]+=" $id"
        fi
        names+="${names:+$(t K_tw_list_sep)}$(t "$TW_LABEL")"
    done
    [[ -n "$names" ]] && qo_add ui 0 "" "$names"
    return 0
}

qo_scan() {
    QO_ID=(); QO_ON=(); QO_SUDO=(); QO_SIZE=(); QO_SUB=()
    qo_scan_tweak
    qo_scan_cache
    qo_scan_logs
    qo_scan_fw
    qo_scan_dev
    qo_scan_inst
    qo_scan_ui
}

# ---------------------------------------------------------------- run
qo_where() { printf '%s %s %s' "$(t "${MENU_GROUPS[CUR_G]}")" "$G_CHEV" "$(t "$CUR_ITEM")"; }

# qo_do <item key> <command...> — one screen's action, with that screen's
# breadcrumb and history row. What failed, and what the action itself left
# alone, are listed at the end; the plan goes on either way.
qo_do() {
    CUR_ITEM="$1"
    CUR_G=$(ra_group "$1") || return 0
    shift
    ACT_RC=""
    "$@"
    QO_RAN=$(( QO_RAN + 1 ))
    case "$ACT_RC" in
        0) ;;
        cancel|"") QO_LEFT[${#QO_LEFT[@]}]="$(qo_where)" ;;
        *)         QO_FAIL[${#QO_FAIL[@]}]="$(qo_where)" ;;
    esac
    return 0
}

# qo_fw — the Basic preset, only while the firewall is still off
qo_fw() {
    fw_read
    if [[ "$FW_global" != off ]]; then
        act_open ""
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    fw_preset_run basic
}

qo_run() { # qo_run <step>
    local i j
    case "$1" in
        tweak)
            (( QO_SPL == 1 )) && qo_do K_it_spot spl_set on
            (( QO_TCP == 1 )) && qo_do K_it_tcp tcp_ack_set 3
            (( QO_SMS == 1 )) && qo_do K_it_sms sms_on ;;
        cache)
            CL_PICK=()
            for (( i = 0; i < ${#CC_SEL[@]}; i++ )); do CL_PICK[i]=$i; done
            qo_do K_it_cache cc_delete ;;
        logs)
            CL_PICK=("${QO_LG[@]}")
            qo_do K_it_logs lg_clean ;;
        fw)
            qo_do K_it_fw qo_fw ;;
        dev)
            CL_PICK=()
            for (( i = 0; i < ${#DC_SEL[@]}; i++ )); do CL_PICK[i]=$i; done
            qo_do K_it_devcache dc_clean ;;
        inst)
            CL_PICK=("${QO_IN[@]}")
            qo_do K_it_junk cf_trash_run jk_inst_recheck ;;
        ui)
            for (( j = 0; j < ${#QO_TWI[@]}; j++ )); do
                # shellcheck disable=SC2086
                qo_do "${QO_TWI[j]}" tw_run set ${QO_TWL[j]}
            done ;;
    esac
    return 0
}

# ---------------------------------------------------------------- screen
qo_row() { # qo_row <index>
    local i="$1" label
    label="$(qo_name "${QO_ID[i]}")"
    if (( QO_ON[i] == 1 )); then
        ui_item "$(( i + 1 ))" "$G_OK $label"
    else
        ui_item_off "$(( i + 1 ))" "  $label" "$(t K_qo_off)"
    fi
    # The size leads the line under the label, so a narrow pane keeps it.
    cc_sub "${QO_SIZE[i]:+${QO_SIZE[i]} $G_SEP }${QO_SUB[i]}"
}

qo_summary() {
    local s
    printf '\n'
    if (( ${#QO_FAIL[@]} == 0 )); then
        box_top "${C_GREEN}${G_OK}${C_RESET} ${C_BOLD}$(t K_done)${C_RESET}"
        (( ${#QO_LEFT[@]} == 0 )) && ra_box_text "$(t K_qo_ok)"
    else
        box_top "${C_RED}${G_FAIL}${C_RESET} ${C_BOLD}$(t K_failed)${C_RESET}"
        ra_box_text "$(printf "$(t K_qo_fail)" "${#QO_FAIL[@]}" "$QO_RAN")"
        for s in "${QO_FAIL[@]}"; do box_row "  $(trunc_text "$(( W - 10 ))" "$s")"; done
    fi
    if (( ${#QO_LEFT[@]} > 0 )); then
        ra_box_text "$(t K_qo_left)"
        for s in "${QO_LEFT[@]}"; do box_row "  $(trunc_text "$(( W - 10 ))" "$s")"; done
    fi
    box_bottom
    printf '\n'
    note "$(t K_qo_undo)"
}

screen_quick_opt() {
    local i k n on need bad=0 save_g="${CUR_G:-0}" save_it="${CUR_ITEM:-}"
    screen_clear
    ui_header
    section "$(t K_menu_quick)"
    printf '\n  %s%s%s\n' "$C_MUTED" "$(t K_qo_wait)" "$C_RESET"
    qo_scan
    n=${#QO_ID[@]}

    while :; do
        screen_clear
        ui_header
        section "$(t K_menu_quick)"
        printf '\n'
        if (( n == 0 )); then
            note "$(t K_qo_none)"
            pause "$(t K_press_enter)"
            return 0
        fi
        note "$(t K_qo_body)"
        printf '\n'
        on=0; need=0
        for (( i = 0; i < n; i++ )); do
            qo_row "$i"
            (( QO_ON[i] == 1 )) || continue
            on=$(( on + 1 ))
            (( QO_SUDO[i] == 1 )) && need=1
        done
        printf '\n'
        (( need == 1 )) && note "$(t K_qo_admin)"
        case "$bad" in
            1) note "$(t K_jk_bad)" ;;
            2) note "$(t K_qo_nopick)" ;;
        esac
        bad=0
        note "$(t K_qo_how)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            y|Y|yes|YES|"$(t K_confirm_yes)")
                (( on > 0 )) && break
                bad=2 ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *)
                if cl_pick "$n" "$REPLY"; then
                    for k in "${CL_PICK[@]}"; do QO_ON[k]=$(( 1 - QO_ON[k] )); done
                else
                    bad=1
                fi ;;
        esac
    done

    if (( need == 1 )); then
        printf '\n'
        auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    fi
    QO_FAIL=(); QO_LEFT=(); QO_RAN=0
    ACT_BATCH=1; ACT_AUTO=1
    for (( i = 0; i < n; i++ )); do
        (( QO_ON[i] == 1 )) && qo_run "${QO_ID[i]}"
    done
    ACT_AUTO=0; ACT_BATCH=0
    CUR_G="$save_g"; CUR_ITEM="$save_it"
    qo_summary
    pause "$(t K_press_enter)"
}
