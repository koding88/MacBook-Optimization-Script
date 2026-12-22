# shellcheck shell=bash
# security_set.sh — Security group, the parts that change settings: firewall
# and Touch ID for sudo. Same steps as power_set.sh: admin rights once, the
# old value kept for undo, the write, a read-back, a line in the history.

# ---------------------------------------------------------------- firewall
fw_name() {
    case "$1" in
        global)    t K_sec_fw ;;
        stealth)   t K_sec_stealth ;;
        block)     t K_fw_block ;;
        signed)    t K_fw_signed ;;
        signedapp) t K_fw_signedapp ;;
    esac
}

fw_state() { # fw_state <key> — the value as shown; the main switch in colour
    local v
    v=$(fw_val "$1")
    case "$1:$v" in
        global:on)  st "$C_GREEN" "$(t K_st_on)" ;;
        global:off) st "$C_YELLOW" "$(t K_st_off)" ;;
        *:on)       t K_st_on ;;
        *:off)      t K_st_off ;;
        *)          t K_st_unknown ;;
    esac
}

fw_flip() { [[ "$1" == on ]] && printf off || printf on; }

fw_apps_draw() {
    local a p n i=0 max=10
    section "$(printf "$(t K_fw_apps)" "${#FW_APPS[@]}")" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( ${#FW_APPS[@]} == 0 )); then
        note "$(t K_fw_no_apps)"
        return 0
    fi
    for a in "${FW_APPS[@]}"; do
        (( i < max )) || break
        p="${a%|*}"; n="${p##*/}"; n="${n%.app}"
        n=$(LC_ALL=C tr -d '\000-\037\177' <<< "$n")
        if [[ "${a##*|}" == block ]]; then
            printf '  %s%s%s %s\n' "$C_YELLOW" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$n $G_SEP $(t K_fw_deny)")"
        else
            printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$n $G_SEP $(t K_fw_allow)")"
        fi
        i=$(( i + 1 ))
    done
    (( ${#FW_APPS[@]} > max )) && note "$(printf "$(t K_fw_apps_more)" "$(( ${#FW_APPS[@]} - max ))")"
    return 0
}

screen_fw() {
    local k n v
    while :; do
        fw_read
        fw_apps_read
        act_open "$(t K_fw_body)"
        if [[ -z "$FW_global" ]]; then
            act_cancel "$(t K_fw_none)"
            return 0
        fi
        for k in $FW_KEYS; do
            mon_row "$(fw_name "$k")" "$(fw_state "$k")"
        done
        fw_apps_draw

        section "$(t K_fw_presets)" "${C_HUE[CUR_G]}"
        printf '\n'
        ui_item 1 "$(t K_fw_p_basic)" "$(t K_fw_p_basic_d)"
        ui_item 2 "$(t K_fw_p_public)" "$(t K_fw_p_public_d)"
        ui_item 3 "$(t K_fw_p_lock)" "$(t K_fw_p_lock_d)"
        ui_item 4 "$(t K_fw_p_apple)" "$(t K_fw_p_apple_d)"
        section "$(t K_fw_switches)" "${C_HUE[CUR_G]}"
        printf '\n'
        n=5
        for k in $FW_KEYS; do
            v=$(fw_val "$k")
            if [[ -n "$v" ]]; then
                ui_item "$n" "$(fw_name "$k")" "$(t "K_fw_to_$(fw_flip "$v")")"
            else
                ui_item_off "$n" "$(fw_name "$k")" "$(t K_st_unknown)"
            fi
            n=$(( n + 1 ))
        done
        printf '\n'
        if fw_saved; then
            ui_item 10 "$(t K_ds_opt_undo)"
        else
            ui_item_off 10 "$(t K_ds_opt_undo)" "$(t K_ds_no_undo)"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) fw_preset_run basic ;;
            2) fw_preset_run public ;;
            3) fw_preset_run lockdown ;;
            4) fw_preset_run apple ;;
            5) fw_toggle global ;;
            6) fw_toggle stealth ;;
            7) fw_toggle block ;;
            8) fw_toggle signed ;;
            9) fw_toggle signedapp ;;
            10) fw_saved && fw_undo ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

fw_preset_run() {
    local pairs
    pairs=$(fw_preset "$1")
    act_open ""
    # shellcheck disable=SC2086
    if fw_are $pairs; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    if [[ "$1" == lockdown ]]; then
        note "$(t K_fw_w_block)"
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    fi
    # shellcheck disable=SC2086
    fw_run $pairs
}

fw_toggle() {
    local k="$1" v
    v=$(fw_val "$k")
    [[ -n "$v" ]] || return 0
    v=$(fw_flip "$v")
    act_open ""
    case "$k:$v" in
        global:off)              note "$(t K_fw_w_off)" ;;
        block:on)                note "$(t K_fw_w_block)" ;;
        signed:off|signedapp:off) note "$(t K_fw_w_signed)" ;;
    esac
    case "$k:$v" in
        global:off|block:on|signed:off|signedapp:off)
            ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; } ;;
    esac
    fw_run "$k" "$v"
}

# fw_known <key> <value>... — 0 when each of these switches could be read;
# else says which could not. An unknown value would be kept for undo as
# macopt's own, later.
fw_known() {
    while (( $# >= 2 )); do
        [[ -n "$(fw_val "$1")" ]] || { act_cancel "$(printf "$(t K_fw_unknown)" "$(fw_name "$1")")"; return 1; }
        shift 2
    done
    return 0
}

# fw_run <key> <value>... — one step per switch that changes
fw_run() {
    local rc=0 k v had=""
    fw_known "$@" || return 0
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    # Read again: these are the values kept for undo.
    fw_read
    fw_known "$@" || return 0
    for k in $FW_KEYS; do saved_get "fw.$k" > /dev/null && had+=" $k"; done
    task_run "$(t K_ds_s_save)" fw_save "$@" || { fw_forget "$had"; act_result 1 K_act_apply ""; return 0; }
    while (( $# >= 2 )); do
        k="$1"; v="$2"; shift 2
        [[ "$(fw_val "$k")" == "$v" ]] && continue
        task_run "$(fw_name "$k") $G_SEP $(t "K_fw_to_$v")" fw_set "$k" "$v"
        rc=$?
        (( rc == 0 )) || break
    done
    (( rc == 0 )) || fw_forget "$had"
    if (( rc == 3 )); then
        printf '\n'
        finding "$C_YELLOW" "$(t K_fw_managed)"
    fi
    act_result "$rc" K_act_apply ""
}

fw_undo() {
    local rc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_ds_s_restore)" fw_restore
    rc=$?
    if (( rc == 3 )); then
        printf '\n'
        finding "$C_YELLOW" "$(t K_fw_managed)"
    fi
    act_result "$rc" K_act_undo ""
}

# ---------------------------------------------------------------- Touch ID for sudo
screen_touchid() {
    while :; do
        tid_read
        act_open "$(t K_tid_body)"
        if (( TID_ON == 1 )); then
            mon_row "$(t K_ds_now)" "$(st "$C_GREEN" "$(t K_st_on)")"
        else
            mon_row "$(t K_ds_now)" "$(t K_st_off)"
        fi
        mon_row "$(t K_tid_file)" "$TID_FILE"
        if [[ "$TID_FINGERS" =~ ^[1-9] ]]; then
            mon_row "$(t K_tid_fingers)" "$TID_FINGERS"
        else
            mon_row "$(t K_tid_fingers)" "$(st "$C_YELLOW" "${TID_FINGERS:-$(t K_st_unknown)}")"
        fi
        printf '\n'
        if [[ "$TID_FINGERS" == 0 ]]; then
            finding "$C_YELLOW" "$(t K_tid_nofinger)"
        elif [[ -z "$TID_FINGERS" ]]; then
            note "$(t K_tid_finger_unknown)"
        fi
        (( TID_ODD == 1 )) && finding "$C_YELLOW" "$(t K_tid_odd)"
        (( TID_MODERN == 0 )) && finding "$C_YELLOW" "$(t K_tid_legacy_warn)"
        (( TID_MUX == 1 )) && finding "$C_BLUE" "$(t K_tid_mux)"
        (( TID_MUX == 2 )) && finding "$C_YELLOW" "$(t K_tid_mux_late)"
        printf '\n'
        if (( TID_ODD == 1 )); then
            ui_item_off 1 "$(t K_tid_o_on)" "$(t K_tid_odd_short)"
            ui_item_off 2 "$(t K_tid_o_off)" "$(t K_tid_odd_short)"
        elif (( TID_ON == 1 )); then
            ui_item_off 1 "$(t K_tid_o_on)" "$(t K_tid_is_on)"
            ui_item 2 "$(t K_tid_o_off)"
        else
            if [[ -e "$TID_MOD" ]]; then
                ui_item 1 "$(t K_tid_o_on)"
            else
                ui_item_off 1 "$(t K_tid_o_on)" "$(t K_tid_e_mod)"
            fi
            ui_item_off 2 "$(t K_tid_o_off)" "$(t K_tid_is_off)"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) (( TID_ON == 0 && TID_ODD == 0 )) && [[ -e "$TID_MOD" ]] && tid_enable ;;
            2) (( TID_ON == 1 && TID_ODD == 0 )) && tid_disable ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# tid_enable — write, read back, then one real sudo through the new rules
# (-k: the cached rights are neither used nor renewed). If that fails, the
# rule comes out again while macopt still holds its admin rights.
tid_enable() {
    local rc text old_int made=0
    act_open ""
    tid_read
    note "$(printf "$(t K_tid_what)" "$TID_FILE")"
    (( TID_MODERN == 0 )) && finding "$C_YELLOW" "$(t K_tid_legacy_warn)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    if (( TID_MODERN == 1 )); then
        saved_get tid.created > /dev/null || made=1
        task_run "$(t K_ds_s_save)" tid_save || { act_result 1 K_act_apply ""; return 0; }
    fi
    task_run "$(t K_ds_s_write)" tid_write_on
    rc=$?
    # Nothing turned on: the record this run made goes again, or Put
    # everything back would later take a sudo_local the user made for macopt's.
    # It stays when the file macopt was to create is there all the same.
    if (( rc != 0 && made == 1 )); then
        tid_read
        if (( TID_ON == 0 )) \
            && [[ ! -e "$TID_FILE" || "$(saved_get tid.created)" == 0 ]]; then
            saved_del tid.created || true
        fi
    fi
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" tid_is 1
        rc=$?
    fi
    if (( rc == 0 )); then
        # After a Ctrl-C in the steps above no test starts: it would wait
        # for an answer. That is a cancelled test too.
        TID_INT=$TASK_STOP
        if (( TID_INT == 0 )); then
            printf '\n'
            note "$(t K_tid_test_now)"
            printf '\n'
            # Ctrl-C here is a failed test: the rule comes out, macopt stays.
            old_int=$(trap -p INT)
            trap 'TID_INT=1' INT
            sudo -k -p "  $(t K_auth_prompt) " true
            rc=$?
            if [[ -n "$old_int" ]]; then eval "$old_int"; else trap - INT; fi
        fi
        (( TID_INT == 1 && rc == 0 )) && rc=130
        if (( rc == 0 )); then
            printf '  %s%s%s %s\n' "$C_GREEN" "$G_OK" "$C_RESET" "$(t K_tid_s_test)"
        else
            printf '  %s%s%s %s\n' "$C_RED" "$G_FAIL" "$C_RESET" "$(t K_tid_s_test)"
            if (( TID_INT == 1 )); then
                printf '%s\n' "$(t K_tid_e_cancel)" > "$TASK_ERR"
            else
                printf '%s\n' "$(t K_tid_e_test)" > "$TASK_ERR"
            fi
            if task_run "$(t K_tid_s_revert)" tid_revert; then
                saved_del tid.created || true
            else
                # In place of the text above, which says it was taken out.
                printf '%s\n' "$(t K_tid_e_revert)" > "$TASK_ERR"
            fi
        fi
    fi
    text="$(t K_tid_on_ok)"
    (( TID_MODERN == 0 )) && text="$(t K_tid_on_ok_legacy)"
    act_result "$rc" K_act_apply "$text"
}

tid_revert() { tid_write_off && tid_is 0; }

tid_disable() {
    local rc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_ds_s_write)" tid_write_off
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" tid_is 0
        rc=$?
    fi
    (( rc == 0 )) && { saved_del tid.created || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"; }
    act_result "$rc" K_act_apply "$(t K_tid_off_ok)"
}
