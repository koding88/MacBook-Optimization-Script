# shellcheck shell=bash
# ui.sh — header, prompt, quit.

# The spinner hides the cursor and live screens turn echo off; give both
# back on any exit.
ui_restore_tty() {
    (( ${UI_NOECHO:-0} == 1 )) && stty echo 2>/dev/null
    (( ${UI_COLOR:-0} == 1 )) && printf '\033[0m\033[?25h'
    return 0
}

screen_clear() {
    if [[ "${MACOPT_NO_CLEAR:-0}" == "1" ]]; then
        printf '\n'
        return 0
    fi
    clear 2>/dev/null || printf '\033[H\033[2J'
}

# stat_cell <label> <percent> <bar cells> [up] — empty when the value is unknown
stat_cell() {
    [[ -n "$2" ]] || return 0
    printf '%s%s%s %s %s%3s%%%s' \
        "$C_MUTED" "$1" "$C_RESET" "$(bar "$2" "$3" "${4:-}")" "$C_BOLD" "$2" "$C_RESET"
}

# Live, read-only numbers. Bars shrink until every cell fits; at the
# smallest size, cells that still do not fit are dropped.
ui_stats_row() {
    local inner=$(( W - 8 )) cells row cell part dropped
    local disk mem batt
    disk=$(sys_disk_pct); mem=$(sys_mem_pct); batt=$(sys_batt_pct)

    for cells in 10 8 6 4; do
        row=""; dropped=0
        for part in disk mem batt; do
            case "$part" in
                disk) cell=$(stat_cell "$(t K_stat_disk)" "$disk" "$cells") ;;
                mem)  cell=$(stat_cell "$(t K_stat_mem)"  "$mem"  "$cells") ;;
                batt) cell=$(stat_cell "$(t K_stat_batt)" "$batt" "$cells" up) ;;
            esac
            [[ -n "$cell" ]] || continue
            if [[ -z "$row" ]] && (( $(vis_width "$cell") <= inner )); then
                row="$cell"
            elif [[ -n "$row" ]] && (( $(vis_width "$row   $cell") <= inner )); then
                row+="   $cell"
            else
                dropped=1
            fi
        done
        (( dropped == 0 )) && break
    done
    printf '%s' "$row"
}

# ui_uptime — "13d 21h" style, in the current language; empty when unknown
ui_uptime() {
    local d h m
    read -r d h m <<< "$(sys_uptime)"
    [[ -n "$m" ]] || return 0
    if (( d > 0 )); then
        printf "$(t K_up_dh)" "$d" "$h"
    elif (( h > 0 )); then
        printf "$(t K_up_hm)" "$h" "$m"
    else
        printf "$(t K_up_m)" "$m"
    fi
}

ui_header() {
    local left right sub up machine v

    left="${C_ACCENT}${G_BRAND}${C_RESET} ${C_BOLD}macopt${C_RESET}  ${C_MUTED}$(t K_app_sub)${C_RESET}"
    # A checkout's "2.0.0-beta.1-3-g55a113d" shows as "2.0.0-beta.1+3".
    v="${MACOPT_VERSION%-dirty}"
    [[ "$v" =~ ^(.+)-([0-9]+)-g[0-9a-f]+$ ]] && v="${BASH_REMATCH[1]}+${BASH_REMATCH[2]}"
    right="${C_MUTED}v${v}${C_RESET}"
    if [[ -n "${MACOPT_LANG:-}" ]]; then
        right+=" ${C_BORDER}${G_SEP}${C_RESET} ${C_MUTED}$(printf '%s' "$MACOPT_LANG" | tr '[:lower:]' '[:upper:]')${C_RESET}"
    fi
    # Narrow panes keep the brand and drop the subtitle.
    if (( $(vis_width "$left") + $(vis_width "$right") > W - 9 )); then
        left="${C_ACCENT}${G_BRAND}${C_RESET} ${C_BOLD}macopt${C_RESET}"
    fi

    machine="$(sys_machine_line)"
    # Narrow panes drop the model identifier first.
    (( $(disp_width "$machine") > W - 8 )) && machine="${machine#* $G_SEP }"
    machine="$(trunc_text "$(( W - 8 ))" "$machine")"
    up="$(ui_uptime)"
    sub="${C_MUTED}${machine}${C_RESET}"
    if [[ -n "$up" ]] && (( $(disp_width "$machine $G_SEP $(t K_stat_up) $up") <= W - 8 )); then
        sub+=" ${C_BORDER}${G_SEP}${C_RESET} ${C_MUTED}$(t K_stat_up) ${up}${C_RESET}"
    fi

    printf '\n'
    box_top
    box_row "$left" "$right"
    box_row "$sub"
    box_row
    box_row "$(ui_stats_row)"
    box_bottom
}

ui_item() { # ui_item <key> <label> [description]
    local key="$1" label="$2" desc="${3:-}"

    # Narrow panes cut the label, then drop what does not fit of the description.
    label=$(trunc_text "$(( W - 7 ))" "$label")
    printf '  %s  %s%s%s' "$(kbd "$key")" "$C_BOLD" "$label" "$C_RESET"

    if [[ -n "$desc" ]] && (( W - 9 - $(disp_width "$label") > 3 )); then
        printf '  %s%s%s' "$C_MUTED" "$(trunc_text "$(( W - 9 - $(disp_width "$label") ))" "$desc")" "$C_RESET"
    fi
    printf '\n'
}

ui_item_off() { # ui_item_off <key> <label> <why> — greyed out, with the reason
    printf '  %s %s   %s%s\n' "$C_DIM" "$1" "$(trunc_text "$(( W - 8 ))" "$2  $3")" "$C_RESET"
}

# ui_confirm — 0 only when the answer is y (or the language's own yes); 0
# without asking while Quick optimize runs the plan the user said y to
ui_confirm() {
    # After a Ctrl-C the answer is no, in Quick optimize too: the action
    # goes on to its card and History line, then macopt quits.
    (( ${TASK_STOP:-0} == 1 )) && return 1
    (( ${ACT_AUTO:-0} == 1 )) && return 0
    printf '\n'
    note "$(t K_confirm)"
    ui_prompt
    case "$REPLY" in
        y|Y|yes|YES|"$(t K_confirm_yes)") return 0 ;;
    esac
    return 1
}

ui_prompt() {
    task_quit_if_stopped
    printf '\n  %s%s%s ' "$C_ACCENT" "$G_PROMPT" "$C_RESET"
    # EOF (pipe closed, Ctrl-D) is a quit, never an infinite redraw.
    if ! read -r REPLY; then
        REPLY="__quit__"
    fi
}

ui_quit() {
    screen_clear
    printf '\n  %s%s%s %s%s%s\n\n' "$C_ACCENT" "$G_BRAND" "$C_RESET" "$C_MUTED" "$(t K_bye)" "$C_RESET"
    exit 0
}
