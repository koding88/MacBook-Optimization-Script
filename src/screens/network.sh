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

# ---------------------------------------------------------------- Wi-Fi details
# `wdutil info` needs root. Only its WIFI section is read; the raw output (MAC
# addresses, Bluetooth device names) is wiped as soon as it is parsed. The
# signal and SNR bands are common rules of thumb, not Apple's.
wf_phy_name() {
    case "$1" in
        11be) printf 'Wi-Fi 7 (802.11be)' ;;
        11ax) [[ "$WF_BAND" == 6 ]] && printf 'Wi-Fi 6E (802.11ax)' || printf 'Wi-Fi 6 (802.11ax)' ;;
        11ac) printf 'Wi-Fi 5 (802.11ac)' ;;
        11n)  printf 'Wi-Fi 4 (802.11n)' ;;
        *)    printf '802.%s' "$1" ;;
    esac
}

wf_draw() {
    local v snr
    ADV=()
    if [[ "$WF_POWER" == Off ]]; then
        mon_row "Wi-Fi" "$(t K_st_off)"
        return 0
    fi
    if [[ -z "$WF_SSID" ]]; then
        mon_row "Wi-Fi" "$(t K_wf_nocon)"
        return 0
    fi
    mon_row "$(t K_net_ssid)" "$WF_SSID"

    case "$WF_SEC" in
        *WPA3*|*WPA2*) mon_row "$(t K_wf_sec)" "$(st "$C_GREEN" "$WF_SEC")" ;;
        "")            ;;
        *)             mon_row "$(t K_wf_sec)" "$(st "$C_RED" "$WF_SEC")"
                       adv "$C_RED" "$(t K_fix_wf_sec)" ;;
    esac
    [[ -n "$WF_PHY" ]] && mon_row "$(t K_wf_std)" "$(wf_phy_name "$WF_PHY")"
    if [[ -n "$WF_BAND" ]]; then
        v="$WF_BAND GHz $G_SEP $(printf "$(t K_wf_ch)" "$WF_CH")${WF_WIDTH:+ $G_SEP $WF_WIDTH MHz}"
        mon_row "$(t K_wf_band)" "$v"
    fi

    if [[ -n "$WF_RSSI" ]]; then
        if (( WF_RSSI >= -60 )); then
            mon_row "$(t K_wf_rssi)" "$(st "$C_GREEN" "$WF_RSSI dBm $G_SEP $(t K_wf_good)")"
        elif (( WF_RSSI >= -70 )); then
            mon_row "$(t K_wf_rssi)" "$(st "$C_YELLOW" "$WF_RSSI dBm $G_SEP $(t K_wf_fair)")"
        else
            mon_row "$(t K_wf_rssi)" "$(st "$C_RED" "$WF_RSSI dBm $G_SEP $(t K_wf_weak)")"
            adv "$C_YELLOW" "$(t K_fix_wf_weak)"
        fi
    fi
    if [[ -n "$WF_RSSI" && -n "$WF_NOISE" ]]; then
        snr=$(( WF_RSSI - WF_NOISE ))
        mon_row "$(t K_wf_noise)" "$WF_NOISE dBm"
        if (( snr >= 25 )); then
            mon_row "SNR" "$(st "$C_GREEN" "$snr dB $G_SEP $(t K_wf_good)")"
        elif (( snr >= 15 )); then
            mon_row "SNR" "$(st "$C_YELLOW" "$snr dB $G_SEP $(t K_wf_fair)")"
        else
            mon_row "SNR" "$(st "$C_RED" "$snr dB $G_SEP $(t K_wf_weak)")"
            adv "$C_YELLOW" "$(t K_fix_wf_noise)"
        fi
    fi
    [[ -n "$WF_RATE" ]] && mon_row "$(t K_wf_rate)" "$WF_RATE Mbps${WF_NSS:+ $G_SEP $(printf "$(t K_wf_nss)" "$WF_NSS")}"
    [[ "$WF_BAND" == 2.4 ]] && adv "$C_BLUE" "$(t K_fix_wf_24)"
    printf '\n'
    note "$(t K_wf_note)"
    adv_draw
}

screen_wifi() {
    local rc
    act_open "$(t K_wf_body)"
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_wf_run)" sudo -n wdutil info
    rc=$?
    if (( rc != 0 )); then
        : > "$TASK_LOG"
        act_result "$rc" K_act_run ""
        return 0
    fi
    wf_parse "$TASK_LOG"
    : > "$TASK_LOG"
    printf '\n'
    wf_draw
    pause "$(t K_press_enter)"
}
