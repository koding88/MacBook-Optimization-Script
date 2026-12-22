# shellcheck shell=bash
# log.sh — the visual vocabulary: rules, sections, boxes, tasks, key/value, states.
# Every line starts with two spaces so the UI breathes inside a terminal.
# A width goes into a variable first and is used as ${w:-0}: in an action a
# Ctrl-C ends the $( ) that measures it, and an empty term in $(( )) would end
# macopt with bash's own error.

rule() {
    local ch="${1:-$G_H}"
    printf '  %s%s%s\n' "$C_BORDER" "$(repeat_utf "$((W - 2))" "$ch")" "$C_RESET"
}

section() { # section <title> [color] — a blank line, then a titled rule
    local title color="${2:-$C_ACCENT}" pad w
    # Long titles (a disk's model name) are cut to leave room for the rule.
    title="$(trunc_text "$(( W - 7 ))" "$1")"
    w=$(disp_width "$title")
    pad=$(( W - 5 - ${w:-0} ))
    (( pad < 2 )) && pad=2
    printf '\n  %s%s%s %s%s%s %s%s%s\n' \
        "$color" "$G_DOT" "$C_RESET" \
        "$C_BOLD" "$title" "$C_RESET" \
        "$C_BORDER" "$(repeat_utf "$pad" "$G_H")" "$C_RESET"
}

# ---------------------------------------------------------------- inline bits
kbd() { # kbd <key> — a keycap; brackets when there is no color
    if [[ -n "$C_KBD" ]]; then
        printf '%s %s %s' "$C_KBD" "$1" "$C_RESET"
    else
        printf '[%s]' "$1"
    fi
}

# bar <percent> <cells> [up] — green, yellow past 70, red past 90. With "up"
# (more is better, as for a battery): red under 20, yellow under 40.
bar() {
    local pct="$1" len="$2" on color
    on=$(( (pct * len + 50) / 100 ))
    (( on > len )) && on=$len
    if [[ "${3:-}" == up ]]; then
        if (( pct < 20 )); then color="$C_RED"
        elif (( pct < 40 )); then color="$C_YELLOW"
        else color="$C_GREEN"; fi
    elif (( pct >= 90 )); then
        color="$C_RED"
    elif (( pct >= 70 )); then
        color="$C_YELLOW"
    else
        color="$C_GREEN"
    fi
    printf '%s%s%s%s%s' \
        "$color" "$(repeat_utf "$on" "$G_BAR_ON")" \
        "$C_BORDER" "$(repeat_utf "$(( len - on ))" "$G_BAR_OFF")" \
        "$C_RESET"
}

# ---------------------------------------------------------------- boxes
# A box spans the full width. Rows take colored text; width ignores SGR codes.
box_top() { # box_top [title] [color]
    local title="${1:-}" color="${2:-$C_BORDER}" fill=$(( W - 4 )) w
    if [[ -z "$title" ]]; then
        printf '  %s%s%s%s%s\n' "$C_BORDER" "$G_TL" "$(repeat_utf "$fill" "$G_H")" "$G_TR" "$C_RESET"
        return 0
    fi
    w=$(vis_width "$title")
    fill=$(( fill - 3 - ${w:-0} ))
    (( fill < 1 )) && fill=1
    printf '  %s%s%s%s %s%s%s %s%s%s%s\n' \
        "$C_BORDER" "$G_TL" "$G_H" "$C_RESET" \
        "$color" "$title" "$C_RESET" \
        "$C_BORDER" "$(repeat_utf "$fill" "$G_H")" "$G_TR" "$C_RESET"
}

box_row() { # box_row [left] [right]
    local left="${1:-}" right="${2:-}" l r gap
    l=$(vis_width "$left"); r=$(vis_width "$right")
    gap=$(( W - 8 - ${l:-0} - ${r:-0} ))
    (( gap < 0 )) && gap=0
    printf '  %s%s%s  %s%*s%s  %s%s%s\n' \
        "$C_BORDER" "$G_V" "$C_RESET" "$left" "$gap" '' "$right" "$C_BORDER" "$G_V" "$C_RESET"
}

box_bottom() {
    printf '  %s%s%s%s%s\n' "$C_BORDER" "$G_BL" "$(repeat_utf "$(( W - 4 ))" "$G_H")" "$G_BR" "$C_RESET"
}

# ---------------------------------------------------------------- text
# wrap_text <width> <text> — greedy word wrap by display width into WRAPPED.
# A word wider than <width> (a URL, or Chinese without spaces) is cut by
# character, and the function returns 1 so callers can give it more room.
wrap_text() {
    local width="$1" word line="" ww lw=0 long=0 words=() j ch cw
    WRAPPED=()
    read -r -a words <<< "$2"
    for word in ${words[@]+"${words[@]}"}; do
        ww=$(disp_width "$word")
        if (( ww > width )); then
            long=1
            [[ -n "$line" ]] && WRAPPED[${#WRAPPED[@]}]="$line"
            line=""; lw=0
            for (( j = 0; j < ${#word}; j++ )); do
                ch="${word:j:1}"
                cw=$(disp_width "$ch")
                if (( lw + cw > width )); then
                    WRAPPED[${#WRAPPED[@]}]="$line"
                    line=""; lw=0
                fi
                line+="$ch"; lw=$(( lw + cw ))
            done
            continue
        fi
        if [[ -z "$line" ]]; then
            line="$word"; lw=$ww
        elif (( lw + 1 + ww <= width )); then
            line+=" $word"; lw=$(( lw + 1 + ww ))
        else
            WRAPPED[${#WRAPPED[@]}]="$line"
            line="$word"; lw=$ww
        fi
    done
    WRAPPED[${#WRAPPED[@]}]="$line"
    return "$long"
}

# kv <key> <value> — the value sits in a column 18 cells in and wraps there.
# A value with a word too long for that column moves under its key instead.
kv() {
    local key="$1" value="$2" col=18 i w pad
    w=$(disp_width "$key")
    pad=$(( col - 2 - ${w:-0} ))
    (( pad < 1 )) && pad=1

    if wrap_text "$(( W - col ))" "$value"; then
        printf '  %s%s%s%*s%s\n' "$C_MUTED" "$key" "$C_RESET" "$pad" '' "${WRAPPED[0]}"
        for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
            printf '%*s%s\n' "$col" '' "${WRAPPED[i]}"
        done
    else
        printf '  %s%s%s\n' "$C_MUTED" "$key" "$C_RESET"
        # Indent under the key; drop to the margin if even that is too narrow.
        local ind=4
        wrap_text "$(( W - ind ))" "$value" || { ind=2; wrap_text "$(( W - ind ))" "$value"; }
        for (( i = 0; i < ${#WRAPPED[@]}; i++ )); do
            printf '%*s%s\n' "$ind" '' "${WRAPPED[i]}"
        done
    fi
}

breadcrumb() { # breadcrumb <parent> <current> [parent color]
    local color="${3:-$C_ACCENT}"
    printf '  %s%s%s %s%s%s %s%s%s\n' \
        "$color" "$1" "$C_RESET" \
        "$C_BORDER" "$G_CHEV" "$C_RESET" \
        "$C_BOLD" "$2" "$C_RESET"
}

ok() { # ok <text> — a tick, then text wrapped under itself
    local i
    wrap_text "$(( W - 4 ))" "$1"
    printf '  %s%s%s %s\n' "$C_GREEN" "$G_OK" "$C_RESET" "${WRAPPED[0]}"
    for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
        printf '    %s\n' "${WRAPPED[i]}"
    done
}

note() { # note <text> — wraps, continuation lines line up with the text
    local i
    wrap_text "$(( W - 4 ))" "$1"
    printf '  %s%s%s %s%s%s\n' \
        "$C_BLUE" "$G_INFO" "$C_RESET" \
        "$C_MUTED" "${WRAPPED[0]}" "$C_RESET"
    for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
        printf '    %s%s%s\n' "$C_MUTED" "${WRAPPED[i]}" "$C_RESET"
    done
}

pause() {
    # Waiting for the user: a Ctrl-C heard in the steps before quits now.
    task_quit_if_stopped
    printf '\n  %s %s%s%s ' "$(kbd '↵')" "$C_MUTED" "$1" "$C_RESET"
    read -r _ || true
}
