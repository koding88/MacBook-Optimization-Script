# shellcheck shell=bash
# network.sh — network group screens.

# Same two commands on every macOS from 10.15 to 26 (27 not yet confirmed).
screen_dns() {
    local rc r

    act_open "$(t K_dns_body)"
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    task_run "$(t K_dns_s1)" sudo -n dscacheutil -flushcache
    rc=$?
    task_run "$(t K_dns_s2)" sudo -n killall -HUP mDNSResponder
    r=$?
    (( rc == 0 )) && rc=$r

    act_result "$rc" K_act_run "$(t K_dns_ok)"
}

# ---------------------------------------------------------------- network quality
# networkQuality (macOS 12+, no sudo) takes about 20 seconds and moves a few
# hundred megabytes on a fast line.
screen_netq() {
    local rc key
    act_open "$(t K_nq_body)"
    task_run "$(t K_nq_run)" networkQuality
    rc=$?
    if (( rc != 0 )); then
        act_result "$rc" K_act_run ""
        return 0
    fi
    nq_parse "$TASK_LOG"
    printf '\n'
    if [[ -z "$NQ_DOWN$NQ_UP$NQ_LEVEL" ]]; then
        note "$(t K_nq_unread)"
        pause "$(t K_press_enter)"
        return 0
    fi
    [[ -n "$NQ_DOWN" ]] && mon_row "$(t K_net_down)" "$NQ_DOWN Mbps"
    [[ -n "$NQ_UP" ]] && mon_row "$(t K_net_up)" "$NQ_UP Mbps"
    if [[ -n "$NQ_LEVEL" ]]; then
        case "$NQ_LEVEL" in
            High)   key=K_nq_high; mon_row "$(t K_nq_resp)" "$(st "$C_GREEN" "$(t K_nq_l_high) ($NQ_RPM RPM)")" ;;
            Medium) key=K_nq_med;  mon_row "$(t K_nq_resp)" "$(st "$C_YELLOW" "$(t K_nq_l_med) ($NQ_RPM RPM)")" ;;
            Low)    key=K_nq_low;  mon_row "$(t K_nq_resp)" "$(st "$C_RED" "$(t K_nq_l_low) ($NQ_RPM RPM)")" ;;
            *)      key="";        mon_row "$(t K_nq_resp)" "${C_MUTED}$NQ_LEVEL ($NQ_RPM RPM)${C_RESET}" ;;
        esac
    fi
    [[ -n "$NQ_IDLE" ]] && mon_row "$(t K_nq_idle)" "$NQ_IDLE ms"
    printf '\n'
    [[ -n "$NQ_LEVEL" && -n "$key" ]] && note "$(t "$key")"
    note "$(t K_nq_note)"
    pause "$(t K_press_enter)"
}

# ---------------------------------------------------------------- DNS and ports
netinfo_collect() { net_read; ni_read; }

netinfo_draw() {
    local p i
    mon_net_draw_basic || true
    section "DNS" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( ${#NI_DNS[@]} > 0 )); then
        for (( i = 0; i < ${#NI_DNS[@]}; i++ )); do
            printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "${NI_DNS[i]}"
        done
    else
        note "$(t K_ni_dns_none)"
    fi

    section "$(t K_ni_ports)" "${C_HUE[CUR_G]}"
    printf '\n'
    for p in ${NI_PORTS[@]+"${NI_PORTS[@]}"}; do
        mon_row "${p%%|*}" "$(cut -d'|' -f2 <<< "$p") ${C_MUTED}$G_SEP ${p##*|}${C_RESET}"
    done
    (( ${#NI_PORTS[@]} == 0 )) && note "$(t K_net_none)"
    printf '\n'
    if (( ${#NI_VPN[@]} > 0 )); then
        mon_row "VPN" "$(IFS=,; printf '%s' "${NI_VPN[*]}" | sed 's/,/, /g')"
    else
        mon_row "VPN" "$(t K_ni_none_found)"
    fi
    mon_row "Proxy" "${NI_PROXY:-$(t K_ni_none)}"
    if (( NI_HOSTS > 0 )); then
        mon_row "/etc/hosts" "$(st "$C_YELLOW" "$(printf "$(t K_ni_hosts_n)" "$NI_HOSTS")")"
    else
        mon_row "/etc/hosts" "$(t K_ni_hosts_def)"
    fi
    printf '\n'
    note "$(t K_ni_note)"
}

screen_netinfo() { view_static netinfo_collect netinfo_draw; }
