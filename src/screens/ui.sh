# shellcheck shell=bash
# ui.sh — Interface group: animations, Dock, Liquid Glass, Finder (with
# typing), windows, Mission Control, menu bar spacing, and a settings
# profile to copy the switches to another Mac. Each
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
# restart once. Leaves TW_LATER and TW_MANAGED (tw_pend) and TW_FAILED (the
# ids that did not work); returns the first failure.
# tw_steps to <id>=<value>... — the same with a value per switch (a settings
# profile); each value is checked against the row's import range
# (tw_valid_from), then by tw_set.
tw_steps() {
    local mode="$1" id r rc=0 p to pre
    shift
    TW_PENDING=""; TW_LATER=""; TW_MANAGED=""; TW_FAILED=""
    for id in "$@"; do
        # Ctrl-C: no next switch; what changed still gets its restart below.
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        if [[ "$mode" == to ]]; then
            to="${id#*=}"; id="${id%%=*}"
            # Empty would make tw_set write macopt's own value.
            [[ -n "$to" ]] || to="?"
        fi
        tw_row "$id" || continue
        case "$mode" in
            set)     to="$TW_WANT" ;;
            default) to=absent ;;
            restore) to=$(saved_get "tw.$id") || to="?" ;;
            # A value from a file: only what pf_read would offer.
            to)      tw_valid_from "$to" || to="?" ;;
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
        # Not running (a Finder that was quit): nothing to restart, it reads
        # the new value when it starts.
        tw_kick_none "$p" && continue
        task_run "$(printf "$(t K_tw_s_restart)" "$p")" tw_kick "$p"
        r=$?
        (( r != 0 && rc == 0 )) && rc=$r
    done
    TW_PENDING=""
    return "$rc"
}

# tw_kick <process> — restart the user's Dock, Finder or SystemUIServer:
# killall, then wait up to 5 s for the old process to end, and kill -KILL
# it while it is still that process, as Restart a service does. A stuck one
# never handles the quit request, and launchd starts a new one only once it
# has ended. The PIDs come from killall -d (it sends nothing), so they are
# the processes killall itself matches. Fails when one of them stays. When
# killall -d lists none it understands, the step is only killall, as before.
tw_kick() {
    local pids p n
    pids=$(killall -d "$1" 2>/dev/null | sed -n 's/^sig:.*[ ,]pid:\([0123456789][0123456789]*\).*/\1/p')
    killall "$1" || return
    for (( n = 0; n < 10; n++ )); do
        tw_kick_left "$1" $pids || return 0
        sleep 0.5
    done
    for p in $pids; do
        tw_kick_left "$1" "$p" && kill -KILL "$p" 2>/dev/null
    done
    for (( n = 0; n < 4; n++ )); do
        tw_kick_left "$1" $pids || return 0
        sleep 0.5
    done
    # It may have ended during the last wait.
    ! tw_kick_left "$1" $pids
}

# tw_kick_none <process> — 0 when the user runs no such process: killall -d
# lists none and exits 1. Any other exit code proves nothing.
tw_kick_none() {
    local out rc
    out=$(killall -d "$1" 2>/dev/null)
    rc=$?
    (( rc == 1 )) && [[ "$out" != *pid:[0123456789]* ]]
}

# tw_kick_left <name> <pid>... — 0 when one of the PIDs is still that process
tw_kick_left() {
    local name="$1" p c
    shift
    for p in "$@"; do
        c=$(ps -p "$p" -o comm= 2>/dev/null) || continue
        [[ "$c" == "$name" || "$c" == */"$name" ]] && return 0
    done
    return 1
}

# tw_after_text — what the user still has to do, and which switches may have
# no effect, for the result card
tw_after_text() {
    local w out=""
    for w in $TW_LATER; do
        out+="${out:+ }$(t "K_tw_n_$w")"
    done
    [[ -n "$TW_MANAGED" ]] && out+="${out:+ }$(printf "$(t K_tw_managed)" "$TW_MANAGED")"
    printf '%s' "$out"
}

# tw_finish <rc> <action key> — warnings, then the result card
tw_finish() {
    if [[ " $TW_FAILED" == *" ua."* ]]; then
        printf '\n'
        finding "$C_YELLOW" "$(t K_an_ua_fail)"
    fi
    # A Failed card leaves out what the switches that did change still need.
    if (( $1 != 0 )) && [[ -n "$TW_LATER$TW_MANAGED" ]]; then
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
    local note=K_an_open_note
    # Reduce Motion moved from Display to a pane of its own, Motion.
    (( PLAT_OS >= 2600 )) && note=K_an_open_note26
    tw_open_pane com.apple.Accessibility-Settings.extension com.apple.preference.universalaccess "$note"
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

# ---------------------------------------------------------------- settings profile
# The switches above as a text file, to copy them to another Mac: Export
# writes this Mac's values, Import shows how a file differs and sets only
# the rows the user types, each through tw_set (original kept for u and Put
# everything back, read back). Per-host rows (host:) belong to one Mac and
# are left out both ways. A file is untrusted: read line by line, never
# sourced; each line is matched against TW_ROWS and its allowed values, and
# only the parsed values are used. Research:
# docs/research/verification/settings_profile.md.
PF_HEAD="macopt-profile 1"
PF_MAX=65536    # bytes; a full profile is under 2 KB
# Every character an id or a value may have, spelled out: in a UTF-8 locale
# [0-9] also matches ½ and ², which 10# cannot read.
PF_CH='[ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-]'
PF_GLASS=g.com.apple.SwiftUI.DisableSolarium

pf_ids() { # the switches a profile carries, in screen order
    local r id dom
    for r in "${TW_ROWS[@]}"; do
        IFS='|' read -r _ id dom _ <<< "$r"
        [[ "$dom" == host:* ]] || printf '%s\n' "$id"
    done
}

# pf_collect — PF_BODY (the file), PF_N rows in it; PF_LEFT rows left out
# (not on this macOS, a value macopt cannot read or write back, or one
# outside the range a profile may carry: tw_valid_from)
pf_collect() {
    local id v usable=()
    PF_BODY="$PF_HEAD"$'\n'"meta os $PLAT_OS"$'\n'; PF_N=0; PF_LEFT=0
    while read -r id; do
        [[ -n "$id" ]] || continue
        if tw_ok "$id"; then usable[${#usable[@]}]="$id"; else PF_LEFT=$(( PF_LEFT + 1 )); fi
    done < <(pf_ids)
    tw_snap ${usable[@]+"${usable[@]}"}
    for id in ${usable[@]+"${usable[@]}"}; do
        tw_row "$id"    # tw_cur runs in a subshell: tw_valid needs the row here
        v=$(tw_cur "$id")
        # Never a value Import would refuse (tw_valid_from).
        if [[ "$v" == "?" ]] || ! tw_valid_from "$v"; then
            PF_LEFT=$(( PF_LEFT + 1 ))
            continue
        fi
        PF_BODY+="tw $id $v"$'\n'
        PF_N=$(( PF_N + 1 ))
    done
}

pf_write() { # pf_write <file> — PF_BODY to it, then read back
    printf '%s' "$PF_BODY" | file_write "$1" || return 1
    [[ "$(cat "$1" 2>/dev/null)" == "${PF_BODY%$'\n'}" ]]
}

# pf_free <file.txt> — that path, or with -2, -3… when it is taken: a second
# file made in the same minute never replaces the first
pf_free() {
    local f="$1" n=1
    while [[ -e "$f" || -L "$f" ]]; do
        n=$(( n + 1 ))
        f="${1%.txt}-$n.txt"
    done
    printf '%s' "$f"
}

pf_export() {
    local name file rc ok
    act_open "$(t K_pf_ex_body)"
    pf_collect
    (( PF_N > 0 )) || { act_cancel "$(t K_pf_ex_none)"; return 0; }
    # As the diagnostic report: the Desktop can be refused, macopt's own
    # folder works (Import looks in both).
    name="macopt-profile-$(date +%Y%m%d-%H%M).txt"
    file=$(pf_free "$HOME/Desktop/$name")
    task_run "$(printf "$(t K_rp_write)" "$(tilde "$file")")" pf_write "$file"
    rc=$?
    if (( rc != 0 )); then
        file=$(pf_free "$STATE_DIR/$name")
        task_run "$(printf "$(t K_rp_write)" "$(tilde "$file")")" pf_write "$file"
        rc=$?
    fi
    ok=$(printf "$(t K_pf_ex_ok)" "$PF_N")
    (( PF_LEFT > 0 )) && ok+=" $(printf "$(t K_pf_ex_left)" "$PF_LEFT")"
    ok+=" $(printf "$(t K_pf_ex_where)" "$(cf_show "$file")")"
    act_result "$rc" K_act_run "$ok"
}

# pf_find — PF_FILES: profiles on the Desktop, in Downloads and in macopt's
# folder; PF_DENIED: those folders macOS would not let the terminal list
pf_find() {
    local d f
    PF_FILES=(); PF_DENIED=()
    for d in "$HOME/Desktop" "$HOME/Downloads" "$STATE_DIR"; do
        [[ -d "$d" ]] || continue
        ls "$d" > /dev/null 2>&1 || { PF_DENIED[${#PF_DENIED[@]}]="$d"; continue; }
        for f in "$d"/macopt-profile*.txt; do
            [[ -f "$f" && ! -L "$f" && "$f" != *$'\n'* ]] && PF_FILES[${#PF_FILES[@]}]="$f"
        done
    done
    return 0
}

# pf_skip <label> <why> — a row of the file that is left out, and why
pf_skip() {
    PF_SKL[${#PF_SKL[@]}]="$1"
    PF_SKW[${#PF_SKW[@]}]="$2"
}

# pf_read <file> — what the file would change here: PF_ID, PF_TO, PF_CUR
# (in file order), rows left out (PF_SKL, PF_SKW), PF_SAME rows already
# as in the file, PF_BAD lines not understood, PF_OS the macOS it was made
# on. 1 when it cannot be read, 2 when it is not a profile.
pf_read() {
    local file="$1" line id v size n=0 seen=" " cur ids=() re
    PF_ID=(); PF_TO=(); PF_CUR=(); PF_SKL=(); PF_SKW=(); PF_SAME=0; PF_BAD=0; PF_OS=""
    [[ -f "$1" && ! -L "$1" && -r "$1" ]] || return 1
    size=$(stat -f %z "$file" 2>/dev/null) || return 1
    [[ "$size" =~ ^[0123456789]+$ ]] && (( size <= PF_MAX )) || return 2
    { IFS= read -r line; } < "$file" || [[ -n "$line" ]] || return 2
    [[ "${line%$'\r'}" == "$PF_HEAD" ]] || return 2

    # One read per domain for the current values.
    while read -r id; do
        [[ -n "$id" ]] && tw_ok "$id" && ids[${#ids[@]}]="$id"
    done < <(pf_ids)
    tw_snap ${ids[@]+"${ids[@]}"}

    re="^tw ($PF_CH{1,80}) ($PF_CH{1,40})\$"
    while IFS= read -r line || [[ -n "$line" ]]; do
        n=$(( n + 1 ))
        (( n == 1 )) && continue
        line="${line%$'\r'}"
        [[ -z "$line" || "$line" == "#"* ]] && continue
        if [[ "$line" =~ ^meta\ os\ ([123456789][0123456789]{3})$ ]]; then
            PF_OS="${BASH_REMATCH[1]}"
            continue
        fi
        if ! [[ "$line" =~ $re ]]; then
            PF_BAD=$(( PF_BAD + 1 ))
            continue
        fi
        id="${BASH_REMATCH[1]}"; v="${BASH_REMATCH[2]}"
        # Unknown, or named twice (which one is meant is not known).
        if ! tw_row "$id" || [[ "$seen" == *" $id "* ]]; then
            PF_BAD=$(( PF_BAD + 1 ))
            continue
        fi
        seen+="$id "
        if [[ "$TW_DOM" == host:* ]]; then
            pf_skip "$(t "$TW_LABEL")" "$(t K_pf_w_host)"
        elif ! tw_valid_from "$v"; then
            pf_skip "$(t "$TW_LABEL")" "$(t K_pf_w_value)"
        elif ! tw_ok "$id"; then
            pf_skip "$(t "$TW_LABEL")" "$REQ_WHY"
        else
            cur=$(tw_cur "$id")
            if [[ "$cur" == "?" ]]; then
                pf_skip "$(t "$TW_LABEL")" "$(t K_pf_w_cur)"
            elif tw_same "$cur" "$v" || { [[ "$TW_TYPE" == string ]] && tw_same_word "$cur" "$v"; }; then
                # Also JPG here and jpg in the file: the preview shows both as JPG.
                PF_SAME=$(( PF_SAME + 1 ))
            else
                PF_ID[${#PF_ID[@]}]="$id"
                PF_TO[${#PF_TO[@]}]="$v"
                PF_CUR[${#PF_CUR[@]}]="$cur"
            fi
        fi
    done < "$file"
    return 0
}

# pf_draw <file> — the preview: numbered rows that would change (now → in
# the file), then the rows left out with the reason, then the counts
pf_draw() {
    local i kw=${#PF_ID[@]} from
    kw=${#kw}
    from=$(cf_show "$1")
    if [[ -n "$PF_OS" ]]; then
        note "$(printf "$(t K_pf_im_from_os)" "$from" "$(plat_os_label "$PF_OS")")"
    else
        note "$(printf "$(t K_pf_im_from)" "$from")"
    fi
    printf '\n'
    for (( i = 0; i < ${#PF_ID[@]}; i++ )); do
        tw_row "${PF_ID[i]}"
        tw_line "$(( i + 1 ))" "$(t "$TW_LABEL")" \
            "$(tw_value_name "${PF_CUR[i]}") ${C_MUTED}→${C_RESET} $(tw_value_name "${PF_TO[i]}")" 0 0 "$kw"
    done
    if (( ${#PF_SKL[@]} > 0 )); then
        printf '\n'
        section "$(t K_pf_left)" "${C_HUE[CUR_G]}"
        printf '\n'
        for (( i = 0; i < ${#PF_SKL[@]}; i++ )); do
            tw_line "" "${PF_SKL[i]}" "${PF_SKW[i]}" 1 0 "$kw"
        done
    fi
    printf '\n'
    (( PF_SAME > 0 )) && note "$(printf "$(t K_pf_same)" "$PF_SAME")"
    (( PF_BAD > 0 )) && finding "$C_YELLOW" "$(printf "$(t K_pf_bad)" "$PF_BAD")"
    return 0
}

# pf_apply <file> — preview, the user's pick (nothing chosen by default),
# then one tw_set per picked row
pf_apply() {
    local file="$1" rc i bad=0 pairs=() glass=0
    pf_read "$file"
    rc=$?
    if (( rc != 0 )); then
        act_open ""
        if (( rc == 1 )); then act_cancel "$(t K_pf_e_read)"; else act_cancel "$(t K_pf_e_fmt)"; fi
        return 0
    fi
    while :; do
        act_open ""
        pf_draw "$file"
        if (( ${#PF_ID[@]} == 0 )); then
            # "Matches" only when no switch of the file was left out (lines
            # not understood are counted above either way).
            if (( ${#PF_SKL[@]} > 0 )); then
                act_cancel "$(t K_pf_none_left)"
            elif (( PF_SAME > 0 )); then
                act_cancel "$(t K_pf_none)"
            else
                act_cancel "$(t K_pf_empty)"
            fi
            return 0
        fi
        for (( i = 0; i < ${#PF_ID[@]}; i++ )); do
            [[ "${PF_ID[i]}" == "$PF_GLASS" && "${PF_TO[i]}" == 1 ]] && finding "$C_YELLOW" "$(t K_pf_gl_warn)"
        done
        note "$(t K_pf_im_note)"
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_pf_pick)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        cl_pick "${#PF_ID[@]}" "$REPLY" && break
        bad=1
    done
    for i in "${CL_PICK[@]}"; do
        pairs[${#pairs[@]}]="${PF_ID[i]}=${PF_TO[i]}"
        [[ "${PF_ID[i]}" == "$PF_GLASS" && "${PF_TO[i]}" == 1 ]] && glass=1
    done
    # The same question as on the Liquid Glass screen, never skipped.
    if (( glass == 1 )); then
        act_open ""
        finding "$C_YELLOW" "$(t K_pf_gl_warn)"
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    fi
    tw_run to "${pairs[@]}"
}

pf_import() {
    local i n
    pf_find
    act_open "$(t K_pf_im_body)"
    for (( i = 0; i < ${#PF_DENIED[@]}; i++ )); do
        finding "$C_YELLOW" "$(printf "$(t K_pf_denied)" "$(cf_show "${PF_DENIED[i]}")")"
    done
    (( ${#PF_FILES[@]} > 0 )) || { act_cancel "$(t K_pf_im_nofile)"; return 0; }
    for (( i = 0; i < ${#PF_FILES[@]}; i++ )); do
        ui_item "$(( i + 1 ))" "$(cf_tail "$(( W - 8 ))" "$(cf_show "${PF_FILES[i]}")")"
    done
    ui_item 0 "$(t K_menu_back)"
    ui_prompt
    case "$REPLY" in
        q|Q|__quit__) ui_quit ;;
    esac
    [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]] || return 0
    n=$(( 10#$REPLY ))
    (( n >= 1 && n <= ${#PF_FILES[@]} )) || return 0
    pf_apply "${PF_FILES[n - 1]}"
}

# No u here: an import is undone where each switch is shown (u on its own
# screen) or by Put everything back, so nothing is put back unseen.
screen_profile() {
    while :; do
        act_open "$(printf "$(t K_pf_body)" "$(pf_ids | grep -c .)")"
        ui_item 1 "$(t K_pf_o_export)"
        ui_item 2 "$(t K_pf_o_import)"
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        note "$(t K_pf_note)"
        ui_prompt
        case "$REPLY" in
            1) pf_export ;;
            2) pf_import ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}
