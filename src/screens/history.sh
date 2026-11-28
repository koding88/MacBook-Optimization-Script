# shellcheck shell=bash
# history.sh — what macopt has run on this Mac, newest first.

screen_history() {
    local ts item action rc when mark lines what

    screen_clear
    ui_header
    section "$(t K_menu_history)"
    printf '\n'

    lines=$(history_lines 15)
    if [[ -z "$lines" ]]; then
        note "$(t K_hist_empty)"
    else
        while IFS=$'\t' read -r ts item action rc; do
            when=$(date -r "$ts" '+%d/%m %H:%M' 2>/dev/null)
            if [[ "$rc" == 0 ]]; then
                mark="${C_GREEN}${G_OK}${C_RESET}"
            else
                mark="${C_RED}${G_FAIL}${C_RESET} ${C_MUTED}$(printf "$(t K_exit_code)" "$rc")${C_RESET}"
            fi
            # date (11) + gaps (6) + mark; the label gives way on narrow panes
            what="$(trunc_text "$(( W - 17 - $(vis_width "$mark") ))" "$(t "$item") $G_SEP $(t "$action")")"
            printf '  %s%s%s  %s  %s\n' "$C_MUTED" "$when" "$C_RESET" "$what" "$mark"
        done <<< "$lines"
    fi

    printf '\n'
    note "$(printf "$(t K_hist_where)" "$(tilde "$STATE_HISTORY")")"
    pause "$(t K_press_enter)"
}
