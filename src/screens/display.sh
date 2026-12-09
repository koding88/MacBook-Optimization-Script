# shellcheck shell=bash
# display.sh — Displays group, read-only parts. Uses src/jxa/displays.js.

DISP_MAX=12   # sizes listed per kind before "and N more"

disp_collect() {
    DISP_RC=0
    DISP_OUT=$(osascript -l JavaScript "$MACOPT_ROOT/src/jxa/displays.js" 2>/dev/null) || DISP_RC=1
    return 0
}

# disp_sizes <id> <hidpi 1|0> — "W×H" point sizes, largest first, no repeats
disp_sizes() {
    awk -F'|' -v id="$1" -v hi="$2" '$1 == "M" && $2 == id && (($5 > $3) == hi) { print $3, $4 }' <<< "$DISP_OUT" \
        | sort -k1,1nr -k2,2nr -u | awk '{ printf "%s%s×%s", (NR > 1 ? "  " : ""), $1, $2 }'
}

disp_list_row() { # disp_list_row <label> <sizes>
    local label="$1" all="$2" shown="" n=0 more=0 w i
    for w in $all; do
        n=$(( n + 1 ))
        if (( n <= DISP_MAX )); then shown+="${shown:+  }$w"; else more=$(( more + 1 )); fi
    done
    (( n == 0 )) && return 0
    (( more > 0 )) && shown+="  $(printf "$(t K_dp_more)" "$more")"
    wrap_text "$(( W - MON_COL ))" "$shown"
    mon_row "$label" "${WRAPPED[0]}"
    for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
        printf '%*s%s\n' "$MON_COL" '' "${WRAPPED[i]}"
    done
}

disp_draw() {
    local tag id name builtin w h pw ph hz cur n=0
    while IFS='|' read -r tag id name builtin w h pw ph hz _; do
        [[ "$tag" == D ]] || continue
        n=$(( n + 1 ))
        section "$name" "${C_HUE[CUR_G]}"
        printf '\n'
        if [[ "$builtin" == 1 ]]; then
            mon_row "$(t K_dp_kind)" "$(t K_dp_builtin)"
        else
            mon_row "$(t K_dp_kind)" "$(t K_dp_external)"
        fi
        cur="${w}×${h}"
        (( hz > 0 )) && cur+=" $G_SEP ${hz} Hz"
        (( pw > w )) && cur+=" $G_SEP HiDPI ${C_MUTED}(${pw}×${ph} px)${C_RESET}"
        mon_row "$(t K_dp_now)" "$cur"
        disp_list_row "HiDPI" "$(disp_sizes "$id" 1)"
        disp_list_row "$(t K_dp_1x)" "$(disp_sizes "$id" 0)"
    done <<< "$DISP_OUT"
    if (( DISP_RC != 0 )); then
        note "$(t K_dp_fail)"
    elif (( n == 0 )); then
        note "$(t K_dp_none)"
    fi
    printf '\n'
    note "$(t K_dp_note)"
}

screen_dispinfo() { view_static disp_collect disp_draw; }
