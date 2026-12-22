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

# slg_parse <file> — the sleeps in either log, from one pass of awk: a log can
# hold tens of thousands of lines, and bash 3.2 walks an array from its start
# to reach an element. Lines in any other form are left out.
# SLG_FROM, SLG_BFROM  the first sleep or wake line, the first charge (local
#                      times as printed)
# SLG_N                complete sleeps; of the newest SLG_MAX, oldest first:
# SLG_P0[], SLG_P1[]   when it began and ended
# SLG_PC[]             its charge, for slg_batt
# SLG_PW[], SLG_PK[]   its short wakes, and the most common reason for them
#
# A sleep runs from "Entering … state" to a full wake. A full wake the Mac
# goes back to sleep from within a minute (a notification lit the screen) is
# a short wake, not the end. Not listed, only told:
# SLG_CUT    1: the log starts during a sleep (its first line a dark wake,
#            such a short full wake, or "Entering" for maintenance or back to
#            sleep), so that sleep has no start
# SLG_SHORT  sleeps under 5 minutes
# SLG_LOST   sleeps that ended as the Mac started again (a restart, a crash, a
#            power loss): their wake is never written, powerd knows only the
#            sleeps it saw begin. pmset's log has a Start row for each start.
#            In the unified log, where a search for the boot marker takes about
#            ten times as long, a start shows as another process number of
#            powerd (it can be the same again), the last one as kern.boottime
# SLG_OPEN   1: the last sleep has no wake line
#
# powerd posts the charge when it changes, and once when the power source
# changes. A sleep's first reading is the last one before it; its last is the
# first in the 10 minutes after waking when that one is on battery, or came
# with the wake and is the first on the adapter (the charger went in as the
# lid opened), else the last one posted during the sleep (in a dark wake, or
# as the charger went in: that one still gives the level before any charging).
slg_parse() {
    local boot kind a b c d e f g i n=0 top=0 ks=() cs=()
    SLG_FROM=""; SLG_BFROM=""; SLG_N=0; SLG_SHORT=0; SLG_LOST=0; SLG_CUT=0; SLG_OPEN=0
    SLG_P0=(); SLG_P1=(); SLG_PC=(); SLG_PW=(); SLG_PK=()
    boot=$(tcp_boot)
    [[ -n "$boot" ]] && boot=$(date -r "$boot" '+%Y-%m-%d %H:%M:%S' 2>/dev/null)
    while IFS='|' read -r kind a b c d e f g; do
        case "$kind" in
            all)
                SLG_FROM="$a"; SLG_BFROM="$b"; SLG_N=$c
                SLG_SHORT=$d; SLG_LOST=$e; SLG_CUT=$f; SLG_OPEN=$g ;;
            sleep)
                n=${#SLG_P0[@]}; top=0; ks=(); cs=()
                SLG_P0[n]="$a"; SLG_P1[n]="$b"; SLG_PC[n]="$c"; SLG_PW[n]=$d; SLG_PK[n]="" ;;
            why)
                # A reason of the sleep above and its count, added up by what
                # the reasons mean; equal counts: the first key by name.
                slg_key "$b"
                for (( i = 0; i < ${#ks[@]}; i++ )); do [[ "${ks[i]}" == "$SLG_K" ]] && break; done
                ks[i]="$SLG_K"; cs[i]=$(( ${cs[i]:-0} + a ))
                if (( cs[i] > top )) || { (( cs[i] == top )) && [[ "$SLG_K" < "${SLG_PK[n]}" ]]; }; then
                    top=${cs[i]}; SLG_PK[n]="$SLG_K"
                fi ;;
        esac
    done < <(LC_ALL=C grep -a -E 'Entering |Wake from |Capacity:|powerd process is started' "$1" 2>/dev/null |
        LC_ALL=C awk -v boot="$boot" -v max="$SLG_MAX" '
        # Seconds as if every day had 24 hours: only for gaps of minutes.
        function secs(s,   y, m, d) {
            y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
            if (m <= 2) y--
            d += int((153 * ((m + 9) % 12) + 2) / 5) + y * 365 + int(y / 4) - int(y / 100) + int(y / 400)
            return d * 86400 + substr(s, 12, 2) * 3600 + substr(s, 15, 2) * 60 + substr(s, 18, 2)
        }
        # An event: S asleep, D dark wake, F full wake, C charge (batt: 1 on
        # battery), B the Mac started. what: the reason, or the percent.
        function add(type, what, batt) {
            n++; T[n] = type; TS[n] = ts; SEC[n] = secs(ts); A[n] = what; BATT[n] = batt
        }
        function charge(   s) {
            if (match(msg, /Using [A-Za-z]+ \(Charge: ?[0-9]+%\)/)) {
                s = substr(msg, RSTART + 6, RLENGTH - 6)
                add("C", substr(s, index(s, ":") + 1) + 0, tolower(s) ~ /^batt /)
            } else if (match(msg, /Capacity:[0-9]+ Source:[A-Za-z]+/)) {
                s = substr(msg, RSTART + 9, RLENGTH - 9)
                add("C", s + 0, tolower(s) ~ /:batt$/)
            }
        }
        function back(i,   j) {
            for (j = i + 1; j <= n && SEC[j] - SEC[i] <= 60; j++) if (T[j] == "S") return 1
            return 0
        }
        !/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]/ { next }
        {
            ts = substr($0, 1, 19); msg = substr($0, 20)
            # unified log, --style compact: "2026-01-02 03:04:05.678 Df powerd[55:1a] [com.apple.powerd:sleepWake] <message>"
            if (match(msg, /^\.[0-9]+ +[A-Za-z]+ +powerd\[[^\]]*\] \[[^\]]*\] /)) {
                msg = substr(msg, RLENGTH + 1)
                p = $4; sub(/:.*/, "", p)
                if (n && (p != pid || (!booted && ts > boot))) add("B")
                pid = p
                if (ts > boot) booted = 1
            }
            # pmset -g log: "2026-01-02 03:04:05 +0100 DarkWake  <tab><message> Using BATT (Charge:94%) 5 secs"
            else if (match(msg, /^ [+-][0-9][0-9][0-9][0-9] +(Sleep|Wake|DarkWake|Start)[ \t]+/)) msg = substr(msg, RLENGTH + 1)
            else next
            r = msg; sub(/^[^:]*: due to /, "", r); sub(/ Using .*/, "", r)
            if (msg ~ /^powerd process is started/) add("B")
            else if (match(msg, /^Entering (Sleep|DarkWake) state due to \047[^\047]*\047/)) {
                r = substr(msg, 1, RLENGTH)
                charge()   # as it went to sleep: before the sleep
                add("S", r)
            }
            else if (msg ~ /^(DarkWake to FullWake|Wake) from [^:]*: due to /) { add("F", r); charge() }
            else if (msg ~ /^DarkWake from [^:]*: due to /) { add("D", r); charge() }
            else if (msg ~ /Capacity:/) charge()
        }
        END {
            # st: the open sleep; last: the last charge since the Mac started;
            # pre: 1 in the sleep the log starts in.
            for (i = 1; i <= n; i++) {
                if (T[i] == "C") { if (bfrom == "") bfrom = TS[i]; last = i; continue }
                if (T[i] == "B") { if (st) lost++; st = last = pre = 0; seen = 1; continue }
                if (from == "") from = TS[i]
                if (!seen) {
                    seen = 1
                    if (T[i] == "D" || (T[i] == "F" && back(i)) || (T[i] == "S" && A[i] ~ /Maintenance|Back to Sleep/)) pre = cut = 1
                }
                if (T[i] == "S" && !st && !pre) { st = i; a = last }
                else if (T[i] == "F" && !back(i)) {
                    if (st && SEC[i] - SEC[st] < 300) short++
                    else if (st) { k++; P0[k] = st; P1[k] = i; PA[k] = a }
                    st = pre = 0
                }
            }
            printf "all|%s|%s|%d|%d|%d|%d|%d\n", from, bfrom, k, short, lost, cut, (st > 0)
            for (j = (k > max ? k - max + 1 : 1); j <= k; j++) {
                st = P0[j]; en = P1[j]; a = PA[j]; b = w = ac = 0
                delete why
                for (i = st + 1; i < en; i++) {
                    if (T[i] == "C") b = i
                    else if (T[i] != "S") { w++; why[A[i]]++ }
                }
                for (i = en + 1; i <= n && SEC[i] - SEC[en] <= 600; i++)
                    if (T[i] == "C") { if (BATT[i] || (SEC[i] == SEC[en] && (!b || BATT[b]))) b = i; break }
                for (i = a; i && i < b; i++) if (T[i] == "C" && !BATT[i]) ac = 1
                if (a && (ac || !BATT[a])) c = "ac"
                else if (a && b) c = A[a] " " A[b] (BATT[b] ? "" : " ac")
                else c = ""
                printf "sleep|%s|%s|%s|%d\n", TS[st], TS[en], c, w
                for (r in why) { c = r; gsub(/\|/, " ", c); printf "why|%d|%s\n", why[r], c }
            }
        }')
    return 0
}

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

# slg_batt <charge> — "90 85" (percent before and after): "90% → 85%" on
# battery; "90 85 ac": the charger went in at the end; "ac": "on the adapter"
# when it was plugged in before or during the sleep; "": "?", no readings.
slg_batt() {
    local a b ac
    read -r a b ac <<< "$1"
    case "$a" in
        "") printf '?' ;;
        ac) t K_slg_ac ;;
        *)
            if [[ -n "$ac" ]]; then printf "$(t K_slg_pct_ac)" "$a" "$b"
            else printf "$(t K_slg_pct)" "$a" "$b"; fi ;;
    esac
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
    local src="$1" i v line
    printf '\n'
    mon_row "$(t K_slg_src)" "$src"
    if [[ -z "$SLG_FROM" ]]; then
        printf '\n'
        note "$(t K_slg_none)"
        return 0
    fi
    mon_row "$(t K_slg_from)" "$(slg_when "$SLG_FROM")"
    if (( PLAT_BATT == 1 )); then
        v="$(t K_slg_nodata)"
        [[ -n "$SLG_BFROM" ]] && v=$(slg_when "$SLG_BFROM")
        mon_row "$(t K_slg_bfrom)" "$v"
    fi

    section "$(t K_slg_list)" "${C_HUE[CUR_G]}"
    printf '\n'
    (( SLG_N == 0 )) && note "$(t K_slg_nosleep)"
    for (( i = ${#SLG_P0[@]} - 1; i >= 0; i-- )); do
        line=$(printf "$(t K_slg_span)" "$(slg_when "${SLG_P0[i]}")" "$(slg_when "${SLG_P1[i]}")")
        printf '  %s%s%s  %s\n' "$C_BOLD" "$line" "$C_RESET" "$(slg_dur "${SLG_P0[i]}" "${SLG_P1[i]}")"
        v=""
        (( PLAT_BATT == 1 )) && v="$(slg_batt "${SLG_PC[i]}") $G_SEP "
        v+=$(printf "$(t K_slg_wk)" "${SLG_PW[i]}")
        [[ -n "${SLG_PK[i]}" ]] && v+=" $G_SEP $(printf "$(t K_slg_most)" "$(t "${SLG_PK[i]}")")"
        wrap_text "$(( W - 4 ))" "$v"
        for line in "${WRAPPED[@]}"; do
            printf '    %s%s%s\n' "$C_MUTED" "$line" "$C_RESET"
        done
    done
    printf '\n'
    (( SLG_N > SLG_MAX )) && note "$(printf "$(t K_slg_more)" $(( SLG_N - SLG_MAX )))"
    (( SLG_SHORT > 0 )) && note "$(printf "$(t K_slg_short)" "$SLG_SHORT")"
    (( SLG_CUT == 1 )) && note "$(t K_slg_cut)"
    (( SLG_LOST > 0 )) && note "$(printf "$(t K_slg_lost)" "$SLG_LOST")"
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
    if (( SLG_N == 0 )); then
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
    fi
    slg_draw "$src" "$ul"
    pause "$(t K_press_enter)"
}

# slg_sched — `pmset -g sched` (no sudo): "<event>|<when and by whom>", as it
# prints them, but for the date: month first there, day first in macopt.
slg_sched() {
    local line v d='[0123456789][0123456789]'
    SLG_SCH=()
    while IFS= read -r line; do
        line=$(LC_ALL=C tr -d '\000-\037\177' <<< "$line")
        [[ "$line" =~ ^[[:space:]]*(\[[0123456789]+\][[:space:]]+)?([A-Za-z]+)\ at\ (.+)$ ]] || continue
        line="${BASH_REMATCH[2]}"; v="${BASH_REMATCH[3]}"
        [[ "$v" =~ ^($d)/($d)/(.*)$ ]] && v="${BASH_REMATCH[2]}/${BASH_REMATCH[1]}/${BASH_REMATCH[3]}"
        SLG_SCH[${#SLG_SCH[@]}]="$line|$v"
    done < <(pmset -g sched 2>/dev/null)
    return 0
}

screen_sleeplog() {
    local k e s v i lines=()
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
            # Wrapped here: for an owner longer than its column (they are
            # one long word) kv would move the date to the margin too.
            wrap_text "$(( W - 18 ))" "${e#*|}"
            lines=("${WRAPPED[@]}")
            kv "${e%%|*}" "${lines[0]}"
            for (( i = 1; i < ${#lines[@]}; i++ )); do printf '%18s%s\n' '' "${lines[i]}"; done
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
