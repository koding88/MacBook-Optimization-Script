# shellcheck shell=bash
# tcc.sh — Security group: make one app ask again for a privacy permission,
# with tccutil reset <service> <bundle id>. One app at a time, never every
# app. No sudo: these are the current user's choices. Cannot be undone, the
# database is protected by SIP.

# Overridable, so tests can point them at fake folders.
TC_APPS_DIR=/Applications
TC_SYS_DIR=/System/Applications

# <tccutil service>|<label key>|<Privacy pane anchor>. tccutil adds the
# kTCCService prefix; the names are the ones tccd knows (13.2).
TC_SVCS=(
    "ScreenCapture|K_tc_s_screen|Privacy_ScreenCapture"
    "Accessibility|K_tc_s_acc|Privacy_Accessibility"
    "Microphone|K_tc_s_mic|Privacy_Microphone"
    "Camera|K_tc_s_cam|Privacy_Camera"
    "ListenEvent|K_tc_s_input|Privacy_ListenEvent"
    "SystemPolicyAllFiles|K_tc_s_fda|Privacy_AllFiles"
    "AppleEvents|K_tc_s_auto|Privacy_Automation"
    "All|K_tc_s_all|Privacy"
)

# tc_apps_read — TC_P/TC_N/TC_ID: apps in the app folders, three folders deep
# (some makers have a folder of their own; an app inside an app is not
# opened), Apple's included (Terminal is a common case), that have a readable
# bundle ID, one per ID, by name. TC_SKIP: how many had no readable ID.
tc_apps_read() {
    local a n id lid seen=" " i P=() N=() I=()
    TC_P=(); TC_N=(); TC_ID=(); TC_SKIP=0
    while IFS= read -r -d '' a; do
        [[ "$a" == *$'\n'* || -L "$a" ]] && continue
        n="${a##*/}"; n="${n%.app}"
        id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$a/Contents/Info.plist" 2>/dev/null)
        if ! un_id_ok "$id" || ! un_name_ok "$n"; then
            TC_SKIP=$(( TC_SKIP + 1 ))
            continue
        fi
        lid=$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]')
        [[ "$seen" == *" $lid "* ]] && continue
        seen+="$lid "
        P[${#P[@]}]="$a"; N[${#N[@]}]="$n"; I[${#I[@]}]="$id"
    done < <(find -P "$TC_APPS_DIR" "$HOME/Applications" "$TC_SYS_DIR" \
        -mindepth 1 -maxdepth 3 -type d -name '*.app' -prune -print0 2>/dev/null)
    (( ${#P[@]} > 0 )) || return 0
    while IFS=$'\t' read -r _ i; do
        TC_P[${#TC_P[@]}]="${P[i]}"; TC_N[${#TC_N[@]}]="${N[i]}"; TC_ID[${#TC_ID[@]}]="${I[i]}"
    done < <(for i in "${!P[@]}"; do printf '%s\t%s\n' "${N[i]}" "$i"; done | sort -f -t $'\t' -k1,1)
}

screen_tcc() {
    local bad=0 i n
    cf_wait
    tc_apps_read
    while :; do
        act_open "$(t K_tc_body)"
        (( PLAT_OS >= 2700 )) && finding "$C_YELLOW" "$(t K_tc_27)"
        if (( ${#TC_P[@]} == 0 )); then
            act_cancel "$(t K_tc_none)"
            return 0
        fi
        cf_section "$(printf "$(t K_un_title)" "${#TC_P[@]}")"
        printf '\n'
        for i in "${!TC_P[@]}"; do
            n=$(trunc_text "$(( W - 7 ))" "${TC_N[i]}")
            printf '  %s%3s%s  %s' "$C_BOLD" "$(( i + 1 ))" "$C_RESET" "$n"
            if (( W - 9 - $(disp_width "$n") > 6 )); then
                printf '  %s%s%s' "$C_MUTED" "$(trunc_text "$(( W - 9 - $(disp_width "$n") ))" "${TC_ID[i]}")" "$C_RESET"
            fi
            printf '\n'
        done
        (( TC_SKIP > 0 )) && { printf '\n'; note "$(printf "$(t K_un_skip)" "$TC_SKIP")"; }
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_un_ask)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{1,4}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#TC_P[@]} )); then
            bad=0
            tc_app "$(( 10#$REPLY - 1 ))"
        else
            bad=1
        fi
    done
}

tc_app() { # tc_app <index> — which permission to reset for that app
    local i="$1" bad=0 k lk
    while :; do
        act_open ""
        cf_section "$(printf "$(t K_tc_svc)" "${TC_N[i]}")"
        printf '\n'
        for k in "${!TC_SVCS[@]}"; do
            lk="${TC_SVCS[k]#*|}"
            ui_item "$(( k + 1 ))" "$(t "${lk%%|*}")"
        done
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_tc_svc_ask)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]$ ]] && (( REPLY >= 1 && REPLY <= ${#TC_SVCS[@]} )); then
            tc_reset "$i" "$(( REPLY - 1 ))"
            return 0
        fi
        bad=1
    done
}

# tc_reset <app index> <service index> — confirm, run tccutil, show what it said
tc_reset() {
    local i="$1" svc label anchor name="${TC_N[$1]}" id="${TC_ID[$1]}" rc line undo=K_tc_undo ok=K_tc_ok
    IFS='|' read -r svc label anchor <<< "${TC_SVCS[$2]}"
    label=$(t "$label")
    un_id_ok "$id" || return 0
    # macOS has no question for Full Disk Access: the app only loses it.
    case "$svc" in
        SystemPolicyAllFiles) undo=K_tc_undo_fda; ok=K_tc_ok_fda ;;
        All)                  undo=K_tc_undo_all; ok=K_tc_ok_all ;;
    esac
    act_open ""
    mon_row "$(t K_tc_app)" "$name"
    mon_row "$(t K_tc_id)" "$id"
    mon_row "$(t K_tc_perm)" "$label"
    printf '\n'
    note "$(printf "$(t K_tc_what)" "$svc" "$id")"
    finding "$C_YELLOW" "$(t "$undo")"
    if ! cl_run_read; then
        finding "$C_YELLOW" "$(t K_tc_run_unk)"
    elif cl_running "$id"; then
        finding "$C_YELLOW" "$(printf "$(t K_tc_running)" "$name")"
    fi
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }

    printf '\n'
    task_run "$(printf "$(t K_tc_s_run)" "$label" "$name")" tccutil reset "$svc" "$id"
    rc=$?
    if (( rc == 0 )); then
        while IFS= read -r line; do
            [[ -n "$line" ]] && printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 6 ))" "$line")" "$C_RESET"
        done < <(LC_ALL=C tr -d '\000-\010\013-\037\177' < "$TASK_LOG" | tail -n 3)
    fi
    act_result "$rc" K_act_reset "$(printf "$(t "$ok")" "$name")"
    (( rc == 0 )) || return 0

    act_open ""
    ui_item 1 "$(t K_tc_open)" "$label"
    ui_item 0 "$(t K_menu_back)"
    ui_prompt
    case "$REPLY" in
        1) open "x-apple.systempreferences:com.apple.preference.security?$anchor" 2>/dev/null \
               || open -b com.apple.systempreferences 2>/dev/null ;;
        q|Q|__quit__) ui_quit ;;
    esac
    return 0
}
