# shellcheck shell=bash
# power_set.sh — Power & battery group, the parts that change settings.
# Each one: admin rights once, the old value kept for undo (first change
# only), the write, a read-back, and a line in the history.

# ---------------------------------------------------------------- shared
# pm_secs_rows <key> <namer fn> — the value named once when every power
# source has the same, else "battery: … · adapter: …"
pm_secs_rows() {
    local s v first="" same=1 out=""
    for s in $PM_SECS; do
        v=$(pm_val "$s" "$1")
        [[ -z "$out" ]] && first="$v"
        [[ "$v" == "$first" ]] || same=0
        out+="${out:+ $G_SEP }$(t "K_pm_sec_$s"): $("$2" "$v")"
    done
    if (( same == 1 )); then
        "$2" "$first"
    else
        printf '%s' "$out"
    fi
}

pm_undo_run() { # pm_undo_run <key>...
    local rc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    pm_read
    task_run "$(t K_ds_s_restore)" pm_restore "$@"
    rc=$?
    act_result "$rc" K_act_undo ""
}

# ---------------------------------------------------------------- energy mode
pm_mode_name() {
    case "$1" in
        0) t K_st_auto ;;
        1) t K_pm_low ;;
        2) t K_pm_high ;;
        *) t K_st_unknown ;;
    esac
}

screen_pmode() {
    while :; do
        pm_read
        act_open "$(t K_pm_body)"
        mon_row "$(t K_ds_now)" "$(pm_secs_rows mode pm_mode_name)"
        printf '\n'
        ui_item 1 "$(t K_pm_o_low)"
        ui_item 2 "$(t K_pm_o_auto)"
        if (( PM_HPM == 1 )); then
            ui_item 3 "$(t K_pm_o_high)"
        else
            ui_item_off 3 "$(t K_pm_o_high)" "$(t K_pm_no_hpm)"
        fi
        if pm_saved mode; then
            ui_item 4 "$(t K_ds_opt_undo)"
        else
            ui_item_off 4 "$(t K_ds_opt_undo)" "$(t K_ds_no_undo)"
        fi
        ui_item 5 "$(t K_pm_o_reset)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) pm_mode_apply 1 ;;
            2) pm_mode_apply 0 ;;
            3) (( PM_HPM == 1 )) && pm_mode_apply 2 ;;
            4) pm_saved mode && pm_undo_run mode ;;
            5) pm_reset ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# pm_mode_apply <0|1|2> — always both power sources, as decided.
pm_mode_apply() {
    local want="$1" rc text="" bad had
    act_open ""
    if pm_are mode "$want"; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    bad=$(pm_unsaved mode)
    if [[ -n "$bad" ]]; then
        note "$(printf "$(t K_pm_no_undo)" "$bad")"
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    had=$(pm_kept mode)
    task_run "$(t K_ds_s_save)" pm_save mode || { pm_forget "$had" mode; act_result 1 K_act_apply ""; return 0; }
    if (( want == 2 )); then
        task_run "$(t K_pm_s_write)" pm_set_high
    else
        task_run "$(t K_pm_s_write)" pm_write "$PM_KEY" "$want"
    fi
    rc=$?
    if (( rc == 0 )); then
        if (( want == 2 )); then
            task_run "$(t K_ds_s_verify)" pm_are_in c mode 2
        else
            task_run "$(t K_ds_s_verify)" pm_are mode "$want"
        fi
        rc=$?
    fi
    (( rc == 0 )) || pm_forget "$had" mode
    (( rc == 0 && want == 2 )) && ! pm_are mode 2 && text="$(t K_pm_ac_only)"
    act_result "$rc" K_act_apply "$text"
}

# pm_set_high — pmset refuses the whole command when a Mac has High Power on
# the adapter only; then it is set for the adapter.
pm_set_high() {
    pm_write "$PM_KEY" 2 > /dev/null 2>&1
    pm_are mode 2 && return 0
    sudo -n pmset -c "$PM_KEY" 2
}

# pm_reset — every power setting back to Apple's defaults (pmset restoredefaults).
# The values kept for undo no longer describe "before macopt", so they go.
pm_reset() {
    local rc s k v sms_was
    act_open "$(t K_pm_reset_warn)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    pm_read
    sms_was=$(pm_val "${PM_SECS%% *}" sms)
    task_run "$(t K_pm_s_reset)" sudo -n pmset restoredefaults
    rc=$?
    # The energy mode is the one value whose default is known everywhere.
    if (( rc == 0 )) && [[ -n "$PM_KEY" ]]; then
        task_run "$(t K_ds_s_verify)" pm_are mode 0
        rc=$?
    fi
    if (( rc == 0 )); then
        for s in b c; do
            for k in mode hibernatemode standby autopoweroff $WS_KEYS; do
                saved_del "pm.$s.$k" || { note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"; break 2; }
            done
        done
        # Hard drive protection (kept by Quick optimize) goes too when the
        # reset leaves nothing to undo: back at the kept value, or changed by
        # the reset itself. Unchanged at 1, it cannot tell: R still offers it.
        if v=$(saved_get sms.value); then
            pm_read
            s=$(pm_val "${PM_SECS%% *}" sms)
            if [[ -n "$s" ]] && [[ "$s" == "$v" || ( -n "$sms_was" && "$s" != "$sms_was" ) ]]; then
                saved_del sms.value || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
            fi
        fi
    fi
    # restoredefaults does not touch the switch of the whole system (pmset
    # disablesleep): it is stored apart from the settings per power source.
    if (( rc == 0 )) && [[ "$(sleep_disabled)" != 0 ]]; then
        caff_sleep_back
        rc=$?
    fi
    act_result "$rc" K_act_reset "$(t K_pm_reset_ok)"
}

# ---------------------------------------------------------------- sleep mode
sl_name() {
    case "$1" in
        0)  t K_sl_0 ;;
        3)  t K_sl_3 ;;
        25) t K_sl_25 ;;
        *)  t K_st_unknown ;;
    esac
}

onoff_name() { case "$1" in 1) t K_st_on ;; 0) t K_st_off ;; *) t K_st_unknown ;; esac; }

# sl_preset <default|noimage|hibernate> — prints the pmset pairs for this Mac
sl_preset() {
    case "$1" in
        default)
            if (( PLAT_BATT == 1 )); then
                printf 'hibernatemode 3'
                pm_has standby && printf ' standby 1'
                pm_has autopoweroff && printf ' autopoweroff 1'
            else
                printf 'hibernatemode 0'
            fi ;;
        noimage)
            printf 'hibernatemode 0'
            pm_has standby && printf ' standby 0'
            pm_has autopoweroff && printf ' autopoweroff 0' ;;
        hibernate)
            printf 'hibernatemode 25' ;;
    esac
}

screen_sleep() {
    local size
    while :; do
        pm_read
        act_open "$(t K_sl_body)"
        mon_row "$(t K_ds_now)" "$(pm_secs_rows hibernatemode sl_name)"
        pm_has standby && mon_row "standby" "$(pm_secs_rows standby onoff_name)"
        pm_has autopoweroff && mon_row "autopoweroff" "$(pm_secs_rows autopoweroff onoff_name)"
        size=$(stat -f %z /var/vm/sleepimage 2>/dev/null)
        if [[ "$size" =~ ^[0-9]+$ ]]; then
            mon_row "$(t K_sl_image)" "$(awk -v b="$size" 'BEGIN { printf "%.1f GB", b / 1073741824 }')"
        else
            mon_row "$(t K_sl_image)" "$(t K_sl_noimage)"
        fi
        printf '\n'
        # Without hibernatemode (Apple silicon virtual Macs) pmset accepts the
        # write but keeps nothing.
        if pm_has hibernatemode; then
            ui_item 1 "$(t K_sl_o_default)"
            ui_item 2 "$(t K_sl_o_noimage)"
            ui_item 3 "$(t K_sl_o_hib)"
        else
            ui_item_off 1 "$(t K_sl_o_default)" "$(t K_sl_no_hib)"
            ui_item_off 2 "$(t K_sl_o_noimage)" "$(t K_sl_no_hib)"
            ui_item_off 3 "$(t K_sl_o_hib)" "$(t K_sl_no_hib)"
        fi
        if pm_saved hibernatemode standby autopoweroff; then
            ui_item 4 "$(t K_ds_opt_undo)"
        else
            ui_item_off 4 "$(t K_ds_opt_undo)" "$(t K_ds_no_undo)"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) pm_has hibernatemode && sl_apply default ;;
            2) pm_has hibernatemode && sl_apply noimage ;;
            3) pm_has hibernatemode && sl_apply hibernate ;;
            4) pm_saved hibernatemode standby autopoweroff && pm_undo_run hibernatemode standby autopoweroff ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

sl_apply() {
    local preset="$1" pairs rc bad had
    act_open ""
    pairs=$(sl_preset "$preset")
    # shellcheck disable=SC2086
    if pm_are $pairs; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    # shellcheck disable=SC2046,SC2086
    bad=$(pm_unsaved $(printf '%s %s\n' $pairs | awk '{ print $1 }'))
    [[ -n "$bad" ]] && note "$(printf "$(t K_pm_no_undo)" "$bad")"
    case "$preset" in
        noimage)   note "$(t K_sl_warn_noimage)" ;;
        hibernate) note "$(t K_sl_warn_hib)" ;;
    esac
    if [[ -n "$bad" || "$preset" != default ]]; then
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    had=$(pm_kept hibernatemode standby autopoweroff)
    task_run "$(t K_ds_s_save)" pm_save hibernatemode standby autopoweroff \
        || { pm_forget "$had" hibernatemode standby autopoweroff; act_result 1 K_act_apply ""; return 0; }
    # shellcheck disable=SC2086
    task_run "$(t K_ds_s_write)" pm_write $pairs
    rc=$?
    if (( rc == 0 )); then
        # shellcheck disable=SC2086
        task_run "$(t K_ds_s_verify)" pm_are $pairs
        rc=$?
    fi
    # With no image at all, the old file is never written again.
    if (( rc == 0 )) && [[ "$preset" == noimage && -e /var/vm/sleepimage ]]; then
        task_run "$(t K_sl_s_rm)" sudo -n /bin/rm -f /var/vm/sleepimage
        rc=$?
    fi
    (( rc == 0 )) || pm_forget "$had" hibernatemode standby autopoweroff
    act_result "$rc" K_act_apply ""
}

# ---------------------------------------------------------------- start on lid open
ab_name() {
    if [[ "$PLAT_ARCH" == as ]]; then
        case "$1" in
            absent) t K_ab_both ;;
            %00)    t K_ab_none ;;
            %01)    t K_ab_power ;;
            %02)    t K_ab_lid ;;
            *)      t K_st_unknown ;;
        esac
    else
        case "$1" in
            absent|%03) t K_ab_both ;;
            %00)        t K_ab_none ;;
            *)          t K_st_unknown ;;
        esac
    fi
}

screen_autoboot() {
    while :; do
        ab_read
        act_open "$(t K_ab_body)"
        mon_row "$(t K_ds_now)" "$(ab_name "$AB_VAL")"
        printf '\n'
        if [[ "$PLAT_ARCH" == as ]]; then
            ui_item 1 "$(t K_ab_o_none)"
            ui_item 2 "$(t K_ab_o_power)"
            ui_item 3 "$(t K_ab_o_lid)"
            ui_item 4 "$(t K_ab_o_both)"
        else
            ui_item 1 "$(t K_ab_o_none)"
            ui_item 2 "$(t K_ab_o_both)"
        fi
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        note "$(t K_ab_note)"
        ui_prompt

        case "$PLAT_ARCH:$REPLY" in
            as:1|intel:1) ab_apply %00 ;;
            as:2)         ab_apply %01 ;;
            as:3)         ab_apply %02 ;;
            as:4)         ab_apply absent ;;
            intel:2)      ab_apply %03 ;;
            *:0|*:b|*:B|*:) return 0 ;;
            *:q|*:Q|*:__quit__) ui_quit ;;
        esac
    done
}

# ab_apply <%00…%03|absent> — "absent" is Apple's default on Apple silicon.
ab_apply() {
    local want="$1" var rc
    var=$(ab_var)
    act_open ""
    ab_read
    if [[ "$AB_VAL" == "$want" ]] || [[ "$PLAT_ARCH" == intel && "$want" == %03 && "$AB_VAL" == absent ]]; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    if [[ "$want" == absent ]]; then
        task_run "$(t K_ds_s_write)" sudo -n nvram -d "$var"
    else
        task_run "$(t K_ds_s_write)" sudo -n nvram "$var=$want"
    fi
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" ab_is "$want"
        rc=$?
    fi
    act_result "$rc" K_act_apply "$(t K_ab_ok)"
}

# ---------------------------------------------------------------- hard drive protection
screen_sms() {
    local v
    while :; do
        pm_read
        act_open "$(t K_sms_body)"
        v=$(pm_val "${PM_SECS%% *}" sms)
        mon_row "$(t K_ds_now)" "$(onoff_name "$v")"
        printf '\n'
        if [[ "$v" == 0 ]]; then
            ui_item 1 "$(t K_sms_o_on)"
        else
            ui_item_off 1 "$(t K_sms_o_on)" "$(t K_ds_already)"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1)  [[ "$v" == 0 ]] && sms_on ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# sms_on — the protection back on (macOS's default), read back
sms_on() {
    local rc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    sms_write 1
    rc=$?
    act_result "$rc" K_act_apply ""
}

sms_write() { # sms_write <0|1> — battery and adapter, read back
    local rc
    task_run "$(t K_ds_s_write)" pm_write sms "$1"
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" pm_are sms "$1"
        rc=$?
    fi
    return "$rc"
}

# sms_undo — the protection off again, as it was before Quick optimize
# turned it on (kept as sms.value), for Put everything back
sms_undo() {
    local v rc=0
    act_open ""
    saved_get sms.value > /dev/null
    v="$SAVED_VAL"
    if [[ "$v" != 0 && "$v" != 1 ]]; then
        saved_del sms.value
        printf '%s\n' "$(t K_saved_bad)" > "$TASK_ERR"
        act_result 1 K_act_undo ""
        return 0
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    pm_are sms "$v" || sms_write "$v" || rc=$?
    (( rc == 0 )) && { saved_del sms.value || rc=1; }
    act_result "$rc" K_act_undo ""
}

# ---------------------------------------------------------------- wake settings
# docs/research/verification/wake_settings.md: each setting, each power source
# on its own (-b or -c, never -a: Apple sets womp apart for battery and
# adapter), only where pmset -g custom lists it. No Quick optimize.
WS_KEYS="womp powernap tcpkeepalive ttyskeepawake proximitywake"

ws_name() { case "$1" in 1) t K_ws_on ;; 0) t K_ws_off ;; *) t K_st_unknown ;; esac; }
# ws_row_name <value> — as ws_name, but a source that does not list the key
# says so, and a value other than 0/1 is shown as it is
ws_row_name() {
    case "$1" in
        0|1) ws_name "$1" ;;
        "") t K_ws_absent ;;
        *) printf "$(t K_ws_odd)" "$1" ;;
    esac
}

# ws_listed <key> — some power source lists it
ws_listed() {
    local s
    for s in $PM_SECS; do [[ -n "$(pm_val "$s" "$1")" ]] && return 0; done
    return 1
}

# ws_save <b|c> <key> — keep the original of the one power source changed,
# so Undo never rewrites the other one (set since, maybe by hand)
ws_save() {
    local PM_SECS="$1"
    pm_save "$2"
}

screen_wakeset() {
    local k i
    while :; do
        pm_read
        act_open "$(t K_ws_body)"
        for k in $WS_KEYS; do
            ws_listed "$k" && kv "$k" "$(pm_secs_rows "$k" ws_row_name)"
        done
        [[ -n "$PM_SECS" ]] || note "$(t K_ws_noread)"
        printf '\n'
        i=0
        for k in $WS_KEYS; do
            i=$(( i + 1 ))
            if ws_listed "$k"; then
                ui_item "$i" "$(t "K_ws_$k")"
            else
                ui_item_off "$i" "$(t "K_ws_$k")" "$(t K_ws_absent)"
            fi
        done
        # shellcheck disable=SC2086
        if pm_saved $WS_KEYS; then
            ui_item 6 "$(t K_ds_opt_undo)"
        else
            ui_item_off 6 "$(t K_ds_opt_undo)" "$(t K_ds_no_undo)"
        fi
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        note "$(printf "$(t K_ws_note)" "$(t K_g_power) $G_CHEV $(t K_it_sleeplog)")"
        ui_prompt

        case "$REPLY" in
            1) ws_listed womp && ws_key womp ;;
            2) ws_listed powernap && ws_key powernap ;;
            3) ws_listed tcpkeepalive && ws_key tcpkeepalive ;;
            4) ws_listed ttyskeepawake && ws_key ttyskeepawake ;;
            5) ws_listed proximitywake && ws_key proximitywake ;;
            # shellcheck disable=SC2086
            6) pm_saved $WS_KEYS && pm_undo_run $WS_KEYS ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# ws_key <key> — one setting: battery (1) and adapter (2), each with its
# value now and the one it would get
ws_key() {
    local k="$1" s i v
    while :; do
        pm_read
        act_open "$(t "K_ws_${k}_d")"
        i=0
        for s in b c; do
            i=$(( i + 1 ))
            v=$(pm_val "$s" "$k")
            if [[ -z "$v" ]]; then
                ui_item_off "$i" "$(t "K_pm_sec_$s")" "$(t K_ws_absent)"
            elif [[ "$v" != 0 && "$v" != 1 ]]; then
                ui_item_off "$i" "$(t "K_pm_sec_$s")" "$(printf "$(t K_ws_odd)" "$v")"
            else
                ui_item "$i" "$(printf "$(t K_ws_row)" "$(t "K_pm_sec_$s")" "$(ws_name "$v")" "$(ws_name $(( 1 - v )))")"
            fi
        done
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1|2)
                [[ "$REPLY" == 1 ]] && s=b || s=c
                v=$(pm_val "$s" "$k")
                [[ "$v" == 0 || "$v" == 1 ]] && ws_apply "$k" "$s" $(( 1 - v )) ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# ws_apply <key> <b|c> <0|1> — one power source only, kept for undo first
ws_apply() {
    local k="$1" s="$2" want="$3" rc had warn=""
    act_open ""
    if pm_are_in "$s" "$k" "$want"; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    mon_row "$k" "$(printf "$(t K_ws_row)" "$(t "K_pm_sec_$s")" "$(ws_name "$(pm_val "$s" "$k")")" "$(ws_name "$want")")"
    if [[ "$want" == 0 ]]; then
        case "$k" in
            womp)          warn=K_ws_warn_womp ;;
            tcpkeepalive)  warn=K_ws_warn_tcp ;;
            ttyskeepawake) warn=K_ws_warn_tty ;;
        esac
    fi
    if [[ -n "$warn" ]]; then
        printf '\n'
        note "$(t "$warn")"
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    had=$(pm_kept "$k")
    task_run "$(t K_ds_s_save)" ws_save "$s" "$k" || { pm_forget "$had" "$k"; act_result 1 K_act_apply ""; return 0; }
    # pm_save passes over a value it could not read: no change without its undo.
    saved_get "pm.$s.$k" > /dev/null || {
        pm_forget "$had" "$k"
        printf "$(t K_fw_unknown)\n" "$k" > "$TASK_ERR"
        act_result 1 K_act_apply ""
        return 0
    }
    task_run "$(t K_ds_s_write)" sudo -n pmset "-$s" "$k" "$want"
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" pm_are_in "$s" "$k" "$want"
        rc=$?
    fi
    (( rc == 0 )) || pm_forget "$had" "$k"
    act_result "$rc" K_act_apply ""
}

# ---------------------------------------------------------------- keep awake
# caffeinate holds the assertions and ends with macopt (-w), even if macopt is
# killed. The lid-closed variant turns sleep off system-wide (pmset
# disablesleep), which nothing undoes on its own: the stop here or the exit
# trap puts it back, a root watcher does when macopt is killed or its window
# closed, and a check at every start says so after a power cut.
CAFF_START=0
CAFF_SECS=0
CAFF_WANT_LID=0
CAFF_GUARD=0   # PID of the root watcher of caff_run, 0 when none runs
CAFF_SD=""     # SleepDisabled as the live screen last read it

screen_caff() {
    local sd
    while :; do
        sd=$(sleep_disabled)
        act_open "$(t K_caff_body)"
        [[ "$sd" == 1 ]] && { finding "$C_YELLOW" "$(t K_caff_sd_on)"; printf '\n'; }
        ui_item 1 "$(t K_caff_30)"
        ui_item 2 "$(t K_caff_60)"
        ui_item 3 "$(t K_caff_120)"
        ui_item 4 "$(t K_caff_ever)"
        if (( PLAT_BATT == 1 )); then
            ui_item 5 "$(t K_caff_lid)"
        fi
        [[ "$sd" == 1 ]] && ui_item 6 "$(t K_caff_allow)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) caff_run 1800 0 ;;
            2) caff_run 3600 0 ;;
            3) caff_run 7200 0 ;;
            4) caff_run 0 0 ;;
            5) (( PLAT_BATT == 1 )) && caff_run 0 1 ;;
            6) [[ "$sd" == 1 ]] && caff_allow ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

caff_hms() { printf '%d:%02d:%02d' "$(( $1 / 3600 ))" "$(( $1 % 3600 / 60 ))" "$(( $1 % 60 ))"; }

# caff_quit — end caffeinate; its PID is forgotten, another process can get it
caff_quit() {
    [[ -n "$CAFF_PID" ]] || return 0
    kill "$CAFF_PID" 2>/dev/null
    wait "$CAFF_PID" 2>/dev/null
    CAFF_PID=""
}

# caff_collect — the time, and CAFF_PID emptied once the keep-awake is over.
# caffeinate -t does not count the time the Mac slept in between, so it is
# ended here at the time chosen (caff_draw could not: it runs in a subshell).
# Sleep can be turned back on elsewhere (another macopt's Put everything
# back, another tool): what is said about it follows the real state.
caff_collect() {
    CAFF_NOW=$(date +%s)
    if (( CAFF_SECS > 0 && CAFF_NOW - CAFF_START >= CAFF_SECS )) || ! kill -0 "$CAFF_PID" 2>/dev/null; then
        caff_quit
    fi
    if (( CAFF_WANT_LID == 1 )) || [[ -z "$CAFF_PID" ]]; then CAFF_SD=$(sleep_disabled); fi
    return 0
}

caff_draw() {
    local gone=$(( CAFF_NOW - CAFF_START ))
    (( gone < 0 )) && gone=0   # the clock was set back
    if [[ -n "$CAFF_PID" ]]; then
        ok "$(t K_caff_on)"
        printf '\n'
        if (( CAFF_SECS > 0 )); then
            mon_row "$(t K_caff_left)" "$(caff_hms "$(( CAFF_SECS - gone ))")"
        else
            mon_row "$(t K_caff_for)" "$(caff_hms "$gone")"
        fi
        if (( CAFF_WANT_LID == 1 )); then
            printf '\n'
            if [[ "$CAFF_SD" == 0 ]]; then
                finding "$C_YELLOW" "$(t K_caff_lid_gone)"
            else
                finding "$C_YELLOW" "$(t K_caff_lid_warn)"
            fi
        fi
    else
        case "$CAFF_SD" in
            0) note "$(t K_caff_over)" ;;
            1) finding "$C_YELLOW" "$(t K_caff_sd_on)" ;;
            *) note "$(t K_caff_sd_unread)" ;;
        esac
    fi
}

caff_run() { # caff_run <seconds, 0 = until stopped> <lid closed too: 0|1>
    local secs="$1" lid="$2" rc=0 args pid
    # Sleep already off (another tool, or by hand): use it, never undo it.
    CAFF_WANT_LID="$lid"
    [[ "$lid" == 1 && "$(sleep_disabled)" == 1 ]] && lid=0
    if (( lid == 1 )); then
        act_open "$(t K_caff_lid_body)"
        auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
        # Set first: a Ctrl-C while the write runs must still give sleep back
        # (sleep was on, so 0 is always what it was).
        CAFF_LID=1
        CAFF_WRITING=1
        # The exit trap's sudo -n can fail once the Terminal window is closed
        # (no terminal), and a killed macopt runs no trap: a root watcher
        # gives sleep back within 5 s of macopt ending. It prints its PID and
        # lives only while macopt holds sleep: caff_sleep_on stops it, and
        # finds it by this script's first line: change both together.
        task_run "$(t K_caff_s_off)" sudo -n /bin/sh -c '/usr/bin/pmset -a disablesleep 1 || exit 1
            [ "$2" -gt 1 ] 2>/dev/null && /bin/kill -0 "$2" 2>/dev/null && exit 0
            ( trap "" HUP INT
              while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 5; done
              /usr/bin/pmset -a disablesleep 0 ) </dev/null >/dev/null 2>&1 &
            echo "$!"' sh "$MACOPT_PID" "$CAFF_GUARD"
        rc=$?
        CAFF_WRITING=0
        if (( rc == 0 )); then
            pid=$(tail -n 1 "$TASK_LOG")
            [[ "$pid" =~ ^[0-9]+$ ]] && CAFF_GUARD="$pid"
            task_run "$(t K_ds_s_verify)" caff_sd_is 1
            rc=$?
        fi
        (( rc == 0 )) || { caff_end; act_result "$rc" K_act_run ""; return 0; }
        # Ctrl-C during the write: sleep back on (the watcher's PID is known
        # now) and the action ends here, recorded; then macopt quits.
        if (( TASK_STOP == 1 )); then
            task_run "$(t K_caff_s_on)" caff_sleep_on \
                && task_run "$(t K_ds_s_verify)" caff_sd_is 0 && CAFF_LID=0
            act_result 130 K_act_run ""
            return 0
        fi
    fi

    args=(-dims -w "$MACOPT_PID")
    (( secs > 0 )) && args=(-dims -w "$MACOPT_PID" -t "$secs")
    caffeinate "${args[@]}" &
    CAFF_PID=$!
    CAFF_START=$(date +%s)
    CAFF_SECS="$secs"
    mon_live caff_collect caff_draw 1 K_caff_stop

    caff_quit
    if (( CAFF_LID == 1 )); then
        act_open ""
        caff_sleep_back
        act_result "$?" K_act_run "$(t K_caff_over)"
    else
        history_add "$CUR_ITEM" K_act_run 0 || true
    fi
    case "$MON_KEY" in q|Q|__quit__) ui_quit ;; esac
    return 0
}

caff_sd_is() { [[ "$(sleep_disabled)" == "$1" ]]; }

# caff_sleep_back — sleep on again for the whole system, read back, and no
# longer held by a Keep awake of this macopt
caff_sleep_back() {
    local rc
    task_run "$(t K_caff_s_on)" caff_sleep_on
    rc=$?
    # Forgotten only once gone: a watcher still running is not doubled.
    /bin/ps -p "$CAFF_GUARD" >/dev/null 2>&1 || CAFF_GUARD=0
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" caff_sd_is 0
        rc=$?
    fi
    (( rc == 0 )) && CAFF_LID=0
    return "$rc"
}

caff_allow() {
    local rc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_caff_s_on)" sudo -n pmset -a disablesleep 0
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" caff_sd_is 0
        rc=$?
    fi
    (( rc == 0 )) && CAFF_LID=0   # a stop that failed had left it 1
    act_result "$rc" K_act_run "$(t K_caff_over)"
}

# ---------------------------------------------------------------- charge limit
# Decisions (28/11): Apple silicon before 26.4 and Intel use the macopt
# service; Apple silicon 26.4+ opens System Settings (macOS's own Charge
# Limit). No discharge while plugged in (CHIE), ever.
screen_chglimit() {
    local pct others v ok_new=0 ok_rm=0
    while :; do
        chg_read; chg_route; chg_svc_read
        pct=$(sys_batt_pct)
        if [[ "$CHG_ROUTE" == nokeys && "$PLAT_ARCH" == intel ]]; then
            act_open "$(t K_cl_body_nobclm)"
        else
            act_open "$(t "K_cl_body_$CHG_ROUTE")"
        fi

        mon_row "$(t K_stat_batt)" "${pct:-?}%"
        if (( CHG_SVC == 1 )); then
            mon_row "$(t K_pw_limit_row)" "${CHG_SVC_LIMIT:-?}% ${C_MUTED}(macopt)${C_RESET}"
        elif [[ "$CHG_LIMIT" == "?" ]]; then
            mon_row "$(t K_pw_limit_row)" "${C_MUTED}$(t K_st_unknown)${C_RESET}"
        elif [[ -n "$CHG_LIMIT" ]]; then
            # As on the Battery screen (pw_batt_draw).
            case "$CHG_BY" in
                native) v="$(t K_pw_by_native)" ;;
                bclm)   v="BCLM" ;;
                *)      v="bclm" ;;
            esac
            mon_row "$(t K_pw_limit_row)" "$CHG_LIMIT% ${C_MUTED}($v)${C_RESET}"
        else
            mon_row "$(t K_pw_limit_row)" "$(t K_pw_limit_none)"
        fi
        if (( CHG_BLOCKED == 1 )); then
            # Paused, and nothing left to resume it below the limit: not green.
            if (( CHG_SVC == 1 )) && [[ "$CHG_SVC_STATE" == off || "$CHG_SVC_STATE" == fail ]]; then
                mon_row "$(t K_pw_charging)" "$(st "$C_YELLOW" "$(t K_cl_stuck)")"
            elif (( CHG_SVC == 1 )); then
                mon_row "$(t K_pw_charging)" "$(st "$C_GREEN" "$(t K_cl_paused)")"
            else
                mon_row "$(t K_pw_charging)" "$(st "$C_YELLOW" "$(t K_pw_blocked)")"
            fi
        fi
        chg_above_note
        case "$CHG_SVC_STATE" in
            ok)   mon_row "$(t K_cl_svc)" "$(st "$C_GREEN" "$(t K_cl_svc_ok)")" ;;
            off)  mon_row "$(t K_cl_svc)" "$(st "$C_YELLOW" "$(t K_cl_svc_off)")" ;;
            fail) mon_row "$(t K_cl_svc)" "$(st "$C_RED" "$(printf "$(t K_cl_svc_fail)" "$CHG_SVC_CODE")")" ;;
        esac

        if [[ "$CHG_ROUTE" == native ]] && (( CHG_SVC == 1 )); then
            printf '\n'
            finding "$C_YELLOW" "$(t K_cl_native_svc)"
        fi
        others=$(chg_others | tr '\n' ' ')
        if [[ -n "$others" ]]; then
            printf '\n'
            finding "$C_YELLOW" "$(printf "$(t K_cl_others)" "${others% }")"
        fi

        printf '\n'
        ok_new=0; ok_rm=0
        case "$CHG_ROUTE" in
            service) ok_new=1; ui_item 1 "$(t K_cl_o_set)" ;;
            native)  ok_new=1; ui_item 1 "$(t K_cl_o_open)" ;;
            nokeys)  ui_item_off 1 "$(t K_cl_o_set)" "$(t K_cl_nokeys)" ;;
        esac
        if (( CHG_SVC == 1 || CHG_BLOCKED == 1 )) || [[ "$CHG_BY" == bclm ]]; then
            ok_rm=1; ui_item 2 "$(t K_cl_o_rm)"
        else
            ui_item_off 2 "$(t K_cl_o_rm)" "$(t K_ds_no_undo)"
        fi
        ui_item 0 "$(t K_menu_back)"
        if [[ "$CHG_ROUTE" == service ]]; then
            printf '\n'
            note "$(t "K_cl_note_$PLAT_ARCH")"
        fi
        ui_prompt

        case "$REPLY" in
            1)  (( ok_new == 1 )) || continue
                if [[ "$CHG_ROUTE" == native ]]; then
                    open "x-apple.systempreferences:com.apple.Battery-Settings.extension" 2>/dev/null \
                        || open -b com.apple.systempreferences 2>/dev/null
                    continue
                fi
                act_open ""
                printf '  %s ' "$(printf "$(t K_cl_ask)" "$CHG_MIN" "$CHG_MAX")"
                read -r v || v=""
                if [[ "$v" =~ ^[0123456789]+$ ]] && (( 10#$v >= CHG_MIN && 10#$v <= CHG_MAX )); then
                    chg_install "$(( 10#$v ))"
                elif [[ -n "$v" ]]; then
                    act_cancel "$(printf "$(t K_cl_bad)" "$CHG_MIN" "$CHG_MAX")"
                fi ;;
            2)  (( ok_rm == 1 )) && chg_remove ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# chg_save — Intel: keep BCLM/BFCL as they were before macopt's first limit.
# While its service is there they hold macopt's own limit, never the original:
# with nothing kept from before, undo charges to 100%. A Mac may lack BFCL;
# without BCLM there is nothing to go back to, so no limit is set.
chg_save() {
    local k v
    [[ "$PLAT_ARCH" == intel && ! -f "$CHG_PLIST" ]] || return 0
    chg_read
    for k in BCLM BFCL; do
        saved_get "chg.$k" > /dev/null && continue
        v=$(smc_get "$k")
        if [[ "$v" =~ ^[0-9]+$ ]] && (( v >= 0 && v <= 100 )); then
            saved_set "chg.$k" "$v" || return 1
        elif [[ "$k" == BCLM ]]; then
            printf '%s\n' "$(t K_ds_e_read)"
            return 1
        fi
    done
    return 0
}

# chg_forget <keys kept before> — Intel, after an install that failed and
# left nothing behind: what this very install kept goes again where the SMC
# still reads it as kept, so Put everything back offers no change that never
# happened.
chg_forget() {
    local k v
    [[ "$PLAT_ARCH" == intel ]] || return 0
    smc_read BCLM BFCL
    for k in BCLM BFCL; do
        [[ " $1 " == *" $k "* ]] && continue
        v=$(saved_get "chg.$k") || continue
        [[ "$(smc_get "$k")" == "$v" ]] && saved_del "chg.$k"
    done
    return 0
}

chg_install() { # chg_install <limit>
    local limit="$1" old="" rc copied=0 had="" k full
    act_open "$(t K_cl_install)"
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    (( CHG_SVC == 1 )) && old="$CHG_SVC_LIMIT"
    for k in BCLM BFCL; do saved_get "chg.$k" > /dev/null && had+=" $k"; done
    task_run "$(t K_ds_s_save)" chg_save || { chg_forget "$had"; act_result 1 K_act_apply ""; return 0; }
    task_run "$(t K_cl_s_copy)" chg_copy "$limit"
    rc=$?
    (( rc == 0 )) && copied=1
    if (( rc == 0 )); then
        task_run "$(t K_cl_s_start)" chg_start "$limit" "$old"
        rc=$?
    fi
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" chg_check "$limit"
        rc=$?
    fi
    # Once files were copied, a failure puts the earlier limit back, or, when
    # there was none or it fails too, leaves nothing half-installed (a failure
    # before that has not stopped an earlier limit). The card shows the first
    # failure; what became of the earlier limit is added to it.
    if (( rc != 0 && copied == 1 )); then
        # shellcheck disable=SC2046
        if [[ -n "$old" ]] && task_run "$(printf "$(t K_cl_s_old)" "$old")" chg_back "$old" "$limit"; then
            copied=0
            printf "$(t K_cl_e_back)\n" "$old" >> "$TASK_ERR"
        elif task_run "$(t K_cl_s_undo)" chg_rollback $(chg_normal_args); then
            copied=0
            if [[ -n "$old" ]]; then
                full=$(chg_normal_args); full="${full%% *}"
                printf "$(t K_cl_e_gone)\n" "$old" "${full:-100}" >> "$TASK_ERR"
                had=""   # no limit left to undo: its record goes too
            fi
        else
            printf '%s\n' "$(t K_cl_e_normal)" >> "$TASK_ERR"
        fi
    fi
    # Nothing of this install left behind.
    (( rc != 0 && copied == 0 )) && chg_forget "$had"
    act_result "$rc" K_act_apply "$(printf "$(t "K_cl_ok_$PLAT_ARCH")" "$limit" "$(( limit - 5 ))")"
}

# chg_remove — stop the service, charge normally (Intel: the BCLM/BFCL kept
# before macopt's first limit), remove its files, check.
# chg_normal_args — Intel: "<bclm> [bfcl]" as kept before macopt's first
# limit, only values the hardware could have held; nothing on Apple silicon.
chg_normal_args() {
    local bclm bfcl
    [[ "$PLAT_ARCH" == intel ]] || return 0
    bclm=$(saved_get chg.BCLM) || bclm=100
    bfcl=$(saved_get chg.BFCL) || bfcl=""
    [[ "$bclm" =~ ^[0-9]+$ ]] && (( bclm >= 50 && bclm <= 100 )) || bclm=100
    [[ -z "$bfcl" ]] || { [[ "$bfcl" =~ ^[0-9]+$ ]] && (( bfcl <= 100 )); } || bfcl=""
    printf '%s %s' "$bclm" "$bfcl"
}

chg_remove() {
    local rc bclm="" bfcl=""
    act_open ""
    read -r bclm bfcl <<< "$(chg_normal_args)"
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    task_run "$(t K_cl_s_stop)" chg_stop
    rc=$?
    if (( rc == 0 )); then
        # shellcheck disable=SC2086
        task_run "$(t K_cl_s_normal)" chg_normal $bclm $bfcl
        rc=$?
    fi
    if (( rc == 0 )); then
        task_run "$(t K_cl_s_rm)" chg_unfiles
        rc=$?
    fi
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" chg_is_normal "$bclm"
        rc=$?
    fi
    if (( rc == 0 )); then
        { saved_del chg.BCLM && saved_del chg.BFCL; } || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
    fi
    act_result "$rc" K_act_undo "$(t K_cl_removed)"
}
