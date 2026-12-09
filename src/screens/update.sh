# shellcheck shell=bash
# update.sh — key U: look for a new version, and update the way this copy
# was installed. Only macopt.app is updated from here, after asking, with
# the new release's own install.sh and no sudo; the other kinds get the
# command to run.

# upd_cmd <command> — on a line of its own and not wrapped, so it can be
# copied whole. The one deliberate exception to the width: the install line
# is longer than 78 columns, and the terminal wraps it on screen only.
upd_cmd() {
    printf '\n    %s%s%s\n' "$C_BOLD" "$1" "$C_RESET"
}

# upd_notice — the main menu's line when the last check found a new version
upd_notice() {
    upd_known || return 0
    printf '\n  %s%s%s\n' "$C_MUTED" \
        "$(trunc_text "$(( W - 4 ))" "$(printf "$(t K_upd_hint)" "$UPD_NEW")")" "$C_RESET"
}

# upd_saved_note <upd_save status> — the answer holds even when it could not
# be kept for the menu
upd_saved_note() {
    (( $1 == 0 )) || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
}

screen_update() {
    CUR_ITEM=K_menu_update
    upd_screen
    [[ -n "$UPD_TMP" ]] && rm -rf "$UPD_TMP"
    UPD_TMP=""
    return 0
}

upd_screen() {
    local rc new="" saved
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
    UPD_TMP=$(mktemp -d -t macopt-update) || UPD_TMP=""
    rc=1
    if [[ -n "$UPD_TMP" ]]; then
        task_run "$(t K_upd_check)" upd_fetch_to 15 "$UPD_TMP/newest"
        rc=$?
    fi
    if (( rc != 0 )); then
        printf '\n'
        if (( rc == 3 )); then
            note "$(t K_upd_check_refused)"
        else
            note "$(t K_upd_check_fail)"
        fi
        pause "$(t K_press_enter)"
        return 0
    fi
    IFS= read -r new < "$UPD_TMP/newest"
    [[ "$new" == - || "$new" =~ $UPD_VER_RE ]] || new=-
    upd_save "$new"
    saved=$?
    UPD_NEW=""
    [[ "$new" != - ]] && upd_allowed "$new" "$MACOPT_VERSION" && UPD_NEW="$new"
    printf '\n'
    if [[ -z "$UPD_NEW" ]]; then
        ok "$(t K_upd_latest)"
        upd_saved_note "$saved"
        printf '\n'
        note "$(t K_upd_auto)"
        pause "$(t K_press_enter)"
        return 0
    fi
    kv "$(t K_upd_newest)" "$UPD_NEW"
    upd_saved_note "$saved"
    printf '\n'

    case "$UPD_KIND" in
        brew)
            note "$(t K_upd_brew)"
            upd_cmd "brew upgrade macopt"
            pause "$(t K_press_enter)"
            return 0 ;;
        other)
            note "$(t K_upd_other)"
            upd_cmd "$(upd_line "$UPD_NEW")"
            pause "$(t K_press_enter)"
            return 0 ;;
    esac

    # macopt.app. A folder it cannot write: the same folder, by an admin,
    # never a second copy somewhere else.
    if ! upd_writable; then
        note "$(printf "$(t K_upd_ro)" "$(tilde "$UPD_APP_DIR")")"
        upd_cmd "$(upd_line "$UPD_NEW" "$UPD_APP_DIR")"
        pause "$(t K_press_enter)"
        return 0
    fi
    note "$(printf "$(t K_upd_body)" "$UPD_NEW" "$(tilde "$UPD_APP_DIR/macopt.app")")"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }

    printf '\n'
    : > "$TASK_ERR"
    mkdir "$UPD_TMP/dl" \
        && task_run "$(printf "$(t K_upd_s_download)" "$UPD_NEW")" upd_download "$UPD_NEW" "$UPD_TMP/dl" \
        && task_run "$(t K_upd_s_sum)" upd_sum "$UPD_TMP/dl" \
        && task_run "$(printf "$(t K_upd_s_install)" "$UPD_NEW")" upd_install "$UPD_TMP/dl"
    rc=$?
    if (( rc != 0 )); then
        # install.sh puts the old app back when it stops half way.
        act_result "$rc" K_act_install ""
        return 0
    fi
    # From here the files on disk are new and this process is still the old
    # one: it closes through the normal exit, which puts the terminal back,
    # ends keep awake and drops sudo.
    task_run "$(t K_upd_s_verify)" upd_verify "$UPD_NEW"
    rc=$?
    (( rc == 0 )) || { printf '\n'; note "$(printf "$(t K_upd_verify_fail)" "$UPD_NEW")"; }
    act_result "$rc" K_act_install "$(printf "$(t K_upd_ok)" "$UPD_NEW")" "$(t K_upd_close)"
    printf '\n\n'
    exit "$rc"
}
