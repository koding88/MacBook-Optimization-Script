# shellcheck shell=bash
# clean_cache.sh — Cleanup group: app caches, developer caches, old logs.
# Caches and logs are deleted for good: apps and macOS make them again. The
# stores of developer tools are cleaned by each tool's own command, as the
# user. The only sudo here is the age-limited find in these two folders.

LG_SYSLOG=/private/var/log
LG_SYSDIAG=/Library/Logs/DiagnosticReports

# ---------------------------------------------------------------- shared
cc_disp() { LC_ALL=C tr -d '\000-\037\177' <<< "$1"; }   # a file name made safe to print

cc_pad() { # cc_pad <width> <text> — cut or padded to exactly <width> cells
    local s
    s=$(trunc_text "$1" "$2")
    printf '%s%*s' "$s" "$(( $1 - $(disp_width "$s") ))" ''
}

cc_wait() {
    (( UI_COLOR == 1 )) || return 0
    act_open ""
    printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
}

cc_sub() { # cc_sub <text> — muted, wrapped, lined up under an item's label
    local i
    wrap_text "$(( W - 9 ))" "$1"
    for (( i = 0; i < ${#WRAPPED[@]}; i++ )); do
        printf '       %s%s%s\n' "$C_MUTED" "${WRAPPED[i]}" "$C_RESET"
    done
}

cc_kb_size() { # cc_kb_size <KB> <1 when part could not be read> — "≥ 1.2 GB"
    [[ "${2:-0}" == 1 ]] && printf '≥ '
    cl_size "$1"
}

cc_hint() { printf '\n'; note "$(t K_cc_hint)"; }

CC_BAD=0
cc_bad_note() { # after an answer cl_pick refused: say so once
    (( CC_BAD == 1 )) || return 0
    CC_BAD=0
    finding "$C_YELLOW" "$(t K_jk_bad)"
}

# cc_result <rc> <action key> <size freed> [more text] — the result card says
# what was freed; when a step failed, the card shows the error instead, so
# the size goes above it.
cc_result() {
    local text
    text="$(printf "$(t K_cc_freed)" "$3")${4:+ $4}"
    (( $1 == 0 )) || { printf '\n'; ok "$(printf "$(t K_cc_freed)" "$3")"; }
    act_result "$1" "$2" "$text"
}

# ---------------------------------------------------------------- app caches
# cc_state <name> <path> — why an entry is left alone (Mole's hard list);
# empty when it may go
cc_state() {
    local lc
    lc=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    if [[ -L "$2" ]]; then printf link
    elif [[ "$lc" == com.apple.* ]]; then printf apple
    # macOS's own caches without a com.apple name (LOCAL 13.2)
    elif [[ " geoservices passkit familycircle familycircled animoji gamekit askpermissiond temporaryitems " == *" $lc "* ]]; then
        printf apple
    elif [[ "$lc" == cloudkit* ]]; then printf cloud
    elif [[ "$lc" == *fontregistry* || "$lc" == *spotlight* ]]; then printf sys
    elif [[ "$lc" == llama.cpp* ]]; then printf llama
    elif [[ "$lc" == homebrew ]]; then printf brew
    # renv's package store: R projects link their libraries into it
    elif [[ "$lc" == org.r-project.r && -d "$2/R/renv" ]]; then printf renv
    # Poetry keeps its projects' virtual environments here by default
    elif [[ "$lc" == pypoetry && -d "$2/virtualenvs" ]]; then printf venv
    fi
}

cc_why() {
    case "$1" in
        link)   t K_cc_r_link ;;
        apple)  t K_cc_r_apple ;;
        cloud)  t K_cc_r_cloud ;;
        sys)    t K_cc_r_sys ;;
        llama)  t K_cc_r_llama ;;
        brew)   t K_cc_r_brew ;;
        renv)   t K_cc_r_renv ;;
        venv)   t K_cc_r_venv ;;
        run)    t K_cc_r_run ;;
    esac
}

# cc_owner <name> — the bundle ID of the app that owns the entry. Plain names
# of command-line tools (pip, go-build, pnpm…) belong to no app. Google's
# folder is shared (Chrome, Android Studio): any com.google.* app holds it,
# and no app has that ID, so Quick optimize leaves it alone.
cc_owner() {
    case "$1" in
        Google)           printf com.google ;;
        Firefox)          printf org.mozilla.firefox ;;
        "Microsoft Edge") printf com.microsoft.edgemac ;;
        BraveSoftware)    printf com.brave.Browser ;;
        *.*)              printf '%s' "$1" ;;
    esac
}

# cc_procs <name> — the process names of the command-line tool that owns a
# plain-named entry (author decision 30/11: such entries stay selectable;
# these are checked with pgrep, the rest are flagged "owner unknown")
cc_procs() {
    case "$1" in
        go-build)          printf 'go' ;;
        pip|pip-*)         printf 'pip pip3 python python3 Python' ;;
        pypoetry)          printf 'poetry' ;;
        uv)                printf 'uv' ;;
        pnpm)              printf 'pnpm' ;;
        Yarn|yarn)         printf 'yarn' ;;
        bun)               printf 'bun' ;;
        deno)              printf 'deno' ;;
        claude-cli-nodejs) printf 'claude' ;;
        copilot)           printf 'copilot' ;;
        ms-playwright)     printf 'playwright' ;;
        node-gyp)          printf 'node-gyp' ;;
        JNA)               printf 'java' ;;
        CocoaPods)         printf 'pod' ;;
    esac
}

# cc_procs_busy <names> — one of them runs: as a binary of that name, or as
# a script started by an interpreter (node, python, ruby), whose command line
# holds …/<name>[.js|.cjs|.py|.rb]. pgrep failing counts as running.
cc_procs_busy() {
    local p rc
    for p in $1; do
        pgrep -x "$p" > /dev/null 2>&1
        rc=$?
        (( rc == 1 )) || return 0
        pgrep -f "(^|/)$p(\.c?js|\.py|\.rb)?( |\$)" > /dev/null 2>&1
        rc=$?
        (( rc == 1 )) || return 0
    done
    return 1
}

# cc_busy <bundle id> — that app, a helper of it, or the app it is a helper
# of (com.x.App.ShipIt → com.x.App) runs. Unknown counts as running.
cc_busy() {
    local id
    cl_running "$1" && return 0
    id=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    printf '%s\n' "$CL_RUN" | awk -v id="$id" '$0 != "" && index(id, $0 ".") == 1 { f = 1 } END { exit !f }'
}

# cc_row_busy <row> — its app or tool runs; a row with neither is not
# checked (cc_unchecked says so before deleting)
cc_row_busy() {
    if [[ -n "${CC_ID[$1]}" ]]; then
        cc_busy "${CC_ID[$1]}"
    elif [[ -n "${CC_PR[$1]}" ]]; then
        cc_procs_busy "${CC_PR[$1]}"
    else
        return 1
    fi
}

cc_scan() {
    local root="$HOME/Library/Caches" p n kb i pt
    CC_P=(); CC_N=(); CC_K=(); CC_PT=(); CC_S=(); CC_ID=(); CC_PR=(); CC_ORD=()
    CC_TOTAL=0; CC_TOTPT=0; CC_ROOT=0; CC_RUNOK=1
    [[ -d "$root" && ! -L "$root" ]] || return 0
    CC_ROOT=1
    cl_run_read || CC_RUNOK=0
    while IFS= read -r -d '' p; do
        n="${p##*/}"
        kb=$(cl_kb "$p")
        pt=$(( $? == 2 ))
        i=${#CC_P[@]}
        CC_P[i]="$p"; CC_N[i]="$n"; CC_K[i]="$kb"; CC_PT[i]=$pt
        CC_S[i]=$(cc_state "$n" "$p")
        CC_ID[i]=$(cc_owner "$n")
        CC_PR[i]=""
        [[ -z "${CC_ID[i]}" ]] && CC_PR[i]=$(cc_procs "$n")
        [[ -n "$kb" ]] && CC_TOTAL=$(( CC_TOTAL + kb ))
        (( pt == 1 )) && CC_TOTPT=1
        if [[ -z "${CC_S[i]}" ]] && cc_row_busy "$i"; then
            CC_S[i]=run
        fi
    done < <(find -P "$root" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    # Biggest first; unreadable ones last.
    while read -r _ i; do
        CC_ORD[${#CC_ORD[@]}]=$i
    done < <(for (( i = 0; i < ${#CC_P[@]}; i++ )); do
                 printf '%s %s\n' "${CC_K[i]:--1}" "$i"
             done | sort -rn -k1,1)
}

# cc_draw — the list; CC_SEL[] maps the numbers shown to scan rows
cc_draw() {
    local i n kb shown=0 rest=0 restkb=0 restpt=0 unk=0 nw label ge
    CC_SEL=()
    act_open "$(t K_cc_body)"
    if (( CC_ROOT == 0 )); then
        note "$(t K_cc_noroot)"
        return 0
    fi
    mon_row "$(t K_cc_total)" "$(cc_kb_size "$CC_TOTAL" "$CC_TOTPT")"
    printf '\n'
    nw=$(( W - 36 ))
    (( nw > 30 )) && nw=30
    (( nw < 12 )) && nw=12
    for i in ${CC_ORD[@]+"${CC_ORD[@]}"}; do
        kb="${CC_K[i]}"
        if [[ -z "$kb" ]]; then
            rest=$(( rest + 1 )); unk=$(( unk + 1 ))
            continue
        fi
        if (( shown >= 30 || kb < 1024 )); then
            rest=$(( rest + 1 )); restkb=$(( restkb + kb ))
            (( CC_PT[i] == 1 )) && restpt=1
            continue
        fi
        shown=$(( shown + 1 ))
        # "≥ " goes left of the size, so the sizes stay in one column.
        ge=0; (( CC_PT[i] == 1 )) && ge=2
        if [[ -z "${CC_S[i]}" ]]; then
            CC_SEL[${#CC_SEL[@]}]=$i
            # A two-digit key is one cell wider: the sizes stay in one column.
            n=${#CC_SEL[@]}
            label="$(cc_pad "$(( nw + 1 - ${#n} - ge ))" "$(cc_disp "${CC_N[i]}")")"
            ui_item "$n" "$label" "$(cc_kb_size "$kb" "${CC_PT[i]}")"
        else
            label="$(cc_pad "$(( nw - ge ))" "$(cc_disp "${CC_N[i]}")")"
            ui_item_off "$G_SEP" "$label  $(cc_pad "$(( 8 + ge ))" "$(cc_kb_size "$kb" "${CC_PT[i]}")")" "$(cc_why "${CC_S[i]}")"
        fi
    done
    (( shown == 0 )) && note "$(t K_cc_empty)"
    (( rest > 0 )) && note "$(printf "$(t K_cc_more)" "$rest" "$(cc_kb_size "$restkb" "$restpt")")"
    (( unk > 0 )) && note "$(printf "$(t K_cc_unk)" "$unk")"
    printf '\n'
    note "$(t K_cc_apple)"
    (( CC_RUNOK == 0 )) && finding "$C_YELLOW" "$(t K_cc_norun)"
    return 0
}

screen_cache() {
    local scan=1
    while :; do
        if (( scan == 1 )); then
            cc_wait
            cc_scan
            scan=0
        fi
        cc_draw
        (( ${#CC_SEL[@]} > 0 )) && cc_hint
        cc_bad_note
        printf '\n'
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *) if cl_pick "${#CC_SEL[@]}" "$REPLY"; then cc_delete; scan=1; else CC_BAD=1; fi ;;
        esac
    done
}

cc_delete() {
    local i r kb=0 pt=0 rc=0 before=0 after=0 b a left=() unk
    act_open ""
    section "$(t K_cc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for i in "${CL_PICK[@]}"; do
        r=${CC_SEL[i]}
        printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" \
            "$(trunc_text "$(( W - 4 ))" "$(cc_disp "${CC_N[r]}") $G_SEP $(cc_kb_size "${CC_K[r]}" "${CC_PT[r]}")")"
        kb=$(( kb + CC_K[r] ))
        (( CC_PT[r] == 1 )) && pt=1
    done
    printf '\n'
    note "$(printf "$(t K_cc_sel)" "${#CL_PICK[@]}" "$(cc_kb_size "$kb" "$pt")")"
    unk=0
    for i in "${CL_PICK[@]}"; do
        r=${CC_SEL[i]}
        [[ -z "${CC_ID[r]}${CC_PR[r]}" ]] && unk=$(( unk + 1 ))
    done
    (( unk > 0 )) && finding "$C_YELLOW" "$(printf "$(t K_cc_unchecked)" "$unk")"
    note "$(t K_cc_back)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }

    # Apps may have opened since the scan.
    printf '\n'
    cl_run_read || true
    for i in "${CL_PICK[@]}"; do
        r=${CC_SEL[i]}
        if cc_row_busy "$r"; then
            finding "$C_YELLOW" "$(printf "$(t K_cc_now_run)" "$(cc_disp "${CC_N[r]}")")"
            ACT_LEFT=$(( ACT_LEFT + 1 ))
            continue
        fi
        left[${#left[@]}]=$r
    done
    (( ${#left[@]} > 0 )) || { act_cancel "$(t K_cc_none_left)"; return 0; }

    for r in "${left[@]}"; do
        b=$(cl_kb "${CC_P[r]}")
        before=$(( before + ${b:-${CC_K[r]}} ))
        if [[ -d "${CC_P[r]}" && ! -L "${CC_P[r]}" ]]; then
            task_run "$(cc_disp "${CC_N[r]}")" cl_rm_inside "${CC_P[r]}" || rc=$?
        else
            task_run "$(cc_disp "${CC_N[r]}")" cl_rm "${CC_P[r]}" || rc=$?
        fi
        a=$(cl_kb "${CC_P[r]}")
        after=$(( after + ${a:-0} ))
    done
    (( before > after )) || after=$before
    cc_result "$rc" K_cc_act "$(cl_size "$(( before - after ))")" "$(t K_cc_back)"
}

# ---------------------------------------------------------------- developer caches
# Rows in this order. Tools are found with command -v and readlink only; one
# is run (read-only, outside any project, no stdin) only when it is not a
# corepack shim, which would download.
DC_IDS=(npm pnpm go brew dd sim)

dc_name() {
    case "$1" in
        npm)  t K_dc_n_npm ;;
        pnpm) t K_dc_n_pnpm ;;
        go)   t K_dc_n_go ;;
        brew) t K_dc_n_brew ;;
        dd)   t K_dc_n_dd ;;
        sim)  t K_dc_n_sim ;;
    esac
}

dc_eff() {
    case "$1" in
        npm)  t K_dc_e_npm ;;
        pnpm) t K_dc_e_pnpm ;;
        go)   t K_dc_e_go ;;
        brew) t K_dc_e_brew ;;
        dd)   t K_dc_e_dd ;;
        sim)  t K_dc_e_sim ;;
    esac
}

dc_cmd() {
    case "$1" in
        npm)  printf '$ npm cache clean --force' ;;
        pnpm) printf '$ pnpm store prune' ;;
        go)   printf '$ go clean -modcache' ;;
        brew) printf '$ brew cleanup --prune=30' ;;
        dd)   t K_dc_c_dd ;;
        sim)  printf '$ xcrun simctl delete unavailable' ;;
    esac
}

dc_in() { (cd / && exec "$@") < /dev/null; }   # a tool, away from any project

# dc_rm_dd — what is inside DerivedData, each entry through cl_rm. Not
# cl_rm_inside: it refuses a folder that is itself one of cl_roots.
dc_rm_dd() {
    local e rc=0
    while IFS= read -r -d '' e; do
        cl_rm "$e" || rc=1
    done < <(find -P "$HOME/Library/Developer/Xcode/DerivedData" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    return "$rc"
}

# dc_tool <command> — 0 found, 1 missing, 2 a corepack shim (never run)
dc_tool() {
    local p
    p=$(command -v "$1" 2>/dev/null) || return 1
    [[ "$p" == /* ]] || return 1
    [[ "$(readlink "$p" 2>/dev/null)" == *corepack* ]] && return 2
    return 0
}

dc_xcode_busy() { # Xcode, Simulator or a build runs; unknown counts as running
    cl_run_read
    cl_running com.apple.dt.Xcode && return 0
    cl_running com.apple.iphonesimulator && return 0
    pgrep -x xcodebuild > /dev/null 2>&1 && return 0
    pgrep -x xctest > /dev/null 2>&1
}

# dc_row <index> <command> <dc_tool status> <folder> — DC_WHY empty when usable
dc_row() {
    DC_P[$1]="$4"; DC_K[$1]=""; DC_PT[$1]=0; DC_WHY[$1]=""
    case "$3" in
        1) DC_WHY[$1]="$(printf "$(t K_why_cmd)" "$2")" ;;
        2) DC_WHY[$1]="$(t K_dc_r_shim)" ;;
        *)
            if [[ -z "$4" ]]; then
                DC_WHY[$1]="$(t K_dc_r_path)"
            elif [[ ! -d "$4" || -L "$4" ]]; then
                DC_WHY[$1]="$(t K_dc_r_none)"
            fi ;;
    esac
    if [[ -z "${DC_WHY[$1]}" ]]; then
        DC_K[$1]=$(cl_kb "$4")
        (( $? == 2 )) && DC_PT[$1]=1
    fi
    return 0
}

dc_read() {
    local rc p
    DC_P=(); DC_K=(); DC_PT=(); DC_WHY=()

    dc_tool npm; rc=$?; p=""
    (( rc == 0 )) && p=$(dc_in env npm_config_update_notifier=false npm config get cache 2>/dev/null | tail -n 1)
    [[ "$p" == /* ]] && p="$p/_cacache" || p=""
    dc_row 0 npm "$rc" "$p"

    dc_tool pnpm; rc=$?; p=""
    (( rc == 0 )) && p=$(dc_in pnpm store path 2>/dev/null | tail -n 1)
    [[ "$p" == /* ]] || p=""
    dc_row 1 pnpm "$rc" "$p"

    dc_tool go; rc=$?; p=""
    (( rc == 0 )) && p=$(dc_in env GOTOOLCHAIN=local go env GOMODCACHE 2>/dev/null | tail -n 1)
    [[ "$p" == /* ]] || p=""
    dc_row 2 go "$rc" "$p"

    dc_tool brew; rc=$?; p=""
    (( rc == 0 )) && p=$(dc_in env HOMEBREW_NO_AUTO_UPDATE=1 brew --cache 2>/dev/null | tail -n 1)
    [[ "$p" == /* ]] || p=""
    dc_row 3 brew "$rc" "$p"

    dc_row 4 "" 0 "$HOME/Library/Developer/Xcode/DerivedData"
    [[ -z "${DC_WHY[4]}" ]] && dc_xcode_busy && DC_WHY[4]="$(t K_dc_r_xcode)"

    # xcrun is a Command Line Tools shim: without them it offers to install.
    DC_P[5]="$HOME/Library/Developer/CoreSimulator/Devices"; DC_K[5]=""; DC_PT[5]=0; DC_WHY[5]=""
    if ! [[ -d "$(xcode-select -p 2>/dev/null)" ]]; then
        DC_WHY[5]="$(t K_dc_r_xcode_no)"
    elif [[ ! -d "$HOME/Library/Developer/CoreSimulator" || -L "$HOME/Library/Developer/CoreSimulator" ]]; then
        DC_WHY[5]="$(t K_dc_r_none)"
    elif ! xcrun --find simctl > /dev/null 2>&1 < /dev/null; then
        DC_WHY[5]="$(t K_dc_r_xcode_no)"
    else
        DC_K[5]=$(cl_kb "${DC_P[5]}")
        (( $? == 2 )) && DC_PT[5]=1
    fi
}

dc_draw() {
    local i id
    DC_SEL=()
    act_open "$(t K_dc_body)"
    for (( i = 0; i < ${#DC_IDS[@]}; i++ )); do
        id=${DC_IDS[i]}
        if [[ -z "${DC_WHY[i]}" ]]; then
            DC_SEL[${#DC_SEL[@]}]=$i
            ui_item "${#DC_SEL[@]}" "$(dc_name "$id")" "$(cc_kb_size "${DC_K[i]}" "${DC_PT[i]}") $G_SEP $(tilde "${DC_P[i]}")"
            cc_sub "$(dc_cmd "$id")"
            cc_sub "$(dc_eff "$id")"
        else
            ui_item_off "$G_SEP" "$(dc_name "$id")" "${DC_WHY[i]}"
        fi
    done
    printf '\n'
    note "$(t K_dc_docker)"
}

screen_devcache() {
    local scan=1
    while :; do
        if (( scan == 1 )); then
            cc_wait
            dc_read
            scan=0
        fi
        dc_draw
        (( ${#DC_SEL[@]} > 0 )) && cc_hint
        cc_bad_note
        printf '\n'
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *) if cl_pick "${#DC_SEL[@]}" "$REPLY"; then dc_clean; scan=1; else CC_BAD=1; fi ;;
        esac
    done
}

dc_clean() {
    local j i id rc=0 r b a before=0 after=0 ran=0 kb=0 pt=0
    act_open ""
    section "$(t K_dc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for j in "${CL_PICK[@]}"; do
        i=${DC_SEL[j]}; id=${DC_IDS[i]}
        printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" \
            "$(trunc_text "$(( W - 4 ))" "$(dc_name "$id") $G_SEP $(cc_kb_size "${DC_K[i]}" "${DC_PT[i]}")")"
        cc_sub "$(dc_cmd "$id")"
        [[ "${DC_K[i]}" =~ ^[0-9]+$ ]] && kb=$(( kb + DC_K[i] ))
        (( DC_PT[i] == 1 )) && pt=1
    done
    printf '\n'
    note "$(printf "$(t K_cc_sel)" "${#CL_PICK[@]}" "$(cc_kb_size "$kb" "$pt")")"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'

    for j in "${CL_PICK[@]}"; do
        i=${DC_SEL[j]}; id=${DC_IDS[i]}
        b=$(cl_kb "${DC_P[i]}")
        r=0
        case "$id" in
            npm)  task_run "npm cache clean --force" \
                      dc_in env npm_config_update_notifier=false npm cache clean --force || r=$? ;;
            pnpm) task_run "pnpm store prune" dc_in pnpm store prune || r=$? ;;
            go)   task_run "go clean -modcache" dc_in env GOTOOLCHAIN=local go clean -modcache || r=$? ;;
            brew) task_run "brew cleanup --prune=30" \
                      dc_in env HOMEBREW_NO_AUTO_UPDATE=1 brew cleanup --prune=30 || r=$? ;;
            dd)
                if dc_xcode_busy; then
                    finding "$C_YELLOW" "$(t K_dc_now_xcode)"
                    ACT_LEFT=$(( ACT_LEFT + 1 ))
                    continue
                fi
                task_run "$(dc_name dd)" dc_rm_dd || r=$? ;;
            sim)  task_run "xcrun simctl delete unavailable" dc_in xcrun simctl delete unavailable || r=$? ;;
        esac
        (( r == 0 )) || rc=$r
        ran=$(( ran + 1 ))
        a=$(cl_kb "${DC_P[i]}")
        # npm and Go remove the folder itself: gone means nothing is left.
        [[ -z "$a" && ! -e "${DC_P[i]}" && ! -L "${DC_P[i]}" ]] && a=0
        printf '    %s%s%s\n' "$C_MUTED" \
            "$(trunc_text "$(( W - 4 ))" "$(cl_size "${b:-}") → $(cl_size "${a:-}")")" "$C_RESET"
        before=$(( before + ${b:-0} ))
        after=$(( after + ${a:-${b:-0}} ))
    done
    (( ran > 0 )) || { act_cancel "$(t K_cancelled)"; return 0; }
    (( before > after )) || after=$before
    cc_result "$rc" K_act_run "$(cl_size "$(( before - after ))")"
}

# ---------------------------------------------------------------- old logs
# Areas: 0 ~/Library/Logs, 1 ~/Library/Logs/DiagnosticReports, 2 the system
# folders. Only files older than 7 days with a log or crash-report name;
# folders always stay.
lg_user_find() {
    find -P "$HOME/Library/Logs" -xdev -path "$HOME/Library/Logs/DiagnosticReports" -prune -o \
        -type f \( -name '*.log' -o -name '*.gz' -o -name '*.bz2' -o -name '*.asl' \) -mtime +7 -print0 2>/dev/null
}

lg_crash_find() {
    find -P "$HOME/Library/Logs/DiagnosticReports" -xdev -type f \
        \( -name '*.ips' -o -name '*.crash' -o -name '*.diag' -o -name '*.spin' -o -name '*.hang' \) \
        ! -iname 'panic*' ! -iname 'kernel*' -mtime +7 -print0 2>/dev/null
}

# lg_sys_find preview|delete|peek — the one sudo delete of the Cleanup group:
# the same find for the preview (sizes) and the delete, nothing else. peek
# is the preview without sudo: only what the user may read (Quick optimize).
lg_sys_find() {
    local rc=0
    local -a act run=(sudo -n)
    case "$1" in
        preview) act=(-exec /usr/bin/stat -f %z {} +) ;;
        delete)  act=(-delete) ;;
        peek)    act=(-exec /usr/bin/stat -f %z {} +); run=() ;;
        *) return 1 ;;
    esac
    if [[ -d "$LG_SYSLOG" ]]; then
        ${run[@]+"${run[@]}"} /usr/bin/find -P "$LG_SYSLOG" -xdev -maxdepth 3 -type f \
            \( -name '*.log' -o -name '*.gz' -o -name '*.asl' -o -name '*.bz2' \) -mtime +7 "${act[@]}" || rc=$?
    fi
    if [[ -d "$LG_SYSDIAG" ]]; then
        ${run[@]+"${run[@]}"} /usr/bin/find -P "$LG_SYSDIAG" -xdev -maxdepth 2 -type f \
            \( -name '*.ips' -o -name '*.crash' -o -name '*.diag' -o -name '*.spin' -o -name '*.hang' \) \
            ! -iname 'panic*' ! -iname 'kernel*' -mtime +7 "${act[@]}" || rc=$?
    fi
    return "$rc"
}

lg_sum() { awk '$1 ~ /^[0-9]+$/ { n++; s += $1 } END { printf "%d %.0f", n, s }'; }

lg_measure() { # lg_measure <area> — LG_N (files) and LG_B (bytes) for it
    local out
    case "$1" in
        0) out=$(lg_user_find | xargs -0 stat -f %z 2>/dev/null | lg_sum) ;;
        1) out=$(lg_crash_find | xargs -0 stat -f %z 2>/dev/null | lg_sum) ;;
        2) out=$(lg_sys_find preview 2>/dev/null | lg_sum) ;;
    esac
    LG_N[$1]="${out% *}"; LG_B[$1]="${out#* }"
}

lg_rm_list() { # lg_rm_list <find fn> — each file it names, through cl_rm
    local f rc=0
    while IFS= read -r -d '' f; do
        cl_rm "$f" || rc=1
    done < <("$1")
    return "$rc"
}

lg_name() {
    case "$1" in
        0) t K_lg_a_user ;;
        1) t K_lg_a_crash ;;
        2) t K_lg_a_sys ;;
    esac
}

lg_where() {
    case "$1" in
        0) printf '~/Library/Logs' ;;
        1) printf '~/Library/Logs/DiagnosticReports' ;;
        2) printf '/var/log %s /Library/Logs/DiagnosticReports' "$G_SEP" ;;
    esac
}

lg_count() { printf "$(t K_lg_n)" "${LG_N[$1]}" "$(fmt_bytes "${LG_B[$1]}" 1000)"; }

lg_scan() {
    LG_N=(); LG_B=()
    lg_measure 0
    lg_measure 1
    LG_N[2]=""; LG_B[2]=""
    # Admin rights are asked only when the area is picked.
    sudo -n true 2> /dev/null && lg_measure 2
    return 0
}

lg_draw() {
    local a
    act_open "$(t K_lg_body)"
    for a in 0 1 2; do
        if [[ -z "${LG_N[a]}" ]]; then
            ui_item "$(( a + 1 ))" "$(lg_name "$a")" "$(t K_lg_ask)"
        elif (( LG_N[a] == 0 )); then
            ui_item_off "$(( a + 1 ))" "$(lg_name "$a")" "$(t K_lg_none)"
        else
            ui_item "$(( a + 1 ))" "$(lg_name "$a")" "$(lg_count "$a")"
        fi
        cc_sub "$(lg_where "$a")"
    done
    printf '\n'
    note "$(t K_lg_unified)"
}

screen_logs() {
    local scan=1
    while :; do
        if (( scan == 1 )); then
            cc_wait
            lg_scan
            scan=0
        fi
        lg_draw
        cc_hint
        cc_bad_note
        printf '\n'
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *) if cl_pick 3 "$REPLY"; then lg_clean; scan=1; else CC_BAD=1; fi ;;
        esac
    done
}

# lg_clean — empty areas among the picked ones are shown and skipped
lg_clean() {
    local a sel=() n=0 bytes=0 rc=0 r before=0 after=0 b was told=0 skip2=0
    act_open ""
    for a in "${CL_PICK[@]}"; do
        if (( a == 2 )) && [[ -z "${LG_N[2]}" ]]; then
            note "$(t K_lg_sys_what)"
            told=1
            # No admin rights: the system area is skipped, the others go on.
            if ! auth_sudo; then
                skip2=1
                continue
            fi
            lg_measure 2
        fi
    done

    section "$(t K_cc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for a in "${CL_PICK[@]}"; do
        if (( a == 2 && skip2 == 1 )); then
            finding "$C_MUTED" "$(lg_name 2) $G_SEP $(t K_auth_fail)"
            continue
        fi
        if (( LG_N[a] == 0 )); then
            finding "$C_MUTED" "$(lg_name "$a") $G_SEP $(t K_lg_none)"
            continue
        fi
        finding "$C_MUTED" "$(lg_name "$a") $G_SEP $(lg_count "$a")"
        sel[${#sel[@]}]=$a
        n=$(( n + LG_N[a] )); bytes=$(( bytes + LG_B[a] ))
    done
    (( ${#sel[@]} > 0 )) || { act_cancel "$(t K_lg_nothing)"; return 0; }
    printf '\n'
    note "$(printf "$(t K_cc_sel)" "$n" "$(fmt_bytes "$bytes" 1000)")"
    for a in "${sel[@]}"; do
        (( a == 1 )) && note "$(printf "$(t K_lg_crash_note)" "$(t K_g_fix) › $(t K_it_crash)")"
        (( a == 2 && told == 0 )) && note "$(t K_lg_sys_what)"
    done
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'

    for a in "${sel[@]}"; do
        r=0
        case "$a" in
            0) task_run "$(lg_name 0)" lg_rm_list lg_user_find || r=$? ;;
            1) task_run "$(lg_name 1)" lg_rm_list lg_crash_find || r=$? ;;
            2)
                if auth_sudo; then
                    task_run "$(lg_name 2)" lg_sys_find delete || r=$?
                else
                    printf '%s\n' "$(t K_auth_fail)" >> "$TASK_ERR"
                    r=1
                fi ;;
        esac
        (( r == 0 )) || rc=$r
        b=${LG_B[a]}; was=$(lg_count "$a")
        before=$(( before + b ))
        lg_measure "$a"
        after=$(( after + ${LG_B[a]:-0} ))
        printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$was → $(lg_count "$a")")" "$C_RESET"
    done
    (( before > after )) || after=$before
    cc_result "$rc" K_cc_act "$(fmt_bytes "$(( before - after ))" 1000)"
    return 0
}
