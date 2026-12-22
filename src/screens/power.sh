# shellcheck shell=bash
# power.sh — Power & battery group, read-only parts. No sudo.

# ---------------------------------------------------------------- battery
pw_batt_collect() { batt_read; flow_read; chg_read; chg_svc_read; }

# chg_above_note — above macopt's limit the battery waits: nothing drains it
# while plugged in (by decision: no discharge), so say so.
chg_above_note() {
    local pct
    (( CHG_SVC == 1 )) && [[ "$CHG_SVC_LIMIT" =~ ^[0-9]+$ ]] || return 0
    pct=$(sys_batt_pct)
    [[ "$pct" =~ ^[0-9]+$ ]] && (( pct > CHG_SVC_LIMIT )) || return 0
    finding "$C_BLUE" "$(printf "$(t K_cl_above)" "$pct" "$CHG_SVC_LIMIT")"
}

pw_batt_draw() {
    local v by

    mon_batt_rows
    [[ -n "$FL_HW" ]] && mon_row "$(t K_pw_hw)" "$FL_HW%"

    section "$(t K_pw_flow)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( FL_EXT == 1 )); then
        v="${FL_ADAPTER_W:+$FL_ADAPTER_W W}"
        [[ -n "$FL_IN_W" ]] && v+="${v:+ $G_SEP }$(printf "$(t K_pw_in)" "$FL_IN_W")"
        mon_row "$(t K_pw_adapter)" "${v:-$(t K_st_on)}"
    else
        mon_row "$(t K_pw_adapter)" "${C_MUTED}$(t K_pw_unplugged)${C_RESET}"
    fi
    [[ -n "$FL_LOAD_W" ]] && mon_row "$(t K_pw_load)" "$FL_LOAD_W W"
    if [[ -n "$FL_BATT_W" ]]; then
        case "$FL_BATT_W" in
            0.0|-0.0)    v="0 W" ;;
            -*)          v="$FL_BATT_W W $G_SEP $(t K_pw_out)" ;;
            *)           v="+$FL_BATT_W W $G_SEP $(t K_pw_into)" ;;
        esac
        mon_row "$(t K_pw_battery)" "$v"
    fi
    # macopt's own pause explains itself below; other codes are shown in hex,
    # the way they are built (one bit per reason).
    if (( FL_EXT == 1 && FL_CHG == 0 && FL_NCR != 0 )) && ! (( CHG_SVC == 1 && CHG_BLOCKED == 1 )); then
        v="$FL_NCR"
        (( ${#v} <= 18 )) && v=$(printf '0x%x' "$FL_NCR")
        mon_row "$(t K_pw_ncr)" "${C_MUTED}$(printf "$(t K_pw_ncr_v)" "$v")${C_RESET}"
    fi

    section "$(t K_pw_limit)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( CHG_SVC == 1 )) && [[ "$CHG_BY" != native ]]; then
        mon_row "$(t K_pw_limit_row)" "${CHG_SVC_LIMIT:-?}% ${C_MUTED}(macopt)${C_RESET}"
    elif [[ "$CHG_LIMIT" == "?" ]]; then
        mon_row "$(t K_pw_limit_row)" "${C_MUTED}$(t K_st_unknown)${C_RESET}"
    elif [[ -n "$CHG_LIMIT" ]]; then
        case "$CHG_BY" in
            native) by="$(t K_pw_by_native)" ;;
            bclm)   by="BCLM" ;;
            chwa)   by="bclm" ;;
        esac
        mon_row "$(t K_pw_limit_row)" "$CHG_LIMIT% ${C_MUTED}($by)${C_RESET}"
    else
        mon_row "$(t K_pw_limit_row)" "$(t K_pw_limit_none)"
    fi
    if (( CHG_BLOCKED == 1 )) && [[ "$CHG_BY" != native ]]; then
        # Paused, and nothing left to resume it below the limit: not green.
        if (( CHG_SVC == 1 )) && [[ "$CHG_SVC_STATE" == off || "$CHG_SVC_STATE" == fail ]]; then
            mon_row "$(t K_pw_charging)" "$(st "$C_YELLOW" "$(t K_cl_stuck)")"
        elif (( CHG_SVC == 1 )); then
            mon_row "$(t K_pw_charging)" "$(st "$C_GREEN" "$(t K_cl_paused)")"
        else
            mon_row "$(t K_pw_charging)" "$(st "$C_YELLOW" "$(t K_pw_blocked)")"
        fi
    fi
    # Upgraded to 26.4+ with macopt's service still there: two limiters.
    (( CHG_SVC == 1 && PLAT_OS >= 2604 )) && [[ "$PLAT_ARCH" == as ]] && finding "$C_YELLOW" "$(t K_cl_native_svc_b)"
    (( CHG_NOAC == 1 )) && mon_row "$(t K_pw_input)" "$(st "$C_YELLOW" "$(t K_pw_noac)")"
    # ACLC is read even without a cable; its meaning then is not known.
    (( FL_EXT == 1 )) && case "$CHG_LED" in
        green)  mon_row "MagSafe" "$(st "$C_GREEN" "$(t K_pw_led_green)")" ;;
        orange) mon_row "MagSafe" "$(st "$C_YELLOW" "$(t K_pw_led_orange)")" ;;
    esac
    chg_above_note
    printf '\n'
    # Optimized Battery Charging came with macOS 11 (Apple 102338).
    (( PLAT_OS >= 1100 )) && note "$(t K_pw_obc)"
    note "$(t K_bat_note)"
}

screen_batt() { mon_live pw_batt_collect pw_batt_draw 3; }

# ---------------------------------------------------------------- why it stays awake
AW_SD=""   # sleep_disabled: no assertion shows the switch of the whole system
aw_collect() { aw_read; AW_SD=$(sleep_disabled); top_read power; }

# aw_line <index> — one assertion: the process, how long, and why
aw_line() {
    local i="$1" why
    case "${AW_PROC[i]}" in
        coreaudiod) why="$(t K_aw_audio)${AW_FOR[i]:+ ($(printf "$(t K_aw_for)" "${AW_FOR[i]}"))}" ;;
        sharingd)   why="$(t K_aw_handoff)" ;;
        *)          why="${AW_WHAT[i]}" ;;
    esac
    printf '  %s%s%s %s%s%s  %s\n' "$C_YELLOW" "$G_DOT" "$C_RESET" \
        "$C_BOLD" "$(trunc_text "$(( W - 16 ))" "${AW_PROC[i]}")" "$C_RESET" "${AW_DUR[i]}"
    printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$why")" "$C_RESET"
}

aw_draw() {
    local i n key kind

    for kind in sys disp; do
        section "$(t "K_aw_$kind")" "${C_HUE[CUR_G]}"
        printf '\n'
        n=0
        if [[ "$kind" == sys && "$AW_SD" != 0 ]]; then
            n=1
            if [[ "$AW_SD" == 1 ]]; then
                finding "$C_YELLOW" "$(t K_caff_sd_on)"
                note "$(t K_aw_sd_fix)"
            else
                note "$(t K_caff_sd_unread)"
            fi
        fi
        for (( i = 0; i < ${#AW_PROC[@]}; i++ )); do
            [[ "${AW_KIND[i]}" == "$kind" ]] || continue
            aw_line "$i"
            n=$(( n + 1 ))
        done
        if (( AW_OK == 0 )); then
            note "$(t K_st_unknown)"
        elif (( n == 0 )); then
            ok "$(t K_aw_none)"
        fi
    done

    section "$(t K_aw_wake)" "${C_HUE[CUR_G]}"
    printf '\n'
    [[ -n "$SLEEP_AT" ]] && mon_row "$(t K_aw_slept)" "$(date -r "$SLEEP_AT" '+%d/%m %H:%M')"
    [[ -n "$WAKE_AT" ]] && mon_row "$(t K_aw_woke)" "$(date -r "$WAKE_AT" '+%d/%m %H:%M')"
    if [[ -n "$WAKE_REASON" ]]; then
        key=$(wake_explain "$WAKE_REASON")
        mon_row "$(t K_aw_reason)" "${key:+$(t "$key") }${C_MUTED}($WAKE_REASON)${C_RESET}"
    fi

    # Per app (top_apps): the score, wakeups per second, the name and how
    # many processes were added up. Left out when top gave no sample; said
    # so when it gave one macopt could not read.
    if (( TOP_OK > 0 )); then
        section "$(t K_aw_power)" "${C_HUE[CUR_G]}"
        printf '\n'
        (( TOP_OK == 2 )) && note "$(t K_mon_top_unread)"
        for (( i = 0; i < ${#TOP_PCT[@]}; i++ )); do
            top_app_row "${TOP_PCT[i]}" "${TOP_WAKE[i]}/s" "${TOP_CMD[i]}" "${TOP_N[i]}"
        done
        (( TOP_OK == 1 && ${#TOP_PCT[@]} == 0 )) && ok "$(t K_aw_none)"
    fi
    printf '\n'
    note "$(t K_aw_note)"
    (( TOP_OK == 1 )) && note "$(t K_aw_apps)"
    return 0
}

screen_awake() { view_static aw_collect aw_draw; }

# ---------------------------------------------------------------- sleep history
# Research: docs/research/verification/sleep_history.md. Read-only, no sudo.
# `pmset -g log` first (its lines carry the charge); when it has no sleep in
# it (empty on some Macs), powerd's lines in the unified log, a search of
# about 15 s, so it runs only when asked. Both are parsed from TASK_LOG.
SLG_PRED='subsystem == "com.apple.powerd" AND (category == "sleepWake" OR category == "battery") AND (eventMessage BEGINSWITH "Entering " OR eventMessage CONTAINS "Wake from " OR eventMessage CONTAINS " Capacity:")'
SLG_MAX=12   # sleeps listed, newest first

# slg_sec <YYYY-MM-DD HH:MM:SS> — SLG_S, seconds since 1970 as if every day
# had 24 hours (civil date arithmetic, no fork): only for gaps of minutes.
slg_sec() {
    local y=$(( 10#${1:0:4} )) m=$(( 10#${1:5:2} )) d=$(( 10#${1:8:2} )) doy
    (( m <= 2 )) && y=$(( y - 1 ))
    doy=$(( (153 * ((m + 9) % 12) + 2) / 5 + d - 1 ))
    SLG_S=$(( (y * 365 + y / 4 - y / 100 + y / 400 + doy - 719468) * 86400 \
        + 10#${1:11:2} * 3600 + 10#${1:14:2} * 60 + 10#${1:17:2} ))
}

# slg_add <time> <type> [a] [b]
slg_add() {
    local n=${#SLG_T[@]}
    slg_sec "$1"
    SLG_TS[n]="$1"; SLG_SEC[n]=$SLG_S; SLG_T[n]="$2"; SLG_A[n]="${3:-}"; SLG_B[n]="${4:-}"
}

# slg_parse <file> — the events of either log, oldest first: SLG_TS[] (local
# time as printed), SLG_T[] S asleep | E dark wake from awake | D dark wake
# | F full wake | C charge, SLG_A[] the reason or the percent, SLG_B[] Batt
# or AC for a charge. Lines in any other form are left out.
slg_parse() {
    local line ts msg r c="" re_ul re_pm re_ch re_in re_fw re_dw re_cap d='[0123456789]'
    SLG_TS=(); SLG_SEC=(); SLG_T=(); SLG_A=(); SLG_B=()
    # unified log, --style compact: "2026-01-02 03:04:05.678 Df powerd[55:1a] [com.apple.powerd:sleepWake] <message>"
    re_ul="^($d{4}-$d{2}-$d{2} $d{2}:$d{2}:$d{2})\\.$d+ +[A-Za-z]+ +powerd\\[[^]]*\\] \\[[^]]*\\] (.*)\$"
    # pmset -g log: "2026-01-02 03:04:05 +0100 DarkWake  <tab><message> Using BATT (Charge:94%) 5 secs"
    re_pm="^($d{4}-$d{2}-$d{2} $d{2}:$d{2}:$d{2}) [+-]$d{4} +(Sleep|Wake|DarkWake)[[:space:]]+(.*)\$"
    re_ch="Using ([A-Za-z]+) \\(Charge: ?($d{1,3})%\\)"
    re_in="^Entering (Sleep|DarkWake) state due to '([^']*)'"
    re_fw='^(DarkWake to FullWake|Wake) from [^:]*: due to (.*)$'
    re_dw='^DarkWake from [^:]*: due to (.*)$'
    re_cap="Capacity:($d{1,3}) Source:([A-Za-z]+)"
    while IFS= read -r line; do
        if [[ "$line" =~ $re_ul ]]; then
            ts="${BASH_REMATCH[1]}"; msg="${BASH_REMATCH[2]}"
        elif [[ "$line" =~ $re_pm ]]; then
            ts="${BASH_REMATCH[1]}"; msg="${BASH_REMATCH[3]}"
        else
            continue
        fi
        c=""
        [[ "$msg" =~ $re_ch ]] && c="${BASH_REMATCH[2]} ${BASH_REMATCH[1]}"
        if [[ "$msg" =~ $re_in ]]; then
            # The charge as it went to sleep comes first.
            [[ -n "$c" ]] && { slg_src "${c#* }"; slg_add "$ts" C "${c%% *}" "$SLG_SRC"; }
            r=S; [[ "${BASH_REMATCH[1]}" == DarkWake ]] && r=E
            slg_add "$ts" "$r" "${BASH_REMATCH[2]}"
            continue
        elif [[ "$msg" =~ $re_fw ]]; then
            r="${BASH_REMATCH[2]}"; slg_add "$ts" F "${r%% Using *}"
        elif [[ "$msg" =~ $re_dw ]]; then
            r="${BASH_REMATCH[1]}"; slg_add "$ts" D "${r%% Using *}"
        elif [[ "$msg" =~ $re_cap ]]; then
            c="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
        else
            continue
        fi
        [[ -n "$c" ]] && { slg_src "${c#* }"; slg_add "$ts" C "${c%% *}" "$SLG_SRC"; }
    done < <(grep -a -E 'Entering |Wake from |Capacity:|Charge:' "$1" 2>/dev/null)
    return 0
}

# slg_src <Batt|BATT|AC…> — SLG_SRC Batt or AC (a variable: one per charge line)
slg_src() { case "$1" in [Bb][Aa][Tt][Tt]) SLG_SRC=Batt ;; *) SLG_SRC=AC ;; esac; }

# slg_key <reason> — SLG_K, the wake_explain key or K_wk_other. Reasons
# repeat (hundreds of dark wakes a night, a handful of texts): each text is
# explained once, so a long log costs no fork per line.
SLG_KR=(); SLG_KK=()
slg_key() {
    local i
    for (( i = 0; i < ${#SLG_KR[@]}; i++ )); do
        [[ "${SLG_KR[i]}" == "$1" ]] && { SLG_K="${SLG_KK[i]}"; return 0; }
    done
    SLG_K=$(wake_explain "$1")
    SLG_K="${SLG_K:-K_wk_other}"
    SLG_KR[i]="$1"; SLG_KK[i]="$SLG_K"
}

# slg_wake <event> — count it as a short wake of the open sleep
slg_wake() { slg_key "${SLG_A[$1]}"; SLG_WK=$(( SLG_WK + 1 )); SLG_KEYS+=" $SLG_K"; }

# slg_back <event> — 0 when a full wake is followed within a minute by
# "Entering … state": a notification lit the screen, then it slept again.
slg_back() {
    local i="$1" j
    for (( j = i + 1; j < ${#SLG_T[@]} && SLG_SEC[j] - SLG_SEC[i] <= 60; j++ )); do
        [[ "${SLG_T[j]}" == [SE] ]] && return 0
    done
    return 1
}

# slg_sessions — SLG_P0[]/SLG_P1[] the event that began and ended each
# sleep, SLG_PW[] its short wakes, SLG_PK[] the most common reason for them.
# A full wake the Mac goes back to sleep from within a minute is a short
# wake, not the end. A log that starts during a sleep (its first line a
# dark wake, or "Entering" for maintenance or back to sleep) has no start
# for that sleep: skipped to its wake, SLG_CUT=1. Sleeps under 5 minutes
# are counted in SLG_SHORT, a last one with no wake line in SLG_OPEN.
slg_sessions() {
    local i j n=${#SLG_T[@]} st=-1 pre=0 seen=0 k
    SLG_P0=(); SLG_P1=(); SLG_PW=(); SLG_PK=(); SLG_SHORT=0; SLG_OPEN=0; SLG_CUT=0
    for (( i = 0; i < n; i++ )); do
        [[ "${SLG_T[i]}" == C ]] && continue
        # The first sleep or wake line: is the Mac asleep already?
        if (( seen == 0 )); then
            seen=1
            case "${SLG_T[i]}:${SLG_A[i]}" in
                D:*|[SE]:*Maintenance*|[SE]:*"Back to Sleep"*) pre=1; SLG_CUT=1 ;;
            esac
        fi
        case "${SLG_T[i]}" in
            S|E)
                (( st < 0 && pre == 0 )) && { st=$i; SLG_WK=0; SLG_KEYS=""; } ;;
            D)
                (( st >= 0 )) && slg_wake "$i" ;;
            F)
                if (( st < 0 )); then
                    # The wake that ends a sleep the log has no start for.
                    (( pre == 1 )) && ! slg_back "$i" && pre=0
                    continue
                fi
                if slg_back "$i"; then
                    slg_wake "$i"
                    continue
                fi
                if (( SLG_SEC[i] - SLG_SEC[st] < 300 )); then
                    SLG_SHORT=$(( SLG_SHORT + 1 ))
                else
                    k=""
                    # shellcheck disable=SC2086
                    [[ -n "$SLG_KEYS" ]] && k=$(printf '%s\n' $SLG_KEYS | sort | uniq -c | sort -k1,1nr -k2 | awk 'NR == 1 { print $2 }')
                    j=${#SLG_P0[@]}
                    SLG_P0[j]=$st; SLG_P1[j]=$i; SLG_PW[j]=$SLG_WK; SLG_PK[j]="$k"
                fi
                st=-1 ;;
        esac
    done
    (( st >= 0 )) && SLG_OPEN=1
    return 0
}

# slg_batt <start event> <end event> — "100% → 97%" on battery, "on the
# adapter" when it was plugged in during the sleep, "?" without readings.
# powerd posts the charge when it changes, and once when the power source
# changes. The start is the last reading before sleep; the end the first in
# the 10 minutes after waking when that one is on battery, else the last one
# posted during the sleep (in a dark wake, or as the charger went in: that
# one still gives the level before any charging).
slg_batt() {
    local st="$1" en="$2" i a=-1 b=-1
    for (( i = st; i >= 0; i-- )); do
        [[ "${SLG_T[i]}" == C ]] && { a=$i; break; }
    done
    (( a >= 0 )) && [[ "${SLG_B[a]}" != Batt ]] && { t K_slg_ac; return 0; }
    for (( i = en + 1; i < ${#SLG_T[@]} && SLG_SEC[i] - SLG_SEC[en] <= 600; i++ )); do
        [[ "${SLG_T[i]}" == C ]] && { [[ "${SLG_B[i]}" == Batt ]] && b=$i; break; }
    done
    if (( b < 0 )); then
        for (( i = en; i > st; i-- )); do
            [[ "${SLG_T[i]}" == C ]] && { b=$i; break; }
        done
    fi
    (( a >= 0 && b >= 0 )) || { printf '?'; return 0; }
    for (( i = a; i < b; i++ )); do
        [[ "${SLG_T[i]}" == C && "${SLG_B[i]}" != Batt ]] && { t K_slg_ac; return 0; }
    done
    if [[ "${SLG_B[b]}" == Batt ]]; then
        printf "$(t K_slg_pct)" "${SLG_A[a]}" "${SLG_A[b]}"
    else
        printf "$(t K_slg_pct_ac)" "${SLG_A[a]}" "${SLG_A[b]}"
    fi
}

slg_when() { printf '%s/%s %s' "${1:8:2}" "${1:5:2}" "${1:11:5}"; }

# slg_dur <start> <end> — "14 h 38 min", from real clock times (DST counted)
slg_dur() {
    local a b m
    a=$(date -j -f '%Y-%m-%d %H:%M:%S' "$1" +%s 2>/dev/null)
    b=$(date -j -f '%Y-%m-%d %H:%M:%S' "$2" +%s 2>/dev/null)
    [[ "$a" =~ ^[0123456789]+$ && "$b" =~ ^[0123456789]+$ ]] || { printf '?'; return 0; }
    m=$(( (b - a) / 60 ))
    printf "$(t K_slg_dur)" $(( m / 60 )) $(( m % 60 ))
}

# slg_draw <source name> <1 when it is the unified log>
slg_draw() {
    local src="$1" i j n first="" bfirst="" v line
    for (( i = 0; i < ${#SLG_T[@]}; i++ )); do
        [[ "${SLG_T[i]}" == C ]] && { [[ -n "$bfirst" ]] || bfirst="${SLG_TS[i]}"; continue; }
        [[ -n "$first" ]] || first="${SLG_TS[i]}"
    done
    printf '\n'
    mon_row "$(t K_slg_src)" "$src"
    if [[ -z "$first" ]]; then
        printf '\n'
        note "$(t K_slg_none)"
        return 0
    fi
    mon_row "$(t K_slg_from)" "$(slg_when "$first")"
    if (( PLAT_BATT == 1 )); then
        v="$(t K_slg_nodata)"
        [[ -n "$bfirst" ]] && v=$(slg_when "$bfirst")
        mon_row "$(t K_slg_bfrom)" "$v"
    fi

    section "$(t K_slg_list)" "${C_HUE[CUR_G]}"
    printf '\n'
    n=${#SLG_P0[@]}
    (( n == 0 )) && note "$(t K_slg_nosleep)"
    for (( j = n - 1; j >= 0 && j >= n - SLG_MAX; j-- )); do
        i=${SLG_P0[j]}
        line=$(printf "$(t K_slg_span)" "$(slg_when "${SLG_TS[i]}")" "$(slg_when "${SLG_TS[SLG_P1[j]]}")")
        printf '  %s%s%s  %s\n' "$C_BOLD" "$line" "$C_RESET" "$(slg_dur "${SLG_TS[i]}" "${SLG_TS[SLG_P1[j]]}")"
        v=""
        (( PLAT_BATT == 1 )) && v="$(slg_batt "$i" "${SLG_P1[j]}") $G_SEP "
        v+=$(printf "$(t K_slg_wk)" "${SLG_PW[j]}")
        [[ -n "${SLG_PK[j]}" ]] && v+=" $G_SEP $(printf "$(t K_slg_most)" "$(t "${SLG_PK[j]}")")"
        wrap_text "$(( W - 4 ))" "$v"
        for line in "${WRAPPED[@]}"; do
            printf '    %s%s%s\n' "$C_MUTED" "$line" "$C_RESET"
        done
    done
    printf '\n'
    (( n > SLG_MAX )) && note "$(printf "$(t K_slg_more)" $(( n - SLG_MAX )))"
    (( SLG_SHORT > 0 )) && note "$(printf "$(t K_slg_short)" "$SLG_SHORT")"
    (( SLG_CUT == 1 )) && note "$(t K_slg_cut)"
    (( SLG_OPEN == 1 )) && note "$(t K_slg_open)"
    note "$(t K_slg_note)"
    # Only the unified log is known to keep these lines a few days (thread
    # 813266); how long the pmset store keeps them is not known.
    (( ${2:-0} == 1 )) && note "$(t K_slg_keep)"
    return 0
}

# slg_run — read the history (behind a choice: the unified log is slow)
slg_run() {
    local rc src="pmset -g log" ul=0
    act_open ""
    task_run "$(t K_slg_s_pm)" pmset -g log
    slg_parse "$TASK_LOG"
    slg_sessions
    if (( ${#SLG_P0[@]} == 0 )); then
        src="$(t K_slg_src_log)"; ul=1
        # Only this step's error belongs on the card.
        : > "$TASK_ERR"
        task_run "$(t K_slg_s_log)" log show --last 7d --style compact --predicate "$SLG_PRED"
        rc=$?
        if (( rc != 0 )); then
            act_result "$rc" K_act_run ""
            return 0
        fi
        slg_parse "$TASK_LOG"
        slg_sessions
    fi
    slg_draw "$src" "$ul"
    pause "$(t K_press_enter)"
}

# slg_sched — `pmset -g sched` (no sudo): "<event>|<when and by whom>"
slg_sched() {
    local line
    SLG_SCH=()
    while IFS= read -r line; do
        line=$(LC_ALL=C tr -d '\000-\037\177' <<< "$line")
        [[ "$line" =~ ^[[:space:]]*(\[[0123456789]+\][[:space:]]+)?([A-Za-z]+)\ at\ (.+)$ ]] || continue
        SLG_SCH[${#SLG_SCH[@]}]="${BASH_REMATCH[2]}|${BASH_REMATCH[3]}"
    done < <(pmset -g sched 2>/dev/null)
    return 0
}

screen_sleeplog() {
    local k e s v
    while :; do
        pm_read
        slg_sched
        act_open "$(t K_slg_body)"
        section "$(t K_slg_set)" "${C_HUE[CUR_G]}"
        printf '\n'
        for k in powernap tcpkeepalive womp; do
            # Listed under any power source (pm_has reads only the first).
            v=""
            for s in $PM_SECS; do v+=$(pm_val "$s" "$k"); done
            [[ -n "$v" ]] && kv "$k" "$(pm_secs_rows "$k" onoff_name)"
        done
        note "$(t K_slg_set_note)"
        section "$(t K_slg_sched)" "${C_HUE[CUR_G]}"
        printf '\n'
        for e in ${SLG_SCH[@]+"${SLG_SCH[@]}"}; do
            kv "${e%%|*}" "${e#*|}"
        done
        (( ${#SLG_SCH[@]} == 0 )) && note "$(t K_slg_sch_none)"
        printf '\n'
        ui_item 1 "$(t K_slg_o_read)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) slg_run ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# ---------------------------------------------------------------- SMC / NVRAM guide
# Apple 102605 (SMC) and 102603 (startup keys). Only prints; changes nothing.
smc_collect() { sec_read; }

smc_draw() {
    local laptop=0
    (( PLAT_BATT == 1 )) && laptop=1

    if [[ "$PLAT_ARCH" == as ]]; then
        mon_row "$(t K_smc_type)" "$(t K_smc_t_as)"
        printf '\n'
        note "$(t K_smc_as)"
    elif (( SEC_T2 == 1 )); then
        mon_row "$(t K_smc_type)" "$(t K_smc_t_t2)"
        printf '\n'
        if (( laptop == 1 )); then
            note "$(t K_smc_t2_1)"
            note "$(t K_smc_t2_2)"
        else
            note "$(t K_smc_desk)"
        fi
    else
        mon_row "$(t K_smc_type)" "$(t K_smc_t_old)"
        printf '\n'
        if (( laptop == 1 )); then
            note "$(t K_smc_old)"
        else
            note "$(t K_smc_desk)"
        fi
    fi

    section "NVRAM" "${C_HUE[CUR_G]}"
    printf '\n'
    if [[ "$PLAT_ARCH" == as ]]; then
        note "$(t K_nvram_as)"
    else
        note "$(t K_nvram_intel)"
    fi
    printf '\n'
    note "$(t K_smc_when)"
}

screen_smc() { view_static smc_collect smc_draw; }
