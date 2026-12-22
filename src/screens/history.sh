# shellcheck shell=bash
# history.sh — what macopt has run on this Mac, newest first.

screen_history() {
    local ts item action rc when mark lines what room show=15 more=0

    screen_clear
    ui_header
    section "$(t K_menu_history)"
    printf '\n'

    lines=$(history_lines "$(( show + 1 ))")
    if (( $(wc -l <<< "$lines") > show )); then
        more=1
        lines=$(head -n "$show" <<< "$lines")
    fi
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
            # date (11) + gaps (6) + mark; the item's name gives way on narrow
            # panes, not the action, unless the action and an exit code
            # leave the name no room: then the whole label is cut
            room=$(( W - 17 - $(vis_width "$mark") ))
            what=" $G_SEP $(t "$action")"
            if (( room - $(disp_width "$what") >= 6 )); then
                what="$(trunc_text "$(( room - $(disp_width "$what") ))" "$(t "$item")")$what"
            else
                what="$(trunc_text "$room" "$(t "$item")$what")"
            fi
            printf '  %s%s%s  %s  %s\n' "$C_MUTED" "$when" "$C_RESET" "$what" "$mark"
        done <<< "$lines"
    fi

    printf '\n'
    (( more == 1 )) && note "$(printf "$(t K_hist_more)" "$show")"
    note "$(printf "$(t K_hist_where)" "$(tilde "$STATE_HISTORY")")"
    pause "$(t K_press_enter)"
}
