# shellcheck shell=bash
# security.sh — Security group, read-only parts. No sudo.

# ---------------------------------------------------------------- shared
# Screens that judge something collect advice while drawing rows, then print
# it under "What to do".
ADV=()
adv() { ADV[${#ADV[@]}]="$1|$2"; }   # adv <colour> <text>

adv_draw() { # adv_draw [text when there is no advice]
    local a
    (( ${ADV_OFF:-0} == 1 )) && return 0   # the report lists advice once
    section "$(t K_adv)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( ${#ADV[@]} == 0 )); then
        ok "${1:-$(t K_adv_none)}"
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

# view_static_ask <collect fn> <draw fn> — the same, for a screen that offers
# options: the answer is left in REPLY.
view_static_ask() {
    if (( UI_COLOR == 1 )); then
        act_open ""
        printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
    fi
    "$1"
    act_open ""
    "$2"
    printf '\n'
    mon_hint "$(t K_mon_opt)"
    printf '\n'
    ui_prompt
}

# ---------------------------------------------------------------- status rows
# sec_rows [full] — the short set is reused by the quick check.
sec_rows() {
    local full="${1:-}" d v on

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
        custom) mon_row "$(t K_sec_sip)" "$(st "$C_YELLOW" "$(t K_sec_sip_custom)")"
             adv "$C_YELLOW" "$(t K_fix_sip_custom)" ;;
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

    # Unset keys mean the macOS default, which is on. macOS 27 no longer
    # honours these settings, so there "on" is not shown as a good state.
    on="$C_GREEN"
    (( PLAT_OS >= 2700 )) && on="$C_MUTED"
    if [[ "$SEC_AU_ConfigDataInstall" == 0 || "$SEC_AU_CriticalUpdateInstall" == 0 ]]; then
        mon_row "$(t K_sec_data)" "$(st "$C_YELLOW" "$(t K_st_off)")"
        adv "$C_YELLOW" "$(t K_fix_data)"
    else
        mon_row "$(t K_sec_data)" "$(st "$on" "$(t K_st_auto)")"
    fi

    if [[ "$SEC_AU_AutomaticCheckEnabled" == 0 ]]; then
        mon_row "$(t K_sec_check)" "$(st "$C_YELLOW" "$(t K_st_off)")"
        # From macOS 15 on, Apple's guide lists no switch of its own for this.
        if (( PLAT_OS >= 1500 )); then
            adv "$C_YELLOW" "$(t K_fix_check_15)"
        else
            adv "$C_YELLOW" "$(t K_fix_check)"
        fi
    else
        mon_row "$(t K_sec_check)" "$(st "$on" "$(t K_st_on)")"
    fi

    if [[ -n "$full" ]]; then
        # Judged by its English name, shown in macOS's own words.
        case "$SEC_BOOT_EN" in
            "Full Security") mon_row "$(t K_sec_boot)" "$(st "$C_GREEN" "$SEC_BOOT")" ;;
            "Reduced Security"|"Permissive Security"|"Medium Security"|"No Security")
                             mon_row "$(t K_sec_boot)" "$(st "$C_YELLOW" "$SEC_BOOT")"
                             adv "$C_YELLOW" "$(t K_fix_boot)" ;;
            *)               [[ -z "$SEC_BOOT" ]] || mon_row "$(t K_sec_boot)" "$(st "$C_MUTED" "$SEC_BOOT")" ;;
        esac
        case "$SEC_ALOCK" in
            on)  mon_row "$(t K_sec_alock)" "$(t K_st_on)" ;;
            off) mon_row "$(t K_sec_alock)" "$(t K_st_off)" ;;
        esac
    elif (( SEC_MANAGED == 1 )); then
        note "$(t K_sec_au_mdm)"
    fi
    return 0
}

sec_draw() {
    ADV=()
    sec_rows full
    printf '\n'
    note "$(t K_sec_todo)"
    # macOS 27 no longer honours the legacy Software Update settings (Apple
    # 148830): the two rows read from them are for reference only.
    if (( PLAT_OS >= 2700 )); then
        note "$(t K_sec_au_ref)"
    elif (( SEC_MANAGED == 1 )); then
        note "$(t K_sec_au_mdm)"
    fi
    adv_draw
}

screen_secstat() { view_static sec_read sec_draw; }

# ---------------------------------------------------------------- MDM
# Read-only. macopt never removes the hosts lines, renews enrollment or helps
# get around MDM: a Mac assigned in Apple Business Manager belongs to that
# organisation until it releases it.
yes_no() { [[ "$1" == yes ]] && t K_yes || { [[ "$1" == no ]] && t K_no || t K_st_unknown; }; }

mdm_draw() {
    local f v
    ADV=()
    if [[ "$MDM_ENROLLED" == yes ]]; then
        v="$(t K_yes)"
        (( MDM_APPROVED == 1 )) && v+=" ($(t K_mdm_approved))"
        mon_row "$(t K_mdm_enrolled)" "$(st "$C_RED" "$v")"
        adv "$C_RED" "$(t K_fix_mdm_on)"
    else
        mon_row "$(t K_mdm_enrolled)" "$(yes_no "$MDM_ENROLLED")"
    fi
    if [[ "$MDM_DEP" == yes ]]; then
        mon_row "$(t K_mdm_dep)" "$(st "$C_RED" "$(t K_yes)")"
        [[ "$MDM_ENROLLED" == yes ]] || adv "$C_RED" "$(t K_fix_mdm_dep)"
    else
        mon_row "$(t K_mdm_dep)" "$(yes_no "$MDM_DEP")"
    fi
    mon_row "$(t K_mdm_uprof)" "$MDM_USER_PROFILES"

    if (( MDM_HOSTS > 0 )); then
        mon_row "/etc/hosts" "$(st "$C_YELLOW" "$(printf "$(t K_mdm_hosts_n)" "$MDM_HOSTS")")"
        adv "$C_YELLOW" "$(t K_fix_mdm_hosts)"
    else
        mon_row "/etc/hosts" "$(t K_mdm_hosts_none)"
    fi

    if (( ${#MDM_TRACE[@]} > 0 )); then
        section "$(t K_mdm_traces)" "${C_HUE[CUR_G]}"
        printf '\n'
        for f in "${MDM_TRACE[@]}"; do
            printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "$f"
        done
        printf '\n'
        note "$(t K_mdm_traces_note)"
    fi
    if mdm_has_trace .cloudConfigHasActivationRecord || mdm_has_trace .cloudConfigRecordFound; then
        [[ "$MDM_DEP" == yes ]] || adv "$C_YELLOW" "$(t K_fix_mdm_record)"
    fi
    # Bypass tools delete the "assigned" markers and write these two, then
    # block Apple's hosts so macOS cannot ask again.
    if (( MDM_HOSTS > 0 )) && [[ "$MDM_DEP" != yes ]] \
        && mdm_has_trace .cloudConfigRecordNotFound && mdm_has_trace .cloudConfigProfileInstalled; then
        adv "$C_YELLOW" "$(t K_fix_mdm_bypass)"
    fi

    printf '\n'
    note "$(t K_mdm_note)"
    adv_draw
    printf '\n'
    ui_item 1 "$(t K_mdm_sys)"
}

# System-wide profiles need root; `profiles list` only reads them locally.
mdm_profiles() {
    local rc id n=0
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_mdm_sys_run)" sudo -n profiles list
    rc=$?
    if (( rc == 0 )); then
        printf '\n'
        while read -r id; do
            printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$id")"
            n=$(( n + 1 ))
        done < <(sed -n 's/.*profileIdentifier: *//p' "$TASK_LOG" | sort -u)
        (( n == 0 )) && ok "$(t K_mdm_sys_none)"
    fi
    act_result "$rc" K_act_run "$(printf "$(t K_mdm_sys_n)" "$n")"
}

screen_mdm() {
    while :; do
        view_static_ask mdm_read mdm_draw
        case "$REPLY" in
            1) mdm_profiles ;;
            q|Q|__quit__) ui_quit ;;
            *) return 0 ;;
        esac
    done
}

# ---------------------------------------------------------------- launchd items
lb_draw() {
    local dom i n missing=0 open=0 bad=0 color text
    ADV=()
    for dom in daemon agent user; do
        section "$(t "K_lb_$dom")" "${C_HUE[CUR_G]}"
        printf '\n'
        n=0
        for (( i = 0; i < ${#LB_DOM[@]}; i++ )); do
            [[ "${LB_DOM[i]}" == "$dom" ]] || continue
            n=$(( n + 1 ))
            case "${LB_STATE[i]}" in
                ok)      color="$C_GREEN";  text="$(tilde "${LB_PROG[i]}")" ;;
                open)    color="$C_YELLOW"; open=$(( open + 1 ))
                         text="$(printf "$(t K_lb_open)" "$(tilde "${LB_PROG[i]}")")" ;;
                off)     color="$C_MUTED";  text="$(t K_lb_off)" ;;
                unknown) color="$C_MUTED";  text="$(tilde "${LB_PROG[i]}") $G_SEP $(t K_lb_unknown)" ;;
                away)    color="$C_MUTED";  text="$(t K_lb_away) $G_SEP ${LB_PROG[i]}" ;;
                path)    color="$C_MUTED";  text="${LB_PROG[i]} $G_SEP $(t K_lb_path)" ;;
                bad)     color="$C_YELLOW"; text="$(t K_lb_bad)"; bad=$(( bad + 1 )) ;;
                empty)   color="$C_MUTED";  text="$(t K_lb_empty)" ;;
                missing) color="$C_YELLOW"; missing=$(( missing + 1 ))
                         text="$(printf "$(t K_lb_missing)" "$(tilde "${LB_PROG[i]}")")" ;;
            esac
            printf '  %s%s%s %s\n' "$color" "$G_DOT" "$C_RESET" \
                "$(trunc_text "$(( W - 4 ))" "$(cc_disp "${LB_LABEL[i]:-${LB_FILE[i]##*/}}")")"
            [[ -n "$text" ]] && printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$(cc_disp "$text")")" "$C_RESET"
        done
        (( n == 0 )) && printf '  %s%s%s\n' "$C_MUTED" "$(t K_lb_none)" "$C_RESET"
    done
    (( open > 0 )) && adv "$C_YELLOW" "$(printf "$(t K_fix_lb_open)" "$open")"
    (( missing > 0 )) && adv "$C_YELLOW" "$(printf "$(t K_fix_lb_missing)" "$missing")"
    (( bad > 0 )) && adv "$C_YELLOW" "$(printf "$(t K_fix_lb_bad)" "$bad")"
    printf '\n'
    note "$(t K_lb_note)"
    adv_draw "$(t K_lb_fine)"
}

screen_login() { view_static lb_read lb_draw; }
