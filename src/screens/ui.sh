# shellcheck shell=bash
# ui.sh — Interface group: animations, Dock, Liquid Glass, Finder (with
# typing), windows, Mission Control and menu bar spacing. Each
# screen lists its switches (core/tweak.sh) with their current value. A
# number changes one switch, or puts it back when it is already set; r
# applies the recommended set; u puts back everything macopt changed here.

# ---------------------------------------------------------------- shared
# tw_value_name <value> — for the current row, as shown on screen
tw_value_name() {
    case "$1" in
        absent) t K_tw_default; return 0 ;;
        "?")    t K_st_unknown; return 0 ;;
    esac
    case "$TW_TYPE:$1" in
        bool:1)       t K_tw_on ;;
        bool:0)       t K_tw_off ;;
        float:*)      printf "$(t K_tw_secs)" "$1" ;;
        string:genie) t K_dk_genie ;;
        string:scale) t K_dk_scale ;;
        string:suck)  t K_dk_suck ;;
        string:SCcf)  t K_fd_sc_cf ;;
        string:SCsp)  t K_fd_sc_sp ;;
        string:SCev)  t K_fd_sc_ev ;;
        string:*)     printf '%s' "$1" | tr '[:lower:]' '[:upper:]' ;;
        *)            printf '%s' "$1" ;;
    esac
}

# tw_state <current> — for the current row: "✓ value" when it is at least as
# good as macopt's value (tw_good), else "now → what the number changes it to"
tw_state() {
    if [[ "$1" == "?" ]]; then
        printf '%s%s%s' "$C_YELLOW" "$(t K_st_unknown)" "$C_RESET"
    elif tw_good "$1"; then
        printf '%s%s%s %s' "$C_GREEN" "$G_OK" "$C_RESET" "$(tw_value_name "$1")"
    else
        printf '%s %s→%s %s' "$(tw_value_name "$1")" "$C_MUTED" "$C_RESET" "$(tw_value_name "$TW_WANT")"
    fi
}

# tw_draw <part>... — the numbered rows. Leaves TW_SHOWN (ids by number - 1)
# and TW_CURS (their values; "-" when this Mac cannot use the row).
tw_draw() {
    local id i n=0 lw=0 sw=0 w kw part="" one=1 labels=() states=() offs=() parts=() usable=()
    TW_SHOWN=(); TW_CURS=()
    (( $# > 1 )) && one=0
    while read -r id; do
        [[ -n "$id" ]] || continue
        TW_SHOWN[n]="$id"
        tw_ok "$id" && usable[${#usable[@]}]="$id"
        n=$(( n + 1 ))
    done < <(tw_ids "$@")
    tw_snap ${usable[@]+"${usable[@]}"}

    for (( i = 0; i < n; i++ )); do
        id="${TW_SHOWN[i]}"
        if tw_ok "$id"; then
            TW_CURS[i]="$(tw_cur "$id")"
            states[i]="$(tw_state "${TW_CURS[i]}")"
            offs[i]=0
        else
            TW_CURS[i]="-"
            states[i]="$REQ_WHY"
            offs[i]=1
        fi
        parts[i]="$TW_PART"
        labels[i]="$(t "$TW_LABEL")"
        w=$(disp_width "${labels[i]}"); (( w > lw )) && lw=$w
        w=$(vis_width "${states[i]}"); (( w > sw )) && sw=$w
    done

    # One line per row when the widest label and value fit side by side,
    # else the value goes under its label.
    kw=${#n}
    (( kw + 6 + lw + 2 + sw <= W )) || lw=0
    for (( i = 0; i < n; i++ )); do
        if (( one == 0 )) && [[ "${parts[i]}" != "$part" ]]; then
            part="${parts[i]}"
            section "$(t "K_tw_p_$part")" "${C_HUE[CUR_G]}"
            printf '\n'
        fi
        tw_line "$(( i + 1 ))" "${labels[i]}" "${states[i]}" "${offs[i]}" "$lw" "$kw"
    done
}

# tw_line <number> <label> <state> <off> <label column, 0 = two lines> <keys: 1|2 digits>
tw_line() {
    local key="$1" label="$2" state="$3" off="$4" col="$5" kw="$6" k pad
    if (( off == 1 )); then
        k="${C_DIM}$(printf "%$(( kw + 2 ))s" "$key")${C_RESET}"
        label="${C_DIM}$(trunc_text "$(( W - kw - 6 ))" "$label")${C_RESET}"
        state="${C_DIM}$(trunc_text "$(( W - kw - 6 ))" "$state")${C_RESET}"
    else
        k="$(kbd "$key")"
        (( ${#key} < kw )) && k+=" "
        label="${C_BOLD}$(trunc_text "$(( W - kw - 6 ))" "$label")${C_RESET}"
        if (( $(vis_width "$state") > W - kw - 6 )); then
            state="$(trunc_text "$(( W - kw - 6 ))" "$(strip_sgr "$state")")"
        fi
    fi
    if (( col > 0 )); then
        pad=$(( col - $(vis_width "$label") ))
        printf '  %s  %s%*s  %s\n' "$k" "$label" "$pad" '' "$state"
    else
        printf '  %s  %s\n' "$k" "$label"
        printf '%*s%s\n' "$(( kw + 6 ))" '' "$state"
    fi
}

# tw_steps <set|default|restore> <id>... — one step per switch, then each
# restart once. Leaves TW_LATER (what the user still has to do) and
# TW_FAILED (the ids that did not work); returns the first failure.
tw_steps() {
    local mode="$1" id r rc=0 p to pre
    shift
    TW_PENDING=""; TW_LATER=""; TW_FAILED=""
    for id in "$@"; do
        tw_row "$id" || continue
        case "$mode" in
            set)     to="$TW_WANT" ;;
            default) to=absent ;;
            restore) to=$(saved_get "tw.$id") || to="?" ;;
        esac
        pre=$(tw_get "$id")
        if [[ "$mode" == restore ]]; then
            task_run "$(t "$TW_LABEL") $G_SEP $(tw_value_name "$to")" tw_restore "$id"
        else
            task_run "$(t "$TW_LABEL") $G_SEP $(tw_value_name "$to")" tw_set "$id" "$to"
        fi
        r=$?
        if (( r == 0 )); then
            # Nothing to restart for a value that was already there.
            tw_same "$pre" "$to" || tw_pend "$id"
        else
            TW_FAILED="${TW_FAILED:+$TW_FAILED }$id"
            (( rc == 0 )) && rc=$r
        fi
    done
    for p in $TW_PENDING; do
        task_run "$(printf "$(t K_tw_s_restart)" "$p")" killall "$p"
        r=$?
        (( r != 0 && rc == 0 )) && rc=$r
    done
    TW_PENDING=""
    return "$rc"
}

# tw_after_text — what the user still has to do, for the result card
tw_after_text() {
    local w out=""
    for w in $TW_LATER; do
        out+="${out:+ }$(t "K_tw_n_$w")"
    done
    printf '%s' "$out"
}

# tw_finish <rc> <action key> — warnings, then the result card
tw_finish() {
    if [[ " $TW_FAILED" == *" ua."* ]]; then
        printf '\n'
        finding "$C_YELLOW" "$(t K_an_ua_fail)"
    fi
    # A Failed card leaves out what the switches that did change still need.
    if (( $1 != 0 )) && [[ -n "$TW_LATER" ]]; then
        printf '\n'
        note "$(tw_after_text)"
    fi
    act_result "$1" "$2" "$(tw_after_text)"
}

tw_run() { # tw_run <set|default|restore> <id>...
    local mode="$1" rc
    shift
    act_open ""
    tw_steps "$mode" "$@"
    rc=$?
    if [[ "$mode" == restore ]]; then
        tw_finish "$rc" K_act_undo
    else
        tw_finish "$rc" K_act_apply
    fi
}

# tw_pick <number> — one switch: set it, or put back a ✓ row (as wanted, or
# already faster): to the kept original, else to the macOS default
tw_pick() {
    local n="$1" id cur
    [[ "$n" =~ ^[0123456789]{1,3}$ ]] || return 0
    n=$(( 10#$n ))
    (( n >= 1 && n <= ${#TW_SHOWN[@]} )) || return 0
    id="${TW_SHOWN[n - 1]}"
    cur="${TW_CURS[n - 1]}"
    [[ "$cur" == "-" ]] && return 0
    tw_row "$id"
    if [[ "$cur" == "?" ]]; then
        act_open ""
        act_cancel "$(t K_tw_e_unknown)"
    elif ! tw_good "$cur"; then
        tw_run set "$id"
    elif tw_saved "$id"; then
        tw_run restore "$id"
    else
        tw_run default "$id"
    fi
}

tw_saved_ids() { # tw_saved_ids <part>...
    local id
    while read -r id; do
        [[ -n "$id" ]] && tw_saved "$id" && printf '%s\n' "$id"
    done < <(tw_ids "$@")
}

# tw_screen <screen> <body key> <part>...
tw_screen() {
    local name="$1" body="$2" i nums need saved anyrec
    shift 2
    while :; do
        act_open "$(t "$body")"
        tw_draw "$@"

        # The recommended rows, by number, and which still need a change.
        # A screen of preferences only (no row recommended) has no r line.
        nums=""; need=(); anyrec=0
        for (( i = 0; i < ${#TW_SHOWN[@]}; i++ )); do
            tw_row "${TW_SHOWN[i]}"
            [[ "$TW_RECF" == q || "$TW_RECF" == s ]] || continue
            anyrec=1
            [[ "${TW_CURS[i]}" == "-" ]] && continue
            nums+="${nums:+$(t K_tw_list_sep)}$(( i + 1 ))"
            [[ "${TW_CURS[i]}" != "?" ]] && ! tw_good "${TW_CURS[i]}" && need[${#need[@]}]="${TW_SHOWN[i]}"
        done
        saved=$(tw_saved_ids "$@")

        printf '\n'
        if (( anyrec == 0 )); then
            :
        elif [[ -z "$nums" ]]; then
            ui_item_off r "$(t K_tw_o_rec)" "$(t K_tw_rec_none)"
        elif (( ${#need[@]} == 0 )); then
            ui_item_off r "$(t K_tw_o_rec)" "$(t K_tw_rec_done)"
        else
            ui_item r "$(t K_tw_o_rec)" "$(printf "$(t K_tw_rec_d)" "$nums")"
        fi
        if [[ -n "$saved" ]]; then
            ui_item u "$(t K_tw_o_undo)"
        else
            ui_item_off u "$(t K_tw_o_undo)" "$(t K_ds_no_undo)"
        fi
        [[ "$name" == anim ]] && ui_item s "$(t K_an_o_open)"
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        tw_notes "$name"
        note "$(t K_tw_how)"
        ui_prompt

        case "$REPLY" in
            r|R) (( ${#need[@]} > 0 )) && tw_run set "${need[@]}" ;;
            # shellcheck disable=SC2046
            u|U) [[ -n "$saved" ]] && tw_run restore $saved ;;
            s|S) [[ "$name" == anim ]] && tw_open_ua ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *) tw_pick "$REPLY" ;;
        esac
    done
}

# tw_notes <screen> — what the user should know about this screen's rows
tw_notes() {
    case "$1" in
        anim)
            if (( PLAT_OS >= 2600 )); then
                note "$(t K_an_note26)"
            else
                note "$(t K_an_note)"
            fi ;;
        dock)
            [[ "${TW_CURS[0]}" == 1 ]] || note "$(t K_dk_note)" ;;   # row 1: autohide
        finder)
            note "$(t K_fd_note)"
            note "$(t K_tx_note)" ;;
        windows)
            note "$(t K_wn_note)"
            note "$(t K_wn_mb_note)" ;;
    esac
}

# tw_open_pane <13+ id> <12- id> <note key> — System Settings, where the
# user changes it by hand. Older macOS names the pane differently.
tw_open_pane() {
    local id="$1"
    (( PLAT_OS < 1300 )) && id="$2"
    act_open ""
    open "x-apple.systempreferences:$id" 2>/dev/null || open -b com.apple.systempreferences 2>/dev/null
    act_cancel "$(t "$3")"
}

tw_open_ua() {
    tw_open_pane com.apple.Accessibility-Settings.extension com.apple.preference.universalaccess K_an_open_note
}

# ---------------------------------------------------------------- screens
screen_anim()   { tw_screen anim K_an_body anim; }
screen_dock()   { tw_screen dock K_dk_body dock; }
screen_finder() { tw_screen finder K_fd_body finder shot kb text; }
screen_windows() { tw_screen windows K_wn_body windows menubar; }

# Liquid Glass: Apple's own control is in Appearance (26.1+). The debug flag
# is unsupported, so it is never part of a recommended set.
screen_glass() {
    local id=g.com.apple.SwiftUI.DisableSolarium cur
    while :; do
        tw_row "$id"
        cur=$(tw_get "$id")
        act_open "$(t K_gl_body)"
        if [[ "$cur" == 1 ]]; then
            printf '  %s\n' "$(st "$C_YELLOW" "$(printf "$(t K_gl_now)" "$(tw_value_name "$cur")")")"
        else
            printf '  %s\n' "$(st "$C_MUTED" "$(printf "$(t K_gl_now)" "$(tw_value_name "$cur")")")"
        fi
        printf '\n'
        ui_item 1 "$(t K_gl_o_open)"
        if [[ "$cur" == "?" ]]; then
            ui_item_off 2 "$(t K_gl_o_off)" "$(t K_st_unknown)"
        elif [[ "$cur" != 1 ]]; then
            ui_item 2 "$(t K_gl_o_off)"
        elif tw_saved "$id"; then
            ui_item 2 "$(t K_ds_opt_undo)"
        else
            ui_item 2 "$(t K_gl_o_rm)"
        fi
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        finding "$C_YELLOW" "$(t K_gl_warn)"
        ui_prompt

        case "$REPLY" in
            1) tw_open_pane com.apple.Appearance-Settings.extension com.apple.preference.general K_gl_open_note ;;
            2) case "$cur" in
                   "?") ;;
                   1) if tw_saved "$id"; then tw_run restore "$id"; else tw_run default "$id"; fi ;;
                   *) act_open ""
                      finding "$C_YELLOW" "$(t K_gl_warn)"
                      if ui_confirm; then tw_run set "$id"; else act_cancel "$(t K_cancelled)"; fi ;;
               esac ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}
