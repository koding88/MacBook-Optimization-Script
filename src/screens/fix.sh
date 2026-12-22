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
                printf '    %s%s  %s%s\n' "$C_MUTED" "$when" "$(trunc_text "$(( W - 18 ))" "$(cc_disp "${p:-?}")")" "$C_RESET"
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

# ---------------------------------------------------------------- fonts and safe mode
# Safe mode clears the font caches and skips fonts macOS did not install
# (Apple 116946). macopt does not clear font caches itself: see the report.
# -json gives "safe_boot" / "normal_boot" whatever the Mac's language; the
# text, the fallback, is translated ("Chế độ khởi động: An toàn"), so a value
# not known here draws no row rather than a wrong one.
font_collect() {
    FONT_BOOT=$(system_profiler -json SPSoftwareDataType 2>/dev/null \
        | sed -nE 's/.*"boot_mode" *: *"([^"]*)".*/\1/p' | head -1)
    [[ -n "$FONT_BOOT" ]] || FONT_BOOT=$(system_profiler SPSoftwareDataType 2>/dev/null \
        | awk -F': *' '/Boot Mode:/ { print $2; exit }')
    return 0
}

font_draw() {
    case "$FONT_BOOT" in
        safe_boot|Safe)     mon_row "$(t K_fo_boot)" "$(st "$C_YELLOW" "$(t K_fo_safe)")" ;;
        normal_boot|Normal) mon_row "$(t K_fo_boot)" "$(t K_fo_normal)" ;;
    esac
    printf '\n'
    note "$(t K_fo_what)"
    section "$(t K_fo_steps)" "${C_HUE[CUR_G]}"
    printf '\n'
    if [[ "$PLAT_ARCH" == as ]]; then
        note "$(t K_fo_as)"
    else
        note "$(t K_fo_intel)"
    fi
    section "$(t K_fo_then)" "${C_HUE[CUR_G]}"
    printf '\n'
    note "$(t K_fo_after)"
}

screen_font() { view_static font_collect font_draw; }

# ---------------------------------------------------------------- Electron lag (26.x)
el_collect() { el_scan; }

el_draw() {
    local e
    if (( ${#EL_BAD[@]} > 0 )); then
        section "$(t K_el_bad)" "${C_HUE[CUR_G]}"
        printf '\n'
        for e in "${EL_BAD[@]}"; do
            mon_row "$(trunc_text "$(( MON_COL - 3 ))" "${e%%|*}")" "$(st "$C_YELLOW" "Electron ${e#*|}")"
        done
        printf '\n'
        (( PLAT_OS >= 2602 )) && note "$(t K_el_262)"
        note "$(t K_el_fix)"
    elif ia_scan_part; then
        note "$(printf "$(t K_el_none)" "$EL_FIXED")"
    else
        ok "$(printf "$(t K_el_none)" "$EL_FIXED")"
    fi
    printf '\n'
    ia_unread && printf '\n'
    note "$(t K_el_note)"
}

screen_electron() { view_static el_collect el_draw; }
