# shellcheck shell=bash
# display_set.sh — Displays group, the parts that change something: a size
# tried for 15 seconds before it is kept (src/jxa/setmode.js), and
# experimental HiDPI sizes for an external display through an override file.
# docs/research/verification/display_scaling.md §2, §5, §8.

# Overridable, so tests can point them at fake folders.
HD_DIR=/Library/Displays/Contents/Resources/Overrides
HD_SYS_DIR=/System/Library/Displays/Contents/Resources/Overrides
HD_TOP=/Library          # HD_DIR's folders up to here must be root's
HD_NAME="macopt HiDPI"   # DisplayProductName: the mark on the files macopt makes
RZ_JS="$MACOPT_ROOT/src/jxa/setmode.js"
RZ_WAIT=15               # seconds to answer before the old size comes back
RZ_DIR=""                # the trial's folder; bin/macopt removes it on exit

# ---------------------------------------------------------------- shared
disp_wait() {
    (( UI_COLOR == 1 )) || return 0
    act_open ""
    printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
}

# rz_displays — RZ_ID, RZ_NAME, RZ_CUR ("w h pw ph hz"), RZ_UID (UUID or
# empty) from DISP_OUT
rz_displays() {
    local tag id name b w h pw ph hz uid
    RZ_ID=(); RZ_NAME=(); RZ_CUR=(); RZ_UID=()
    while IFS='|' read -r tag id name b w h pw ph hz uid; do
        [[ "$tag" == D && "$id" =~ ^[0-9]{1,10}$ ]] || continue
        [[ "$w $h $pw $ph $hz" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ [0-9]+\ [0-9]+$ ]] || continue
        [[ "$uid" =~ ^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$ ]] || uid=""
        RZ_ID[${#RZ_ID[@]}]=$id
        RZ_UID[${#RZ_UID[@]}]=$uid
        RZ_NAME[${#RZ_NAME[@]}]=$(LC_ALL=C tr -d '\000-\037\177' <<< "$name")
        RZ_CUR[${#RZ_CUR[@]}]="$w $h $pw $ph $hz"
    done <<< "$DISP_OUT"
}

rz_collect() { disp_collect; rz_displays; }

rz_find() { # rz_find <id> — RZ_I: its index in RZ_ID; 1 when not connected
    local i
    for i in ${RZ_ID[@]+"${!RZ_ID[@]}"}; do
        [[ "${RZ_ID[i]}" == "$1" ]] && { RZ_I=$i; return 0; }
    done
    return 1
}

# rz_key <id> — the saved.tsv key of its size from before macopt:
# res.<UUID without dashes>, which outlives a restart; res.<id> when it has
# no UUID, or one another connected display reports too (2.0.0 kept every
# display under its id)
rz_key() {
    local j n=0
    if rz_find "$1" && [[ -n "${RZ_UID[RZ_I]}" ]]; then
        for j in "${!RZ_UID[@]}"; do
            [[ "${RZ_UID[j]}" == "${RZ_UID[RZ_I]}" ]] && n=$(( n + 1 ))
        done
    fi
    if (( n == 1 )); then
        printf 'res.%s' "${RZ_UID[RZ_I]//-/}"
    else
        printf 'res.%s' "$1"
    fi
}

rz_label() { # rz_label <w> <h> <pw> <ph> <hz> — "1920×1080 · HiDPI · 100 Hz"
    local s="$1×$2"
    (( $3 > $1 )) && s+=" $G_SEP HiDPI"
    (( $5 > 0 )) && s+=" $G_SEP $5 Hz"
    printf '%s' "$s"
}

# ---------------------------------------------------------------- resolution
# rz_modes <id> — RZ_M: the desktop modes displays.js lists for it, largest
# first, HiDPI before 1x
rz_modes() {
    local line
    RZ_M=()
    while IFS= read -r line; do
        [[ -n "$line" ]] && RZ_M[${#RZ_M[@]}]="$line"
    done < <(awk -F'|' -v id="$1" '$1 == "M" && $2 == id && ($3 $4 $5 $6 $7) ~ /^[0-9]+$/ { print $3, $4, $5, $6, $7 }' <<< "$DISP_OUT" \
        | sort -k1,1nr -k2,2nr -k3,3nr)
}

# rz_prev <id> <current> — the saved size from before macopt changed it, as
# "w h pw ph hz", when it is well formed, not in use, and still in the
# display's mode list; empty otherwise. A record of the size in use is
# forgotten: the display is back to it already (in System Settings, say).
# One 2.0.0 made under the id is only read: it does not say whose it is, and
# macOS may have given the id to another display since.
rz_prev() {
    local k v own=1
    k=$(rz_key "$1")
    v=$(saved_get "$k") || { own=0; v=$(saved_get "res.$1"); } || return 0
    [[ "$v" =~ ^[0-9]{1,5}x[0-9]{1,5}x[0-9]{1,5}x[0-9]{1,5}x[0-9]{1,3}$ ]] || return 0
    v="${v//x/ }"
    if [[ "$v" == "$2" ]]; then
        (( own == 1 )) && saved_del "$k"
        return 0
    fi
    # shellcheck disable=SC2086
    [[ "$(osascript -l JavaScript "$RZ_JS" check "$1" $v 2>/dev/null)" == found ]] || return 0
    printf '%s' "$v"
}

screen_res() {
    local bad=0 i n
    while :; do
        disp_wait
        rz_collect
        act_open "$(t K_rz_body)"
        if (( DISP_RC != 0 )); then
            act_cancel "$(t K_dp_fail)"
            return 0
        fi
        if (( ${#RZ_ID[@]} == 0 )); then
            act_cancel "$(t K_dp_none)"
            return 0
        fi
        cf_section "$(t K_rz_disps)"
        printf '\n'
        for i in "${!RZ_ID[@]}"; do
            printf '  %s%3s%s  %s\n' "$C_BOLD" "$(( i + 1 ))" "$C_RESET" "$(trunc_text "$(( W - 7 ))" "${RZ_NAME[i]}")"
            # shellcheck disable=SC2086
            printf '       %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 9 ))" "$(rz_label ${RZ_CUR[i]})")" "$C_RESET"
        done
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_rz_ask_disp)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#RZ_ID[@]} )); then
            bad=0
            n=$(( 10#$REPLY - 1 ))
            rz_display "${RZ_ID[n]}"
        else
            bad=1
        fi
    done
}

# rz_display <id> — that display's sizes; one is picked to try
rz_display() {
    local id="$1" bad=0 i n name cur prev line
    while :; do
        disp_wait
        rz_collect
        if ! rz_find "$id"; then
            act_open ""
            act_cancel "$(t K_rz_e_gone)"
            return 0
        fi
        name="${RZ_NAME[RZ_I]}"
        cur="${RZ_CUR[RZ_I]}"
        rz_modes "$id"
        prev=$(rz_prev "$id" "$cur")

        act_open ""
        cf_section "$name"
        printf '\n'
        # shellcheck disable=SC2086
        mon_row "$(t K_dp_now)" "$(rz_label $cur)"
        printf '\n'
        for i in ${RZ_M[@]+"${!RZ_M[@]}"}; do
            # shellcheck disable=SC2086
            line=$(rz_label ${RZ_M[i]})
            if [[ "${RZ_M[i]}" == "$cur" ]]; then
                printf '  %s%3s%s  %s%s%s\n' "$C_BOLD" "$(( i + 1 ))" "$C_RESET" "$C_GREEN" \
                    "$(trunc_text "$(( W - 7 ))" "$line  $G_DOT $(t K_rz_in_use)")" "$C_RESET"
            else
                printf '  %s%3s%s  %s\n' "$C_BOLD" "$(( i + 1 ))" "$C_RESET" "$(trunc_text "$(( W - 7 ))" "$line")"
            fi
        done
        printf '\n'
        if [[ -n "$prev" ]]; then
            # shellcheck disable=SC2086
            ui_item r "$(t K_rz_restore)" "$(rz_label $prev)"
        else
            ui_item_off r "$(t K_rz_restore)" "$(t K_ds_no_undo)"
        fi
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_rz_ask_mode)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            r|R) bad=0; [[ -n "$prev" ]] && rz_try "$id" "$name" "$cur" "$prev" undo; continue ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#RZ_M[@]} )); then
            bad=0
            n=$(( 10#$REPLY - 1 ))
            rz_try "$id" "$name" "$cur" "${RZ_M[n]}" apply "$prev"
        else
            bad=1
        fi
    done
}

# rz_try <id> <name> <current> <new> <apply|undo> [size offered to put back]
# — say what happens, confirm, then run the trial
rz_try() {
    local id="$1" name="$2" cur="$3" new="$4" kind="$5"
    act_open ""
    if [[ "$new" == "$cur" ]]; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    mon_row "$(t K_rz_disp)" "$name"
    # shellcheck disable=SC2086
    mon_row "$(t K_rz_from)" "$(rz_label $cur)"
    # shellcheck disable=SC2086
    mon_row "$(t K_rz_to)" "$(rz_label $new)"
    printf '\n'
    finding "$C_YELLOW" "$(printf "$(t K_rz_how)" "$RZ_WAIT")"
    note "$(t K_rz_fs)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    rz_run "$id" "$cur" "$new" "$kind" "${6:-}"
}

rz_alive() { [[ -n "${RZ_PID:-}" ]] && kill -0 "$RZ_PID" 2>/dev/null; }

# rz_end <tenths> — wait that long for setmode.js to finish, then stop it.
# Stopping it is what makes macOS put the old size back.
rz_end() {
    local i
    for (( i = 0; i < $1; i++ )); do
        rz_alive || break
        sleep 0.1
    done
    rz_alive && kill "$RZ_PID" 2>/dev/null
    RZ_PID=""
    TASK_PID=""
    trap - TSTP
}

rz_err() { # rz_err <status> — why the trial did not start
    case "$1" in
        "")            t K_rz_e_nostart ;;
        "error missing") t K_rz_e_missing ;;
        "error verify")  t K_rz_e_verify ;;
        *)             printf "$(t K_rz_e_cg)" "${1#error }" ;;
    esac
}

# rz_now <id> — its mode right now, read again; empty when not connected
rz_now() {
    rz_collect
    rz_find "$1" && printf '%s' "${RZ_CUR[RZ_I]}"
}

# rz_run <id> <current> <new> <apply|undo> <size offered to put back> —
# setmode.js applies the new size for itself only; y within RZ_WAIT seconds
# keeps it, anything else stops it.
rz_run() {
    local id="$1" cur="$2" new="$3" kind="$4" act=K_act_apply dir st ans now i key orig made=0
    [[ "$kind" == undo ]] && act=K_act_undo
    act_open ""
    dir=$(mktemp -d -t macopt) || { act_cancel "$(t K_rz_e_nostart)"; return 0; }
    RZ_DIR=$dir

    # Ctrl-Z would stop macopt and setmode.js together and hold the trial
    # size: both ignore it until rz_end (the helper inherits the ignore).
    trap '' TSTP
    # shellcheck disable=SC2086
    osascript -l JavaScript "$RZ_JS" set "$id" $new "$dir/status" "$dir/control" > /dev/null 2>&1 < /dev/null &
    RZ_PID=$!
    # Out of the job table (no "Terminated" line), and stopped by auth_end if
    # macopt exits now, Ctrl-C included.
    disown "$RZ_PID" 2>/dev/null
    TASK_PID=$RZ_PID
    # shellcheck disable=SC2086
    note "$(printf "$(t K_rz_s_try)" "$(rz_label $new)")"
    for (( i = 0; i < 100; i++ )); do
        [[ -s "$dir/status" ]] && break
        rz_alive || break
        sleep 0.1
    done
    st=$(cat "$dir/status" 2>/dev/null)
    if [[ "$st" != applied ]]; then
        rz_end 0
        rm -rf "$dir"; RZ_DIR=""
        printf 'setmode.js: %s\n' "${st:-no answer}" > "$TASK_ERR"
        printf '\n'
        finding "$C_RED" "$(rz_err "$st")"
        act_result 1 "$act" ""
        return 0
    fi

    # Lines typed before the question are not an answer to it. Bash 3.2
    # takes whole seconds only, and "read -t 0" drains nothing. Every line
    # already typed goes, for 2 s at most: the helper's own deadline runs.
    i=$(( SECONDS + 2 ))
    while (( SECONDS < i )) && read -r -t 1 _; do :; done
    printf '\n'
    finding "$C_YELLOW" "$(printf "$(t K_rz_keep_q)" "$RZ_WAIT")"
    printf '\n  %s%s%s ' "$C_ACCENT" "$G_PROMPT" "$C_RESET"
    # After a Ctrl-C the answer is no: the old size comes back.
    if (( ${TASK_STOP:-0} == 1 )) || ! read -r -t "$RZ_WAIT" ans; then
        ans=""
        printf '\n'
    fi

    case "$ans" in
        y|Y|yes|YES|"$(t K_confirm_yes)")
            # The size from before macopt, recorded before the change can stay
            # (the first time only), so it can be put back even if macopt
            # stops or the reading below goes wrong: the size offered from a
            # record under the id (rz_prev), else the size in use.
            key=$(rz_key "$id")
            orig=$(saved_get "$key") || orig=""
            if [[ "$kind" == apply && -z "$orig" ]]; then
                orig="${5:-$cur}"
                orig="${orig// /x}"
                if saved_set "$key" "$orig"; then
                    made=1
                else
                    printf '\n'
                    note "$(printf "$(t K_rz_e_nosave)" "$(tilde "$STATE_DIR")")"
                fi
            fi
            printf 'keep\n' > "$dir/control"
            rz_end 100
            st=$(cat "$dir/status" 2>/dev/null)
            rm -rf "$dir"; RZ_DIR=""
            sleep 1
            now=$(rz_now "$id")
            if [[ "$st" == kept && "$now" == "$new" ]]; then
                # Putting the size from before back forgets it, also the
                # record under the ID it was offered from.
                if [[ "$kind" == undo || "$orig" == "${new// /x}" ]]; then
                    saved_del "$key"
                    [[ "$(saved_get "res.$id")" == "${new// /x}" ]] && saved_del "res.$id"
                fi
                # shellcheck disable=SC2086
                act_result 0 "$act" "$(printf "$(t K_rz_kept)" "$(rz_label $new)")"
                return 0
            fi
            # Forget only the record made just now, once the old size is back.
            (( made == 1 )) && [[ "$now" == "$cur" ]] && saved_del "$key"
            printf 'setmode.js: %s\n' "${st:-no answer}" > "$TASK_ERR"
            printf '\n'
            if [[ -n "$now" ]]; then
                # shellcheck disable=SC2086
                finding "$C_RED" "$(printf "$(t K_rz_e_now)" "$(rz_label $now)")"
            else
                finding "$C_RED" "$(t K_rz_e_gone)"
            fi
            act_result 1 "$act" "" ;;
        *)
            printf 'revert\n' > "$dir/control"
            printf '\n'
            # shellcheck disable=SC2086
            note "$(printf "$(t K_rz_s_back)" "$(rz_label $cur)")"
            rz_end 30
            st=$(cat "$dir/status" 2>/dev/null)
            rm -rf "$dir"; RZ_DIR=""
            for (( i = 0; i < 5; i++ )); do
                sleep 1
                now=$(rz_now "$id")
                [[ "$now" == "$cur" ]] && break
            done
            if [[ "$now" == "$cur" ]]; then
                # shellcheck disable=SC2086
                act_cancel "$(printf "$(t K_rz_back)" "$(rz_label $cur)")"
                return 0
            fi
            printf 'setmode.js: %s\n' "${st:-no answer}" > "$TASK_ERR"
            printf '\n'
            if [[ -n "$now" ]]; then
                # shellcheck disable=SC2086
                finding "$C_RED" "$(printf "$(t K_rz_e_back)" "$(rz_label $now)")"
            else
                finding "$C_RED" "$(t K_rz_e_gone)"
            fi
            act_result 1 "$act" "" ;;
    esac
}

# ---------------------------------------------------------------- HiDPI (experimental)
# Point sizes offered, when they keep the panel's shape exactly. The ultrawide
# ones are one-key-hidpi's for 3440×1440.
HD_WIDTHS="3840 3600 3456 3360 3200 3008 2880 2752 2580 2560 2400 2365 2304 2240 2048 1935 1920 1792 1728 1720 1680 1600 1536 1440 1344 1280 1152 1024"

# hd_collect — per vendor/product pair: HD_ID (first display), HD_V/HD_P,
# HD_B (built in), HD_NW/HD_NH (native pixels), HD_DN (name), HD_CNT
# (displays sharing the IDs). HD_BD when BetterDisplay runs; HD_CAP the
# widest HiDPI backing this chip draws on an external display (0: no limit
# known).
hd_collect() {
    local out tag id b v p nw nh i j
    HD_ID=(); HD_V=(); HD_P=(); HD_B=(); HD_NW=(); HD_NH=(); HD_DN=(); HD_CNT=(); HD_RC=0
    rz_collect
    out=$(osascript -l JavaScript "$RZ_JS" list 2>/dev/null) || HD_RC=1
    while IFS='|' read -r tag id b v p nw nh; do
        [[ "$tag" == X && "$id" =~ ^[0-9]{1,10}$ && "$b" =~ ^[01]$ ]] || continue
        [[ "$v" =~ ^[0-9]{1,5}$ && "$p" =~ ^[0-9]{1,5}$ && "$nw" =~ ^[0-9]{1,5}$ && "$nh" =~ ^[0-9]{1,5}$ ]] || continue
        (( v <= 65535 && p <= 65535 )) || continue
        # Two identical monitors share one file.
        j=-1
        for i in ${HD_V[@]+"${!HD_V[@]}"}; do
            [[ "${HD_V[i]}:${HD_P[i]}:${HD_B[i]}" == "$v:$p:$b" ]] && j=$i
        done
        if (( j >= 0 )); then
            HD_CNT[j]=$(( HD_CNT[j] + 1 ))
            continue
        fi
        HD_ID[${#HD_ID[@]}]=$id; HD_V[${#HD_V[@]}]=$v; HD_P[${#HD_P[@]}]=$p; HD_B[${#HD_B[@]}]=$b
        HD_NW[${#HD_NW[@]}]=$nw; HD_NH[${#HD_NH[@]}]=$nh; HD_CNT[${#HD_CNT[@]}]=1
        if rz_find "$id"; then HD_DN[${#HD_DN[@]}]="${RZ_NAME[RZ_I]}"; else HD_DN[${#HD_DN[@]}]="$id"; fi
    done <<< "$out"

    HD_BD=0
    pgrep -x BetterDisplay > /dev/null 2>&1 && HD_BD=1
    # M4 and M5 cap the backing of an external display at 6720 px wide
    # (smcleod.net, 2026/03); later chips are assumed to do the same.
    HD_CHIP=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
    HD_CAP=0
    [[ "$HD_CHIP" =~ ^Apple\ M([4-9]|[1-9][0-9])($|\ ) ]] && HD_CAP=6720
    return 0
}

hd_hex() { printf '%x' "$1"; }
hd_vdir() { printf '%s/DisplayVendorID-%x' "$HD_DIR" "$1"; }
hd_file() { printf '%s/DisplayVendorID-%x/DisplayProductID-%x' "$HD_DIR" "$1" "$2"; }
hd_key() { printf 'hidpi.%x.%x' "$1" "$2"; }

hd_marked() { # hd_marked <file> — it carries macopt's name
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :DisplayProductName' "$1" 2>/dev/null)" == "$HD_NAME" ]]
}

# hd_ours <vendor> <product> — the file is macopt's: recorded when it was
# written, a plain file, and it carries macopt's name
hd_ours() {
    local f rec
    f=$(hd_file "$1" "$2")
    rec=$(saved_get "$(hd_key "$1" "$2")") || return 1
    [[ "$rec" == dir || "$rec" == file ]] || return 1
    [[ -f "$f" && ! -L "$f" ]] || return 1
    hd_marked "$f"
}

# hd_taken <vendor> <product> — another app has put its own file in the place
# of the one macopt recorded. macopt has nothing to undo there any more, so
# the record goes. Not for a link or a file that cannot be read: that one may
# still be macopt's. Nor after a Ctrl-C, which may have ended the read
# (saved_get).
hd_taken() {
    local f k
    f=$(hd_file "$1" "$2"); k=$(hd_key "$1" "$2")
    saved_get "$k" > /dev/null || return 1
    [[ -f "$f" && ! -L "$f" && ! -L "$(hd_vdir "$1")" ]] || return 1
    plutil -lint -s "$f" > /dev/null 2>&1 && ! hd_marked "$f" && (( TASK_STOP == 0 )) && saved_del "$k"
}

hd_state() { # hd_state <index> — builtin | ours | other | sys | none
    local v="${HD_V[$1]}" p="${HD_P[$1]}" f
    f=$(hd_file "$v" "$p")
    if [[ "${HD_B[$1]}" == 1 ]]; then printf builtin
    elif [[ -e "$f" || -L "$f" ]]; then
        if hd_ours "$v" "$p"; then printf ours; else printf other; fi
    elif [[ -e "$HD_SYS_DIR/DisplayVendorID-$(hd_hex "$v")/DisplayProductID-$(hd_hex "$p")" ]]; then printf sys
    else printf none
    fi
}

# hd_presets <index> — HD_S: "w h" point sizes below the panel's own, same
# shape, not HiDPI already; HD_CAPPED when the chip's limit hid some
hd_presets() {
    local nw="${HD_NW[$1]}" nh="${HD_NH[$1]}" w h have
    HD_S=(); HD_CAPPED=0
    (( nw > 0 && nh > 0 )) || return 0
    have=" $(awk -F'|' -v id="${HD_ID[$1]}" '$1 == "M" && $2 == id && $5 > $3 { printf "%sx%s ", $3, $4 }' <<< "$DISP_OUT")"
    for w in $HD_WIDTHS; do
        (( w < nw && w * 2 > nw && (w * nh) % nw == 0 )) || continue
        h=$(( w * nh / nw ))
        [[ "$have" == *" ${w}x${h} "* ]] && continue
        if (( HD_CAP > 0 && w * 2 > HD_CAP )); then
            HD_CAPPED=1
            continue
        fi
        HD_S[${#HD_S[@]}]="$w $h"
    done
}

hd_row() { # hd_row <index> <number or -> <colour> <state text>
    local i="$1" n="${HD_DN[$1]}" d
    # macOS numbers identical displays, "LG FHD (1)": one row stands for all.
    if (( HD_CNT[i] > 1 )); then
        [[ "$n" =~ ^(.*[^ ])\ \([0-9]+\)$ ]] && n="${BASH_REMATCH[1]}"
        n+=" (×${HD_CNT[i]})"
    fi
    d="$(printf "$(t K_hd_ids)" "$(hd_hex "${HD_V[i]}")" "$(hd_hex "${HD_P[i]}")")"
    (( HD_NW[i] > 0 )) && d+=" $G_SEP ${HD_NW[i]}×${HD_NH[i]} px"
    d+=" $G_SEP $4"
    printf '  %s%3s%s  %s\n' "$C_BOLD" "$2" "$C_RESET" "$(trunc_text "$(( W - 7 ))" "$n")"
    printf '       %s%s%s\n' "$3" "$(trunc_text "$(( W - 9 ))" "$d")" "$C_RESET"
}

screen_hidpi() {
    local bad=0 i n st ext
    while :; do
        disp_wait
        hd_collect
        act_open "$(t K_hd_body)"
        if (( HD_BD == 1 )); then
            finding "$C_YELLOW" "$(t K_hd_bd)"
            act_cancel "$(t K_hd_bd_how)"
            return 0
        fi
        if (( HD_RC != 0 )); then
            act_cancel "$(t K_dp_fail)"
            return 0
        fi
        cf_section "$(t K_hd_disps)"
        printf '\n'
        ext=0
        for i in ${HD_V[@]+"${!HD_V[@]}"}; do
            st=$(hd_state "$i")
            case "$st" in
                builtin) hd_row "$i" - "$C_DIM" "$(t K_hd_st_builtin)"; continue ;;
                ours)    hd_row "$i" "$(( i + 1 ))" "$C_GREEN" "$(t K_hd_st_ours)" ;;
                other)   hd_row "$i" "$(( i + 1 ))" "$C_YELLOW" "$(t K_hd_st_other)" ;;
                sys)     hd_row "$i" "$(( i + 1 ))" "$C_YELLOW" "$(t K_hd_st_sys)" ;;
                *)       hd_row "$i" "$(( i + 1 ))" "$C_MUTED" "$(t K_hd_st_none)" ;;
            esac
            ext=1
        done
        printf '\n'
        if (( ext == 0 )); then
            act_cancel "$(t K_hd_none)"
            return 0
        fi
        [[ "$PLAT_ARCH" == intel ]] && (( PLAT_OS >= 1500 )) && note "$(t K_hd_intel)"
        # Unconfirmed there: 11 likely not, 12 unknown, 13 only indirectly
        # (display_scaling.md §2.3).
        [[ "$PLAT_ARCH" == as ]] && (( PLAT_OS < 1400 )) && note "$(t K_hd_as_old)"
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_hd_ask)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#HD_V[@]} )) \
            && [[ "${HD_B[10#$REPLY - 1]}" == 0 ]]; then
            bad=0
            n=$(( 10#$REPLY - 1 ))
            case "$(hd_state "$n")" in
                ours)  hd_remove "$n" ;;
                other)
                    hd_taken "${HD_V[n]}" "${HD_P[n]}"
                    act_open ""; act_cancel "$(printf "$(t K_hd_other)" "$(hd_file "${HD_V[n]}" "${HD_P[n]}")")" ;;
                sys)   act_open ""; act_cancel "$(printf "$(t K_hd_sys)" "$HD_SYS_DIR")" ;;
                none)  hd_add "$n" ;;
            esac
        else
            bad=1
        fi
    done
}

# hd_add <index> — pick sizes, show the file and how to remove it, two
# confirmations, then write it as root
hd_add() {
    local i="$1" bad=0 k w h sizes="" list=() f
    hd_presets "$i"
    while :; do
        act_open ""
        cf_section "${HD_DN[i]}"
        printf '\n'
        mon_row "$(t K_hd_native)" "${HD_NW[i]}×${HD_NH[i]} px"
        printf '\n'
        if (( HD_CAPPED == 1 )); then
            note "$(printf "$(t K_hd_cap)" "$HD_CHIP" "$HD_CAP")"
        fi
        if (( ${#HD_S[@]} == 0 )); then
            act_cancel "$(t K_hd_nopreset)"
            return 0
        fi
        for k in "${!HD_S[@]}"; do
            read -r w h <<< "${HD_S[k]}"
            printf '  %s%3s%s  %s  %s%s%s\n' "$C_BOLD" "$(( k + 1 ))" "$C_RESET" "${w}×${h}" \
                "$C_MUTED" "$(trunc_text "$(( W - 10 - ${#w} - ${#h} ))" "$(printf "$(t K_hd_px)" "$(( w * 2 ))×$(( h * 2 ))")")" "$C_RESET"
        done
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_hd_pick_ask)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        cl_pick "${#HD_S[@]}" "$REPLY" && break
        bad=1
    done

    # Largest first, whatever order they were typed in.
    for k in "${!HD_S[@]}"; do
        [[ " ${CL_PICK[*]} " == *" $k "* ]] || continue
        list[${#list[@]}]="${HD_S[k]}"
        sizes+="${sizes:+, }${HD_S[k]/ /×}"
    done
    f=$(hd_file "${HD_V[i]}" "${HD_P[i]}")

    act_open ""
    finding "$C_YELLOW" "$(t K_hd_exp)"
    cf_section "$(t K_hd_what)"
    printf '\n'
    kv "$(t K_hd_file)" "$f"
    kv "$(t K_hd_sizes)" "$sizes"
    kv "$(t K_hd_name)" "$HD_NAME"
    note "$(printf "$(t K_hd_rename)" "$HD_NAME")"
    (( HD_CNT[i] > 1 )) && note "$(printf "$(t K_hd_both)" "${HD_CNT[i]}")"
    # 0:0 is no identity at all (virtual displays): the file is not one display's.
    (( HD_V[i] == 0 && HD_P[i] == 0 )) && finding "$C_YELLOW" "$(t K_hd_noid)"
    cf_section "$(t K_hd_rm_title)"
    printf '\n'
    finding "$C_BLUE" "$(t K_hd_rm1)"
    finding "$C_BLUE" "$(printf "$(t K_hd_rm2)" "$f")"
    finding "$C_BLUE" "$(printf "$(t K_hd_rm3)" "$f")"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'
    finding "$C_YELLOW" "$(t K_hd_confirm2)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }

    hd_write "$i" "${list[@]}"
}

# hd_data <32-bit number>... — them as big-endian bytes, in base64
hd_data() {
    local fmt="" n
    for n in "$@"; do
        fmt+=$(printf '\\x%02x\\x%02x\\x%02x\\x%02x' \
            $(( n >> 24 & 255 )) $(( n >> 16 & 255 )) $(( n >> 8 & 255 )) $(( n & 255 )))
    done
    # shellcheck disable=SC2059
    printf "$fmt" | base64
}

# hd_plist <vendor> <product> <"w h">... — the override file. Each size gets
# two HiDPI entries, itself and twice itself (bbhardin's guide); an entry is
# width, height, 0x1, 0x200000, the form Apple's own override files use.
hd_plist() {
    local v="$1" p="$2" s w h
    shift 2
    cat <<EOP
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>DisplayProductID</key>
	<integer>$p</integer>
	<key>DisplayProductName</key>
	<string>$HD_NAME</string>
	<key>DisplayVendorID</key>
	<integer>$v</integer>
	<key>scale-resolutions</key>
	<array>
EOP
    for s in "$@"; do
        w="${s% *}"; h="${s#* }"
        printf '\t\t<data>%s</data>\n' "$(hd_data "$w" "$h" 1 2097152)"
        printf '\t\t<data>%s</data>\n' "$(hd_data "$(( w * 2 ))" "$(( h * 2 ))" 1 2097152)"
    done
    printf '\t</array>\n</dict>\n</plist>\n'
}

# hd_dirs <folder> — it and every folder above it up to HD_TOP are root's,
# writable by nobody else, and not links; the missing ones are made by root,
# top down, and checked the same way. They are never removed again.
hd_dirs() {
    local d="$1" i missing=()
    while :; do
        if [[ -e "$d" || -L "$d" ]]; then
            chg_root_dir "$d" || { printf "$(t K_cl_e_dir)\n" "$d"; return 1; }
        else
            missing=("$d" ${missing[@]+"${missing[@]}"})
        fi
        [[ "$d" == "$HD_TOP" || "$d" != /*/* ]] && break
        d="${d%/*}"
    done
    for i in ${missing[@]+"${!missing[@]}"}; do
        sudo -n /usr/bin/install -d -o root -g wheel -m 755 "${missing[i]}" || return 1
        chg_root_dir "${missing[i]}" || { printf "$(t K_cl_e_dir)\n" "${missing[i]}"; return 1; }
    done
    return 0
}

# hd_install <vendor folder> <target> <content> — as root, never over a
# file; root_put keeps it 600 until it reads back equal to <content>
hd_install() {
    hd_dirs "$1" || return 1
    [[ -e "$2" || -L "$2" ]] && { printf '%s\n' "$(t K_hd_e_exists)"; return 1; }
    root_put "$2" "$3"
}

# hd_verify <target> <content> — the installed file is exactly what macopt
# made (not compared with the temp file, which the user could swap);
# otherwise it comes out again
hd_verify() {
    if [[ -f "$1" && ! -L "$1" ]] && plutil -lint -s "$1" > /dev/null && cmp -s "$1" <(printf '%s\n' "$2"); then
        return 0
    fi
    printf '%s\n' "$(t K_hd_e_verify)"
    sudo -n /bin/rm -f "$1"
    return 1
}

hd_write() { # hd_write <index> <"w h">...
    local i="$1" v p f d tmp want rec=file rc
    shift
    v="${HD_V[i]}"; p="${HD_P[i]}"
    f=$(hd_file "$v" "$p"); d=$(hd_vdir "$v")
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    want=$(hd_plist "$v" "$p" "$@")
    tmp=$(mktemp -t macopt) || { act_cancel "$(t K_hd_e_gen)"; return 0; }
    if ! printf '%s\n' "$want" > "$tmp" || ! plutil -lint -s "$tmp" > /dev/null 2>&1; then
        rm -f "$tmp"
        act_cancel "$(t K_hd_e_gen)"
        return 0
    fi
    # Only checked: what is installed comes from $want, not this file.
    rm -f "$tmp"
    [[ -e "$d" || -L "$d" ]] || rec=dir
    # Recorded first, so a half-done write can still be removed from here.
    if ! saved_set "$(hd_key "$v" "$p")" "$rec"; then
        act_cancel "$(printf "$(t K_hd_e_save)" "$(tilde "$STATE_DIR")")"
        return 0
    fi
    task_run "$(t K_hd_s_write)" hd_install "$d" "$f" "$want" \
        && task_run "$(t K_hd_s_check)" hd_verify "$f" "$want"
    rc=$?
    if [[ ! -e "$f" ]]; then
        # Nothing stayed: forget it, and take out a folder macopt just made.
        saved_del "$(hd_key "$v" "$p")"
        [[ "$rec" == dir && -d "$d" ]] && sudo -n /bin/rmdir "$d" 2>/dev/null
    fi
    act_result "$rc" K_act_apply "$(t K_hd_ok)"
}

# hd_rm <vendor> <product> — the file, then its folder when macopt made it
# and it is empty (rmdir refuses otherwise)
hd_rm() {
    local f d rec other
    f=$(hd_file "$1" "$2"); d=$(hd_vdir "$1")
    rec=$(saved_get "$(hd_key "$1" "$2")")
    if [[ -L "$d" ]] || ! hd_ours "$1" "$2"; then
        printf "$(t K_hd_rm_not)\n" "$f"
        return 1
    fi
    sudo -n /bin/rm -f "$f" || return 1
    [[ -e "$f" ]] && return 1
    if [[ "$rec" == dir ]]; then
        sudo -n /bin/rmdir "$d" 2>/dev/null
        # Still there with another display's file in it: removing that one
        # takes the folder (not a record whose file is gone already).
        if [[ -d "$d" ]]; then
            while read -r other; do
                [[ -e "$d/DisplayProductID-${other##*.}" ]] || continue
                saved_set "$other" dir
                break
            done < <(saved_others "$(hd_key "$1" "$2")" \
                | awk -F '\t' -v p="hidpi.$(hd_hex "$1")." 'index($1, p) == 1 { print $1 }')
        fi
    fi
    return 0
}

hd_remove() { # hd_remove <index>
    local i="$1" f rc
    f=$(hd_file "${HD_V[i]}" "${HD_P[i]}")
    act_open ""
    cf_section "${HD_DN[i]}"
    printf '\n'
    kv "$(t K_hd_file)" "$f"
    printf '\n'
    note "$(t K_hd_rm_what)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_hd_s_rm)" hd_rm "${HD_V[i]}" "${HD_P[i]}"
    rc=$?
    [[ -e "$f" ]] || saved_del "$(hd_key "${HD_V[i]}" "${HD_P[i]}")"
    act_result "$rc" K_act_undo "$(t K_hd_rm_ok)"
}
