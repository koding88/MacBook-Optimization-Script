# shellcheck shell=bash
# monitor.sh — Monitoring group. Read-only, no sudo except the opt-in
# powermetrics detail on the temperature screen.

MON_COL=20   # where values start

# mon_row <label> <value> — value may carry colour codes. A value too wide
# for the pane loses its colours and is cut with "…".
mon_row() {
    local value="$2" w pad
    w=$(disp_width "$1")   # see log.sh
    pad=$(( MON_COL - 2 - ${w:-0} ))
    (( pad < 1 )) && pad=1
    w=$(vis_width "$value")
    if (( ${w:-0} > W - MON_COL )); then
        value="$(trunc_text "$(( W - MON_COL ))" "$(strip_sgr "$value")")"
    fi
    printf '  %s%s%s%*s%s\n' "$C_MUTED" "$1" "$C_RESET" "$pad" '' "$value"
}

# mon_pct_row <label> <percent> <suffix> [up] — the bar shrinks before the
# suffix is dropped, so the number always fits. "up": more is better (bar).
mon_pct_row() {
    local avail=$(( W - MON_COL )) sw cells=16 suffix="$3"
    [[ "$2" =~ ^[0-9]+$ ]] || { mon_row "$1" "${C_MUTED}—${C_RESET}"; return 0; }
    sw=$(vis_width "$suffix")
    while (( cells > 4 && cells + 7 + sw > avail )); do
        cells=$(( cells / 2 ))
    done
    (( cells + 7 + sw > avail )) && suffix=""
    mon_row "$1" "$(bar "$2" "$cells" "${4:-}") ${C_BOLD}$(printf '%3s%%' "$2")${C_RESET}${suffix:+  $suffix}"
}

# top_app_row <value> <second value or ""> <name> [processes] — one line of a
# per-app or per-process list (top_apps, net_top_read): the values
# right-aligned in 10 cells, then the name, cut to fit, and how many
# processes were added up when more than one.
top_app_row() {
    local a b="" more=""
    (( ${4:-1} > 1 )) && more=" ($4)"
    a=$(top_cell "$1")
    [[ -n "$2" ]] && b="$(top_cell "$2")  "
    printf '  %s%s%s  %s%s%s%s%s%s%s\n' "$C_BOLD" "$a" "$C_RESET" "$C_MUTED" "$b" "$C_RESET" \
        "$(trunc_text "$(( W - 4 - $(disp_width "$a$b$more") ))" "$3")" "$C_MUTED" "$more" "$C_RESET"
}
top_cell() { # top_cell <text> — right-aligned in 10 cells
    local n=$(( 10 - $(disp_width "$1") ))
    (( n < 0 )) && n=0
    printf '%*s%s' "$n" '' "$1"
}

mon_hint() { # mon_hint <text> — "↵  text", wrapped under itself, no final newline
    local i
    wrap_text "$(( W - 8 ))" "$1"
    printf '  %s  %s%s%s' "$(kbd '↵')" "$C_MUTED" "${WRAPPED[0]}" "$C_RESET"
    for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
        printf '\n       %s%s%s' "$C_MUTED" "${WRAPPED[i]}" "$C_RESET"
    done
}

# mon_live <collect fn> <draw fn> <seconds> [hint key] — redraw in place until
# Enter. What was typed before Enter is left in MON_KEY, so a screen can offer
# an option ("1" then Enter) while it refreshes. Without colour (pipes,
# NO_COLOR) or with --no-clear it draws once.
mon_live() {
    local collect="$1" draw="$2" every="$3" hint="${4:-K_press_enter}" body frame rows cols lines line n prompt
    MON_KEY=""
    task_quit_if_stopped

    if (( UI_COLOR == 0 )) || [[ "${MACOPT_NO_CLEAR:-0}" == "1" ]]; then
        "$collect"
        act_open ""
        "$draw"
        printf '\n'
        mon_hint "$(t "$hint")"
        printf '\n'
        ui_prompt
        MON_KEY="$REPLY"
        return 0
    fi

    # Some collectors take two seconds; show where we are meanwhile.
    act_open ""
    printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
    prompt="  ${C_ACCENT}${G_PROMPT}${C_RESET} "
    # Keys typed while a frame is collected would be echoed anywhere on the
    # screen; mon_keys prints them itself, at the prompt.
    stty -echo 2>/dev/null && UI_NOECHO=1
    while :; do
        theme_width
        "$collect"
        body="$(
            ui_header
            printf '\n'
            breadcrumb "$(t "${MENU_GROUPS[CUR_G]}")" "$(t "$CUR_ITEM")" "${C_HUE[CUR_G]}"
            printf '\n'
            "$draw"
        )"
        frame="$body"$'\n\n'"$(mon_hint "$(t K_mon_auto) $(t "$hint")")"$'\n\n'
        # A frame taller than the window would scroll on every redraw and
        # push its top out of sight: draw it once instead.
        # In a window narrower than the pane (W is at least 50) lines wrap:
        # count the rows each line takes, in cells.
        read -r rows cols < <(stty size 2>/dev/null < /dev/tty)
        lines=$(printf '%s\n' "$frame" | wc -l)
        if [[ "$cols" =~ ^[1-9][0-9]*$ ]] && (( cols < W )); then
            lines=0
            while IFS= read -r line; do
                n=$(vis_width "$line")
                lines=$(( lines + (n > cols ? (n + cols - 1) / cols : 1) ))
            done <<< "$frame"
        fi
        if [[ "$rows" =~ ^[0-9]+$ ]] && (( lines >= rows )); then
            screen_clear
            printf '%s\n\n%s\n\n%s' "$body" "$(mon_hint "$(t "$hint")")" "$prompt"
            mon_keys 0
            break
        fi
        # Home, draw over the old frame, clear what is left of each line and
        # below; the cursor waits at the prompt.
        printf '\033[?25l\033[H%s\033[K\033[J%s\033[?25h' "${frame//$'\n'/$'\033[K\n'}" "$prompt"
        mon_keys "$every" && break
    done
    if (( ${UI_NOECHO:-0} == 1 )); then
        stty echo 2>/dev/null
        UI_NOECHO=0
    fi
    printf '\n'
    return 0
}

# mon_keys <seconds, 0 = no limit> — a small line editor at the prompt. 0 when
# the line is done (Enter, or the end of input: MON_KEY=__quit__); 1 when the
# time ran out with nothing typed, so the frame is redrawn. Once something is
# typed the refresh waits; deleting it all lets the refresh go on.
# bash 3.2 returns 1 both on timeout and at end of input: on a terminal a
# failure is the timeout; from a pipe it is the end.
mon_keys() {
    local limit="$1" key ok
    while :; do
        if [[ -z "$MON_KEY" ]] && (( limit > 0 )); then
            IFS= read -s -t "$limit" -n 1 -r key; ok=$?
        else
            IFS= read -s -n 1 -r key; ok=$?
        fi
        if (( ok != 0 )); then
            [[ -z "$MON_KEY" ]] && (( limit > 0 )) && [[ -t 0 ]] && return 1
            [[ -t 0 ]] || MON_KEY="__quit__"
            return 0
        fi
        case "$key" in
            "")
                return 0 ;;
            $'\177'|$'\b')
                if [[ -n "$MON_KEY" ]]; then
                    MON_KEY="${MON_KEY%?}"
                    printf '\b \b'
                fi ;;
            $'\004')
                [[ -z "$MON_KEY" ]] && { MON_KEY="__quit__"; return 0; } ;;
            $'\033')
                # Arrow and function keys send ESC [ <digits, ";"> <final> or
                # ESC O <final>: drop the whole sequence, not only the ESC.
                # ":<=>?" are parameter bytes too (mouse reports, private modes).
                if IFS= read -s -t 1 -n 1 -r key; then
                    case "$key" in
                        "") return 0 ;;
                        "[") while IFS= read -s -t 1 -n 1 -r key && [[ "$key" == [0-9:\;\<=\>?] ]]; do :; done ;;
                        O) IFS= read -s -t 1 -n 1 -r key ;;
                    esac
                fi ;;
            [[:cntrl:]]|" ")
                ;;
            *)
                MON_KEY="$MON_KEY$key"
                printf '%s' "$key" ;;
        esac
    done
}

# ---------------------------------------------------------------- CPU
mon_cpu_draw() {
    local i
    mon_row "$(t K_cpu_chip)" "$CPU_NAME"
    mon_row "$(t K_cpu_cores)" "${CPU_TOPO:-$(printf "$(t K_cpu_threads)" "$CPU_PHYS" "$CPU_NCPU")}"
    mon_pct_row "$(t K_cpu_load)" "$CPU_BUSY" \
        "${C_MUTED}$(printf "$(t K_cpu_split)" "${CPU_USER:-?}" "${CPU_SYS:-?}")${C_RESET}"
    [[ -n "$CPU_LOAD" ]] && mon_row "$(t K_cpu_avg)" "$CPU_LOAD ${C_MUTED}$(t K_cpu_avg_v)${C_RESET}"

    section "$(t K_cpu_top)" "${C_HUE[CUR_G]}"
    printf '\n'
    for (( i = 0; i < ${#TOP_PCT[@]}; i++ )); do
        printf '  %s%6s%%%s  %s\n' "$C_BOLD" "${TOP_PCT[i]}" "$C_RESET" \
            "$(trunc_text "$(( W - 13 ))" "${TOP_CMD[i]}")"
    done
    printf '\n'
    note "$(t K_cpu_note)"
}
screen_mon_cpu() { mon_live cpu_read mon_cpu_draw 1; }

# ---------------------------------------------------------------- GPU
mon_gpu_draw() {
    local i
    if (( ${#GPU_MODEL[@]} == 0 )); then
        note "$(t K_gpu_none)"
        return 0
    fi
    for (( i = 0; i < ${#GPU_MODEL[@]}; i++ )); do
        (( i > 0 )) && printf '\n'
        mon_row "$(t K_gpu_model)" "${GPU_MODEL[i]:-?}"
        [[ -n "${GPU_CORES[i]}" ]] && mon_row "$(t K_gpu_cores)" "${GPU_CORES[i]}"
        mon_pct_row "$(t K_gpu_busy)" "${GPU_BUSY[i]}" ""
        [[ "${GPU_MEM[i]}" =~ ^[0-9]+$ ]] && mon_row "$(t K_gpu_mem)" "$(fmt_bytes "${GPU_MEM[i]}")"
    done
}
screen_mon_gpu() { mon_live gpu_read mon_gpu_draw 2; }

# ---------------------------------------------------------------- memory
mon_mem_draw() {
    local pct="" press color
    [[ "$MEM_USED" =~ ^[0-9]+$ ]] && (( MEM_TOTAL > 0 )) && pct=$(pct_of "$MEM_USED" "$MEM_TOTAL")
    (( ${pct:-0} > 100 )) && pct=100
    mon_pct_row "$(t K_mem_used)" "$pct" \
        "$(fmt_bytes "${MEM_USED:-0}") / $(fmt_bytes "$MEM_TOTAL")"
    case "$MEM_PRESSURE" in
        4) press="$(t K_press_4)"; color="$C_RED" ;;
        2) press="$(t K_press_2)"; color="$C_YELLOW" ;;
        *) press="$(t K_press_1)"; color="$C_GREEN" ;;
    esac
    mon_row "$(t K_mem_pressure)" "${color}${G_DOT}${C_RESET} $press"
    printf '\n'
    mon_row "$(t K_mem_app)" "$(fmt_bytes "${MEM_APP:-0}")"
    mon_row "$(t K_mem_wired)" "$(fmt_bytes "${MEM_WIRED:-0}")"
    mon_row "$(t K_mem_comp)" "$(fmt_bytes "${MEM_COMP:-0}")"
    mon_row "$(t K_mem_cached)" "$(fmt_bytes "${MEM_CACHED:-0}")"
    [[ -n "$SWAP_TOTAL" ]] && mon_row "$(t K_mem_swap)" \
        "$(fmt_bytes "$(( SWAP_USED * 1048576 ))") / $(fmt_bytes "$(( SWAP_TOTAL * 1048576 ))")"
    printf '\n'
    note "$(t K_mem_note)"
}

# The apps behind the total, on their own screen (1), titled by the
# breadcrumb: on Memory or Network the list would add about 11 rows, and
# mon_live stops refreshing a frame as tall as the window (Network was 21
# rows, 23 with the option; a 24-row window). Opening either screen runs
# neither top nor nettop. Research: docs/research/verification/top_processes.md.
mon_mem_draw_opt() {
    mon_mem_draw
    ui_item 1 "$(t K_mem_top)"
}

# mon_top_live <title key> <collect> <draw> <seconds> — a list screen, the
# title in the breadcrumb; q quits
mon_top_live() {
    local item="$CUR_ITEM"
    CUR_ITEM="$1"
    mon_live "$2" "$3" "$4"
    CUR_ITEM="$item"
    [[ "$MON_KEY" == [qQ] || "$MON_KEY" == __quit__ ]] && ui_quit
    return 0
}

# mon_mem_top_draw — the 5 apps using the most memory (top_apps)
mon_mem_top_draw() {
    local i
    case "$TOP_OK" in
        0) note "$(t K_mon_top_none)"; return 0 ;;
        2) note "$(t K_mon_top_unread)"; return 0 ;;
    esac
    for (( i = 0; i < ${#TOP_PCT[@]}; i++ )); do
        top_app_row "$(fmt_bytes "${TOP_PCT[i]}")" "" "${TOP_CMD[i]}" "${TOP_N[i]}"
    done
    (( ${#TOP_PCT[@]} == 0 )) && ok "$(t K_aw_none)"
    printf '\n'
    note "$(t K_mem_top_note)"
}
mon_mem_top_read() { top_read mem; }

screen_mon_mem() {
    while :; do
        mon_live mem_read mon_mem_draw_opt 2 K_mon_opt
        case "$MON_KEY" in
            1) mon_top_live K_mem_top mon_mem_top_read mon_mem_top_draw 3 ;;
            q|Q|__quit__) ui_quit ;;
            *) return 0 ;;
        esac
    done
}

# ---------------------------------------------------------------- battery
mon_batt_rows() {
    local state cond
    case "$BATT_STATE" in
        charging*)       state="$(t K_bat_charging)" ;;
        discharging*)    state="$(t K_bat_discharging)" ;;
        charged*)        state="$(t K_bat_charged)" ;;
        "AC attached"*)  state="$(t K_bat_hold)" ;;
        finishing*)      state="$(t K_bat_finishing)" ;;
        *)               state="$BATT_STATE" ;;
    esac
    [[ -n "$BATT_LEFT" ]] && state+=" ${C_MUTED}$G_SEP $(printf "$(t K_bat_left)" "$BATT_LEFT")${C_RESET}"
    mon_pct_row "$(t K_bat_charge)" "$BATT_PCT" "" up
    mon_row "$(t K_bat_state)" "$state"
    printf '\n'
    if [[ -n "${BATT_HEALTH:-}" ]]; then
        mon_pct_row "$(t K_bat_health)" "$BATT_HEALTH" "" up
    fi
    case "${BATT_COND:-}" in
        "") ;;
        Normal) mon_row "$(t K_bat_cond)" "${C_GREEN}${G_DOT}${C_RESET} $(t K_bat_normal)" ;;
        *)      mon_row "$(t K_bat_cond)" "${C_YELLOW}${G_DOT}${C_RESET} $BATT_COND" ;;
    esac
    [[ -n "$BATT_CYCLES" ]] && mon_row "$(t K_bat_cycles)" "$BATT_CYCLES${BATT_CYCLES_MAX:+ / $BATT_CYCLES_MAX}"
    [[ -n "$BATT_TEMP" ]] && mon_row "$(t K_bat_temp)" "$BATT_TEMP °C"
    return 0
}

mon_batt_draw() {
    mon_batt_rows
    printf '\n'
    note "$(t K_bat_note)"
}
screen_mon_batt() { mon_live batt_read mon_batt_draw 5; }

# ---------------------------------------------------------------- disk
mon_disk_draw() {
    local pct=""
    [[ "$DISK_USED" =~ ^[0-9]+$ ]] && (( DISK_TOTAL > 0 )) && pct=$(pct_of "$DISK_USED" "$DISK_TOTAL")
    mon_pct_row "$(t K_disk_used)" "$pct" \
        "$(fmt_bytes "${DISK_USED:-0}" 1000) / $(fmt_bytes "${DISK_TOTAL:-0}" 1000)"
    mon_row "$(t K_disk_free)" "$(fmt_bytes "${DISK_FREE:-0}" 1000)"
    [[ -n "$DISK_FS" ]] && mon_row "$(t K_disk_fs)" "$DISK_FS"
    case "$DISK_SMART" in
        Verified) mon_row "SMART" "${C_GREEN}${G_DOT}${C_RESET} $(t K_disk_ok)" ;;
        Failing)  mon_row "SMART" "${C_RED}${G_DOT}${C_RESET} $(t K_disk_failing)" ;;
        "")       ;;
        *)        mon_row "SMART" "${C_MUTED}$DISK_SMART${C_RESET}" ;;
    esac
    printf '\n'
    note "$(t K_disk_note)"
}
screen_mon_disk() { mon_live disk_read mon_disk_draw 5; }

# ---------------------------------------------------------------- network
# Throughput is the counter difference over one second: bash 3.2 counts time
# only in whole seconds, so the time between two refreshes is not known.
mon_net_collect() {
    local rx tx
    net_read
    NET_RATE_RX=""; NET_RATE_TX=""
    [[ "$NET_RX" =~ ^[0-9]+$ ]] || return 0
    rx="$NET_RX"; tx="$NET_TX"
    # Only the counters again, so the window stays one second long.
    sleep 1
    net_bytes
    [[ "$NET_RX" =~ ^[0-9]+$ ]] || return 0
    NET_RATE_RX=$(( NET_RX - rx ))
    NET_RATE_TX=$(( NET_TX - tx ))
    (( NET_RATE_RX < 0 )) && NET_RATE_RX=0
    (( NET_RATE_TX < 0 )) && NET_RATE_TX=0
    return 0
}

# mon_net_draw_basic — the connection rows; 1 when there is no connection
mon_net_draw_basic() {
    if [[ -z "$NET_IF" ]]; then
        note "$(t K_net_none)"
        return 1
    fi
    mon_row "$(t K_net_if)" "${NET_PORT:+$NET_PORT }${C_MUTED}($NET_IF)${C_RESET}"
    [[ -n "$NET_IP" ]] && mon_row "$(t K_net_ip)" "$NET_IP"
    [[ -n "$NET_GW" ]] && mon_row "$(t K_net_gw)" "$NET_GW"
    if [[ -n "$NET_SSID" ]]; then
        mon_row "$(t K_net_ssid)" "$NET_SSID"
    elif [[ "$NET_PORT" == Wi-Fi* ]]; then
        mon_row "$(t K_net_ssid)" "${C_MUTED}$(t K_net_ssid_hidden)${C_RESET}"
    fi
    return 0
}

mon_net_draw() {
    mon_net_draw_basic || return 0
    printf '\n'
    if [[ -n "$NET_RATE_RX" ]]; then
        mon_row "$(t K_net_down)" "$(fmt_bytes "$NET_RATE_RX" 1000)/s"
        mon_row "$(t K_net_up)" "$(fmt_bytes "$NET_RATE_TX" 1000)/s"
    else
        mon_row "$(t K_net_down)" "${C_MUTED}…${C_RESET}"
        mon_row "$(t K_net_up)" "${C_MUTED}…${C_RESET}"
    fi
}

# The processes on their own screen (1), as for Memory.
mon_net_draw_opt() {
    mon_net_draw
    ui_item 1 "$(t K_net_top)"
}

# mon_net_top_draw — the 5 processes that moved the most bytes in one
# second (net_top_read): received, sent, name.
mon_net_top_draw() {
    local i
    case "$NTOP_OK" in
        0) note "$(t K_mon_top_none)"; return 0 ;;
        2) note "$(t K_mon_top_unread)"; return 0 ;;
    esac
    if (( ${#NTOP_CMD[@]} == 0 )); then
        ok "$(t K_net_top_none)"
    else
        printf '  %s%s  %s%s\n' "$C_MUTED" "$(top_cell "$(t K_net_down)")" "$(top_cell "$(t K_net_up)")" "$C_RESET"
        for (( i = 0; i < ${#NTOP_CMD[@]}; i++ )); do
            top_app_row "$(fmt_bytes "${NTOP_IN[i]}" 1000)/s" "$(fmt_bytes "${NTOP_OUT[i]}" 1000)/s" "${NTOP_CMD[i]}"
        done
    fi
    printf '\n'
    note "$(t K_net_top_note)"
}

screen_mon_net() {
    while :; do
        mon_live mon_net_collect mon_net_draw_opt 1 K_mon_opt
        case "$MON_KEY" in
            1) mon_top_live K_net_top net_top_read mon_net_top_draw 1 ;;
            q|Q|__quit__) ui_quit ;;
            *) return 0 ;;
        esac
    done
}

# ---------------------------------------------------------------- temperature
mon_therm_collect() {
    therm_read
    sensors_read
    (( ${#SENS_G[@]} == 0 && PLAT_BATT == 1 )) && batt_read
    return 0
}

# mon_temp_row <group letter> <values> — "max 55 °C · avg 52 °C", then every
# reading under it when there are several.
mon_temp_row() {
    local g="$1" vals="$2" max avg n all i
    # n counts readings, all counts sensors; "-" is a sensor without one.
    read -r max avg n all <<< "$(awk '{ s = 0; c = 0; m = -1
        for (i = 1; i <= NF; i++) if ($i != "-") { s += $i; c++; if ($i > m) m = $i }
        if (c) printf "%.0f %.0f %d %d", m, s / c, c, NF; else printf "- - 0 %d", NF }' <<< "$vals")"
    if (( n == 0 )); then
        mon_row "$(t "K_tp_$g")" "${C_MUTED}–${C_RESET}"
    elif (( all > 1 )); then
        mon_row "$(t "K_tp_$g")" "$(printf "$(t K_tp_maxavg)" "$max" "$avg")"
        wrap_text "$(( W - MON_COL ))" "$(awk '{ for (i = 1; i <= NF; i++) printf "%s%s", (i > 1 ? " " : ""), ($i == "-" ? "–" : sprintf("%.0f", $i)) }' <<< "$vals")"
        for (( i = 0; i < ${#WRAPPED[@]}; i++ )); do
            printf '%*s%s%s%s\n' "$MON_COL" '' "$C_MUTED" "${WRAPPED[i]}" "$C_RESET"
        done
    else
        mon_row "$(t "K_tp_$g")" "$max °C"
    fi
}

# therm_lvl <level> — TH_C and TH_N, the colour and name of a thermal
# pressure level: never green (0 is also what macOS reports without a
# level), yellow for Moderate and Heavy, red above. Names are macOS's own,
# as powermetrics prints them.
therm_lvl() {
    TH_C=$C_MUTED
    case "$1" in
        0) TH_N=Nominal ;;
        1) TH_C=$C_YELLOW; TH_N=Moderate ;;
        2) TH_C=$C_YELLOW; TH_N=Heavy ;;
        3) TH_C=$C_RED; TH_N=Trapping ;;
        4) TH_C=$C_RED; TH_N=Sleeping ;;
        *) TH_N=$(printf "$(t K_th_press_odd)" "$1") ;;
    esac
}

# therm_rows [full] — the heat rows of Temperature and Quick check (after
# therm_read). pmset's own state when it gave one; the pressure level when
# macOS reports one, in place of "no heat level" or when it is not Nominal.
# full adds the load advice when not Great and the highest level seen
# when it is above the level now (Temperature).
# TH_ROWS is 1 when a level was shown (the note that explains it follows).
# Research: docs/research/verification/thermal_pressure.md.
therm_rows() {
    TH_ROWS=0
    # Green only when nothing says otherwise: pmset's full speed beside a
    # Heavy level shows the level alone.
    if [[ -n "$THERM_LIMIT" ]] && (( THERM_LIMIT < 100 )); then
        mon_row "$(t K_th_state)" "$(st "$C_YELLOW" "$(printf "$(t K_th_limit)" "$THERM_LIMIT")")"
    elif (( THERM_PM == 1 )); then
        (( THERM_OK == 1 )) && mon_row "$(t K_th_state)" "$(st "$C_GREEN" "$(t K_th_ok)")"
    elif (( THERM_PM == 0 )); then
        mon_row "$(t K_th_state)" "$(st "$C_YELLOW" "$(t K_th_warn)")"
    elif [[ -z "$THERM_PRESS" ]]; then
        mon_row "$(t K_th_state)" "$(st "$C_MUTED" "$(t K_th_unknown)")"
    fi
    if [[ -n "$THERM_PRESS" ]] && { (( THERM_PM == 2 )) || [[ "$THERM_PRESS" != 0 ]]; }; then
        therm_lvl "$THERM_PRESS"
        # Said as macOS's word, not as a fact about the Mac: 0 is also what
        # macOS reports without a level.
        [[ "$THERM_PRESS" == [01234] ]] && TH_N=$(printf "$(t K_th_press_val)" "$TH_N")
        mon_row "$(t K_th_press)" "$(st "$TH_C" "$TH_N")"
        TH_ROWS=1
    fi
    [[ "${1:-}" == full ]] || return 0
    # The advisory only when it is not Great: Great proves nothing.
    [[ "$THERM_LOAD" == OK || "$THERM_LOAD" == Bad ]] \
        && mon_row "$(t K_th_load)" "$(st "$C_YELLOW" "$THERM_LOAD")"
    # The peak only when it says more than the row above.
    if [[ "$THERM_PEAK" == [1234] ]] \
        && { [[ "$THERM_PRESS" != [01234] ]] || (( THERM_PEAK > THERM_PRESS )); }; then
        therm_lvl "$THERM_PEAK"
        mon_row "$(t K_th_peak)" "$(st "$TH_C" "$TH_N")"
        TH_ROWS=1
    fi
    return 0
}

mon_therm_draw() {
    local i
    therm_rows full

    if (( ${#SENS_G[@]} > 0 )); then
        section "$(t K_tp_temps)" "${C_HUE[CUR_G]}"
        printf '\n'
        for (( i = 0; i < ${#SENS_G[@]}; i++ )); do
            mon_temp_row "${SENS_G[i]}" "${SENS_V[i]}"
        done
    elif (( PLAT_BATT == 1 )) && [[ -n "$BATT_TEMP" ]]; then
        printf '\n'
        mon_row "$(t K_bat_temp)" "$BATT_TEMP °C"
    fi

    if (( ${#FAN_AC[@]} > 0 )); then
        section "$(t K_tp_fans)" "${C_HUE[CUR_G]}"
        printf '\n'
        for (( i = 0; i < ${#FAN_AC[@]}; i++ )); do
            if [[ "${FAN_AC[i]}" =~ ^[0-9]+$ ]] && (( FAN_AC[i] > 0 )); then
                mon_row "$(printf "$(t K_tp_fan)" "$(( i + 1 ))")" \
                    "${FAN_AC[i]} rpm$([[ -n "${FAN_MN[i]}" && -n "${FAN_MX[i]}" ]] && printf ' %s(%s–%s)%s' "$C_MUTED" "${FAN_MN[i]}" "${FAN_MX[i]}" "$C_RESET")"
            else
                mon_row "$(printf "$(t K_tp_fan)" "$(( i + 1 ))")" "${C_MUTED}$(t K_tp_fan_off)${C_RESET}"
            fi
        done
    fi
    printf '\n'
    (( TH_ROWS == 1 )) && note "$(t K_th_press_note)"
    note "$(t K_th_note)"
    printf '\n'
    ui_item 1 "$(t K_th_more)"
}

# powermetrics needs root: Apple silicon has only a thermal pressure level,
# Intel adds CPU die temperature and fan speed from the SMC.
mon_therm_detail() {
    local sampler=thermal rc
    [[ "$PLAT_ARCH" == intel ]] && sampler=smc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_th_measure)" sudo -n powermetrics -n 1 -i 1000 --samplers "$sampler"
    rc=$?
    if (( rc == 0 )); then
        printf '\n'
        grep -E 'pressure level|die temperature|Fan:' "$TASK_LOG" | while IFS= read -r line; do
            mon_row "${line%%:*}" "${line#*: }"
        done
    fi
    act_result "$rc" K_act_run "$(t K_done)"
}

screen_mon_therm() {
    SENS_LAST=""   # nothing kept from an earlier visit
    while :; do
        mon_live mon_therm_collect mon_therm_draw 3 K_mon_opt
        case "$MON_KEY" in
            1) mon_therm_detail ;;
            q|Q|__quit__) ui_quit ;;
            *) return 0 ;;
        esac
    done
}

# ---------------------------------------------------------------- slow or hot
finding() { # finding <colour> <text> — a dot, then text wrapped under itself
    local i
    wrap_text "$(( W - 4 ))" "$2"
    printf '  %s%s%s %s\n' "$1" "$G_DOT" "$C_RESET" "${WRAPPED[0]}"
    for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
        printf '    %s\n' "${WRAPPED[i]}"
    done
}

# Explains the usual suspects instead of only listing numbers. Never suggests
# killing a system process: "quit it" is only for apps, and for the pages of
# Safari and others, which WebKit runs outside their app.
slow_explain() { # slow_explain <command> <path of its program> — prints an i18n key
    case "$1" in
        # Cooling the Mac is one of its jobs: the reason only when macOS reports heat.
        kernel_task) (( THERM_OK == 0 )) && printf K_slow_p_kernel || printf K_slow_p_core ;;
        WindowServer)                                 printf K_slow_p_ws ;;
        mds|mds_stores|mdworker*|corespotlightd)      printf K_slow_p_spot ;;
        photoanalysisd|mediaanalysisd)                printf K_slow_p_photos ;;
        fileproviderd|bird|cloudd)                    printf K_slow_p_cloud ;;
        backupd*)                                     printf K_slow_p_tm ;;
        softwareupdated)                              printf K_slow_p_update ;;
        *)  case "$2" in
                */com.apple.WebKit.*)               printf K_slow_p_app ;;
                /System/Library/*|/Library/Apple/*) printf K_slow_p_sys ;;
                *.app/*)                            printf K_slow_p_app ;;
                *)                                  printf K_slow_p_sys ;;
            esac ;;
    esac
}

mon_slow_collect() { cpu_read; mem_read; disk_read; therm_read; }

mon_slow_draw() {
    local i n=0 key pct d h m free_pct=100

    section "$(t K_slow_found)" "${C_HUE[CUR_G]}"
    printf '\n'
    for (( i = 0; i < ${#TOP_PCT[@]}; i++ )); do
        pct="${TOP_PCT[i]%.*}"
        (( pct >= 50 )) || continue
        key=$(slow_explain "${TOP_CMD[i]}" "${TOP_PATH[i]:-}")
        printf '  %s%s%s %s%s%s  %s%%\n' "$C_YELLOW" "$G_DOT" "$C_RESET" \
            "$C_BOLD" "$(trunc_text "$(( W - 14 ))" "${TOP_CMD[i]}")" "$C_RESET" "${TOP_PCT[i]}"
        note "$(t "$key")"
        n=$(( n + 1 ))
    done

    if [[ "$MEM_PRESSURE" == 2 || "$MEM_PRESSURE" == 4 ]]; then
        finding "$C_YELLOW" "$(t K_slow_mem)"
        n=$(( n + 1 ))
    fi
    [[ "$DISK_FREE" =~ ^[0-9]+$ ]] && (( DISK_TOTAL > 0 )) && free_pct=$(( DISK_FREE * 100 / DISK_TOTAL ))
    if (( free_pct < 10 )); then
        finding "$C_YELLOW" "$(printf "$(t K_slow_disk)" "$(fmt_bytes "$DISK_FREE" 1000)")"
        n=$(( n + 1 ))
    fi
    if (( THERM_OK == 0 )); then
        finding "$C_YELLOW" "$(t K_slow_hot)"
        n=$(( n + 1 ))
    fi
    read -r d h m <<< "$(sys_uptime)"
    if [[ "${d:-0}" =~ ^[0-9]+$ ]] && (( d >= 14 )); then
        finding "$C_BLUE" "$(printf "$(t K_slow_uptime)" "$d")"
        n=$(( n + 1 ))
    fi
    (( n == 0 )) && ok "$(t K_slow_none)"

    printf '\n'
    note "$(t K_slow_note)"
}

screen_mon_slow() {
    mon_live mon_slow_collect mon_slow_draw 3
    [[ "$MON_KEY" == [qQ] || "$MON_KEY" == __quit__ ]] && ui_quit
    return 0
}
