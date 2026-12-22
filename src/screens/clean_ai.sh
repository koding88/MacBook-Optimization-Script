# shellcheck shell=bash
# clean_ai.sh — Cleanup › AI models: what local AI tools downloaded and what
# coding agents keep, with its size. Models are deleted only by the tool's
# own command (ollama rm, hf cache rm), as the user, after a list where
# nothing is picked and a warning that it cannot be undone: a deleted model
# must be downloaded again, so nothing is saved and there is no Undo. The
# rest (PyTorch Hub, Whisper, LM Studio, Claude Code, Codex) is only
# measured, with the way to remove it named
# (docs/research/verification/ai_models.md).

# ai_kb <folder> — its size in KB; 1 when it is missing or a link (du -P
# would measure the link, not the models behind it); 2, as cl_kb, when du
# could read only part of it
ai_kb() {
    [[ -n "$1" && -d "$1" && ! -L "$1" ]] || return 1
    cl_kb "$1"
}

# ai_where <folder> — "<size> · <folder>", or why it has no size
ai_where() {
    local kb rc p
    [[ -n "$1" ]] || { t K_ai_r_path; return 0; }
    p=$(cc_disp "$(tilde "$1")")
    if [[ -L "$1" ]]; then
        printf "$(t K_ai_link)" "$p"
    elif [[ ! -d "$1" ]]; then
        printf "$(t K_ai_none)" "$p"
    else
        kb=$(cl_kb "$1"); rc=$?
        printf '%s %s %s' "$(cc_kb_size "$kb" "$(( rc == 2 ? 1 : 0 ))")" "$G_SEP" "$p"
    fi
}

# ai_abs <path> — the path when it is a full one, else nothing: a path
# relative to some other program's folder is not guessed
ai_abs() { [[ "$1" == /* ]] && printf '%s' "$1"; return 0; }

# ---------------------------------------------------------------- Ollama
# The server's folder: OLLAMA_MODELS of this shell, then the one launchd
# gives apps (Ollama's FAQ sets it with launchctl setenv), then Ollama's
# default (ai_models.md §1).
ai_ol_dir() {
    local p="${OLLAMA_MODELS:-}"
    [[ -n "$p" ]] || p=$(launchctl getenv OLLAMA_MODELS 2>/dev/null | tail -n 1)
    [[ -n "$p" ]] || p="$HOME/.ollama/models"
    ai_abs "$p"
}

# ai_ol_url — the server's address from OLLAMA_HOST, read as Ollama reads
# it (no scheme: http and port 11434; http:// 80; https:// 443), but only for
# this Mac: 127.0.0.1, localhost, [::1], 0.0.0.0 or no host. 1 for any other
# host, for a path (what answers there may pass it on to another computer) or
# a form macopt does not know, so a model on another computer is never
# deleted while a folder here is measured. The ollama commands are given this
# address too: a proxy variable would send 0.0.0.0 elsewhere.
ai_ol_url() {
    local h="${OLLAMA_HOST:-}" sch=http port=11434 host
    case "$h" in
        http://*)  h=${h#http://}; port=80 ;;
        https://*) h=${h#https://}; sch=https; port=443 ;;
        *://*)     return 1 ;;
    esac
    h=${h%/}
    [[ "$h" =~ ^(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])?(:([0123456789]{1,5}))?$ ]] || return 1
    host=${BASH_REMATCH[1]}
    [[ -n "${BASH_REMATCH[3]}" ]] && port=$(( 10#${BASH_REMATCH[3]} ))
    (( port >= 1 && port <= 65535 )) || return 1
    [[ -z "$host" || "$host" == 0.0.0.0 ]] && host=127.0.0.1
    printf '%s://%s:%s' "$sch" "$host" "$port"
}

# ai_ol_up — the server answers GET /api/version. Asked over HTTP, never
# with the ollama command: "ollama ls" or "rm" with no server opens the
# Ollama app (checkServerHeartbeat, ai_models.md §1). No proxy: a proxy
# variable must not send localhost elsewhere.
ai_ol_up() {
    local u
    u=$(ai_ol_url) || return 1
    curl --noproxy '*' -s -m 2 "$u/api/version" 2>/dev/null < /dev/null | grep -q '"version"'
}

# ai_ol_parse <ollama ls output> — AI_ID[] names, AI_SZ[] sizes as Ollama
# prints them. 1 when the header or a name is not what macopt knows: then
# nothing from it is offered.
ai_ol_parse() {
    local l nm id s1 s2 first=1
    AI_ID=(); AI_SZ=()
    while IFS= read -r l; do
        if (( first == 1 )); then
            [[ "$l" =~ ^NAME[[:space:]]+ID[[:space:]]+SIZE ]] || return 1
            first=0; continue
        fi
        [[ -n "${l//[[:space:]]/}" ]] || continue
        read -r nm id s1 s2 _ <<< "$l"
        [[ "$nm" =~ ^[A-Za-z0123456789][A-Za-z0123456789._:/-]*$ ]] || return 1
        AI_ID[${#AI_ID[@]}]="$nm"
        if [[ "$s1" == - ]]; then
            AI_SZ[${#AI_SZ[@]}]="$(t K_ai_cloud)"
        elif [[ "$s1" =~ ^[0123456789.]+$ && "$s2" =~ ^[KMGTP]?B$ ]]; then
            AI_SZ[${#AI_SZ[@]}]="$s1 $s2"
        else
            AI_SZ[${#AI_SZ[@]}]="?"
        fi
    done <<< "$1"
    (( first == 0 ))
}

# ai_ol_gone <name> — read back: the server no longer lists it
ai_ol_gone() {
    local out n
    ai_ol_up || { t K_ai_ol_stopped; printf '\n'; return 1; }
    out=$(dc_in_limit 60 env OLLAMA_HOST="$(ai_ol_url)" ollama ls 2>/dev/null) || return 1
    ai_ol_parse "$out" || { printf "$(t K_ai_odd)\n" "ollama ls"; return 1; }
    for n in ${AI_ID[@]+"${AI_ID[@]}"}; do
        [[ "$n" == "$1" ]] && { printf "$(t K_ai_still)\n" "$1"; return 1; }
    done
    return 0
}

# ---------------------------------------------------------------- Hugging Face
# ai_hf_ok — this hf has "cache rm" with --dry-run, --yes and --cache-dir
# (the preview, no question on a closed stdin, the folder shown)
ai_hf_ok() {
    local h
    h=$(dc_in_limit 30 env HF_HUB_DISABLE_UPDATE_CHECK=1 hf cache rm --help 2>/dev/null) || return 1
    grep -q -- '--dry-run' <<< "$h" && grep -q -- '--yes' <<< "$h" && grep -q -- '--cache-dir' <<< "$h"
}

# ai_hf_parse <hf cache ls output> — AI_ID[] repo IDs (model/org/name),
# AI_SZ[] hf's sizes: the rows from the header (and the dashes under it,
# which the "agent" list does not have) to the first blank or "Found" line.
# 1 when there is no header or a row is not an ID macopt knows. For an empty
# folder hf prints one sentence alone, another one before 1.11.
ai_hf_parse() {
    local l id sz rest st=0
    AI_ID=(); AI_SZ=()
    case "${1%%$'\n'*}" in "No results found."|"No cached repositories found.") return 0 ;; esac
    while IFS= read -r l; do
        case $st in
            0) [[ "$l" =~ ^ID[[:space:]]+SIZE ]] && st=1
               [[ "$l" == id$'\t'size* ]] && st=2 ;;
            1) [[ "$l" =~ ^-+[-[:space:]]*$ ]] || return 1
               st=2 ;;
            2) [[ -z "${l//[[:space:]]/}" || "$l" == Found* ]] && break
               read -r id sz rest <<< "$l"
               [[ "$id" =~ ^[a-z]+/[A-Za-z0123456789._-]+(/[A-Za-z0123456789._-]+)?$ ]] || return 1
               [[ "$sz" =~ ^[0123456789.]+[KMGTP]?B?$ ]] || sz="?"
               AI_ID[${#AI_ID[@]}]="$id"; AI_SZ[${#AI_SZ[@]}]="$sz" ;;
        esac
    done <<< "$1"
    (( st == 2 ))
}

# ai_hf_ls <folder> — hf cache ls of that folder; never its update check.
# Its "agent" list has tabs between the columns and no ID cut; the one for
# people cuts a long ID ("...8B-In..."). hf before 1.11 refuses that option
# (exit code 2) and has only the one for people, not cut there but with
# colour codes, even into a pipe, unless NO_COLOR is set.
ai_hf_ls() {
    local c=(env NO_COLOR=1 HF_HUB_DISABLE_UPDATE_CHECK=1 hf cache ls --cache-dir "$1") rc=0
    dc_in_limit 120 "${c[@]}" --format agent 2>/dev/null || rc=$?
    (( rc == 2 )) || return "$rc"
    dc_in_limit 120 "${c[@]}" 2>/dev/null
}

# ai_hf_gone <folder> <id>... — read back: hf no longer lists them. hf cache
# rm passes over an ID it does not find without an error.
ai_hf_gone() {
    local out d="$1" n m rc=0
    shift
    out=$(ai_hf_ls "$d") || return 1
    ai_hf_parse "$out" || { printf "$(t K_ai_odd)\n" "hf cache ls"; return 1; }
    for n in "$@"; do
        for m in ${AI_ID[@]+"${AI_ID[@]}"}; do
            [[ "$m" == "$n" ]] && { printf "$(t K_ai_still)\n" "$n"; rc=1; }
        done
    done
    return "$rc"
}

# ai_purge_ok — "claude purge --help" is purge's own help, with --dry-run
ai_purge_ok() {
    local h
    h=$(dc_in_limit 10 claude purge --help 2>/dev/null) || return 1
    grep -q 'claude purge' <<< "$h" && grep -q -- '--dry-run' <<< "$h"
}

# ---------------------------------------------------------------- the screen
# ai_line <n|s> <text> — a row of the "size only" part: a name, or a line under it
ai_line() { AI_RL[${#AI_RL[@]}]="$1|$2"; }

ai_read() {
    local rc d c
    AI_RL=()
    AI_OD=$(ai_ol_dir); AI_OW=""
    if ! dc_tool ollama; then
        AI_OW=$(printf "$(t K_why_cmd)" ollama)
    elif ! ai_ol_url > /dev/null; then
        AI_OW=$(t K_ai_r_remote)
    elif ! ai_ol_up; then
        AI_OW=$(t K_ai_r_off)
    fi

    AI_HD=$(dc_hf_dir); AI_HW=""
    dc_tool hf; rc=$?
    if (( rc != 0 )); then
        AI_HW=$(printf "$(t K_why_cmd)" hf)
    elif [[ -z "$AI_HD" ]]; then
        AI_HW=$(t K_ai_r_path)
    elif [[ ! -d "$AI_HD" ]]; then
        AI_HW=$(t K_dc_r_none)
    elif ! ai_hf_ok; then
        AI_HW=$(t K_dc_r_old)
    fi

    c="${XDG_CACHE_HOME:-$HOME/.cache}"
    ai_line n "$(t K_ai_n_torch)"
    ai_line s "$(ai_where "$(ai_abs "${TORCH_HOME:-$c/torch}/hub")")"
    ai_line s "$(t K_ai_h_files)"
    ai_line n "$(t K_ai_n_whisper)"
    ai_line s "$(ai_where "$(ai_abs "$c/whisper")")"
    ai_line s "$(t K_ai_h_files)"
    # Only third-party pages name these two folders: the first that exists
    # is shown, both when neither does.
    ai_line n "$(t K_ai_n_lms)"
    if [[ -e "$HOME/.lmstudio/models" ]]; then
        ai_line s "$(ai_where "$HOME/.lmstudio/models")"
    elif [[ -e "$HOME/.cache/lm-studio/models" ]]; then
        ai_line s "$(ai_where "$HOME/.cache/lm-studio/models")"
    else
        ai_line s "$(ai_where "$HOME/.lmstudio/models")"
        ai_line s "$(ai_where "$HOME/.cache/lm-studio/models")"
    fi
    ai_line s "$(t K_ai_h_lms)"
    ai_line n "$(t K_ai_n_xet)"
    ai_line s "$(ai_where "$(ai_abs "${HF_XET_CACHE:-${HF_HOME:-$c/huggingface}/xet}")")"
    ai_line s "$(t K_ai_h_xet)"

    d=$(ai_abs "${CLAUDE_CONFIG_DIR:-$HOME/.claude}")
    ai_line n "$(t K_ai_n_claude)"
    ai_line s "$(ai_where "${d:+$d/projects}")"
    ai_line s "$(ai_where "${d:+$d/file-history}")"
    ai_line s "$(t K_ai_h_claude)"
    # claude purge came with 2.1.288 (claude project purge before): named
    # only when this claude has it, and only its --dry-run. No claude at
    # all is said as such, not as a version too old.
    if ! dc_tool claude; then
        ai_line s "$(printf "$(t K_why_cmd)" claude)"
    elif ai_purge_ok; then
        ai_line s "$(t K_ai_c_purge)"
        ai_line s "$(t K_ai_h_purge)"
    else
        ai_line s "$(t K_ai_h_nopurge)"
    fi

    d=$(ai_abs "${CODEX_HOME:-$HOME/.codex}")
    ai_line n "$(t K_ai_n_codex)"
    ai_line s "$(ai_where "${d:+$d/sessions}")"
    ai_line s "$(ai_where "${d:+$d/archived_sessions}")"
    ai_line s "$(t K_ai_h_codex)"
}

# ai_row <number> <name key> <desc key> <why off> <folder> [line when off]
ai_row() {
    if [[ -z "$4" ]]; then
        ui_item "$1" "$(t "$2")" "$(t "$3")"
    else
        ui_item_off "$G_SEP" "$(t "$2")" "$4"
    fi
    cc_sub "$(ai_where "$5")"
    [[ -n "$4" && -n "${6:-}" ]] && cc_sub "$6"
    return 0
}

ai_draw() {
    local l off=""
    act_open "$(t K_ai_body)"
    [[ "$AI_OW" == "$(t K_ai_r_off)" ]] && off=$(t K_ai_ol_open)
    ai_row 1 K_ai_n_ol K_ai_d_ol "$AI_OW" "$AI_OD" "$off"
    ai_row 2 K_ai_n_hf K_ai_d_hf "$AI_HW" "$AI_HD"
    printf '\n'
    section "$(t K_ai_only)" "${C_HUE[CUR_G]}"
    printf '\n'
    for l in ${AI_RL[@]+"${AI_RL[@]}"}; do
        case "$l" in
            n\|*) printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "${l#n|}")" ;;
            *)    cc_sub "${l#s|}" ;;
        esac
    done
    printf '\n'
    finding "$C_RED" "$(t K_ai_gone)"
}

screen_ai() {
    local scan=1
    while :; do
        if (( scan == 1 )); then
            cc_wait
            ai_read
            scan=0
        fi
        ai_draw
        printf '\n'
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            1) [[ -z "$AI_OW" ]] && { ai_ol; scan=1; } ;;
            2) [[ -z "$AI_HW" ]] && { ai_hf; scan=1; } ;;
        esac
    done
}

# ai_stop <text> — nothing ran
ai_stop() { act_open ""; act_cancel "$1"; }

# ai_pick <body> — AI_ID/AI_SZ as a list; CL_PICK what was typed. 1 on back.
ai_pick() {
    local i j n
    while :; do
        act_open "$1"
        finding "$C_RED" "$(t K_ai_gone)"
        printf '\n'
        # A long name is wrapped, never cut: two names may differ at the end.
        for (( i = 0; i < ${#AI_ID[@]}; i++ )); do
            # The key is [n]: one cell more for each digit past the first.
            n=$(( i + 1 ))
            wrap_text "$(( W - 6 - ${#n} ))" "${AI_ID[i]}"
            ui_item "$n" "${WRAPPED[0]}"
            for (( j = 1; j < ${#WRAPPED[@]}; j++ )); do
                printf '       %s%s%s\n' "$C_BOLD" "${WRAPPED[j]}" "$C_RESET"
            done
            cc_sub "${AI_SZ[i]}"
        done
        cc_hint
        cc_bad_note
        printf '\n'
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 1 ;;
            q|Q|__quit__) ui_quit ;;
            *) cl_pick "${#AI_ID[@]}" "$REPLY" && return 0
               CC_BAD=1 ;;
        esac
    done
}

# ai_will — the picked IDs, under "Will be deleted for good"; AI_PICKED[] them
ai_will() {
    local j
    AI_PICKED=()
    act_open ""
    section "$(t K_cc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for j in "${CL_PICK[@]}"; do
        AI_PICKED[${#AI_PICKED[@]}]="${AI_ID[j]}"
        finding "$C_MUTED" "${AI_ID[j]} $G_SEP ${AI_SZ[j]}"
    done
    printf '\n'
}

# ai_ask — the warning, then y/n; act_cancel on anything but y
ai_ask() {
    finding "$C_RED" "$(t K_ai_gone)"
    ui_confirm && return 0
    act_cancel "$(t K_cancelled)"
    return 1
}

# ai_done <rc> <KB before> <KB after> <ai_kb rc before> <ai_kb rc after> —
# measured, never added up from the tools' own sizes (Ollama layers and
# Hugging Face files are shared); a folder du read only in part is a minimum
ai_done() {
    local pb=0 pa=0
    (( $4 == 2 )) && pb=1
    (( $5 == 2 )) && pa=1
    printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$(cc_kb_size "$2" "$pb") → $(cc_kb_size "$3" "$pa")")" "$C_RESET"
    if [[ "$2" =~ ^[0123456789]+$ && "$3" =~ ^[0123456789]+$ ]]; then
        if (( pb + pa > 0 )); then
            cc_result "$1" K_act_run "$(cl_size "$(( $2 > $3 ? $2 - $3 : 0 ))")" "$(t K_ai_partial)"
        else
            cc_result "$1" K_act_run "$(cl_size "$(( $2 > $3 ? $2 - $3 : 0 ))")"
        fi
    else
        act_result "$1" K_act_run "$(t K_ai_unmeasured)"
    fi
}

ai_ol() {
    local out rc r=0 k n b a pb pa
    cc_wait
    ai_ol_up || { ai_stop "$(t K_ai_ol_off)"; return 0; }
    out=$(dc_in_limit 60 env OLLAMA_HOST="$(ai_ol_url)" ollama ls 2>/dev/null)
    rc=$?
    (( rc == 0 )) || { ai_stop "$(printf "$(t K_ai_list_fail)" "ollama ls")"; return 0; }
    ai_ol_parse "$out" || { ai_stop "$(printf "$(t K_ai_odd)" "ollama ls")"; return 0; }
    (( ${#AI_ID[@]} > 0 )) || { ai_stop "$(t K_ai_empty)"; return 0; }
    ai_pick "$(t K_ai_ol_body)" || return 0
    ai_will
    ai_ask || return 0
    printf '\n'
    b=$(ai_kb "$AI_OD"); pb=$?
    # One model per command: ollama rm stops at the first error.
    for n in "${AI_PICKED[@]}"; do
        task_stopped && { (( r == 0 )) && r=130; break; }
        # Stopped since the list: ollama would open the app.
        if ! ai_ol_up; then
            finding "$C_YELLOW" "$(t K_ai_ol_stopped)"
            [[ -s "$TASK_ERR" ]] || t K_ai_ol_stopped > "$TASK_ERR"
            r=1
            break
        fi
        task_run "ollama rm $n" dc_in env OLLAMA_HOST="$(ai_ol_url)" ollama rm "$n" || { k=$?; (( r == 0 )) && r=$k; continue; }
        task_run "$(t K_ai_s_check)" ai_ol_gone "$n" || { (( r == 0 )) && r=1; }
    done
    a=$(ai_kb "$AI_OD"); pa=$?
    ai_done "$r" "$b" "$a" "$pb" "$pa"
}

ai_hf() {
    local out rc r=0 b a pb pa l n=0 more=0 said=""
    cc_wait
    out=$(ai_hf_ls "$AI_HD")
    rc=$?
    (( rc == 0 )) || { ai_stop "$(printf "$(t K_ai_list_fail)" "hf cache ls")"; return 0; }
    ai_hf_parse "$out" || { ai_stop "$(printf "$(t K_ai_odd)" "hf cache ls")"; return 0; }
    (( ${#AI_ID[@]} > 0 )) || { ai_stop "$(t K_ai_empty)"; return 0; }
    ai_pick "$(printf "$(t K_ai_hf_body)" "$(cc_disp "$(tilde "$AI_HD")")")" || return 0
    ai_will
    # hf's own preview of what goes; when it fails, nothing is asked.
    out=$(dc_in_limit 120 env NO_COLOR=1 HF_HUB_DISABLE_UPDATE_CHECK=1 \
        hf cache rm "${AI_PICKED[@]}" --dry-run --cache-dir "$AI_HD" 2>&1)
    rc=$?
    (( rc == 0 )) || { act_cancel "$(t K_ai_hf_prev_fail)"; return 0; }
    note "$(t K_ai_hf_prev)"
    # At most 20 of its lines; how many more there are is said.
    while IFS= read -r l; do
        l=$(cc_disp "$l")
        [[ -n "${l//[[:space:]]/}" ]] || continue
        (( n < 20 )) || { more=$(( more + 1 )); continue; }
        wrap_text "$(( W - 6 ))" "$l"
        for l in "${WRAPPED[@]}"; do printf '    %s%s%s\n' "$C_MUTED" "$l" "$C_RESET"; done
        n=$(( n + 1 ))
    done <<< "$out"
    (( more == 0 )) || printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$(printf "$(t K_ai_more)" "$more")")" "$C_RESET"
    printf '\n'
    ai_ask || return 0
    printf '\n'
    b=$(ai_kb "$AI_HD"); pb=$?
    task_run "hf cache rm --yes" dc_in env NO_COLOR=1 HF_HUB_DISABLE_UPDATE_CHECK=1 \
        hf cache rm "${AI_PICKED[@]}" --yes --cache-dir "$AI_HD" || r=$?
    if (( r == 0 )); then
        # hf's own figure ("✓ Deleted … freed 1.9G.", no ✓ before hf 1.11),
        # shown next to du's, never added to it (ai_models.md §2)
        said=$(grep -E '^(✓ )?Deleted .*freed' "$TASK_LOG" 2>/dev/null | tail -n 1)
        said=${said#✓ }
        task_run "$(t K_ai_s_check)" ai_hf_gone "$AI_HD" "${AI_PICKED[@]}" || r=1
    fi
    a=$(ai_kb "$AI_HD"); pa=$?
    if [[ -n "$said" ]]; then
        wrap_text "$(( W - 6 ))" "$(printf "$(t K_ai_hf_said)" "$(cc_disp "$said")")"
        for l in "${WRAPPED[@]}"; do printf '    %s%s%s\n' "$C_MUTED" "$l" "$C_RESET"; done
    fi
    ai_done "$r" "$b" "$a" "$pb" "$pa"
}
