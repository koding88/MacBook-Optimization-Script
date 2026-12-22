# shellcheck shell=bash
# clean_cache.sh — Cleanup group: app caches, developer caches, old logs.
# Caches and logs are deleted for good: apps and macOS make them again. What
# does not come back stays (cc_state, cc_keep). The stores of developer tools
# are cleaned by each tool's own command, as the user. The only sudo here is
# the age-limited find in these two folders.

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
# that goes above it.
cc_result() {
    local text
    text="$(printf "$(t K_cc_freed)" "$3")${4:+ $4}"
    (( $1 == 0 )) || { printf '\n'; ok "$text"; }
    act_result "$1" "$2" "$text"
}

# ---------------------------------------------------------------- app caches
# cc_holds <folder> <find tests>... — something there matches; what cannot be
# read counts too
cc_holds() {
    local out
    out=$(find -P "$@" 2>/dev/null) || return 0
    [[ -n "$out" ]]
}

# cc_rclone <path> — for cc_state: files written to a mount and not uploaded
# yet (vfsMeta marks them), or the lists bisync needs at its next run
cc_rclone() {
    local rc=1
    if [[ -d "$1/vfsMeta" ]]; then
        LC_ALL=C grep -Erqs '"Dirty": *true' "$1/vfsMeta"
        rc=$?
    fi
    if (( rc == 0 )); then printf upload
    elif (( rc != 1 )); then printf work
    elif [[ -d "$1/bisync" ]] && cc_holds "$1/bisync" -type f; then printf sync
    fi
}

# cc_ide <path> — an IDE's folder from before 2020.1, or that of a maker with
# such a folder in it: IDEs on JetBrains' platform keep a LocalHistory there
cc_ide() {
    local d
    for d in "$1/LocalHistory" "$1"/*/LocalHistory; do [[ -d "$d" ]] && return 0; done
    return 1
}

# cc_state <name> <path> — why an entry is left alone (Mole's hard list, and
# folders that hold more than caches); empty when it may go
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
    # InDesign saves the changes of open documents here, for after a crash;
    # InCopy has the same recovery
    elif [[ "$lc" == "adobe indesign"* || "$lc" == "adobe incopy"* ]]; then printf work
    # A folder for each open document, with its recovery file:
    # FreeCAD/[<version>/]Cache/FreeCAD_Doc_…; it goes when the document closes
    elif [[ "$lc" == freecad ]] && cc_holds "$2" -maxdepth 3 -type d -name '*_Doc_*'; then printf work
    elif [[ "$lc" == "aquamacs emacs" && -d "$2/AutoSave" ]] && cc_holds "$2/AutoSave" -mindepth 1; then printf work
    elif [[ "$lc" == rclone ]]; then cc_rclone "$2"
    # The browser profiles of Playwright MCP
    elif [[ "$lc" == ms-playwright-mcp ]]; then printf login
    # More than caches, and each version adds to it: Local History (with the
    # old files in "caches"), Git worktrees of reviews and of JetBrains Air's
    # tasks, installed skills. The IDE knows what may go: Invalidate Caches.
    # Android Studio is in Google's folder, see cc_keep.
    elif [[ "$lc" == jetbrains ]] || { [[ "$lc" != google ]] && cc_ide "$2"; }; then printf ide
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
        work)   t K_cc_r_work ;;
        upload) t K_cc_r_upload ;;
        sync)   t K_cc_r_sync ;;
        login)  t K_cc_r_login ;;
        ide)    t K_cc_r_ide ;;
        run)    t K_cc_r_run ;;
    esac
}

# cc_keep <name> — what stays when the entry is emptied, because it does not
# come back (<names> of cl_rm_inside); nothing for most
cc_keep() (
    shopt -s nocasematch
    case "$1" in
        # Android Studio, see "ide" in cc_state
        Google)        printf 'AndroidStudio*' ;;
        # localStorage and Deno KV, and what was typed in the REPL
        deno)          printf 'location_data deno_history.txt' ;;
        # Inputs found by go test -fuzz; go clean -cache keeps them too
        go-build)      printf 'fuzz' ;;
        # Browser profiles of Playwright's CLI, and of older versions of its MCP
        # server (mcp-<browser>…)
        ms-playwright) printf 'mcp-* daemon' ;;
    esac
)

# cc_kept_kb <path> <names> — the size of what cc_keep names, in KB; empty
# when there is none
cc_kept_kb() {
    find -P "$1" -mindepth 1 -maxdepth 1 \( -iname "${2%% *}" -o -iname "${2##* }" \) -print0 2>/dev/null \
        | xargs -0 du -skPc 2>/dev/null | tail -n 1 | cut -f 1
}

# cc_owner <name> — the bundle ID of the app that owns the entry. Plain names
# of command-line tools (pip, go-build, pnpm…) belong to no app. Google's
# folder is shared by several apps, and no app has the ID given here, so
# Quick optimize leaves it alone.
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
        rclone)            printf 'rclone' ;;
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
    local id ids=("${CC_ID[$1]}")
    case "${CC_N[$1]}" in
        # Only those that keep something in Google's folder: its other apps
        # (Drive, the updater, the remote desktop host) run all day.
        Google)  ids=(com.google.Chrome com.google.android.studio com.google.android.studio-EAP
                      com.google.android.performance.analyzer) ;;
        # Its other editions use the same folder.
        Firefox) ids+=(org.mozilla.firefoxdeveloperedition org.mozilla.nightly) ;;
    esac
    if [[ -n "${CC_ID[$1]}" ]]; then
        for id in "${ids[@]}"; do cc_busy "$id" && return 0; done
        return 1
    elif [[ -n "${CC_PR[$1]}" ]]; then
        cc_procs_busy "${CC_PR[$1]}"
    else
        return 1
    fi
}

# cc_unchecked <row>... — how many of them nothing could be checked for: a
# plain name of no known tool, or a dotted name that is not the bundle ID of
# an installed app, nor of a helper of one (com.x.App.ShipIt)
cc_unchecked() {
    local r id have n=0 ids=()
    for r in "$@"; do
        id="${CC_ID[r]}"
        [[ "$id" == "${CC_N[r]}" ]] || continue
        while [[ "$id" == *.* ]]; do ids[${#ids[@]}]="$id"; id="${id%.*}"; done
    done
    have=$'\n'"$(cl_apps_exist ${ids[@]+"${ids[@]}"})"$'\n'
    for r in "$@"; do
        id="${CC_ID[r]}"
        if [[ -z "$id" ]]; then
            [[ -n "${CC_PR[r]}" ]] || n=$(( n + 1 ))
        elif [[ "$id" == "${CC_N[r]}" ]]; then
            while [[ "$id" == *.* && "$have" != *$'\n'"$id"$'\n'* ]]; do id="${id%.*}"; done
            [[ "$id" == *.* ]] || n=$(( n + 1 ))
        fi
    done
    printf '%s' "$n"
}

cc_scan() {
    local root="$HOME/Library/Caches" p n kb i pt kept
    CC_P=(); CC_N=(); CC_K=(); CC_PT=(); CC_S=(); CC_ID=(); CC_PR=(); CC_KP=(); CC_ORD=()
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
        [[ -z "$kb" || "$pt" == 1 ]] && CC_TOTPT=1
        if [[ -z "${CC_S[i]}" ]] && cc_row_busy "$i"; then
            CC_S[i]=run
        fi
        # The row counts only what it would free, not what stays in it.
        CC_KP[i]=$(cc_keep "$n")
        [[ -n "${CC_KP[i]}" && -n "$kb" ]] || continue
        kept=$(cc_kept_kb "$p" "${CC_KP[i]}")
        [[ -n "$kept" ]] || { CC_KP[i]=""; continue; }
        CC_K[i]=$(( kb > kept ? kb - kept : 0 ))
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
    local i n kb shown=0 rest=0 restkb=0 restpt=0 unk=0 nw label ge ide=0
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
            unk=$(( unk + 1 ))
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
            [[ "${CC_S[i]}" == ide ]] && ide=1
        fi
    done
    (( shown == 0 )) && note "$(t K_cc_empty)"
    (( rest > 0 )) && note "$(printf "$(t K_cc_more)" "$rest" "$(cc_kb_size "$restkb" "$restpt")")"
    (( unk > 0 )) && note "$(printf "$(t K_cc_unk)" "$unk")"
    printf '\n'
    note "$(t K_cc_apple)"
    (( ide == 1 )) && note "$(t K_cc_ide)"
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
    local i r n kb=0 pt=0 rc=0 before=0 after=0 b a rows=() left=() unk stay="" back why
    back=$(t K_cc_back)
    act_open ""
    section "$(t K_cc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for i in "${CL_PICK[@]}"; do
        r=${CC_SEL[i]}
        n=$(cc_disp "${CC_N[r]}")
        printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" \
            "$(trunc_text "$(( W - 4 ))" "$n $G_SEP $(cc_kb_size "${CC_K[r]}" "${CC_PT[r]}")")"
        rows[${#rows[@]}]=$r
        kb=$(( kb + CC_K[r] ))
        (( CC_PT[r] == 1 )) && pt=1
        [[ -n "${CC_KP[r]}" ]] && stay+="${stay:+, }$n/${CC_KP[r]// /, $n/}"
        case "${CC_N[r]}" in ms-playwright|Cypress|Coursier) back="$(t K_cc_back) $(t K_cc_again)" ;; esac
    done
    printf '\n'
    note "$(printf "$(t K_cc_sel)" "${#CL_PICK[@]}" "$(cc_kb_size "$kb" "$pt")")"
    [[ -n "$stay" ]] && note "$(printf "$(t K_cc_kept)" "$stay")"
    unk=$(cc_unchecked "${rows[@]}")
    (( unk > 0 )) && finding "$C_YELLOW" "$(printf "$(t K_cc_unchecked)" "$unk")"
    note "$back"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }

    # Since the scan an app or a document may have opened, or a file may wait
    # for its upload.
    printf '\n'
    cl_run_read || true
    for i in "${CL_PICK[@]}"; do
        r=${CC_SEL[i]}
        why=$(cc_state "${CC_N[r]}" "${CC_P[r]}")
        if cc_row_busy "$r"; then
            finding "$C_YELLOW" "$(printf "$(t K_cc_now_run)" "$(cc_disp "${CC_N[r]}")")"
        elif [[ -n "$why" ]]; then
            finding "$C_YELLOW" "$(printf "$(t K_cc_now_left)" "$(cc_why "$why")" "$(cc_disp "${CC_N[r]}")")"
        else
            left[${#left[@]}]=$r
            continue
        fi
        ACT_LEFT=$(( ACT_LEFT + 1 ))
    done
    (( ${#left[@]} > 0 )) || { act_cancel "$(t K_cc_none_left)"; return 0; }

    for r in "${left[@]}"; do
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        b=$(cl_kb "${CC_P[r]}")
        # Again: measuring a large folder takes a while.
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        before=$(( before + ${b:-${CC_K[r]}} ))
        if [[ -d "${CC_P[r]}" && ! -L "${CC_P[r]}" ]]; then
            task_run "$(cc_disp "${CC_N[r]}")" cl_rm_inside "${CC_P[r]}" "$(cc_keep "${CC_N[r]}")" || rc=$?
        else
            task_run "$(cc_disp "${CC_N[r]}")" cl_rm "${CC_P[r]}" || rc=$?
        fi
        a=$(cl_kb "${CC_P[r]}")
        # Still there but not readable any more: that frees nothing.
        [[ -z "$a" && -e "${CC_P[r]}" ]] && a="${b:-${CC_K[r]}}"
        after=$(( after + ${a:-0} ))
    done
    (( before > after )) || after=$before
    cc_result "$rc" K_cc_act "$(cl_size "$(( before - after ))")" "$back"
}

# ---------------------------------------------------------------- developer caches
# Rows in this order. Tools are found with command -v and readlink only; one
# is run (read-only, outside any project, no stdin) only when it is not a
# corepack shim, which would download. uv, bun, Hugging Face and Docker
# come last, so the numbers of the older rows stay
# (docs/research/verification/dev_caches.md).
DC_IDS=(npm pnpm go brew dd sim uv bun hf docker)
DC_DK=(docker)   # docker, pinned to the context that was read (dc_dk_pin)

dc_name() {
    case "$1" in
        npm)  t K_dc_n_npm ;;
        pnpm) t K_dc_n_pnpm ;;
        go)   t K_dc_n_go ;;
        brew) t K_dc_n_brew ;;
        dd)   t K_dc_n_dd ;;
        sim)  t K_dc_n_sim ;;
        uv)   t K_dc_n_uv ;;
        bun)  t K_dc_n_bun ;;
        hf)   t K_dc_n_hf ;;
        docker) t K_dc_n_docker ;;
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
        uv)   t K_dc_e_uv ;;
        bun)  t K_dc_e_bun ;;
        hf)   t K_dc_e_hf ;;
        docker) t K_dc_e_docker ;;
    esac
}

dc_cmd() {
    case "$1" in
        npm)  printf '$ npm cache clean --force' ;;
        pnpm) printf '$ pnpm store prune' ;;
        go)   printf '$ go clean -modcache' ;;
        # Without the variable brew also uninstalls formulae nothing needs.
        brew) printf '$ HOMEBREW_NO_AUTOREMOVE=1 brew cleanup --prune=30' ;;
        dd)   t K_dc_c_dd ;;
        sim)  printf '$ xcrun simctl delete unavailable' ;;
        uv)   printf '$ uv cache prune' ;;
        bun)  printf '$ bun pm cache prune' ;;
        hf)   printf '$ hf cache prune --yes --cache-dir %s' "$(tilde "${DC_P[8]}")" ;;
        # As pinned by dc_dk_read: shown only for a row that can be picked.
        docker) printf '$ %s builder prune -f --filter until=168h; %s image prune -f' "${DC_DK[*]}" "${DC_DK[*]}" ;;
    esac
}

dc_in() { (cd / && exec "$@") < /dev/null; }   # a tool, away from any project

# dc_pnpm <arguments...> — pnpm 9 to 11 make a temp file in the folder they
# work in, which fails in "/": they get ~/Library, on the same disk as the
# default store. pnpm 10 may first download the version a package.json in
# the home folder names; the variable turns that off.
dc_pnpm() { dc_in env npm_config_manage_package_manager_versions=false pnpm --dir "$HOME/Library" "$@"; }

# dc_in_limit <seconds> <command...> — dc_in, stopped after that long (124):
# macOS has no timeout(1). Used for the Docker engine, which may not answer.
# The limit is clock time (SECONDS, whole seconds, so <seconds> to one more):
# counting the 0.1 s sleeps ran long on a slow Mac, where each also forks.
# Run in a process group of its own, stopped as a whole (a process left
# holding the output would keep a $(...) waiting), and killed when TERM has
# not ended it within 2 s.
dc_in_limit() {
    local end=$(( SECONDS + $1 + 1 )) pid i
    shift
    # Bash 3.2's setpgid warning goes nowhere; the command's own errors keep
    # the caller's stderr (fd 8 holds it while the job starts).
    set -m
    { (exec 2>&8 8>&-; cd / && exec "$@") < /dev/null & } 8>&2 2>/dev/null
    pid=$!
    set +m
    while kill -0 "$pid" 2>/dev/null; do
        if (( SECONDS >= end )); then
            # The group, and the command itself should set -m not have
            # made one.
            kill -- "-$pid" 2>/dev/null; kill "$pid" 2>/dev/null
            for (( i = 0; i < 20; i++ )); do
                kill -0 -- "-$pid" 2>/dev/null || kill -0 "$pid" 2>/dev/null || break
                sleep 0.1
            done
            kill -KILL -- "-$pid" 2>/dev/null; kill -KILL "$pid" 2>/dev/null
            wait "$pid" 2>/dev/null
            return 124
        fi
        sleep 0.1
    done
    wait "$pid"
    i=$?
    # What it left behind in its group goes too: still holding the output,
    # it would keep a $( ) waiting past the limit.
    kill -KILL -- "-$pid" 2>/dev/null
    return "$i"
}

# dc_bun_new — bun 1.4.4 or newer, the first with "bun pm cache prune"
# (dev_caches.md §2). The version is read, never "prune --help": an older bun
# may not know --help there.
dc_bun_new() { upd_gt "$(dc_in bun --version 2>/dev/null | tail -n 1)" 1.4.3; }

# dc_hf_prune — this hf has "cache prune" with --dry-run, --cache-dir and
# --yes, which the prune needs as it gets no terminal (huggingface_hub 1.x);
# older ones have no prune and refuse it. Never its update check, which asks
# PyPI (dev_caches.md §3).
dc_hf_prune() {
    local h
    h=$(dc_in env HF_HUB_DISABLE_UPDATE_CHECK=1 hf cache prune --help 2>/dev/null) || return 1
    grep -q -- '--dry-run' <<< "$h" && grep -q -- '--cache-dir' <<< "$h" && grep -q -- '--yes' <<< "$h"
}

# dc_hf_dir — the folder huggingface_hub documents, in its order; empty when
# it is not a full path (dev_caches.md §3). AI models uses it too.
dc_hf_dir() {
    local p="${HF_HUB_CACHE:-${HUGGINGFACE_HUB_CACHE:-${HF_HOME:-${XDG_CACHE_HOME:-$HOME/.cache}/huggingface}/hub}}"
    [[ "$p" == /* ]] && printf '%s' "$p"
    return 0
}

# dc_si_kb <size> — a size as Docker prints it ("5.5GB", "400MB", "0B";
# powers of 1000) in KB of 1024 bytes, like du; 1 when it is not one
dc_si_kb() {
    [[ "$1" =~ ^([0123456789]+(\.[0123456789]+)?)(B|kB|KB|MB|GB|TB|PB)$ ]] || return 1
    awk -v n="${BASH_REMATCH[1]}" -v u="${BASH_REMATCH[3]}" 'BEGIN {
        m["B"] = 1; m["kB"] = 1e3; m["KB"] = 1e3; m["MB"] = 1e6; m["GB"] = 1e9
        m["TB"] = 1e12; m["PB"] = 1e15
        printf "%d", n * m[u] / 1024
    }'
}

# dc_dk_df — "<images + build cache KB> <reclaimable build cache KB>" from
# docker system df; 1 when the engine does not answer within 10 s, 2 when it
# prints something else. The images' own reclaimable column also counts
# tagged images that image prune keeps, so it is not used.
dc_dk_df() {
    local out ty sz rc img="" bc="" bcr="" k
    out=$(dc_in_limit 10 "${DC_DK[@]}" system df --format '{{.Type}}\t{{.Size}}\t{{.Reclaimable}}' 2>/dev/null) || return 1
    while IFS=$'\t' read -r ty sz rc; do
        case "$ty" in
            Images)        img=$(dc_si_kb "$sz") || return 2 ;;
            "Build Cache") bc=$(dc_si_kb "$sz") || return 2
                           k=$(dc_si_kb "${rc%% *}") || return 2
                           bcr=$k ;;
        esac
    done <<< "$out"
    [[ -n "$img" && -n "$bc" && -n "$bcr" ]] || return 2
    printf '%s %s' "$(( img + bc ))" "$bcr"
}

# dc_dk_kb — images + build cache in KB, measured before and after
dc_dk_kb() {
    local v
    v=$(dc_dk_df) || return 1
    printf '%s' "${v%% *}"
}

# dc_dk_where — the engine docker would use now: DC_DKH its host
# (DOCKER_HOST first, as the docker CLI does; empty when it could not be
# read), DC_DKC the current context's name when a plain word. Returns 124
# when docker did not answer in time, other non-zero when context inspect
# failed (a docker CLI without contexts).
dc_dk_where() {
    local out rc=0
    DC_DKC=""
    DC_DKH="${DOCKER_HOST:-}"
    if [[ -z "$DC_DKH" ]]; then
        out=$(dc_in_limit 10 docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || rc=$?
        (( rc == 0 )) && DC_DKH=$(tail -n 1 <<< "$out")
    fi
    [[ "$DC_DKH" == unix://* ]] || return "$rc"
    DC_DKC=$(dc_in_limit 10 docker context show 2>/dev/null | tail -n 1)
    [[ "$DC_DKC" =~ ^[A-Za-z0123456789_.+-]+$ ]] || DC_DKC=""
    return 0
}

# dc_dk_pin — every later docker command goes to the context just read, so
# a "docker context use" elsewhere cannot send it to another engine. Not
# with DOCKER_HOST: --context would override it.
dc_dk_pin() {
    DC_DK=(docker)
    [[ -z "${DOCKER_HOST:-}" && -n "$DC_DKC" ]] && DC_DK=(docker --context "$DC_DKC")
    return 0
}

# dc_dk_read — DC_WHY[9] empty when Docker can be offered: the engine of the
# current context is on this Mac (a unix socket) and answers. Sets DC_P[9]
# (the context), DC_DKB (reclaimable build cache KB), DC_DKN (untagged images).
# "Not on this Mac" only for a host that was read and is not a unix socket.
dc_dk_read() {
    local rc v n
    DC_P[9]=""; DC_K[9]=""; DC_PT[9]=0; DC_WHY[9]=""; DC_DKB=""; DC_DKN=""
    dc_tool docker; rc=$?
    if (( rc != 0 )); then
        dc_row 9 docker "$rc" ""
        return 0
    fi
    dc_dk_where; rc=$?
    if [[ -z "$DC_DKH" ]]; then
        (( rc == 124 )) && DC_WHY[9]="$(t K_dc_r_engine)" || DC_WHY[9]="$(t K_dc_r_odd)"
        return 0
    fi
    if [[ "$DC_DKH" != unix://* ]]; then
        DC_WHY[9]="$(t K_dc_r_remote)"
        return 0
    fi
    DC_P[9]="$DC_DKC"
    dc_dk_pin
    v=$(dc_dk_df); rc=$?
    if (( rc != 0 )); then
        (( rc == 2 )) && DC_WHY[9]="$(t K_dc_r_odd)" || DC_WHY[9]="$(t K_dc_r_engine)"
        return 0
    fi
    DC_DKB="${v#* }"
    n=$(dc_in_limit 10 "${DC_DK[@]}" images -q --filter dangling=true 2>/dev/null) || { DC_WHY[9]="$(t K_dc_r_engine)"; return 0; }
    DC_DKN=$(printf '%s\n' "$n" | grep -c '[0123456789abcdef]')
    if (( DC_DKB == 0 && DC_DKN == 0 )); then
        DC_WHY[9]="$(t K_dc_r_none)"
    fi
    return 0
}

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

    # Not for Quick optimize, which never offers these two: measuring a big
    # pnpm store takes seconds.
    if [[ "${1:-}" != qo ]]; then
        dc_tool pnpm; rc=$?; p=""
        (( rc == 0 )) && p=$(dc_pnpm store path 2>/dev/null | tail -n 1)
        [[ "$p" == /* ]] || p=""
        dc_row 1 pnpm "$rc" "$p"

        dc_tool go; rc=$?; p=""
        (( rc == 0 )) && p=$(dc_in env GOTOOLCHAIN=local go env GOMODCACHE 2>/dev/null | tail -n 1)
        [[ "$p" == /* ]] || p=""
        dc_row 2 go "$rc" "$p"
    fi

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

    # Nor does Quick optimize offer any of the rows below: it does not ask them.
    if [[ "${1:-}" == qo ]]; then
        for rc in 1 2 6 7 8 9; do
            DC_P[rc]=""; DC_K[rc]=""; DC_PT[rc]=0; DC_WHY[rc]="qo"
        done
        return 0
    fi

    dc_tool uv; rc=$?; p=""
    (( rc == 0 )) && p=$(dc_in uv cache dir 2>/dev/null | tail -n 1)
    [[ "$p" == /* ]] || p=""
    dc_row 6 uv "$rc" "$p"

    dc_tool bun; rc=$?; p=""
    if (( rc == 0 )) && ! dc_bun_new; then
        DC_P[7]=""; DC_K[7]=""; DC_PT[7]=0; DC_WHY[7]="$(t K_dc_r_old)"
    else
        (( rc == 0 )) && p=$(dc_in bun pm cache 2>/dev/null | tail -n 1)
        [[ "$p" == /* ]] || p=""
        dc_row 7 bun "$rc" "$p"
    fi

    # The prune is given the folder shown (--cache-dir), so what is shown is
    # what is pruned (dev_caches.md §3).
    dc_tool hf; rc=$?
    p=$(dc_hf_dir)
    if (( rc == 0 )) && ! dc_hf_prune; then
        DC_P[8]=""; DC_K[8]=""; DC_PT[8]=0; DC_WHY[8]="$(t K_dc_r_old)"
    else
        dc_row 8 hf "$rc" "$p"
    fi

    dc_dk_read
}

# dc_dk_what — what Docker's two commands may remove, as measured
dc_dk_what() {
    printf "$(t K_dc_dk_what)" "$DC_DKN" "$(cl_size "$DC_DKB")"
}

dc_draw() {
    local i id
    DC_SEL=()
    act_open "$(t K_dc_body)"
    for (( i = 0; i < ${#DC_IDS[@]}; i++ )); do
        id=${DC_IDS[i]}
        if [[ -z "${DC_WHY[i]}" && "$id" == docker ]]; then
            DC_SEL[${#DC_SEL[@]}]=$i
            ui_item "${#DC_SEL[@]}" "$(dc_name "$id")" "${DC_P[i]}"
            cc_sub "$(dc_cmd "$id")"
            cc_sub "$(dc_dk_what)"
            cc_sub "$(dc_eff "$id")"
        elif [[ -z "${DC_WHY[i]}" ]]; then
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
        dc_xe_item
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            x|X) dc_xe_on && dc_xe ;;
            *) if cl_pick "${#DC_SEL[@]}" "$REPLY"; then dc_clean; scan=1; else CC_BAD=1; fi ;;
        esac
    done
}

dc_clean() {
    local j i id rc=0 r k b a before=0 after=0 ran=0 kb=0 pt=0 dk=0 unk=0 brew=0 more=""
    act_open ""
    section "$(t K_dc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for j in "${CL_PICK[@]}"; do
        i=${DC_SEL[j]}; id=${DC_IDS[i]}
        if [[ "$id" == docker ]]; then
            # Docker has no folder: what it may remove, not a size to add up.
            printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$(dc_name "$id")")"
            cc_sub "$(dc_cmd "$id")"
            cc_sub "$(dc_dk_what)"
            dk=1
            continue
        fi
        printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" \
            "$(trunc_text "$(( W - 4 ))" "$(dc_name "$id") $G_SEP $(cc_kb_size "${DC_K[i]}" "${DC_PT[i]}")")"
        cc_sub "$(dc_cmd "$id")"
        [[ "${DC_K[i]}" =~ ^[0-9]+$ ]] && kb=$(( kb + DC_K[i] ))
        (( DC_PT[i] == 1 )) && pt=1
    done
    printf '\n'
    # Most rows remove only part of their store: K_dc_sel, not K_cc_sel.
    (( ${#CL_PICK[@]} > dk )) && note "$(printf "$(t K_dc_sel)" "$(( ${#CL_PICK[@]} - dk ))" "$(cc_kb_size "$kb" "$pt")")"
    (( dk == 1 )) && note "$(t K_dc_dk_sel)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'

    for j in "${CL_PICK[@]}"; do
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        i=${DC_SEL[j]}; id=${DC_IDS[i]}
        if [[ "$id" == docker ]]; then
            # The context may have changed since the list ("docker context
            # use" in another terminal): never prune an engine not shown.
            dc_dk_where
            task_stopped && { (( rc == 0 )) && rc=130; break; }
            if [[ "$DC_DKH" != unix://* || "$DC_DKC" != "${DC_P[i]}" ]]; then
                finding "$C_YELLOW" "$(t K_dc_now_ctx)"
                ACT_LEFT=$(( ACT_LEFT + 1 ))
                continue
            fi
            dc_dk_pin
            b=$(dc_dk_kb)
        else
            b=$(cl_kb "${DC_P[i]}")
        fi
        # Again: measuring a large folder takes a while.
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        r=0
        case "$id" in
            npm)  task_run "npm cache clean --force" \
                      dc_in env npm_config_update_notifier=false npm cache clean --force || r=$? ;;
            pnpm) task_run "pnpm store prune" dc_pnpm store prune || r=$? ;;
            go)   task_run "go clean -modcache" dc_in env GOTOOLCHAIN=local go clean -modcache || r=$? ;;
            brew) brew=1
                  task_run "brew cleanup --prune=30" \
                      dc_in env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_AUTOREMOVE=1 brew cleanup --prune=30 || r=$? ;;
            dd)
                if dc_xcode_busy; then
                    finding "$C_YELLOW" "$(t K_dc_now_xcode)"
                    ACT_LEFT=$(( ACT_LEFT + 1 ))
                    continue
                fi
                task_run "$(dc_name dd)" dc_rm_dd || r=$? ;;
            sim)  task_run "xcrun simctl delete unavailable" dc_in xcrun simctl delete unavailable || r=$? ;;
            # uv may wait up to 5 minutes for another uv to let go of the cache.
            uv)   task_run "uv cache prune" dc_in uv cache prune || r=$? ;;
            bun)  task_run "bun pm cache prune" dc_in bun pm cache prune || r=$? ;;
            hf)   task_run "hf cache prune --yes --cache-dir" dc_in env HF_HUB_DISABLE_UPDATE_CHECK=1 \
                      hf cache prune --yes --cache-dir "${DC_P[i]}" || r=$? ;;
            # The builder named after the context is the engine's own, the
            # one docker system df measures (dev_caches.md §4). Never -a, never
            # volumes, containers or the disk image.
            docker)
                if [[ -n "${DC_P[i]}" ]]; then
                    task_run "docker builder prune" dc_in env BUILDX_BUILDER="${DC_P[i]}" \
                        "${DC_DK[@]}" builder prune -f --filter until=168h || r=$?
                else
                    task_run "docker builder prune" dc_in "${DC_DK[@]}" builder prune -f --filter until=168h || r=$?
                fi
                task_run "docker image prune" dc_in "${DC_DK[@]}" image prune -f || { k=$?; (( r == 0 )) && r=$k; } ;;
        esac
        (( r == 0 )) || rc=$r
        ran=$(( ran + 1 ))
        if [[ "$id" == docker ]]; then
            a=$(dc_dk_kb)
        else
            a=$(cl_kb "${DC_P[i]}")
            # npm and Go remove the folder itself: gone means nothing is left.
            [[ -z "$a" && ! -e "${DC_P[i]}" && ! -L "${DC_P[i]}" ]] && a=0
        fi
        printf '    %s%s%s\n' "$C_MUTED" \
            "$(trunc_text "$(( W - 4 ))" "$(cl_size "${b:-}") → $(cl_size "${a:-}")")" "$C_RESET"
        # Not measured before or after: not counted, and the card says so.
        if [[ -n "$b" && -n "$a" ]]; then
            before=$(( before + b )); after=$(( after + a ))
        else
            unk=1
        fi
    done
    (( ran > 0 )) || { act_cancel "$(t K_cancelled)"; return 0; }
    (( before > after )) || after=$before
    (( unk == 1 )) && more=$(t K_dc_unmeasured)
    # Only brew's download cache is measured, not the old versions it removes.
    (( brew == 1 )) && more+="${more:+ }$(t K_dc_cellar)"
    cc_result "$rc" K_act_run "$(cl_size "$(( before - after ))")" "$more"
}

# ---------------------------------------------------------------- Xcode extras
# Opened with x from Developer caches. Old DeviceSupport folders and Archives
# go to the Trash through the cf_* list (clean_files.sh), so Put Back works;
# nothing is picked until typed. Simulator runtimes are only listed: one
# deleted with simctl can come back after a restart, so macopt points to
# Xcode's own Settings instead (docs/research/verification/xcode_extras.md).
# Only the default folders are read; Archives moved in Xcode's Locations are not.
DC_XE="$HOME/Library/Developer/Xcode"

# dc_xe_on — something to open: Xcode's folder, or a full Xcode selected.
# Only tests folders: the walk opens Developer caches.
dc_xe_on() {
    local p
    [[ -d "$DC_XE" ]] && return 0
    p=$(xcode-select -p 2>/dev/null)
    [[ -d "$p" && "$p" != */CommandLineTools ]]
}

dc_xe_item() {
    if dc_xe_on; then
        ui_item x "$(t K_dc_xe)" "$(t K_dc_xe_d)"
    else
        ui_item_off x "$(t K_dc_xe)" "$(t K_dc_r_none)"
    fi
}

# dc_xe_dir_ok <folder> — a real folder, with no link on the way to it
dc_xe_dir_ok() { [[ -d "$1" && ! -L "$1" ]] && cl_parent_ok "$1"; }

# dc_xe_why <folder>... — empty when one of them can be read; else why not
dc_xe_why() {
    local d seen=0
    for d in "$@"; do
        dc_xe_dir_ok "$d" && return 0
        if [[ -L "$d" ]] || { [[ -e "$d" ]] && ! cl_parent_ok "$d"; }; then seen=1; fi
    done
    if (( seen == 1 )); then t K_dc_xe_r_link; else t K_dc_r_none; fi
}

# dc_xe_read — DC_XW[0..2]: why DeviceSupport, Archives or runtimes are off
dc_xe_read() {
    local p
    DC_XW=()
    DC_XW[0]=$(dc_xe_why "$DC_XE"/*DeviceSupport)
    DC_XW[1]=$(dc_xe_why "$DC_XE/Archives")
    # xcrun is a Command Line Tools shim: without them it offers to install.
    p=$(xcode-select -p 2>/dev/null)
    if ! [[ -d "$p" ]] || ! xcrun --find simctl > /dev/null 2>&1 < /dev/null; then
        DC_XW[2]=$(t K_dc_r_xcode_no)
    else
        DC_XW[2]=""
    fi
}

# dc_xe_denied <folder> — 1 (and DC_XDEN gets it) when it cannot be listed
dc_xe_denied() {
    ls "$1" > /dev/null 2>&1 && return 1
    DC_XDEN[${#DC_XDEN[@]}]="$1"
}

# dc_xe_ds_scan — one row per OS version folder in each *DeviceSupport
# folder. The 2 most recently changed of each folder (platform) are marked:
# a device may still use them. By date, not by name, which differs between
# Xcode versions (xcode_extras.md §1).
dc_xe_ds_scan() {
    local d f i j n kb m names times
    cf_list_reset
    DC_XDEN=()
    CF_NOW=$(date +%s)
    for d in "$DC_XE"/*DeviceSupport; do
        dc_xe_dir_ok "$d" || continue
        dc_xe_denied "$d" && continue
        names=(); times=()
        while IFS= read -r -d '' f; do
            [[ "$f" == *$'\n'* || -L "$f" ]] && continue
            m=$(stat -f %m "$f" 2>/dev/null)
            [[ "$m" =~ ^[0123456789]+$ ]] || m=0
            names[${#names[@]}]="$f"; times[${#times[@]}]=$m
        done < <(find -P "$d" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null)
        for (( i = 0; i < ${#names[@]}; i++ )); do
            n=0
            for (( j = 0; j < ${#names[@]}; j++ )); do
                (( times[j] > times[i] || (times[j] == times[i] && j < i) )) && n=$(( n + 1 ))
            done
            kb=$(cl_kb "${names[i]}")
            if (( n < 2 )); then
                cf_add "${names[i]}" "$(cf_show "${names[i]}")" "$kb" "$(cl_size "$kb")" "$(t K_dc_xe_ds_new)"
            else
                cf_add "${names[i]}" "$(cf_show "${names[i]}")" "$kb" \
                    "$(cl_size "$kb") $G_SEP $(cf_age "$(cf_days "${times[i]}")")"
            fi
        done
    done
    cf_sort
}

# dc_xe_ar_scan — every <date>/<name>.xcarchive in the default Archives
# folder; each is marked: it holds the app, and its dSYMs when its dSYMs
# folder has something in it (a dwarf-only build has none)
dc_xe_ar_scan() {
    local d="$DC_XE/Archives" f kb mk
    cf_list_reset
    DC_XDEN=()
    CF_NOW=$(date +%s)
    if dc_xe_dir_ok "$d" && ! dc_xe_denied "$d"; then
        while IFS= read -r -d '' f; do
            [[ "$f" == *$'\n'* || -L "$f" ]] && continue
            kb=$(cl_kb "$f")
            mk=K_dc_xe_ar_nodsym
            [[ -d "$f/dSYMs" && ! -L "$f/dSYMs" && -n "$(ls -A "$f/dSYMs" 2>/dev/null)" ]] && mk=K_dc_xe_ar_mark
            cf_add "$f" "$(cf_show "$f")" "$kb" \
                "$(cl_size "$kb") $G_SEP $(cf_age "$(cf_days "$(stat -f %m "$f" 2>/dev/null)")")" "$(t "$mk")"
        done < <(find -P "$d" -mindepth 2 -maxdepth 2 -type d -name '*.xcarchive' -print0 2>/dev/null)
    fi
    cf_sort
}

dc_xe_head() { # dc_xe_head <body key> <title key>
    local d
    note "$(t "$1")"
    for d in ${DC_XDEN[@]+"${DC_XDEN[@]}"}; do
        printf '\n'
        finding "$C_YELLOW" "$(printf "$(t K_jk_denied)" "$(cf_show "$d")")"
    done
    (( ${#CF_P[@]} > 0 )) || return 0
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t "$2")" "${#CF_P[@]}" "$CF_SUM")"
    printf '\n'
}
dc_xe_ds_head() { dc_xe_head K_dc_xe_ds_body K_dc_xe_ds_title; }
dc_xe_ar_head() { dc_xe_head K_dc_xe_ar_body K_dc_xe_ar_title; }

# Right before the Trash: Xcode may read these while it, Simulator or a build
# runs. Unknown counts as running.
dc_xe_recheck() {
    dc_xcode_busy || return 0
    act_cancel "$(t K_dc_xe_busy)"
    return 1
}

# dc_xe_trash <ds|ar> — scan, pick, confirm, then the Trash
dc_xe_trash() {
    cf_wait
    "dc_xe_$1_scan"
    if (( ${#CF_P[@]} == 0 )); then
        act_open ""
        "dc_xe_$1_head"
        act_cancel "$(t K_dc_xe_none)"
        return 0
    fi
    cf_choose "dc_xe_$1_head" || return 0
    if [[ "$1" == ar ]]; then
        cf_confirm "$(t K_dc_xe_ar_warn)" "$C_RED" || return 0
    elif cf_picked_marked; then
        cf_confirm "$(t K_dc_xe_ds_warn)" || return 0
    else
        cf_confirm "" || return 0
    fi
    cf_trash_run dc_xe_recheck
}

# Simulator runtimes, listed as simctl prints them: its format is known only
# from developers' posts, so it is not parsed (xcode_extras.md §3). Should
# it hang, the screen waits DC_XE_RT_LIMIT seconds at most.
DC_XE_RT_LIMIT=30
dc_xe_rt_read() {
    DC_RT=$(dc_in_limit "$DC_XE_RT_LIMIT" xcrun simctl runtime list 2>/dev/null)
    DC_RT_RC=$?
}

dc_xe_rt_draw() {
    local l i n=0 tab=$'\t'
    note "$(t K_dc_xe_rt_body)"
    printf '\n'
    if (( DC_RT_RC != 0 )); then
        finding "$C_YELLOW" "$(t K_dc_xe_rt_fail)"
        return 0
    fi
    while IFS= read -r l; do
        l=$(cc_disp "${l//$tab/ }")
        [[ -n "${l//[[:space:]]/}" ]] || continue
        n=$(( n + 1 ))
        wrap_text "$(( W - 4 ))" "$l"
        for (( i = 0; i < ${#WRAPPED[@]}; i++ )); do
            printf '  %s%s%s\n' "$C_MUTED" "${WRAPPED[i]}" "$C_RESET"
        done
    done <<< "$DC_RT"
    (( n > 0 )) || note "$(t K_dc_xe_rt_empty)"
}

dc_xe() {
    while :; do
        dc_xe_read
        act_open "$(t K_dc_xe_body)"
        if [[ -z "${DC_XW[0]}" ]]; then ui_item 1 "$(t K_dc_xe_ds)" "$(t K_dc_xe_ds_d)"
        else ui_item_off 1 "$(t K_dc_xe_ds)" "${DC_XW[0]}"; fi
        if [[ -z "${DC_XW[1]}" ]]; then ui_item 2 "$(t K_dc_xe_ar)" "$(t K_dc_xe_ar_d)"
        else ui_item_off 2 "$(t K_dc_xe_ar)" "${DC_XW[1]}"; fi
        if [[ -z "${DC_XW[2]}" ]]; then ui_item 3 "$(t K_dc_xe_rt)" "$(t K_dc_xe_rt_d)"
        else ui_item_off 3 "$(t K_dc_xe_rt)" "${DC_XW[2]}"; fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) [[ -z "${DC_XW[0]}" ]] && dc_xe_trash ds ;;
            2) [[ -z "${DC_XW[1]}" ]] && dc_xe_trash ar ;;
            3) [[ -z "${DC_XW[2]}" ]] && view_static dc_xe_rt_read dc_xe_rt_draw ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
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
    local out rc=0
    case "$1" in
        0) out=$(lg_user_find | xargs -0 stat -f %z 2>/dev/null | lg_sum) ;;
        1) out=$(lg_crash_find | xargs -0 stat -f %z 2>/dev/null | lg_sum) ;;
        2) out=$(lg_sys_find preview 2>/dev/null | lg_sum; exit "${PIPESTATUS[0]}") || rc=$? ;;
    esac
    LG_N[$1]="${out% *}"; LG_B[$1]="${out#* }"
    # A find that failed and counted nothing has not seen "nothing old": both
    # stay empty, unknown.
    if (( rc != 0 && LG_N[$1] == 0 )); then LG_N[$1]=""; LG_B[$1]=""; fi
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

lg_count() { # lg_count <area> — "3 files, 1.2 MB"; ? when it is unknown
    [[ -n "${LG_N[$1]}" ]] || { printf '?'; return 0; }
    printf "$(t K_lg_n)" "${LG_N[$1]}" "$(fmt_bytes "${LG_B[$1]}" 1000)"
}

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

# lg_clean — empty areas among the picked ones are shown and skipped, and so
# is the system area when it could not be read
lg_clean() {
    local a sel=() n=0 bytes=0 rc=0 r before=0 after=0 b was told=0 skip="" more=""
    act_open ""
    for a in "${CL_PICK[@]}"; do
        if (( a == 2 )) && [[ -z "${LG_N[2]}" ]]; then
            note "$(t K_lg_sys_what)"
            told=1
            # No admin rights, or find failed: the system area is skipped,
            # the others go on.
            if ! auth_sudo; then
                skip="$(lg_name 2) $G_SEP $(t K_auth_fail)"
                continue
            fi
            lg_measure 2
            [[ -n "${LG_N[2]}" ]] || skip="$(lg_name 2) $G_SEP $(t K_lg_unread)"
        fi
    done

    section "$(t K_cc_will)" "${C_HUE[CUR_G]}"
    printf '\n'
    for a in "${CL_PICK[@]}"; do
        if (( a == 2 )) && [[ -n "$skip" ]]; then
            finding "$C_MUTED" "$skip"
            ACT_LEFT=$(( ACT_LEFT + 1 ))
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
    (( ${#sel[@]} > 0 )) || { act_cancel "${skip:-$(t K_lg_nothing)}"; return 0; }
    printf '\n'
    note "$(printf "$(t K_cc_sel)" "$n" "$(fmt_bytes "$bytes" 1000)")"
    for a in "${sel[@]}"; do
        (( a == 1 )) && note "$(printf "$(t K_lg_crash_note)" "$(t K_g_fix) › $(t K_it_crash)")"
        (( a == 2 && told == 0 )) && note "$(t K_lg_sys_what)"
    done
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'

    for a in "${sel[@]}"; do
        task_stopped && { (( rc == 0 )) && rc=130; break; }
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
        lg_measure "$a"
        if [[ -n "${LG_B[a]}" ]]; then
            before=$(( before + b )); after=$(( after + LG_B[a] ))
        else
            more=$(t K_dc_unmeasured)
        fi
        printf '    %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$was → $(lg_count "$a")")" "$C_RESET"
    done
    (( before > after )) || after=$before
    cc_result "$rc" K_cc_act "$(fmt_bytes "$(( before - after ))" 1000)" "$more"
    return 0
}
