# shellcheck shell=bash
# fix.sh — Troubleshooting group, read-only parts. No sudo.

# ---------------------------------------------------------------- crashes and panics
cr_collect() { cr_read 30; }

cr_draw() {
    local kind line n shown total=0 p when
    for kind in panic crash hang memory cpu wakeups disk; do
        n=0
        for line in ${CR_LINES[@]+"${CR_LINES[@]}"}; do
            [[ "${line%% *}" == "$kind" ]] && n=$(( n + 1 ))
        done
        (( n > 0 )) || continue
        total=$(( total + n ))
        section "$(t "K_cr_$kind")" "${C_HUE[CUR_G]}"
        printf '\n'
        shown=0
        for line in "${CR_LINES[@]}"; do
            [[ "${line%% *}" == "$kind" ]] || continue
            line="${line#* }"
            [[ "$kind" == panic ]] && continue   # one line per panic below instead
            (( shown < 5 )) && printf '  %s%s%s %s  %s×%s%s\n' "$C_YELLOW" "$G_DOT" "$C_RESET" \
                "$(trunc_text "$(( W - 14 ))" "${line#* }")" "$C_MUTED" "${line%% *}" "$C_RESET"
            shown=$(( shown + 1 ))
        done
        (( shown > 5 )) && printf '    %s%s%s\n' "$C_MUTED" "$(printf "$(t K_cr_more)" "$(( shown - 5 ))")" "$C_RESET"
        if [[ "$kind" == panic ]]; then
            for p in ${CR_PANIC[@]+"${CR_PANIC[@]}"}; do
                when=$(date -r "${p%%|*}" '+%d/%m %H:%M' 2>/dev/null)
                p="${p#*|}"
                printf '    %s%s  %s%s\n' "$C_MUTED" "$when" "$(trunc_text "$(( W - 18 ))" "${p:-?}")" "$C_RESET"
            done
        fi
        note "$(t "K_cr_${kind}_d")"
    done
    if (( total == 0 )); then
        printf '\n'
        ok "$(t K_cr_none)"
    fi
    if (( CR_SYS_OK == 0 )); then
        printf '\n'
        note "$(t K_cr_noadmin)"
    fi
    printf '\n'
    note "$(t K_cr_note)"
}

screen_crash() { view_static cr_collect cr_draw; }
