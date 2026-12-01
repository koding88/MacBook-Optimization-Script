# shellcheck shell=bash
# update.sh — key U: look for a new version, and update the way this copy
# was installed. Only macopt.app is updated from here, after asking, with
# its own install.sh and no sudo; the other kinds get the command to run.

# upd_cmd <command> — on a line of its own and not wrapped, so it can be
# copied whole (the terminal wraps it on narrow panes).
upd_cmd() {
    printf '\n    %s%s%s\n' "$C_BOLD" "$1" "$C_RESET"
}

screen_update() {
    local rc
    CUR_ITEM=K_menu_update
    screen_clear
    ui_header
    section "$(t K_menu_update)"
    printf '\n'
    kv "$(t K_about_ver_label)" "$MACOPT_VERSION"

    upd_kind
    case "$UPD_KIND" in
        git)
            kv "$(t K_upd_folder)" "$(tilde "$MACOPT_ROOT")"
            printf '\n'
            note "$(t K_upd_git)"
            upd_cmd "git pull --ff-only"
            pause "$(t K_press_enter)"
            return 0 ;;
        dev)
            printf '\n'
            note "$(t K_upd_dev)"
            upd_cmd "$(upd_line)"
            pause "$(t K_press_enter)"
            return 0 ;;
    esac
    if upd_is_beta "$MACOPT_VERSION"; then
        kv "$(t K_upd_channel)" "$(t K_upd_ch_beta)"
    else
        kv "$(t K_upd_channel)" "$(t K_upd_ch_stable)"
    fi

    printf '\n'
    : > "$TASK_ERR"
    task_run "$(t K_upd_check)" upd_check 15
    if (( $? != 0 )); then
        printf '\n'
        note "$(t K_upd_check_fail)"
        pause "$(t K_press_enter)"
        return 0
    fi
    printf '\n'
    if ! upd_known; then
        ok "$(t K_upd_latest)"
        printf '\n'
        note "$(t K_upd_auto)"
        pause "$(t K_press_enter)"
        return 0
    fi
    kv "$(t K_upd_newest)" "$UPD_NEW"
    printf '\n'

    case "$UPD_KIND" in
        brew)
            note "$(t K_upd_brew)"
            upd_cmd "brew upgrade macopt"
            pause "$(t K_press_enter)"
            return 0 ;;
        other)
            note "$(t K_upd_other)"
            upd_cmd "$(upd_line)"
            pause "$(t K_press_enter)"
            return 0 ;;
    esac

    # macopt.app
    if ! upd_writable; then
        note "$(printf "$(t K_upd_ro)" "$(tilde "$UPD_APP_DIR")")"
        upd_cmd "$(upd_line)"
        pause "$(t K_press_enter)"
        return 0
    fi
    note "$(printf "$(t K_upd_body)" "$UPD_NEW" "$(tilde "$UPD_APP_DIR/macopt.app")")"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }

    printf '\n'
    : > "$TASK_ERR"
    task_run "$(printf "$(t K_upd_s_install)" "$UPD_NEW")" upd_install "$UPD_NEW" \
        && task_run "$(t K_upd_s_verify)" upd_verify "$UPD_NEW"
    rc=$?
    if (( rc != 0 )); then
        act_result "$rc" K_act_install ""
        return 0
    fi
    # The files on disk are the new version now, and this process is still
    # the old one: it closes through the normal exit, which puts the
    # terminal back, ends keep awake and drops sudo.
    act_result 0 K_act_install "$(printf "$(t K_upd_ok)" "$UPD_NEW")" "$(t K_upd_close)"
    printf '\n\n'
    exit 0
}
