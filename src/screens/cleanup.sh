# shellcheck shell=bash
# cleanup.sh — cleanup group screens.

# .DS_Store on network volumes (Apple support 102064). Takes effect after the
# user logs out and back in. Undo puts back exactly what was there before.
DS_DOMAIN=com.apple.desktopservices
DS_KEY=DSDontWriteNetworkStores
DS_SAVED=ds.network

ds_current() { # prints 1 (blocked), 0 (allowed), absent (never set) or ? (the read failed)
    local v
    if ! v=$(defaults read "$DS_DOMAIN" "$DS_KEY" 2>&1); then
        if [[ "$v" == *"does not exist"* ]]; then printf 'absent'; else printf '?'; fi
        return 0
    fi
    case "$v" in
        1|true|TRUE|yes|YES) printf '1' ;;
        *) printf '0' ;;
    esac
}

ds_is() { [[ "$(ds_current)" == "$1" ]]; }

screen_dsstore() {
    local cur saved
    while :; do
        act_open "$(t K_ds_body)"
        cur=$(ds_current)
        case "$cur" in
            1)   kv "$(t K_ds_now)" "$(t K_ds_on)" ;;
            "?") kv "$(t K_ds_now)" "$(t K_st_unknown)" ;;
            *)   kv "$(t K_ds_now)" "$(t K_ds_off)" ;;
        esac
        saved=$(saved_get "$DS_SAVED") || saved=""

        printf '\n'
        ui_item 1 "$(t K_ds_opt_apply)"
        if [[ -n "$saved" ]]; then
            ui_item 2 "$(t K_ds_opt_undo)"
        else
            printf '  %s 2   %s%s\n' "$C_DIM" \
                "$(trunc_text "$(( W - 8 ))" "$(t K_ds_opt_undo)  $(t K_ds_no_undo)")" "$C_RESET"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) ds_apply ;;
            2) [[ -n "$saved" ]] && ds_undo ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

ds_apply() {
    local cur rc wrc new=0

    act_open ""
    cur=$(ds_current)
    if [[ "$cur" == 1 ]]; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    if [[ "$cur" == "?" ]]; then
        act_cancel "$(t K_ds_e_read)"
        return 0
    fi

    # Keep only the first value, so undo always returns to the original.
    if ! saved_get "$DS_SAVED" > /dev/null; then
        task_run "$(t K_ds_s_save)" saved_set "$DS_SAVED" "$cur"
        rc=$?
        (( rc == 0 )) || { act_result "$rc" K_act_apply ""; return 0; }
        new=1
    fi

    task_run "$(t K_ds_s_write)" defaults write "$DS_DOMAIN" "$DS_KEY" -bool true
    rc=$?
    wrc=$rc
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" ds_is 1
        rc=$?
    fi
    # Refused and still as it was: nothing to undo. A write that went
    # through keeps its record even when the check could not read it back.
    (( wrc != 0 && new == 1 )) && ds_is "$cur" && saved_del "$DS_SAVED"
    act_result "$rc" K_act_apply "$(t K_ds_relogin)$(tw_managed "$DS_DOMAIN" "$DS_KEY" && printf " $(t K_tw_managed)" "$(t K_it_ds)")"
}

ds_undo() {
    local prev rc=0

    act_open ""
    prev=$(saved_get "$DS_SAVED") || { act_cancel "$(t K_ds_no_undo)"; return 0; }
    # Only states macopt itself could have saved; anything else was edited.
    case "$prev" in
        absent|0) ;;
        *) act_cancel "$(t K_saved_bad)"; return 0 ;;
    esac

    if ! ds_is "$prev"; then
        if [[ "$prev" == absent ]]; then
            task_run "$(t K_ds_s_restore)" defaults delete "$DS_DOMAIN" "$DS_KEY"
        else
            task_run "$(t K_ds_s_restore)" defaults write "$DS_DOMAIN" "$DS_KEY" -bool false
        fi
        rc=$?
    fi
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" ds_is "$prev"
        rc=$?
    fi
    (( rc == 0 )) && { saved_del "$DS_SAVED" || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"; }
    act_result "$rc" K_act_undo "$(t K_ds_relogin)$(tw_managed "$DS_DOMAIN" "$DS_KEY" && printf " $(t K_tw_managed)" "$(t K_it_ds)")"
}
