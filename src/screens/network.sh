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
    # Without a network wdutil prints the name None and a signal of 0 dBm.
    if [[ -z "$WF_SSID" || "$WF_SSID $WF_RSSI" == "None 0" ]]; then
        mon_row "Wi-Fi" "$(t K_wf_nocon)"
        return 0
    fi
    # From macOS 15 the name reads "<redacted>".
    if [[ "$WF_SSID" == *redacted* ]]; then
        mon_row "$(t K_net_ssid)" "${C_MUTED}$(t K_net_ssid_hidden)${C_RESET}"
    else
        mon_row "$(t K_net_ssid)" "$(cc_disp "$WF_SSID")"
    fi

    case "$WF_SEC" in
        *WPA3*|*WPA2*) mon_row "$(t K_wf_sec)" "$(st "$C_GREEN" "$WF_SEC")" ;;
        "")            ;;
        *WPA*|*WEP*)   mon_row "$(t K_wf_sec)" "$(st "$C_RED" "$WF_SEC")"
                       adv "$C_RED" "$(t K_fix_wf_sec)" ;;
        # Enhanced Open encrypts without a password and can read None too.
        None)          mon_row "$(t K_wf_sec)" "$(st "$C_RED" "$WF_SEC")"
                       adv "$C_RED" "$(t K_fix_wf_open)" ;;
        *)             v="$WF_SEC"
                       [[ "$v" == "?" ]] && v="$(t K_st_unknown)"
                       mon_row "$(t K_wf_sec)" "${C_MUTED}$v${C_RESET}"
                       adv "$C_BLUE" "$(t K_fix_wf_unk)" ;;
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
            # A weak signal in a quiet band has a low SNR as well.
            (( WF_RSSI >= -70 || WF_NOISE > -80 )) && adv "$C_YELLOW" "$(t K_fix_wf_noise)"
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

# ---------------------------------------------------------------- DHCP
screen_dhcp() {
    local i v
    while :; do
        dh_read
        act_open "$(t K_dh_body)"
        if (( ${#DH_DEV[@]} == 0 )); then
            act_cancel "$(t K_dh_none)"
            return 0
        fi
        for (( i = 0; i < ${#DH_DEV[@]}; i++ )); do
            v="${DH_IP[i]:-$(t K_st_unknown)}"
            [[ -n "${DH_ROUTER[i]}" ]] && v+=" $G_SEP $(t K_dh_router) ${DH_ROUTER[i]}"
            [[ "${DH_DEV[i]}" == "$DH_MAIN" ]] && v+=" $G_SEP $(t K_dh_main)"
            ui_item "$(( i + 1 ))" "${DH_PORT[i]} (${DH_DEV[i]})" "$v"
        done
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *)
                [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#DH_DEV[@]} )) \
                    && dh_renew "${DH_DEV[10#$REPLY - 1]}" ;;
        esac
    done
}

# dh_renew <device> — nothing to undo: a renewal changes no setting.
dh_renew() {
    local dev="$1" old rc
    act_open ""
    old=$(dh_stamp "$dev")
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(printf "$(t K_dh_s_renew)" "$dev")" sudo -n scutil --renew "$dev"
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_dh_s_wait)" dh_wait "$dev" "$old"
        rc=$?
    fi
    # Without a lease time to compare (before macOS 13), only the request is sure.
    if [[ -n "$old" ]]; then
        act_result "$rc" K_act_run "$(printf "$(t K_dh_ok)" "$dev" "$(ipconfig getifaddr "$dev" 2>/dev/null)")"
    else
        act_result "$rc" K_act_run "$(printf "$(t K_dh_ok_req)" "$dev" "$(ipconfig getifaddr "$dev" 2>/dev/null)")"
    fi
}

# ---------------------------------------------------------------- TCP
tcp_label() {
    case "$1" in
        net.inet.tcp.delayed_ack)        printf 'delayed_ack' ;;
        net.inet.tcp.mssdflt)            printf 'mssdflt' ;;
        net.inet.tcp.blackhole)          printf 'blackhole (TCP)' ;;
        net.inet.udp.blackhole)          printf 'blackhole (UDP)' ;;
        net.inet.tcp.path_mtu_discovery) printf 'path MTU disc.' ;;
        net.inet.tcp.always_keepalive)   printf 'always_keepalive' ;;
    esac
}

# With the firewall's stealth mode on, blackhole 2 (TCP) and 1 (UDP) are its own
# values (socketfilterfw writes them, macOS 13.2), not somebody's tweak. A
# firewall that is off writes 0 to both, though its stealth setting still reads on.
screen_tcp() {
    local oid i n v d ack
    fw_read
    while :; do
        tcp_read
        act_open "$(t K_tcp_body)"
        i=0
        for oid in $TCP_OIDS; do
            v="${TCP_VAL[i]}"; d=$(tcp_def "$oid")
            if [[ -z "$v" ]]; then
                mon_row "$(tcp_label "$oid")" "${C_MUTED}$(t K_st_unknown)${C_RESET}"
            elif [[ "$v" == "$d" ]]; then
                mon_row "$(tcp_label "$oid")" "$v ${C_MUTED}$G_SEP $(t K_tcp_def)${C_RESET}"
            elif [[ "$FW_global$FW_stealth" == onon && ( "$oid=$v" == net.inet.tcp.blackhole=2 || "$oid=$v" == net.inet.udp.blackhole=1 ) ]]; then
                mon_row "$(tcp_label "$oid")" "$v ${C_MUTED}$G_SEP $(t K_tcp_stealth)${C_RESET}"
            else
                mon_row "$(tcp_label "$oid")" "$(st "$C_YELLOW" "$v $G_SEP $(printf "$(t K_tcp_def_is)" "$d")")"
            fi
            i=$(( i + 1 ))
        done
        if [[ -r /etc/sysctl.conf ]]; then
            n=$(grep -cE '^[[:space:]]*net\.' /etc/sysctl.conf)
            (( n > 0 )) && mon_row "/etc/sysctl.conf" "$(st "$C_YELLOW" "$(printf "$(t K_tcp_conf)" "$n")")"
        fi
        printf '\n'
        note "$(t K_tcp_note)"
        printf '\n'
        ack="${TCP_VAL[0]}"
        if [[ "$ack" == 0 ]]; then
            ui_item_off 1 "$(t K_tcp_o_smb)" "$(printf "$(t K_tcp_is)" 0)"
        else
            ui_item 1 "$(t K_tcp_o_smb)"
        fi
        if [[ "$ack" == 3 ]]; then
            ui_item_off 2 "$(t K_tcp_o_def)" "$(printf "$(t K_tcp_is)" 3)"
        else
            ui_item 2 "$(t K_tcp_o_def)"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) [[ "$ack" != 0 ]] && tcp_ack_set 0 ;;
            2) [[ "$ack" != 3 ]] && tcp_ack_set 3 ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# tcp_ack_set <0|3> — lasts until restart; "back" is macOS's own value, so
# this screen keeps nothing for undo (Quick optimize keeps what it replaces).
tcp_ack_set() {
    local rc ok
    act_open ""
    if [[ "$1" == 0 ]]; then
        note "$(t K_tcp_w_smb)"
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
        ok="$(t K_tcp_ok_smb)"
    else
        ok="$(t K_tcp_ok_def)"
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    tcp_write "$1"
    rc=$?
    # Set by hand to what it was before Quick optimize: nothing to put back.
    (( rc == 0 )) && [[ "$(saved_get tcp.delayed_ack)" == "$1" ]] && { saved_del tcp.delayed_ack; saved_del tcp.boot; }
    act_result "$rc" K_act_apply "$ok"
}

tcp_write() { # tcp_write <0-3> — write, read back
    local rc
    task_run "$(t K_ds_s_write)" sudo -n sysctl -w "net.inet.tcp.delayed_ack=$1"
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" tcp_ack_is "$1"
        rc=$?
    fi
    return "$rc"
}

# tcp_undo — delayed_ack as it was before Quick optimize set 3 in this boot
# (tcp.delayed_ack, tcp.boot), for Put everything back. A record from another
# boot is gone already: the restart put macOS's value back.
tcp_undo() {
    local v rc=0
    act_open ""
    if ! tcp_kept; then
        act_result 0 K_act_undo ""
        return 0
    fi
    saved_get tcp.delayed_ack > /dev/null
    v="$SAVED_VAL"
    if ! [[ "$v" =~ ^[0-3]$ ]]; then
        # Never usable: dropped, so Put everything back does not fail on it again.
        saved_del tcp.delayed_ack; saved_del tcp.boot
        printf '%s\n' "$(t K_saved_bad)" > "$TASK_ERR"
        act_result 1 K_act_undo ""
        return 0
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    [[ "$(sysctl -n net.inet.tcp.delayed_ack 2>/dev/null)" == "$v" ]] || tcp_write "$v" || rc=$?
    (( rc == 0 )) && { { saved_del tcp.delayed_ack && saved_del tcp.boot; } || rc=1; }
    act_result "$rc" K_act_undo ""
}
