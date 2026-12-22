# shellcheck shell=bash
# restore.sh — Put everything back (key R, `macopt --restore-all`): every
# change macopt keeps track of goes back through the Undo of its own screen,
# one after the other, after one confirmation. A step that does not work is
# reported at the end and does not stop the others; without admin rights only
# the steps that need them are left out. A new resolution is left to its
# screen: putting it back is a trial the user has to see.

RA_RC=0   # 0 done or nothing to do, 1 something was not put back, 2 cancelled

# ra_group <item key> — its group, counted from 0
ra_group() {
    local e
    for e in "${ITEMS[@]}"; do
        [[ "$e" == *"|$1|"* ]] || continue
        printf '%s' "$(( ${e%%|*} - 1 ))"
        return 0
    done
    return 1
}

# ra_add <item key>[:<label key>] <needs admin 0|1> <command...> — one step of
# the plan. The label (RA_SUB) names the part of the item the step puts back,
# when the item does more than that.
ra_add() {
    local g it="${1%%:*}"
    g=$(ra_group "$it") || return 0
    RA_G[${#RA_G[@]}]="$g"
    RA_IT[${#RA_IT[@]}]="$it"
    RA_SUB[${#RA_SUB[@]}]="${1#"$it"}"
    RA_SUDO[${#RA_SUDO[@]}]="$2"
    shift 2
    RA_CMD[${#RA_CMD[@]}]="$*"
}

# ra_hd_keys — the HiDPI files macopt wrote, as "vendor product" (decimal)
ra_hd_keys() {
    local k v p
    [[ -f "$STATE_SAVED" ]] || return 0
    while IFS=$'\t' read -r k _; do
        [[ "$k" =~ ^hidpi\.([0-9a-f]{1,8})\.([0-9a-f]{1,8})$ ]] || continue
        v=$(( 16#${BASH_REMATCH[1]} )); p=$(( 16#${BASH_REMATCH[2]} ))
        printf '%s %s\n' "$v" "$p"
    done < "$STATE_SAVED"
}

ra_has_res() {
    [[ -f "$STATE_SAVED" ]] && grep -Eq $'^res\\.[^\t]+\t' "$STATE_SAVED"
}

# ra_plan — RA_G, RA_IT, RA_SUDO, RA_CMD: what macopt changed and still keeps
# the original of, in menu order. RA_HD: HiDPI files that are another app's now
ra_plan() {
    local ids v p
    RA_G=(); RA_IT=(); RA_SUB=(); RA_SUDO=(); RA_CMD=(); RA_TID_ODD=0; RA_SLEEP=0; RA_HD=()
    # Sleep turned off for the whole system outlives a macopt that was cut
    # short (Keep awake with the lid closed); another tool may have done it.
    if [[ "$(sleep_disabled)" == 1 ]]; then
        RA_SLEEP=1
        ra_add K_it_caff 1 caff_allow
    fi
    pm_saved mode && ra_add K_it_pmode 1 pm_undo_run mode
    pm_saved hibernatemode standby autopoweroff \
        && ra_add K_it_sleep 1 pm_undo_run hibernatemode standby autopoweroff
    { [[ -f "$CHG_PLIST" ]] || saved_get chg.BCLM > /dev/null; } && ra_add K_it_chglim 1 ra_chg
    saved_get sms.value > /dev/null && ra_add K_it_sms 1 sms_undo
    # shellcheck disable=SC2086
    pm_saved $WS_KEYS && ra_add K_it_wakeset 1 pm_undo_run $WS_KEYS
    tcp_kept && ra_add K_it_tcp 1 tcp_undo
    fw_saved && ra_add K_it_fw 1 fw_undo
    if saved_get tid.created > /dev/null; then
        tid_read
        if (( TID_ODD == 1 )); then
            RA_TID_ODD=1
        elif (( TID_ON == 1 )); then
            ra_add K_it_touchid 1 tid_disable
        elif (( TASK_STOP == 0 )); then
            # Already off (by hand, or an enable that failed): nothing to put
            # back. After a Ctrl-C the read may have been cut short (saved_get).
            saved_del tid.created || true
        fi
    fi
    # Only the Time Machine marks: the files moved to the Trash stay there.
    jk_tx_kept && ra_add K_it_junk:K_jk_tx_ra 0 jk_tx_undo
    saved_get "$DS_SAVED" > /dev/null && ra_add K_it_ds 0 ds_undo
    spl_kept && ra_add K_it_spot 1 spl_undo
    ids=$(tw_saved_ids anim);               [[ -n "$ids" ]] && ra_add K_it_anim 0 tw_run restore $ids
    ids=$(tw_saved_ids dock);               [[ -n "$ids" ]] && ra_add K_it_dock 0 tw_run restore $ids
    ids=$(tw_saved_ids glass);              [[ -n "$ids" ]] && ra_add K_it_glass 0 tw_run restore $ids
    ids=$(tw_saved_ids finder shot kb text); [[ -n "$ids" ]] && ra_add K_it_finder 0 tw_run restore $ids
    ids=$(tw_saved_ids windows menubar);    [[ -n "$ids" ]] && ra_add K_it_windows 0 tw_run restore $ids
    mf_rt_expire
    { [[ -e "$MF_DAEMONS/$MF_LABEL.plist" ]] || saved_get mf.f.name > /dev/null \
        || saved_get mf.rt.soft > /dev/null; } && ra_add K_it_maxfiles 1 mf_undo
    while read -r v p; do
        hd_taken "$v" "$p" && RA_HD[${#RA_HD[@]}]=$(hd_file "$v" "$p")
    done < <(ra_hd_keys)
    [[ -n "$(ra_hd_keys)" ]] && ra_add K_it_hidpi 1 ra_hidpi
    return 0
}

ra_chg() {
    chg_read; chg_route; chg_svc_read
    chg_remove
}

# ra_hidpi — remove every HiDPI file macopt wrote, connected display or not
ra_hidpi() {
    local v p f rc=0 r
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    while read -r v p; do
        [[ -n "$v" ]] || continue
        # Before the question below: a Ctrl-C ends this $( ) too (saved_get).
        f=$(hd_file "$v" "$p")
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        # Gone already (removed by hand): only the record is left.
        if [[ ! -e "$f" && ! -L "$f" ]]; then
            saved_del "$(hd_key "$v" "$p")" || rc=1
            continue
        fi
        task_run "$(t K_hd_s_rm) $G_SEP $(hd_file "$v" "$p" | sed "s|^$HD_DIR/||")" hd_rm "$v" "$p"
        r=$?
        [[ -e "$f" ]] || saved_del "$(hd_key "$v" "$p")"
        (( r == 0 || rc != 0 )) || rc=$r
    done < <(ra_hd_keys)
    act_result "$rc" K_act_undo "$(t K_hd_rm_ok)"
}

# ra_name <index> — "Group › Item" of one step
ra_name() {
    printf '%s %s %s' "$(t "${MENU_GROUPS[RA_G[$1]]}")" "$G_CHEV" "$(t "${RA_IT[$1]}")"
}

# ra_sub <index> <width> — the step's label, on a line of its own under its
# name (it would not fit after it); 1 when it has none
ra_sub() {
    [[ -n "${RA_SUB[$1]:-}" ]] || return 1
    printf '%s' "$(trunc_text "$2" "$(t "${RA_SUB[$1]#:}")")"
}

# ra_rows <0|1> — the plan's steps that need no admin rights (0), or those
# that do
ra_rows() {
    local i sub
    for (( i = 0; i < ${#RA_IT[@]}; i++ )); do
        (( RA_SUDO[i] == $1 )) || continue
        printf '  %s%s%s %s\n' "${C_HUE[RA_G[i]]}" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 6 ))" "$(ra_name "$i")")"
        sub=$(ra_sub "$i" "$(( W - 6 ))") && printf '    %s\n' "$sub"
    done
}

ra_tid_text() { printf "$(t K_ra_tid_odd)" "$(t K_g_security) $G_CHEV $(t K_it_touchid)"; }

# ra_left — what this screen does not do, and what macopt has no record of
ra_left() {
    local g f
    if ra_has_res; then
        g=$(ra_group K_it_res)
        printf '\n'
        finding "$C_YELLOW" "$(printf "$(t K_ra_res)" "$(t "${MENU_GROUPS[g]}") $G_CHEV $(t K_it_res)")"
    fi
    if (( RA_SLEEP == 1 )); then
        printf '\n'
        finding "$C_YELLOW" "$(t K_ra_sleep)"
    fi
    if (( RA_TID_ODD == 1 )); then
        printf '\n'
        finding "$C_YELLOW" "$(ra_tid_text)"
    fi
    for f in ${RA_HD[@]+"${RA_HD[@]}"}; do
        printf '\n'
        finding "$C_YELLOW" "$(printf "$(t K_ra_hd_other)" "$f")"
    done
    printf '\n'
    note "$(printf "$(t K_ra_untracked)" "$(t K_g_power) $G_CHEV $(t K_it_autoboot)" \
        "$(t K_g_cleanup) $G_CHEV $(t K_it_spot)" "$(t K_g_security) $G_CHEV $(t K_it_touchid)")"
    if [[ "$PLAT_ARCH" == intel ]]; then
        note "$(printf "$(t K_ra_trim)" "$(t K_g_fix) $G_CHEV $(t K_it_trim)")"
    fi
}

ra_box_text() { # ra_box_text <text> — wrapped inside a result box
    local line
    wrap_text "$(( W - 8 ))" "$1"
    for line in "${WRAPPED[@]}"; do box_row "$line"; done
}

# ra_box_steps <heading> <indexes> — these steps in the result box
ra_box_steps() {
    local i sub
    ra_box_text "$1"
    for i in $2; do
        box_row "  $(trunc_text "$(( W - 10 ))" "$(ra_name "$i")")"
        sub=$(ra_sub "$i" "$(( W - 12 ))") && box_row "    $sub"
    done
}

# ra_left_after <indexes that failed or did not run> — RA_LATER (box rows)
# and RA_NLATER: steps that reported success yet are still in the plan
ra_left_after() {
    local -a old_g old_it old_sub
    local i j sub
    old_g=(${RA_G[@]+"${RA_G[@]}"}); old_it=(${RA_IT[@]+"${RA_IT[@]}"}); old_sub=(${RA_SUB[@]+"${RA_SUB[@]}"})
    RA_LATER=""; RA_NLATER=0
    ra_plan
    for (( j = 0; j < ${#RA_IT[@]}; j++ )); do
        for (( i = 0; i < ${#old_it[@]}; i++ )); do
            [[ "${old_it[i]}" == "${RA_IT[j]}" ]] || continue
            [[ " $1 " == *" $i "* ]] && continue
            RA_LATER+="$(box_row "  $(trunc_text "$(( W - 10 ))" "$(ra_name "$j")")")"$'\n'
            sub=$(ra_sub "$j" "$(( W - 12 ))") && RA_LATER+="$(box_row "    $sub")"$'\n'
            RA_NLATER=$(( RA_NLATER + 1 ))
        done
    done
    RA_G=(${old_g[@]+"${old_g[@]}"})
    RA_IT=(${old_it[@]+"${old_it[@]}"})
    RA_SUB=(${old_sub[@]+"${old_sub[@]}"})
}

screen_restore_all() {
    local i n need=0 failed="" nf=0 na="" ns="" save_g="${CUR_G:-0}" save_it="${CUR_ITEM:-}"
    RA_RC=0
    # Nothing goes back while the kept values cannot be read: the plan would
    # miss steps, and one without its value would write another one back.
    if saved_unread; then
        RA_RC=1
        screen_clear
        ui_header
        section "$(t K_ra_title)"
        printf '\n'
        finding "$C_RED" "$(printf "$(t K_ra_unread)" "$(tilde "$STATE_SAVED")")"
        pause "$(t K_press_enter)"
        return 0
    fi
    ra_plan
    n=${#RA_IT[@]}

    screen_clear
    ui_header
    section "$(t K_ra_title)"
    if (( n == 0 )); then
        # What ra_left names below may still be a change macopt keeps.
        if (( RA_TID_ODD == 1 )); then
            RA_RC=1
        elif ! ra_has_res; then
            printf '\n'
            note "$(t K_ra_none)"
        fi
        ra_left
        pause "$(t K_press_enter)"
        return 0
    fi
    for (( i = 0; i < n; i++ )); do need=$(( need + RA_SUDO[i] )); done
    printf '\n'
    note "$(t K_ra_body)"
    if (( need < n )); then
        printf '\n'
        ra_rows 0
        (( need == 0 )) || printf '\n'
    fi
    if (( need > 0 )); then
        note "$(t K_ra_admin)"
        printf '\n'
        ra_rows 1
    fi
    ra_left
    if ! ui_confirm; then
        RA_RC=2
        return 0
    fi
    if (( need > 0 )); then
        printf '\n'
        if ! auth_sudo; then
            if (( need == n )); then
                act_cancel "$(t K_auth_fail)"
                RA_RC=2
                return 0
            fi
            for (( i = 0; i < n; i++ )); do
                (( RA_SUDO[i] == 1 )) && na+="$i "
            done
        fi
    fi

    ACT_BATCH=1
    for (( i = 0; i < n; i++ )); do
        [[ " $na" == *" $i "* ]] && continue
        CUR_G="${RA_G[i]}"
        CUR_ITEM="${RA_IT[i]}"
        ACT_RC=""
        # Ctrl-C: no next action; the summary names them, then macopt quits.
        # shellcheck disable=SC2086
        (( TASK_STOP == 1 )) || ${RA_CMD[i]}
        if (( TASK_STOP == 1 )) && [[ "$ACT_RC" == cancel || -z "$ACT_RC" ]]; then
            ns+="$i "
        elif [[ "$ACT_RC" != 0 ]]; then
            failed+="$i "
            nf=$(( nf + 1 ))
        fi
    done
    ACT_BATCH=0
    CUR_G="$save_g"; CUR_ITEM="$save_it"

    # A step can work and still keep its record, e.g. limits macOS gives back
    # only after a restart: it shows up in a new plan, so say it is not done.
    # Those left out, or stopped by Ctrl-C, never ran.
    ra_left_after "$failed $na $ns"

    printf '\n'
    if (( nf + RA_NLATER + RA_TID_ODD == 0 )) && [[ -z "$na$ns" ]]; then
        box_top "${C_GREEN}${G_OK}${C_RESET} ${C_BOLD}$(t K_done)${C_RESET}"
        ra_box_text "$(t K_ra_ok)"
    else
        RA_RC=1
        box_top "${C_RED}${G_FAIL}${C_RESET} ${C_BOLD}$(t K_failed)${C_RESET}"
        (( nf > 0 )) && ra_box_steps "$(printf "$(t K_ra_fail)" "$nf" "$n")" "$failed"
        if (( RA_NLATER > 0 )); then
            ra_box_text "$(t K_ra_later)"
            printf '%s' "$RA_LATER"
        fi
        [[ -n "$na" ]] && ra_box_steps "$(t K_ra_noadmin)" "$na"
        [[ -n "$ns" ]] && ra_box_steps "$(t K_ra_stopped)" "$ns"
        (( RA_TID_ODD == 1 )) && ra_box_text "$(ra_tid_text)"
    fi
    box_bottom
    pause "$(t K_press_enter)"
}
