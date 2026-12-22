# shellcheck shell=bash
# menu.sh — the whole menu as data, shown in two levels: the groups, then the
# items of one group. Items this Mac cannot run stay visible, greyed out, with
# the reason in place of their description.
#
# ITEMS row: <group 1-9>|<label key>|<requirement tokens>|<desc key>|<function>
# Rows must stay sorted by group; an item's number is its place in the group.
# Requirement tokens are documented at item_req (src/core/platform.sh).

MENU_GROUPS=(
    K_g_overview
    K_g_power
    K_g_network
    K_g_security
    K_g_cleanup
    K_g_ui
    K_g_monitor
    K_g_fix
    K_g_display
)
GROUP_COUNT=${#MENU_GROUPS[@]}

ITEMS=(
    "1|K_it_quick||K_it_quick_d|screen_quick"
    "1|K_it_used||K_it_used_d|screen_used"
    "1|K_it_intelapps|as|K_it_intelapps_d|screen_intelapps"
    "1|K_it_tm||K_it_tm_d|screen_tm"
    "1|K_it_report||K_it_report_d|screen_report"

    "2|K_it_pmode|lpm|K_it_pmode_d|screen_pmode"
    "2|K_it_caff||K_it_caff_d|screen_caff"
    "2|K_it_sleep||K_it_sleep_d|screen_sleep"
    "2|K_it_autoboot|autoboot|K_it_autoboot_d|screen_autoboot"
    "2|K_it_batt|batt|K_it_batt_d|screen_batt"
    "2|K_it_chglim|batt|K_it_chglim_d|screen_chglimit"
    "2|K_it_awake||K_it_awake_d|screen_awake"
    "2|K_it_smc||K_it_smc_d|screen_smc"
    "2|K_it_sms|sms|K_it_sms_d|screen_sms"
    "2|K_it_sleeplog||K_it_sleeplog_d|screen_sleeplog"
    "2|K_it_wakeset||K_it_wakeset_d|screen_wakeset"

    "3|K_it_netq|min:1200 cmd:networkQuality|K_it_netq_d|screen_netq"
    "3|K_it_dns||K_it_dns_d|screen_dns"
    "3|K_it_netinfo||K_it_netinfo_d|screen_netinfo"
    "3|K_it_dhcp||K_it_dhcp_d|screen_dhcp"
    "3|K_it_wifi|cmd:wdutil|K_it_wifi_d|screen_wifi"
    "3|K_it_tcp||K_it_tcp_d|screen_tcp"

    "4|K_it_secstat||K_it_secstat_d|screen_secstat"
    "4|K_it_fw||K_it_fw_d|screen_fw"
    "4|K_it_mdm||K_it_mdm_d|screen_mdm"
    "4|K_it_touchid||K_it_touchid_d|screen_touchid"
    "4|K_it_login||K_it_login_d|screen_login"
    "4|K_it_tcc||K_it_tcc_d|screen_tcc"

    "5|K_it_space||K_it_space_d|screen_space"
    "5|K_it_cache||K_it_cache_d|screen_cache"
    "5|K_it_devcache||K_it_devcache_d|screen_devcache"
    "5|K_it_logs||K_it_logs_d|screen_logs"
    "5|K_it_junk||K_it_junk_d|screen_junk"
    "5|K_it_uninstall||K_it_uninstall_d|screen_uninstall"
    "5|K_it_snap||K_it_snap_d|screen_snap"
    "5|K_it_ds||K_it_ds_d|screen_dsstore"
    "5|K_it_spot||K_it_spot_d|screen_spot"
    "5|K_it_ai||K_it_ai_d|screen_ai"

    "6|K_it_anim||K_it_anim_d|screen_anim"
    "6|K_it_dock||K_it_dock_d|screen_dock"
    "6|K_it_glass|min:2600|K_it_glass_d|screen_glass"
    "6|K_it_finder||K_it_finder_d|screen_finder"
    "6|K_it_windows||K_it_windows_d|screen_windows"
    "6|K_it_profile||K_it_profile_d|screen_profile"

    "7|K_it_cpu||K_it_cpu_d|screen_mon_cpu"
    "7|K_it_gpu||K_it_gpu_d|screen_mon_gpu"
    "7|K_it_mem||K_it_mem_d|screen_mon_mem"
    "7|K_it_battm|batt|K_it_battm_d|screen_mon_batt"
    "7|K_it_disk||K_it_disk_d|screen_mon_disk"
    "7|K_it_net||K_it_net_d|screen_mon_net"
    "7|K_it_therm||K_it_therm_d|screen_mon_therm"
    "7|K_it_slow||K_it_slow_d|screen_mon_slow"

    "8|K_it_crash||K_it_crash_d|screen_crash"
    "8|K_it_restart||K_it_restart_d|screen_restart"
    "8|K_it_electron|min:2600 upto:26|K_it_electron_d|screen_electron"
    "8|K_it_font||K_it_font_d|screen_font"
    "8|K_it_homeperm||K_it_homeperm_d|screen_homeperm"
    "8|K_it_verify||K_it_verify_d|screen_verify"
    "8|K_it_purge||K_it_purge_d|screen_purge"
    "8|K_it_maxfiles||K_it_maxfiles_d|screen_maxfiles"
    "8|K_it_trim|intel|K_it_trim_d|screen_trim"
    "8|K_it_periodic|upto:14 cmd:periodic|K_it_periodic_d|screen_periodic"

    "9|K_it_dispinfo||K_it_dispinfo_d|screen_dispinfo"
    "9|K_it_res||K_it_res_d|screen_res"
    "9|K_it_hidpi||K_it_hidpi_d|screen_hidpi"
)

# Letter keys on the group screen: <key>|<label key>|<function>
APP_KEYS=(
    "A|K_menu_about|screen_about"
    "H|K_menu_history|screen_history"
    "L|K_menu_language|i18n_change"
    "R|K_menu_restore|screen_restore_all"
    "O|K_menu_quick|screen_quick_opt"
    "U|K_menu_update|screen_update"
    "Q|K_menu_quit|ui_quit"
)

MENU_AT=0     # 0 = group list, 1..9 = inside that group
MENU_MSG=""   # one-shot line shown above the prompt

# ---------------------------------------------------------------- prepare
# Every line is built once per language and width; a redraw only prints.
MENU_PREP=""

menu_prepare() {
    local stamp="${MACOPT_LANG:-}:$W"
    [[ "$MENU_PREP" == "$stamp" ]] && return 0
    MENU_PREP="$stamp"

    local entry ig label req desc fn g k=0 n lw maxw text key lkey line keys

    for (( g = 0; g < GROUP_COUNT; g++ )); do
        GROUP_N[g]=0
        GROUP_W[g]=0
        GROUP_BODY[g]=""
    done

    # Pass 1: availability, and the widest label of each group.
    for entry in "${ITEMS[@]}"; do
        IFS='|' read -r ig label req desc fn <<< "$entry"
        g=$(( ig - 1 ))
        (( GROUP_N[g] == 0 )) && GROUP_FIRST[g]=$k
        GROUP_N[g]=$(( GROUP_N[g] + 1 ))

        ITEM_LABEL[k]="$label"
        ITEM_FN[k]="$fn"
        if item_req "$req"; then
            ITEM_OK[k]=1
            ITEM_TEXT[k]="$( [[ -n "$desc" ]] && t "$desc" )"
        else
            ITEM_OK[k]=0
            ITEM_TEXT[k]="$REQ_WHY"
        fi
        lw=$(disp_width "$(t "$label")")
        (( lw > GROUP_W[g] )) && GROUP_W[g]=$lw
        k=$(( k + 1 ))
    done

    # Pass 2: the lines of each group screen.
    for (( g = 0; g < GROUP_COUNT; g++ )); do
        # A group of 11 rows or more drops the blank under its title, so only
        # the blank first line leaves a 24-line terminal (Power & battery has
        # 11). With a message to show, ui_main_menu drops the other blanks too.
        GROUP_BODY[g]="$(section "$(t "${MENU_GROUPS[g]}")" "${C_HUE[g]}")"$'\n'
        (( GROUP_N[g] <= 10 )) && GROUP_BODY[g]+=$'\n'
        for (( n = 1; n <= GROUP_N[g]; n++ )); do
            k=$(( GROUP_FIRST[g] + n - 1 ))
            label="$(t "${ITEM_LABEL[k]}")"
            lw=$(disp_width "$label")
            maxw=$(( W - 10 - GROUP_W[g] ))
            text=""
            [[ -n "${ITEM_TEXT[k]}" ]] && (( maxw > 3 )) && text="$(trunc_text "$maxw" "${ITEM_TEXT[k]}")"
            if (( ITEM_OK[k] == 1 )); then
                printf -v line '  %s%s%2s%s  %s%*s  %s%s%s' \
                    "${C_HUE[g]}" "$C_BOLD" "$n" "$C_RESET" "$label" \
                    "$(( GROUP_W[g] - lw ))" '' "$C_MUTED" "$text" "$C_RESET"
            else
                printf -v line '  %s%2s  %s%*s  %s%s' \
                    "$C_DIM" "$n" "$label" "$(( GROUP_W[g] - lw ))" '' "$text" "$C_RESET"
            fi
            GROUP_BODY[g]+="$line"$'\n'
        done
        GROUP_BODY[g]+=$'\n'"$(menu_footer "$(kbd 0) $(t K_menu_back)" "$(kbd Q) $(t K_menu_quit)")"
    done

    # The group screen: one line per group.
    maxw=0
    for (( g = 0; g < GROUP_COUNT; g++ )); do
        lw=$(disp_width "$(t "${MENU_GROUPS[g]}")")
        (( lw > maxw )) && maxw=$lw
    done
    MAIN_BODY=""
    for (( g = 0; g < GROUP_COUNT; g++ )); do
        label="$(t "${MENU_GROUPS[g]}")"
        lw=$(disp_width "$label")
        text="$(trunc_text "$(( W - 14 - maxw ))" "$(t "${MENU_GROUPS[g]}_d")")"
        printf -v line '  %s%s%2s%s  %s%s%s %s%s%s%*s  %s%s%s' \
            "${C_HUE[g]}" "$C_BOLD" "$(( g + 1 ))" "$C_RESET" \
            "${C_HUE[g]}" "$G_DOT" "$C_RESET" \
            "$C_BOLD" "$label" "$C_RESET" "$(( maxw - lw ))" '' \
            "$C_MUTED" "$text" "$C_RESET"
        MAIN_BODY+="$line"$'\n'
    done

    keys=()
    for entry in "${APP_KEYS[@]}"; do
        IFS='|' read -r key lkey fn <<< "$entry"
        keys[${#keys[@]}]="$(kbd "$key") $(t "$lkey")"
    done
    MAIN_BODY+=$'\n'"$(menu_footer "${keys[@]}")"
}

# menu_footer <key>... — a rule, the keys (wrapped to the width), and the
# input hint on the right of the last line, or below it when there is no room.
menu_footer() {
    local item line="" hint gap
    rule
    for item in "$@"; do
        if [[ -n "$line" ]] && (( $(vis_width "$line   $item") > W - 2 )); then
            printf '  %s\n' "$line"
            line="$item"
        else
            line="${line:+$line   }$item"
        fi
    done
    hint="${C_MUTED}$(t K_hint_pick)${C_RESET}"
    gap=$(( W - 2 - $(vis_width "$line") - $(vis_width "$hint") ))
    if (( gap >= 2 )); then
        printf '  %s%*s%s' "$line" "$gap" '' "$hint"
    else
        printf '  %s\n  %s' "$line" "$hint"
    fi
}

# ---------------------------------------------------------------- dispatch
# Returns 1 for a key that means nothing here.
menu_dispatch() {
    local key entry k lkey fn n

    # Letters work in either case; leading zeros are not octal. Digits are
    # spelled out: in a UTF-8 locale [0-9] also takes ½, ¹, ² and ³.
    key=$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')
    [[ "$key" =~ ^[0123456789]+$ ]] && key=$(( 10#$key ))

    if (( MENU_AT == 0 )); then
        for entry in "${APP_KEYS[@]}"; do
            IFS='|' read -r k lkey fn <<< "$entry"
            [[ "$k" == "$key" ]] || continue
            "$fn"
            task_quit_if_stopped
            return 0
        done
        [[ "$key" =~ ^[0123456789]+$ ]] && (( key >= 1 && key <= GROUP_COUNT )) || return 1
        MENU_AT=$key
        return 0
    fi

    case "$key" in
        0|B) MENU_AT=0; return 0 ;;
    esac
    CUR_G=$(( MENU_AT - 1 ))
    [[ "$key" =~ ^[0123456789]+$ ]] && (( key >= 1 && key <= GROUP_N[CUR_G] )) || return 1

    n=$(( GROUP_FIRST[CUR_G] + key - 1 ))
    CUR_ITEM="${ITEM_LABEL[n]}"
    if (( ITEM_OK[n] == 0 )); then
        MENU_MSG="$(t "$CUR_ITEM"): ${ITEM_TEXT[n]}"
        return 0
    fi
    "${ITEM_FN[n]}"
    # An action that ends without a result card (a measurement) still quits
    # after a Ctrl-C.
    task_quit_if_stopped
    return 0
}

ui_main_menu() {
    local body nl=$'\n' gap=$'\n'
    # A plan's flags (Quick optimize, Put everything back) end with it,
    # whatever way it was left.
    ACT_AUTO=0; ACT_BATCH=0
    theme_width
    menu_prepare
    screen_clear
    ui_header
    if (( MENU_AT == 0 )); then
        printf '\n%s\n' "$MAIN_BODY"
        upd_notice
    else
        body="${GROUP_BODY[MENU_AT-1]}"
        # A long group and a message: 24 lines only without the blank ones.
        if [[ -n "$MENU_MSG" ]] && (( GROUP_N[MENU_AT-1] >= 10 )); then
            body="${body//$nl$nl/$nl}"
            body="${body#$nl}"
            gap=""
        fi
        printf '%s\n' "$body"
    fi
    if [[ -n "$MENU_MSG" ]]; then
        printf '%s' "$gap"
        note "$MENU_MSG"
        MENU_MSG=""
    fi
    ui_prompt
}
