# shellcheck shell=bash
# quickopt.sh — Quick optimize (key O): look at the Mac, then a plan of only
# the steps it needs, with what each would change or free. Every step starts
# picked (unlike Cleanup, where nothing is); a number leaves one out, y runs
# them. Each step is its own screen's function, with its read-back, its undo
# and the refusals it makes at run time (an app opened since the scan, Xcode
# running); the one y answers the confirmation each would ask for (ACT_AUTO).
# Author decision 30/11 in docs/research/feature-review.md (Tối ưu nhanh).

# The plan: QO_ID (step), QO_ON (1 picked), QO_SUDO (1 needs admin rights),
# QO_SUB (what it does, one line per row of text). QO_CHOSEN: settings left
# out because the user set them through macopt.
qo_add() { # qo_add <step> <needs admin 0|1> <lines>
    local i=${#QO_ID[@]}
    QO_ID[i]="$1"; QO_ON[i]=1; QO_SUDO[i]="$2"; QO_SUB[i]="$3"
}

qo_name() {
    case "$1" in
        spl)   t K_qo_s_spl ;;
        tcp)   t K_qo_s_tcp ;;
        sms)   t K_qo_s_sms ;;
        cache) t K_qo_s_cache ;;
        logs)  t K_qo_s_logs ;;
        fw)    t K_qo_s_fw ;;
        dev)   t K_qo_s_dev ;;
        inst)  t K_qo_s_inst ;;
        ui)    t K_qo_s_ui ;;
    esac
}

qo_where() { # qo_where <item key> — "Group › Item"
    local g
    g=$(ra_group "$1") || return 0
    printf '%s %s %s' "$(t "${MENU_GROUPS[g]}")" "$G_CHEV" "$(t "$1")"
}

# qo_name_size <name> <size> — one row of a list, the name cut to fit
qo_name_size() { printf '%s %s %s' "$(trunc_text "$(( W - 22 ))" "$1")" "$G_SEP" "$2"; }

# ---------------------------------------------------------------- scan
# qo_chosen <item key> <saved key> [since] — the user set this through
# macopt: an Apply or Undo on its screen worked (other actions, such as
# another disk's Spotlight, do not count), after <since> (epoch) when given,
# and Quick optimize keeps no value of its own for it
qo_chosen() {
    saved_get "$2" > /dev/null && return 1
    [[ -f "$STATE_HISTORY" ]] || return 1
    awk -F '\t' -v k="$1" -v s="${3:-0}" '$2 == k && $4 == 0 && $1 >= s \
        && ($3 == "K_act_apply" || $3 == "K_act_undo") { f = 1 } END { exit !f }' "$STATE_HISTORY"
}

# 1-3. Settings whose change only hurts, each back to macOS's default:
# Spotlight indexing on the startup disk, TCP delayed_ack 3, hard drive
# protection on.
qo_scan_tweak() {
    QO_ACK=""; QO_CONF=0
    if command -v mdutil > /dev/null 2>&1; then
        spl_read
        if [[ "$SPL_ROOT" == off || "$SPL_DST" == off ]]; then
            if qo_chosen K_it_spot spl.root; then
                QO_CHOSEN[${#QO_CHOSEN[@]}]=K_it_spot
            else
                qo_add spl 1 "$(t K_qo_t_spl)"
            fi
        fi
    fi
    tcp_read
    tcp_kept || true
    if [[ "${TCP_VAL[0]}" =~ ^[0-2]$ ]]; then
        # delayed_ack resets at every restart: only this boot's choices count.
        if tcp_conf_ack; then
            QO_CONF=1
        elif qo_chosen K_it_tcp tcp.delayed_ack "$(tcp_boot)"; then
            QO_CHOSEN[${#QO_CHOSEN[@]}]=K_it_tcp
        else
            QO_ACK="${TCP_VAL[0]}"
            qo_add tcp 1 "$(printf "$(t K_qo_t_tcp)" "$QO_ACK")"
        fi
    fi
    # Never a choice made in macopt, which can only turn it on. Off for one
    # power source only: left out, because undo keeps a single value.
    item_req sms && pm_are sms 0 && qo_add sms 1 "$(t K_qo_t_sms)"
    return 0
}

# 4. App caches: the entries Cleanup › App caches offers (not macOS's, app
# not running) from 1 MB up, named after an app that is installed. Entries
# of command-line tools, and names no installed app has, stay on that
# screen: nothing here can tell whether they are in use.
qo_scan_cache() {
    local i cand=() ids=() have kb=0 rest=0 restkb=0 lines=""
    cc_scan
    for i in ${CC_ORD[@]+"${CC_ORD[@]}"}; do
        [[ -z "${CC_S[i]}" && -n "${CC_ID[i]}" && "${CC_K[i]}" =~ ^[0-9]+$ ]] || continue
        (( CC_K[i] >= 1024 )) || continue
        cand[${#cand[@]}]=$i
        ids[${#ids[@]}]="${CC_ID[i]}"
    done
    CC_SEL=()
    (( ${#cand[@]} > 0 )) || return 0
    have=$'\n'"$(cl_apps_exist "${ids[@]}")"$'\n'
    for i in "${cand[@]}"; do
        [[ "$have" == *$'\n'"${CC_ID[i]}"$'\n'* ]] || continue
        CC_SEL[${#CC_SEL[@]}]=$i
        kb=$(( kb + CC_K[i] ))
        if (( ${#CC_SEL[@]} <= 5 )); then
            lines+=$'\n'"$(qo_name_size "$(cc_disp "${CC_N[i]}")" "$(cl_size "${CC_K[i]}")")"
        else
            rest=$(( rest + 1 )); restkb=$(( restkb + CC_K[i] ))
        fi
    done
    (( ${#CC_SEL[@]} > 0 )) || return 0
    (( rest > 0 )) && lines+=$'\n'"$(printf "$(t K_qo_more)" "$rest" "$(cl_size "$restkb")")"
    qo_add cache 0 "$(printf "$(t K_qo_total)" "$(cl_size "$kb")" "${#CC_SEL[@]}")$lines"
}

# 5. Logs older than 7 days. The system part is measured without admin
# rights, so it holds only what the user may read ("at least"), and is in
# the plan only when that finds old files; deleting it asks for the
# password, and Cleanup › Old logs measures it all.
qo_scan_logs() {
    local a out n b lines="" sudo=0
    lg_scan
    QO_LG=()
    for a in 0 1 2; do
        if (( a == 2 )) && [[ -z "${LG_N[2]}" ]]; then
            out=$(lg_sys_find peek 2>/dev/null | lg_sum)
            n="${out% *}"; b="${out#* }"
            (( n > 0 )) || continue
            lines+=$'\n'"$(lg_name 2) $G_SEP $(printf "$(t K_qo_atleast)" "$(printf "$(t K_lg_n)" "$n" "$(fmt_bytes "$b" 1000)")")"
        else
            (( LG_N[a] > 0 )) || continue
            lines+=$'\n'"$(lg_name "$a") $G_SEP $(lg_count "$a")"
        fi
        QO_LG[${#QO_LG[@]}]=$a
        (( a == 2 )) && sudo=1
    done
    (( ${#QO_LG[@]} > 0 )) && qo_add logs "$sudo" "${lines#$'\n'}"
    return 0
}

# 6. The firewall, when it is off: the Basic preset of Security › Firewall,
# shown as the switches it changes.
qo_onoff() { case "$1" in on) t K_st_on ;; off) t K_st_off ;; *) t K_st_unknown ;; esac; }

qo_scan_fw() {
    local k v lines="" cur
    fw_read || return 0
    [[ "$FW_global" == off ]] || return 0
    # shellcheck disable=SC2046
    set -- $(fw_preset basic)
    while (( $# >= 2 )); do
        k="$1"; v="$2"; shift 2
        cur=$(fw_val "$k")
        [[ "$cur" == "$v" ]] && continue
        lines+=$'\n'"$(fw_name "$k"): $(qo_onoff "$cur") → $(qo_onoff "$v")"
    done
    qo_add fw 1 "${lines#$'\n'}"
}

# 7. Developer caches: npm's cache and Xcode DerivedData (both emptied, so
# their size is what goes), Homebrew when its own dry run lists something,
# unavailable simulators when simctl lists one. pnpm, Go, uv, bun, Hugging
# Face and Docker stay on Cleanup › Developer caches and are not even asked
# here (dc_read qo). brew's dry run and simctl's list
# may each take minutes (a big Cellar, a cold CoreSimulator: a CI runner
# once kept this screen on "Looking at this Mac..." for over 3 minutes):
# QO_DEV_LIMIT seconds each, then the row is left to Developer caches, and
# the plan says so (QO_SLOW).
QO_DEV_LIMIT=30
qo_brew_free() { # "about <size>" from brew's dry run; 1 when it would remove nothing
    local out sz
    out=$(dc_in_limit "$QO_DEV_LIMIT" env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_AUTOREMOVE=1 \
        brew cleanup --prune=30 --dry-run 2>/dev/null) || return $?
    printf '%s\n' "$out" | grep -Eq '^Would (remove|prune)' || return 1
    sz=$(printf '%s\n' "$out" | sed -n 's/.*would free approximately \([0-9.]*[KMGT]*B\) of disk space.*/\1/p' | tail -n 1)
    [[ -n "$sz" ]] && printf "$(t K_qo_about)" "$sz"
    return 0
}

qo_sim_n() {
    local out
    out=$(dc_in_limit "$QO_DEV_LIMIT" xcrun simctl list devices unavailable 2>/dev/null) || return $?
    printf '%s\n' "$out" | grep -c '(unavailable'
}

qo_scan_dev() {
    local i id s rc lines=""
    dc_read qo
    DC_SEL=()
    for (( i = 0; i < ${#DC_IDS[@]}; i++ )); do
        id=${DC_IDS[i]}
        [[ -z "${DC_WHY[i]}" ]] || continue
        case "$id" in
            npm|dd)
                [[ "${DC_K[i]}" =~ ^[0-9]+$ ]] && (( DC_K[i] >= 1024 )) || continue
                s=$(cl_size "${DC_K[i]}") ;;
            brew|sim)
                if [[ "$id" == brew ]]; then s=$(qo_brew_free); else s=$(qo_sim_n); fi
                rc=$?
                (( rc == 124 )) && QO_SLOW+="${QO_SLOW:+$(t K_tw_list_sep)}$(dc_name "$id")"
                if [[ "$id" == brew ]]; then
                    (( rc == 0 )) || continue
                else
                    [[ "$s" =~ ^[0-9]+$ ]] && (( s > 0 )) || continue
                fi ;;
            *)  continue ;;
        esac
        DC_SEL[${#DC_SEL[@]}]=$i
        lines+=$'\n'"$(dc_name "$id")${s:+ $G_SEP $s}"
    done
    (( ${#DC_SEL[@]} > 0 )) && qo_add dev 0 "${lines#$'\n'}"
    return 0
}

# 8. Installers older than 30 days, as Cleanup › Trash, large and old files
# lists them (attached images and open installers are left out there).
# qo_inst_ok <path> — an installer by name and kind, older than 30 days. A
# disk image or package must also carry the mark of a download: one made on
# this Mac may be the only copy of what is in it.
qo_inst_ok() {
    local lc app=0 mark re='^([0123456789abcdefABCDEF]{1,8});([0123456789abcdefABCDEF]{1,8})(;|$)'
    lc=$(printf '%s' "${1##*/}" | tr '[:upper:]' '[:lower:]')
    [[ ! -L "$1" ]] || return 1
    case "$lc" in
        *.dmg|*.iso|*.xip)  [[ -f "$1" ]] || return 1 ;;
        *.pkg|*.mpkg)       [[ -f "$1" || -d "$1" ]] || return 1 ;;
        "install macos"*.app) [[ -d "$1" ]] || return 1; app=1 ;;
        *) return 1 ;;
    esac
    (( $(cf_days "$(stat -f %m "$1" 2>/dev/null)") > 30 )) || return 1
    # The date can be older than the copy on this Mac: Apple's for an
    # installer app, the one in the archive for an unpacked download. So also
    # the day the app's folder last changed here, or the day of the download:
    # "0083;<seconds, hex>;<browser>;…". The first field is hex too: without
    # its bit 1 (0082, 0086) a sandboxed app wrote the file, no download.
    if (( app == 1 )); then
        (( $(cf_days "$(stat -f %c "$1" 2>/dev/null)") > 30 ))
        return
    fi
    mark=$(xattr -p com.apple.quarantine "$1" 2>/dev/null) || return 1
    [[ "$mark" =~ $re ]] && (( 16#${BASH_REMATCH[1]} & 1 )) \
        && (( $(cf_days "$(( 16#${BASH_REMATCH[2]} ))") > 30 ))
}

# qo_inst_recheck — right before the Trash: each picked file is still that,
# then the installer screen's own check (attached since, opened since)
qo_inst_recheck() {
    local k
    CF_NOW=$(date +%s)
    for k in "${CL_PICK[@]}"; do
        if ! qo_inst_ok "${CF_P[k]}"; then
            act_cancel "$(printf "$(t K_qo_inst_changed)" "$(cf_show "${CF_P[k]}")")"
            return 1
        fi
    done
    jk_inst_recheck
}

qo_scan_inst() { # names every file it would move: the user picks none of them
    local k n=0 lines=""
    jk_inst_scan
    QO_IN=()
    for (( k = 0; k < ${#CF_P[@]}; k++ )); do
        qo_inst_ok "${CF_P[k]}" || continue
        QO_IN[n]=$k
        n=$(( n + 1 ))
        lines+=$'\n'"$(cf_tail "$(( W - 22 ))" "$(cf_show "${CF_P[k]}")") $G_SEP $(cl_size "${CF_KB[k]}")"
    done
    (( n > 0 )) || return 0
    cf_sum "${QO_IN[@]}"
    qo_add inst 0 "$(printf "$(t K_qo_total_f)" "$CF_SUM" "$n")$lines"
}

# 9. The Interface recommended set (TW_REC), only the switches that still
# need it, run per screen so each keeps its own history and undo.
qo_tw_item() {
    case "$1" in
        anim)  printf K_it_anim ;;
        dock)  printf K_it_dock ;;
        glass) printf K_it_glass ;;
        *)     printf K_it_finder ;;
    esac
}

qo_scan_ui() {
    local id it j names=""
    QO_TWI=(); QO_TWL=()
    for id in ${TW_REC[@]+"${TW_REC[@]}"}; do
        tw_needed "$id" || continue
        it=$(qo_tw_item "$TW_PART")
        for (( j = 0; j < ${#QO_TWI[@]}; j++ )); do
            [[ "${QO_TWI[j]}" == "$it" ]] && break
        done
        if (( j == ${#QO_TWI[@]} )); then
            QO_TWI[j]="$it"; QO_TWL[j]="$id"
        else
            QO_TWL[j]+=" $id"
        fi
        names+="${names:+$(t K_tw_list_sep)}$(t "$TW_LABEL")"
    done
    [[ -n "$names" ]] && qo_add ui 0 "$names"
    return 0
}

qo_scan() {
    QO_ID=(); QO_ON=(); QO_SUDO=(); QO_SUB=(); QO_CHOSEN=(); QO_SLOW=""
    qo_scan_tweak
    qo_scan_cache
    qo_scan_logs
    qo_scan_fw
    qo_scan_dev
    qo_scan_inst
    qo_scan_ui
}

# ---------------------------------------------------------------- run
# qo_do <item key> <command...> — one screen's action, with that screen's
# breadcrumb and history row. What failed, what the action left alone and
# what it left partly alone are listed at the end; the plan goes on.
qo_do() {
    local w
    CUR_ITEM="$1"
    # An item missing from the menu cannot run: left alone, said at the end.
    if ! CUR_G=$(ra_group "$1"); then
        QO_LEFT[${#QO_LEFT[@]}]="$(t "$1") $G_SEP $(t K_qo_nomenu)"
        return 0
    fi
    shift
    ACT_RC=""; ACT_LEFT=0
    # Ctrl-C: no next action, also between two of one step.
    (( TASK_STOP == 1 )) || "$@"
    if (( TASK_STOP == 1 )) && [[ "$ACT_RC" == cancel || -z "$ACT_RC" ]]; then
        qo_skip "$CUR_ITEM"
        return 0
    fi
    QO_DID=1
    w=$(qo_where "$CUR_ITEM")
    case "$ACT_RC" in
        0)         (( ACT_LEFT == 0 )) || QO_PART[${#QO_PART[@]}]="$w" ;;
        cancel|"") QO_LEFT[${#QO_LEFT[@]}]="$w" ;;
        *)         QO_FAIL[${#QO_FAIL[@]}]="$w" ;;
    esac
    return 0
}

# qo_still <key>... — 0 when every setting kept under these keys still reads
# as kept (tcp.boot goes with tcp.delayed_ack); 1 when one changed or cannot
# be read
qo_still() {
    local k v
    for k in "$@"; do
        saved_get "$k" > /dev/null || continue
        v="$SAVED_VAL"
        case "$k" in
            spl.root)        spl_read; [[ "$SPL_ROOT" == "$v" ]] ;;
            spl.data)        spl_read; [[ "$SPL_DST" == "$v" ]] ;;
            tcp.delayed_ack) [[ "$(sysctl -n net.inet.tcp.delayed_ack 2>/dev/null)" == "$v" ]] ;;
            tcp.boot)        true ;;
            sms.value)       pm_are sms "$v" ;;
            *)               false ;;
        esac || return 1
    done
    return 0
}

# qo_keep <command> <key> <value>... — keep what a setting was before Quick
# optimize changes it (first change only), so Put everything back can return
# it through the screen's undo, then run the screen's own write. A record
# made here goes again when the write did not run at all, or failed and left
# the setting as it was.
qo_keep() {
    local cmd="$1" made=() k
    shift
    # A Ctrl-C between the record and the write must not leave the record.
    act_trap_start
    while (( $# >= 2 )); do
        if ! saved_get "$1" > /dev/null; then
            if ! saved_set "$1" "$2"; then
                for k in ${made[@]+"${made[@]}"}; do saved_del "$k" || true; done
                act_open ""
                act_cancel "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
                return 0
            fi
            made[${#made[@]}]="$1"
        fi
        shift 2
    done
    $cmd
    if [[ "$ACT_RC" == cancel ]] || { [[ "$ACT_RC" != 0 ]] && qo_still ${made[@]+"${made[@]}"}; }; then
        for k in ${made[@]+"${made[@]}"}; do saved_del "$k" || true; done
    fi
    return 0
}

# qo_fw — the Basic preset, only while the firewall is still off
qo_fw() {
    fw_read
    if [[ "$FW_global" != off ]]; then
        act_open ""
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    fw_preset_run basic
}

# The settings kept for undo are read again right before the change, so a
# value changed since the scan is the one put back. A value that cannot be
# read then is never changed: Put everything back could not return it.
qo_skip() { # qo_skip <item key> [reason key] — a step left alone before it ran
    local why="${2:-}"
    # Ctrl-C also ends the command that was reading the value.
    (( TASK_STOP == 1 )) && why=K_task_not_started
    QO_LEFT[${#QO_LEFT[@]}]="$(qo_where "$1")${why:+ $G_SEP $(t "$why")}"
}

qo_run() { # qo_run <step>
    local i j boot v
    case "$1" in
        spl)
            # spl_set writes both volumes, so both must be known.
            spl_read
            if [[ "$SPL_ROOT$SPL_DST" == *unknown* ]]; then
                qo_skip K_it_spot K_qo_unread
            else
                qo_do K_it_spot qo_keep "spl_set on" spl.root "$SPL_ROOT" ${SPL_DST:+spl.data "$SPL_DST"}
            fi ;;
        tcp)
            tcp_read
            v=${TCP_VAL[0]:-}
            # The boot it belongs to: a restart puts macOS's value back. A
            # value kept without it would be dropped, not put back.
            boot=$(tcp_bootid)
            [[ -n "$boot" ]] || v=""
            case "$v" in
                0|1|2) qo_do K_it_tcp qo_keep "tcp_ack_set 3" tcp.delayed_ack "$v" tcp.boot "$boot" ;;
                3)     qo_skip K_it_tcp K_ds_already ;;
                *)     qo_skip K_it_tcp K_qo_unread ;;
            esac ;;
        sms)
            # sms_on sets 1; what is kept for undo is the 0 it replaces.
            if pm_are sms 0; then
                qo_do K_it_sms qo_keep sms_on sms.value 0
            elif pm_are sms 1; then
                qo_skip K_it_sms K_ds_already
            elif [[ -n "$(pm_val "${PM_SECS%% *}" sms)" ]]; then
                qo_skip K_it_sms # off for one power source only by now
            else
                qo_skip K_it_sms K_qo_unread
            fi ;;
        cache)
            CL_PICK=()
            for (( i = 0; i < ${#CC_SEL[@]}; i++ )); do CL_PICK[i]=$i; done
            qo_do K_it_cache cc_delete ;;
        logs)
            CL_PICK=("${QO_LG[@]}")
            # The system part is measured again with admin rights by lg_clean.
            LG_N[2]=""; LG_B[2]=""
            qo_do K_it_logs lg_clean ;;
        fw)
            qo_do K_it_fw qo_fw ;;
        dev)
            CL_PICK=()
            for (( i = 0; i < ${#DC_SEL[@]}; i++ )); do CL_PICK[i]=$i; done
            qo_do K_it_devcache dc_clean ;;
        inst)
            CL_PICK=("${QO_IN[@]}")
            qo_do K_it_junk cf_trash_run qo_inst_recheck ;;
        ui)
            for (( j = 0; j < ${#QO_TWI[@]}; j++ )); do
                # shellcheck disable=SC2086
                qo_do "${QO_TWI[j]}" tw_run set ${QO_TWL[j]}
            done ;;
    esac
    return 0
}

# ---------------------------------------------------------------- screen
# qo_row <index> — the mark (✓ runs, ✗ left out) before the label, without
# colour, so it shows on any terminal and at any width
qo_row() {
    local i="$1" n=$(( $1 + 1 )) label line
    label="$(trunc_text "$(( W - 11 ))" "$(qo_name "${QO_ID[i]}")")"
    if (( QO_ON[i] == 1 )); then
        printf '  %s  %s %s%s%s\n' "$(kbd "$n")" "$G_OK" "$C_BOLD" "$label" "$C_RESET"
    else
        printf '  %s %s %s  %s %s%s%s\n' "$C_DIM" "$n" "$C_RESET" "$G_FAIL" "$C_DIM" "$label" "$C_RESET"
    fi
    while IFS= read -r line; do
        [[ -n "$line" ]] && cc_sub "$line"
    done <<< "${QO_SUB[i]}"
}

qo_chosen_note() {
    local k list=""
    (( QO_CONF == 1 )) && { printf '\n'; note "$(t K_qo_tcp_conf)"; }
    [[ -z "${QO_SLOW:-}" ]] || { printf '\n'; note "$(printf "$(t K_qo_slow)" "$QO_SLOW" "$QO_DEV_LIMIT" "$(qo_where K_it_devcache)")"; }
    (( ${#QO_CHOSEN[@]} > 0 )) || return 0
    for k in "${QO_CHOSEN[@]}"; do list+="${list:+$(t K_tw_list_sep)}$(qo_where "$k")"; done
    printf '\n'
    note "$(printf "$(t K_qo_chosen)" "$list")"
}

# qo_gone — what the picked steps delete for good, as a list; nothing when
# none of them does (an installer goes to the Trash)
qo_gone() {
    local i j k keys="" out=""
    for (( i = 0; i < ${#QO_ID[@]}; i++ )); do
        (( QO_ON[i] == 1 )) || continue
        case "${QO_ID[i]}" in
            cache|logs) keys+=" K_qo_d_${QO_ID[i]}" ;;
            dev)
                for j in "${DC_SEL[@]}"; do
                    case "${DC_IDS[j]}" in
                        brew|sim) keys+=" K_qo_d_${DC_IDS[j]}" ;;
                        *) [[ "$keys" == *K_qo_d_dev* ]] || keys+=" K_qo_d_dev"
                           # Not a cache: Xcode cannot make them again.
                           [[ "${DC_IDS[j]}" != dd ]] || keys+=" K_qo_d_dd" ;;
                    esac
                done ;;
        esac
    done
    for k in $keys; do out+="${out:+$(t K_tw_list_sep)}$(t "$k")"; done
    printf '%s' "$out"
}

qo_box_list() { # qo_box_list <text> <row>... — a heading and its rows in the box
    local s line
    ra_box_text "$1"
    shift
    for s in "$@"; do
        wrap_text "$(( W - 10 ))" "$s"
        for line in "${WRAPPED[@]}"; do box_row "  $line"; done
    done
}

qo_summary() {
    printf '\n'
    # Not Done when Ctrl-C left steps out, as in Put everything back.
    if (( ${#QO_FAIL[@]} == 0 )) && [[ "${QO_LEFT[*]-}" != *"$(t K_task_not_started)"* ]]; then
        box_top "${C_GREEN}${G_OK}${C_RESET} ${C_BOLD}$(t K_done)${C_RESET}"
        (( ${#QO_LEFT[@]} + ${#QO_PART[@]} == 0 )) && ra_box_text "$(t K_qo_ok)"
    else
        box_top "${C_RED}${G_FAIL}${C_RESET} ${C_BOLD}$(t K_failed)${C_RESET}"
        (( ${#QO_FAIL[@]} > 0 )) && qo_box_list "$(printf "$(t K_qo_fail)" "$QO_NFAIL" "$QO_RAN")" "${QO_FAIL[@]}"
    fi
    (( ${#QO_PART[@]} > 0 )) && qo_box_list "$(t K_qo_part)" "${QO_PART[@]}"
    (( ${#QO_LEFT[@]} > 0 )) && qo_box_list "$(t K_qo_left)" "${QO_LEFT[@]}"
    box_bottom
    printf '\n'
    note "$(t K_qo_undo)"
}

screen_quick_opt() {
    local i k n on need gone bad=0 save_g="${CUR_G:-0}" save_it="${CUR_ITEM:-}"
    screen_clear
    ui_header
    section "$(t K_menu_quick)"
    printf '\n  %s%s%s\n' "$C_MUTED" "$(t K_qo_wait)" "$C_RESET"
    qo_scan
    n=${#QO_ID[@]}

    while :; do
        screen_clear
        ui_header
        section "$(t K_menu_quick)"
        printf '\n'
        if (( n == 0 )); then
            note "$(t K_qo_none)"
            qo_chosen_note
            pause "$(t K_press_enter)"
            return 0
        fi
        note "$(t K_qo_body)"
        printf '\n'
        on=0; need=0
        for (( i = 0; i < n; i++ )); do
            qo_row "$i"
            (( QO_ON[i] == 1 )) || continue
            on=$(( on + 1 ))
            (( QO_SUDO[i] == 1 )) && need=1
        done
        qo_chosen_note
        printf '\n'
        (( need == 1 )) && note "$(t K_qo_admin)"
        gone=$(qo_gone)
        [[ -z "$gone" ]] || finding "$C_YELLOW" "$(printf "$(t K_qo_gone)" "$gone")"
        case "$bad" in
            1) note "$(t K_jk_bad)" ;;
            2) note "$(t K_qo_nopick)" ;;
        esac
        bad=0
        note "$(printf "$(t K_qo_how)" "$G_OK" "$G_FAIL")"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            y|Y|yes|YES|"$(t K_confirm_yes)")
                (( on > 0 )) && break
                bad=2 ;;
            a|A|all|ALL)
                for (( i = 0; i < n; i++ )); do QO_ON[i]=1; done ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *)
                if cl_pick "$n" "$REPLY"; then
                    for k in "${CL_PICK[@]}"; do QO_ON[k]=$(( 1 - QO_ON[k] )); done
                else
                    bad=1
                fi ;;
        esac
    done

    if (( need == 1 )); then
        printf '\n'
        auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    fi
    # QO_RAN and QO_NFAIL count plan steps that ran an action (QO_DID); the
    # lists name each action.
    QO_FAIL=(); QO_LEFT=(); QO_PART=(); QO_RAN=0; QO_NFAIL=0
    ACT_BATCH=1; ACT_AUTO=1
    for (( i = 0; i < n; i++ )); do
        (( QO_ON[i] == 1 )) || continue
        k=${#QO_FAIL[@]}; QO_DID=0
        qo_run "${QO_ID[i]}"
        (( QO_DID == 1 )) && QO_RAN=$(( QO_RAN + 1 ))
        (( ${#QO_FAIL[@]} > k )) && QO_NFAIL=$(( QO_NFAIL + 1 ))
        # Ctrl-C: no next step; the summary names them, then macopt quits
        # (pause).
        if (( TASK_STOP == 1 )); then
            for (( i = i + 1; i < n; i++ )); do
                (( QO_ON[i] == 1 )) && QO_LEFT[${#QO_LEFT[@]}]="$(qo_name "${QO_ID[i]}") $G_SEP $(t K_task_not_started)"
            done
            break
        fi
    done
    ACT_AUTO=0; ACT_BATCH=0
    CUR_G="$save_g"; CUR_ITEM="$save_it"
    qo_summary
    pause "$(t K_press_enter)"
}
