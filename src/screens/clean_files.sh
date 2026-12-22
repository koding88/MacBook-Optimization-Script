# shellcheck shell=bash
# clean_files.sh — Cleanup group: the Trash, old installers, build folders,
# and one app with its leftovers. Everything removed here goes to the Trash
# through Finder (cl_trash), so Put Back works; emptying the Trash is the one
# step that cannot be undone.

# Overridable, so tests can point them at fake folders.
CF_APPS_DIR=/Applications
CF_LIB_DIR=/Library

# ---------------------------------------------------------------- shared
# cf_show <path> — for the screen: ~ for the home folder, no control characters
cf_show() { tilde "$1" | LC_ALL=C tr -d '\000-\037\177'; }

# cf_tail <width> <text> — cut from the left, so a path keeps its file name
cf_tail() {
    local s="$2" n=$(( $1 - 1 )) k
    (( $(disp_width "$s") <= $1 )) && { printf '%s' "$s"; return 0; }
    (( ${#s} > n )) && s="${s:${#s}-n}"
    # Marks (a decomposed "ệ") take no cell: take more while there is room.
    while k=$(disp_width "$s"); (( k < $1 - 1 && n < ${#2} )); do
        n=$(( n + $1 - 1 - k )); (( n > ${#2} )) && n=${#2}
        s="${2:${#2}-n}"
    done
    while [[ -n "$s" ]] && (( k > $1 - 1 )); do s="${s#?}"; k=$(disp_width "$s"); done
    # A mark left without its letter goes too.
    while [[ "${s:0:1}" == [![:ascii:]] ]] && (( $(disp_width "${s:0:1}") == 0 )); do s="${s#?}"; done
    printf '…%s' "$s"
}

# cf_days <epoch> — whole days since then; 0 when unknown or in the future
cf_days() {
    [[ "$1" =~ ^[0-9]+$ ]] || { printf 0; return 0; }
    local d=$(( (CF_NOW - $1) / 86400 ))
    (( d < 0 )) && d=0
    printf '%s' "$d"
}

cf_age() { # cf_age <days> — "30 days old"
    case "$1" in
        0) t K_jk_age0 ;;
        1) t K_jk_age1 ;;
        *) printf "$(t K_jk_age)" "$1" ;;
    esac
}

# cf_parent_ok <path> — its real parent folder is where the path says, so no
# link on the way leads somewhere else
cf_parent_ok() { cl_parent_ok "$1"; }

cf_section() { section "$1" "${C_HUE[CUR_G]}"; }

cf_wait() {
    (( UI_COLOR == 1 )) || return 0
    act_open ""
    printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
}

# The list on screen: path, title, size (KB, empty when unknown), detail line,
# and a mark ("in use…") repeated on the confirm screen.
cf_list_reset() { CF_P=(); CF_T=(); CF_KB=(); CF_D=(); CF_M=(); }

cf_add() { # cf_add <path> <title> <KB> <detail> [mark]
    CF_P[${#CF_P[@]}]="$1"
    CF_T[${#CF_T[@]}]="$2"
    CF_KB[${#CF_KB[@]}]="$3"
    CF_D[${#CF_D[@]}]="$4"
    CF_M[${#CF_M[@]}]="${5:-}"
}

cf_sort() { # biggest first, unknown sizes last
    local i order=() P=() T=() K=() D=() M=()
    (( ${#CF_P[@]} > 1 )) || return 0
    while IFS=$'\t' read -r _ i; do
        order[${#order[@]}]=$i
    done < <(for i in "${!CF_P[@]}"; do printf '%s\t%s\n' "${CF_KB[i]:--1}" "$i"; done | sort -t $'\t' -k1,1nr -k2,2n)
    for i in "${order[@]}"; do
        P[${#P[@]}]="${CF_P[i]}"; T[${#T[@]}]="${CF_T[i]}"; K[${#K[@]}]="${CF_KB[i]}"
        D[${#D[@]}]="${CF_D[i]}"; M[${#M[@]}]="${CF_M[i]}"
    done
    CF_P=("${P[@]}"); CF_T=("${T[@]}"); CF_KB=("${K[@]}"); CF_D=("${D[@]}"); CF_M=("${M[@]}")
}

cf_sum() { # cf_sum <index>... — CF_SUM: their size; "+ unknown" when some are
    local i kb=0 unk=0
    for i in "$@"; do
        if [[ "${CF_KB[i]}" =~ ^[0-9]+$ ]]; then kb=$(( kb + CF_KB[i] )); else unk=1; fi
    done
    CF_SUM=$(cl_size "$kb")
    (( unk == 1 )) && CF_SUM=$(printf "$(t K_jk_plus_q)" "$CF_SUM")
    return 0
}

cf_row() { # cf_row <index> <number shown>
    local i="$1" d="${CF_D[$1]}" c="$C_MUTED"
    [[ -n "${CF_M[i]}" ]] && { d+=" $G_SEP ${CF_M[i]}"; c="$C_YELLOW"; }
    printf '  %s%3s%s  %s\n' "$C_BOLD" "$2" "$C_RESET" "$(cf_tail "$(( W - 8 ))" "${CF_T[i]}")"
    printf '       %s%s%s\n' "$c" "$(trunc_text "$(( W - 9 ))" "$d")" "$C_RESET"
}

# cf_choose <head fn> [tail fn] [what typing does] — the numbered list, then
# the picks. 0 with CL_PICK set; 1 to go back. A wrong answer changes
# nothing and redraws.
cf_choose() {
    local bad=0 i
    while :; do
        act_open ""
        "$1"
        for i in "${!CF_P[@]}"; do cf_row "$i" "$(( i + 1 ))"; done
        [[ -n "${2:-}" ]] && "$2"
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "${3:-$(t K_jk_pick)}"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 1 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        cl_pick "${#CF_P[@]}" "$REPLY" && return 0
        bad=1
    done
}

cf_picked_marked() {
    local k
    for k in "${CL_PICK[@]}"; do [[ -n "${CF_M[k]}" ]] && return 0; done
    return 1
}

# cf_confirm [warning] [colour] — what goes to the Trash, then y. 1 when
# cancelled. The warning is a note, or a finding in <colour> when a colour is
# passed (even an empty one, as without colours: the dot still sets it apart).
cf_confirm() {
    local k
    act_open ""
    cf_sum "${CL_PICK[@]}"
    cf_section "$(printf "$(t K_jk_conf)" "${#CL_PICK[@]}" "$CF_SUM")"
    printf '\n'
    for k in "${CL_PICK[@]}"; do cf_row "$k" "$(( k + 1 ))"; done
    printf '\n'
    if [[ -n "${1:-}" ]] && (( $# >= 2 )); then
        finding "$2" "$1"
    elif [[ -n "${1:-}" ]]; then
        note "$1"
    fi
    note "$(t K_jk_conf_note)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 1; }
}

cf_gone() { # cf_gone <path>... — prints each one still there; 1 when any is
    local p rc=0
    for p in "$@"; do
        if [[ -e "$p" || -L "$p" ]]; then
            printf '%s: %s\n' "$(t K_clx_e_left)" "$(cf_show "$p")"
            rc=1
        fi
    done
    return "$rc"
}

# cf_trash_run [recheck fn] — the picked rows to the Trash in one Finder call,
# after checking they are still what was scanned. The recheck prints its own
# reason and returns 1 to stop. CF_APP: the app being uninstalled, if picked.
cf_trash_run() {
    local k p paths=() rc rc2 moved=() n=0
    act_open ""
    for k in "${CL_PICK[@]}"; do
        p="${CF_P[k]}"
        if [[ -L "$p" || ! -e "$p" ]] || ! cf_parent_ok "$p"; then
            act_cancel "$(printf "$(t K_jk_changed)" "$(cf_show "$p")")"
            return 0
        fi
        paths[${#paths[@]}]="$p"
    done
    if [[ -n "${1:-}" ]] && ! "$1"; then
        return 0
    fi
    task_run "$(t K_jk_s_trash)" cl_trash "${paths[@]}"
    rc=$?
    task_run "$(t K_jk_s_gone)" cf_gone "${paths[@]}"
    rc2=$?
    (( rc == 0 )) && rc=$rc2
    for k in "${CL_PICK[@]}"; do
        [[ -e "${CF_P[k]}" || -L "${CF_P[k]}" ]] && continue
        moved[${#moved[@]}]=$k
        n=$(( n + 1 ))
    done
    cf_sum ${moved[@]+"${moved[@]}"}
    if (( rc != 0 && n > 0 )); then
        printf '\n'
        note "$(printf "$(t K_jk_partial)" "$n" "${#paths[@]}" "$CF_SUM")"
    fi
    if [[ -n "${CF_APP:-}" ]] && [[ -e "$CF_APP" || -L "$CF_APP" ]]; then
        printf '\n'
        note "$(t K_un_drag)"
    fi
    act_result "$rc" K_act_run "$(printf "$(t K_jk_ok)" "$n" "$CF_SUM")"
}

# ---------------------------------------------------------------- the Trash
# jk_trash_kb — JK_TKB: KB in ~/.Trash and in iCloud Drive's own Trash, which
# Finder shows as one; 1 (and empty) when macOS does not let this terminal
# read one of them (Full Disk Access). ~/.Trash comes first, so without that
# access nothing of iCloud Drive is touched. JK_TANY: 1 when anything but
# Finder's .DS_Store is there; a file only in iCloud takes no space here.
jk_trash_kb() {
    local d list kb sum=0 cloud="$HOME/Library/Mobile Documents"
    JK_TKB=""; JK_TANY=0
    for d in "$HOME/.Trash" "$cloud/.Trash" "$cloud/com~apple~CloudDocs/.Trash"; do
        [[ -e "$d" || -L "$d" ]] || continue
        list=$(ls -A "$d" 2>/dev/null) || return 1
        [[ -n "$list" && "$list" != .DS_Store ]] && JK_TANY=1
        kb=$(cl_kb "$d")
        [[ -n "$kb" ]] || return 1
        sum=$(( sum + kb ))
    done
    JK_TKB=$sum
}

jk_trash_row() {
    if jk_trash_kb; then
        if (( JK_TANY == 0 )); then
            mon_row "$(t K_jk_tr_size)" "$(t K_jk_tr_empty)"
        else
            mon_row "$(t K_jk_tr_size)" "$(cl_size "$JK_TKB")"
        fi
        return 0
    fi
    mon_row "$(t K_jk_tr_size)" "$(st "$C_YELLOW" "$(t K_jk_tr_fda)")"
    printf '\n'
    note "$(t K_jk_tr_fda_how)"
    return 1
}

# jk_empty_trash — Finder empties the Trash of every disk. A large Trash takes
# longer than AppleScript's default two-minute wait, hence the timeout.
jk_empty_trash() {
    local out rc
    out=$(osascript -e 'with timeout of 3600 seconds' \
        -e 'tell application "Finder" to empty trash' \
        -e 'end timeout' 2>&1)
    rc=$?
    (( rc == 0 )) && return 0
    case "$out" in
        *-1743*) printf '%s\n' "$(t K_clx_e_auto)" ;;
        *)       printf '%s\n' "$out" ;;
    esac
    return "$rc"
}

# jk_trash_left — 1 when ~/.Trash still holds anything but Finder's .DS_Store
jk_trash_left() {
    local n
    n=$(find -P "$HOME/.Trash" -mindepth 1 -maxdepth 1 ! -name .DS_Store 2>/dev/null | wc -l | tr -d ' ')
    [[ "$n" == 0 ]] && return 0
    printf "$(t K_jk_tr_left)\n" "$n"
    return 1
}

jk_trash() {
    while :; do
        act_open "$(t K_jk_tr_body)"
        jk_trash_row
        printf '\n'
        ui_item 1 "$(t K_jk_tr_o_empty)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) jk_trash_empty ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

jk_trash_empty() {
    local before="" rc text
    act_open "$(t K_jk_tr_warn)"
    jk_trash_row && before="$JK_TKB"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'
    task_run "$(t K_jk_tr_s_empty)" jk_empty_trash
    rc=$?
    if [[ -n "$before" ]]; then
        if (( rc == 0 )); then
            task_run "$(t K_jk_s_gone)" jk_trash_left
            rc=$?
        fi
        jk_trash_kb || JK_TKB="$before"
        text=$(printf "$(t K_jk_tr_ok)" "$(cl_size "$(( before > JK_TKB ? before - JK_TKB : 0 ))")")
    else
        # Not readable: Finder's answer is all there is.
        text="$(t K_jk_tr_ok_fda)"
    fi
    act_result "$rc" K_act_run "$text"
}

# ---------------------------------------------------------------- searching
# jk_find <folder>... <find tests…> — what find prints (end the tests with
# -print0), then "?<folder>" for each one it could not read. One in JK_DENIED
# is named already, and one deleted during the search does not count.
jk_find() {
    local err line d
    { err=$(find -P "$@" 2>&1 >&3); } 3>&1
    while IFS= read -r line; do
        [[ "$line" == "find: "* && "$line" != *": No such file or directory" ]] || continue
        line="${line#find: }"; line="${line%: *}"
        for d in ${JK_DENIED[@]+"${JK_DENIED[@]}"}; do [[ "$line" == "$d" ]] && continue 2; done
        printf '?%s\0' "$line"
    done <<< "$err"
}

# jk_unread <line of jk_find> — 0 when it is a folder find could not read; it
# is then in JK_UNREAD
jk_unread() {
    [[ "$1" == "?"* ]] || return 1
    JK_UNREAD[${#JK_UNREAD[@]}]="${1#?}"
}

# jk_f_none <text> — the list is empty: <text> says so, but not when a folder
# macopt could not read or did not enter may hold some
jk_f_none() {
    if (( ${#JK_DENIED[@]} + ${#JK_LINKED[@]} + ${#JK_UNREAD[@]} > 0 )); then
        act_cancel "$(t K_jk_f_none_part)"
    else
        act_cancel "$1"
    fi
}

# ---------------------------------------------------------------- installers
# jk_att_read — JK_ATT: the disk images attached now, from the image-path and
# image-alias lines of hdiutil info. 1 when that could not be read.
jk_att_read() {
    local out
    JK_ATT=""
    command -v hdiutil > /dev/null 2>&1 || return 1
    out=$(hdiutil info 2>/dev/null) || return 1
    JK_ATT=$(printf '%s\n' "$out" | sed -n \
        -e 's/^image-path[[:space:]]*:[[:space:]]*//p' \
        -e 's/^image-alias[[:space:]]*:[[:space:]]*//p')
    return 0
}

jk_attached() { # jk_attached <path>
    [[ -n "$JK_ATT" ]] || return 1
    printf '%s\n' "$JK_ATT" | grep -Fxq -e "$1" -e "/private$1"
}

jk_is_dmg() { [[ "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" == *.dmg ]]; }

jk_inst_add() { # jk_inst_add <path> <1 when attached images are known>
    local kb det
    jk_unread "$1" && return 0
    [[ "$1" == *$'\n'* ]] && return 0
    kb=$(cl_kb "$1")
    det="$(cl_size "$kb") $G_SEP $(cf_age "$(cf_days "$(stat -f %m "$1" 2>/dev/null)")")"
    if jk_open "$1"; then
        JK_BT[${#JK_BT[@]}]="$(cf_show "$1")"; JK_BD[${#JK_BD[@]}]="$det $G_SEP $(t K_jk_busy_open)"
    elif (( $2 == 1 )) && jk_attached "$1"; then
        JK_BT[${#JK_BT[@]}]="$(cf_show "$1")"; JK_BD[${#JK_BD[@]}]="$det $G_SEP $(t K_jk_busy)"
    elif (( $2 == 0 )) && jk_is_dmg "$1"; then
        JK_BT[${#JK_BT[@]}]="$(cf_show "$1")"; JK_BD[${#JK_BD[@]}]="$det $G_SEP $(t K_jk_busy_unk)"
    else
        cf_add "$1" "$(cf_show "$1")" "$kb" "$det"
    fi
}

jk_inst_scan() {
    local d f att=1
    cf_list_reset
    JK_BT=(); JK_BD=(); JK_DENIED=(); JK_LINKED=(); JK_UNREAD=()
    CF_NOW=$(date +%s)
    jk_att_read || att=0
    JK_RUNOK=1
    cl_run_read || JK_RUNOK=0
    jk_f_denied "$HOME/Downloads" "$HOME/Desktop"
    for d in "$HOME/Downloads" "$HOME/Desktop"; do
        [[ -d "$d" && ! -L "$d" ]] || continue
        while IFS= read -r -d '' f; do
            jk_inst_add "$f" "$att"
        # Packages can be folders (bundle packages); those are not entered.
        done < <(jk_find "$d" -maxdepth 2 \( -type d \( -iname '*.pkg' -o -iname '*.mpkg' \) -prune -print0 \) \
            -o \( -type f \( -iname '*.dmg' -o -iname '*.pkg' -o -iname '*.mpkg' -o -iname '*.iso' -o -iname '*.xip' \) -print0 \))
    done
    for f in "$CF_APPS_DIR"/Install\ macOS*.app "$HOME/Applications"/Install\ macOS*.app; do
        [[ -d "$f" && ! -L "$f" ]] && jk_inst_add "$f" "$att"
    done
    cf_sort
}

jk_inst_head() {
    jk_f_denied_draw
    note "$(t K_jk_in_body)"
    (( ${#CF_P[@]} > 0 )) || return 0
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_jk_in_title)" "${#CF_P[@]}" "$CF_SUM")"
    printf '\n'
}

jk_inst_tail() { # attached images: shown, not numbered
    local i
    (( ${#JK_BT[@]} > 0 )) || return 0
    printf '\n'
    for i in "${!JK_BT[@]}"; do
        printf '  %s%3s%s  %s\n' "$C_MUTED" "-" "$C_RESET" "$(cf_tail "$(( W - 8 ))" "${JK_BT[i]}")"
        printf '       %s%s%s\n' "$C_YELLOW" "$(trunc_text "$(( W - 9 ))" "${JK_BD[i]}")" "$C_RESET"
    done
    printf '\n'
    note "$(t K_jk_busy_note)"
}

# jk_open <path> — a package while Installer runs, or an "Install macOS" app
# that runs; when running apps cannot be read, both count as open
jk_open() {
    local lc id
    lc=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    case "$lc" in
        *.pkg|*.mpkg)
            (( ${JK_RUNOK:-0} == 1 )) || return 0
            cl_running com.apple.installer ;;
        *.app)
            (( ${JK_RUNOK:-0} == 1 )) || return 0
            id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null) || return 0
            [[ -n "$id" ]] || return 0
            cl_running "$id" ;;
        *) return 1 ;;
    esac
}

jk_inst_recheck() { # an image attached or an installer opened since the scan stops everything
    local k ok=1
    jk_att_read || ok=0
    JK_RUNOK=1
    cl_run_read || JK_RUNOK=0
    for k in "${CL_PICK[@]}"; do
        if jk_open "${CF_P[k]}" || { (( ok == 1 )) && jk_attached "${CF_P[k]}"; } || { (( ok == 0 )) && jk_is_dmg "${CF_P[k]}"; }; then
            act_cancel "$(printf "$(t K_jk_now_busy)" "$(cf_show "${CF_P[k]}")")"
            return 1
        fi
    done
    return 0
}

jk_inst() {
    cf_wait
    jk_inst_scan
    if (( ${#CF_P[@]} == 0 )); then
        act_open ""
        jk_inst_head
        jk_inst_tail
        jk_f_none "$(t K_jk_in_none)"
        return 0
    fi
    cf_choose jk_inst_head jk_inst_tail || return 0
    cf_confirm "" || return 0
    cf_trash_run jk_inst_recheck
}

# ---------------------------------------------------------------- build folders
# jk_bd_roots — JK_ROOTS: the usual project folders that exist, by their real
# path, one per device:inode (a case-insensitive disk would otherwise list
# ~/Projects twice: pwd -P keeps the case as typed)
jk_bd_roots() {
    local d real id seen=" "
    JK_ROOTS=()
    for d in dev Developer Projects projects code Code src GitHub git workspace; do
        d="$HOME/$d"
        [[ -d "$d" && ! -L "$d" ]] || continue
        real=$(cd -P "$d" 2>/dev/null && pwd -P) || continue
        id=$(stat -f '%d:%i' "$real" 2>/dev/null) || continue
        [[ "$seen" == *" $id "* ]] && continue
        seen+="$id "
        JK_ROOTS[${#JK_ROOTS[@]}]="$real"
    done
}

# jk_bd_custom_ok <typed> — JK_CUSTOM: the real folder when it is an existing
# folder inside the home folder, not a link and not the home folder itself.
# The text counts as typed first; when that is no folder, as a terminal
# writes one dragged into it (My\ Projects), or in quotes.
jk_bd_custom_ok() {
    local p bare home real
    JK_CUSTOM=""
    case "$1" in
        \'*\'|\"*\") bare="${1:1:${#1}-2}" ;;
        *) bare=$(printf '%s' "$1" | LC_ALL=C sed 's/\\\(.\)/\1/g') ;;
    esac
    for p in "$1" "$bare"; do
        case "$p" in
            "~")   p="$HOME" ;;
            "~/"*) p="$HOME/${p#"~/"}" ;;
        esac
        while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
        [[ -d "$p" ]] && break
    done
    [[ "$p" == /* && "$p" != *$'\n'* ]] || return 1
    case "$p/" in */../*|*/./*) return 1 ;; esac
    [[ -d "$p" && ! -L "$p" ]] || return 1
    home=$(cd -P "$HOME" 2>/dev/null && pwd -P) || return 1
    real=$(cd -P "$p" 2>/dev/null && pwd -P) || return 1
    [[ "$real" == "$home"/?* ]] || return 1
    JK_CUSTOM="$real"
}

jk_bd_mark() { # jk_bd_mark <days>
    case "$1" in
        0) t K_jk_bd_inuse0 ;;
        1) t K_jk_bd_inuse1 ;;
        *) printf "$(t K_jk_bd_inuse)" "$1" ;;
    esac
}

# jk_bd_scan <folder>... — node_modules next to a package.json, target next to
# a Cargo.toml, .build next to a Package.swift; never inside node_modules,
# .git or Library, never through a link
jk_bd_scan() {
    local f par man kb m mm days det
    cf_list_reset
    JK_DENIED=(); JK_LINKED=(); JK_UNREAD=()
    CF_NOW=$(date +%s)
    while IFS= read -r -d '' f; do
        jk_unread "$f" && continue
        [[ "$f" == *$'\n'* || -L "$f" ]] && continue
        par="${f%/*}"
        case "${f##*/}" in
            node_modules) man="$par/package.json" ;;
            target)       man="$par/Cargo.toml" ;;
            .build)       man="$par/Package.swift" ;;
            *)            continue ;;
        esac
        [[ -f "$man" ]] || continue
        kb=$(cl_kb "$f")
        m=$(stat -f %m "$f" 2>/dev/null); [[ "$m" =~ ^[0-9]+$ ]] || m=$CF_NOW
        mm=$(stat -f %m "$man" 2>/dev/null)
        [[ "$mm" =~ ^[0-9]+$ ]] && (( mm > m )) && m=$mm
        days=$(cf_days "$m")
        det="${f##*/} $G_SEP $(cl_size "$kb")"
        if (( days < 7 )); then
            cf_add "$f" "$(cf_show "$par")" "$kb" "$det" "$(jk_bd_mark "$days")"
        else
            cf_add "$f" "$(cf_show "$par")" "$kb" "$det $G_SEP $(cf_age "$days")"
        fi
    done < <(jk_find "$@" -maxdepth 6 -type d \( \
        \( \( -name node_modules -o -name .git -o -name Library \) -prune -name node_modules -print0 \) \
        -o \( -name target -exec test -f '{}/../Cargo.toml' \; -prune -print0 \) \
        -o \( -name .build -exec test -f '{}/../Package.swift' \; -prune -print0 \) \))
    cf_sort
}

jk_bd_head() {
    jk_f_denied_draw
    note "$(t K_jk_bd_body)"
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_jk_bd_title)" "${#CF_P[@]}" "$CF_SUM")"
    printf '\n'
}

jk_bd_run() { # jk_bd_run <folder>...
    local warn=""
    cf_wait
    jk_bd_scan "$@"
    if (( ${#CF_P[@]} == 0 )); then
        act_open ""
        jk_f_denied_draw
        jk_f_none "$(t K_jk_bd_none)"
        return 0
    fi
    cf_choose jk_bd_head || return 0
    cf_picked_marked && warn="$(t K_jk_bd_warn)"
    cf_confirm "$warn" || return 0
    cf_trash_run ""
}

jk_bd_other() { # jk_bd_other [run fn] — jk_bd_run unless given
    local bad=0
    while :; do
        act_open "$(t K_jk_bd_ask)"
        (( bad == 1 )) && note "$(t K_jk_bd_bad)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if jk_bd_custom_ok "$REPLY"; then
            "${1:-jk_bd_run}" "$JK_CUSTOM"
            return 0
        fi
        bad=1
    done
}

# ---------------------------------------------------------------- build folders out of Time Machine
# `tmutil addexclusion` without -p or -v: a "sticky" exclusion, an extended
# attribute on the folder itself, set as the user (no root, no Full Disk
# Access). It follows the folder when it is moved or copied, and is lost
# when a tool deletes the folder and makes it again. macopt records each
# folder it marked (device:inode and path, tm-excluded.txt) and its Undo
# and Put everything back remove only those: a mark macopt did not add is
# never touched. Only the inode is compared: the path already fixes the
# volume, a folder made again gets a new inode, and the device number is the
# disk's node number, which can change when disks attach in another order.
# The state is read from the attribute, not only from
# `tmutil isexcluded`, which also says "[Excluded]" for a folder inside an
# excluded one. docs/research/verification/tm_build_exclusion.md
JK_TX_ATTR=com.apple.metadata:com_apple_backup_excludeItem
JK_TX_FILE="$STATE_DIR/tm-excluded.txt"
JK_TX_REQ="cmd:tmutil cmd:xattr"   # overridable, so tests can grey it out

# jk_tx_ok <record line> — JK_TXI, JK_TXP: device:inode and path, when the
# line is one macopt writes: a build folder inside the home folder
jk_tx_ok() {
    local re=$'^([0123456789]+:[0123456789]+)\t(/.+)$' home
    [[ "$1" =~ $re ]] || return 1
    JK_TXI="${BASH_REMATCH[1]}"; JK_TXP="${BASH_REMATCH[2]}"
    [[ "$JK_TXP" != *[[:cntrl:]]* ]] || return 1
    case "$JK_TXP/" in */../*|*/./*|*//*) return 1 ;; esac
    case "${JK_TXP##*/}" in node_modules|target|.build) ;; *) return 1 ;; esac
    home=$(cd -P "$HOME" 2>/dev/null && pwd -P) || return 1
    [[ "$JK_TXP" == "$home"/?* ]]
}

# jk_tx_recs — JK_RI, JK_RP: the folders macopt marked; JK_RBAD: lines not
# understood. 1 when the list cannot be read.
jk_tx_recs() {
    local line
    JK_RI=(); JK_RP=(); JK_RBAD=0
    [[ -e "$JK_TX_FILE" ]] || return 0
    [[ -f "$JK_TX_FILE" && -r "$JK_TX_FILE" ]] || return 1
    # An empty line counts as one not understood, so a file of them goes too.
    while IFS= read -r line || [[ -n "$line" ]]; do
        if jk_tx_ok "$line"; then
            JK_RI[${#JK_RI[@]}]="$JK_TXI"; JK_RP[${#JK_RP[@]}]="$JK_TXP"
        else
            JK_RBAD=$(( JK_RBAD + 1 ))
        fi
    done < "$JK_TX_FILE"
}

# jk_tx_kept — macopt has marked something it has not put back
jk_tx_kept() { [[ -s "$JK_TX_FILE" ]]; }

# jk_tx_lines <path> [ok] — the list without <path>; with "ok", only the
# lines macopt understands
jk_tx_lines() {
    local line
    [[ -f "$JK_TX_FILE" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -n "$line" ]] || continue
        [[ "$line" == *$'\t'* && "${line#*$'\t'}" == "$1" ]] && continue
        [[ -z "${2:-}" ]] || jk_tx_ok "$line" || continue
        printf '%s\n' "$line"
    done < "$JK_TX_FILE"
}

# jk_tx_put — the list becomes stdin; an empty one is removed
jk_tx_put() {
    local s
    s=$(cat)
    if [[ -z "$s" ]]; then
        rm -f "$JK_TX_FILE" && [[ ! -e "$JK_TX_FILE" ]]
    else
        printf '%s\n' "$s" | file_write "$JK_TX_FILE"
    fi
}

# jk_tx_rec <path> [device:inode] — record <path>, or forget it without one;
# "" as path drops the lines not understood. Under the state lock, so two
# macopt windows do not drop each other's lines. A folder in place of the
# list is refused: the new list would be moved into it.
jk_tx_rec() (
    trap '' INT # see state_lock
    local rc
    [[ ! -e "$JK_TX_FILE" || ( -f "$JK_TX_FILE" && -r "$JK_TX_FILE" ) ]] || return 1
    state_lock || return 1
    if [[ -z "$1" ]]; then
        jk_tx_lines "" ok | jk_tx_put
    else
        { jk_tx_lines "$1"; [[ -z "${2:-}" ]] || printf '%s\t%s\n' "$2" "$1"; } | jk_tx_put
    fi
    rc=$?
    state_unlock
    return "$rc"
)

# jk_tx_has <folder> — 0 Time Machine's mark is on it, 1 it is not, 2 unknown
jk_tx_has() {
    local names
    names=$(xattr "$1" 2>/dev/null) || return 2
    grep -Fxq -- "$JK_TX_ATTR" <<< "$names" && return 0
    return 1
}

jk_tx_id() { stat -f '%d:%i' "$1" 2>/dev/null; }

# jk_tx_same <folder> <device:inode> — 0 still the folder recorded (same
# inode), 1 it is not, 2 unknown: a folder on the way cannot be entered
jk_tx_same() {
    local id d="${1%/*}"
    if [[ ! -d "$1" || -L "$1" ]]; then
        while [[ -n "$d" && ! -d "$d" ]]; do d="${d%/*}"; done
        [[ -x "${d:-/}" ]] && return 1
        return 2
    fi
    id=$(jk_tx_id "$1") || return 2
    [[ "${id#*:}" == "${2#*:}" ]]
}

# jk_tx_ours <folder> — macopt recorded this very folder (not one made again
# at the same path)
jk_tx_ours() {
    local id line lines
    id=$(jk_tx_id "$1") || return 1
    jk_tx_ok "$id"$'\t'"$1" && [[ -f "$JK_TX_FILE" ]] || return 1
    lines=$(grep -F -- ":${id#*:}"$'\t'"$1" "$JK_TX_FILE") || return 1
    while IFS= read -r line; do
        [[ "${line#*:}" == "${id#*:}"$'\t'"$1" ]] && jk_tx_ok "$line" && return 0
    done <<< "$lines"
    return 1
}

# jk_tx_state <folder> — in (backed up), ours, other (marked, not by macopt),
# parent (left out with a folder above it, or by a setting or macOS), unk
jk_tx_state() {
    local out r
    jk_tx_has "$1"
    r=$?
    if (( r == 0 )); then
        if jk_tx_ours "$1"; then printf ours; else printf other; fi
        return 0
    fi
    (( r == 1 )) || { printf unk; return 0; }
    # One folder per call, and only the tag is read: tmutil prints the path
    # its own way (/System/Volumes/Data in front, accents decomposed).
    out=$(tmutil isexcluded "$1" 2>/dev/null) || { printf unk; return 0; }
    case "${out%%$'\n'*}" in
        "[Included]"[[:space:]]*) printf in ;;
        "[Excluded]"[[:space:]]*) printf parent ;;
        *) printf unk ;;
    esac
}

# jk_tx_step <key> <folder> — a task_run line that keeps the folder's end
jk_tx_step() {
    local l
    l="$(t "$1") $G_SEP "
    printf '%s%s' "$l" "$(cf_tail "$(( W - 6 - $(disp_width "$l") ))" "$(cf_show "$2")")"
}

# jk_tx_add_one <folder> — a task_run step: record it first (a Ctrl-C after
# the mark still leaves Undo its line), mark it, read the mark back
jk_tx_add_one() {
    local id rc r
    id=$(jk_tx_id "$1") && jk_tx_ok "$id"$'\t'"$1" && jk_tx_rec "$1" "$id" \
        || { printf '%s\n' "$(t K_jk_tx_e_save)"; return 1; }
    tmutil addexclusion "$1"
    rc=$?
    jk_tx_has "$1"
    r=$?
    (( r == 0 )) && return "$rc"
    # Not marked: nothing for Undo to do.
    (( r == 1 )) && { jk_tx_rec "$1" || printf '%s\n' "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"; }
    printf '%s\n' "$(t K_jk_tx_e_verify)"
    return 1
}

# jk_tx_rm_one <folder> <device:inode> — a task_run step: remove the mark,
# read back, forget. tmutil says 0 whether or not there was a mark: the
# attribute decides. A folder that cannot be checked keeps its line.
jk_tx_rm_one() {
    local r=2
    if jk_tx_same "$1" "$2"; then
        jk_tx_has "$1"
        r=$?
    fi
    if (( r == 0 )); then
        tmutil removeexclusion "$1"
        jk_tx_has "$1"
        r=$?
        (( r == 1 )) || { printf '%s\n' "$(t K_jk_tx_e_left)"; return 1; }
    elif (( r == 2 )); then
        printf '%s\n' "$(t K_jk_tx_e_read)"
        return 1
    fi
    jk_tx_rec "$1" || { printf '%s\n' "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"; return 1; }
}

jk_tx_head() {
    jk_f_denied_draw
    note "$(t K_jk_tx_body)"
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_jk_tx_title)" "${#CF_P[@]}" "$CF_SUM")"
    printf '\n'
}

jk_tx_tail() { # build folders already out of Time Machine: shown, not numbered
    local i
    (( ${#JK_XT[@]} > 0 )) || return 0
    printf '\n'
    for i in "${!JK_XT[@]}"; do
        printf '  %s%3s%s  %s\n' "$C_MUTED" "-" "$C_RESET" "$(cf_tail "$(( W - 8 ))" "${JK_XT[i]}")"
        printf '       %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 9 ))" "${JK_XD[i]}")" "$C_RESET"
    done
    printf '\n'
    note "$(t K_jk_tx_tail_note)"
}

jk_tx_confirm() {
    local k
    act_open ""
    cf_sum "${CL_PICK[@]}"
    cf_section "$(printf "$(t K_jk_tx_conf)" "${#CL_PICK[@]}" "$CF_SUM")"
    printf '\n'
    for k in "${CL_PICK[@]}"; do cf_row "$k" "$(( k + 1 ))"; done
    printf '\n'
    note "$(t K_jk_tx_note)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 1; }
}

# jk_tx_apply — mark the picked rows, after checking each is still a folder
# Time Machine backs up. Its breadcrumb and History line name the marks
# (CUR_ITEM), not the whole item, whose other rows move files to the Trash.
jk_tx_apply() {
    local k p rc=0 r marked=() CUR_ITEM=K_jk_tx_ra
    act_open ""
    for k in "${CL_PICK[@]}"; do
        p="${CF_P[k]}"
        if [[ -L "$p" || ! -d "$p" ]] || ! cf_parent_ok "$p" || [[ "$(jk_tx_state "$p")" != in ]]; then
            act_cancel "$(printf "$(t K_jk_tx_changed)" "$(cf_show "$p")")"
            return 0
        fi
    done
    for k in "${CL_PICK[@]}"; do
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        p="${CF_P[k]}"
        task_run "$(jk_tx_step K_jk_tx_s_add "$p")" jk_tx_add_one "$p"
        r=$?
        (( r != 0 && rc == 0 )) && rc=$r
        # Read here, not from the step: it ran apart from this shell.
        [[ "$(jk_tx_state "$p")" == ours ]] && marked[${#marked[@]}]=$k
    done
    cf_sum ${marked[@]+"${marked[@]}"}
    if (( rc != 0 && ${#marked[@]} > 0 )); then
        printf '\n'
        note "$(printf "$(t K_jk_tx_partial)" "${#marked[@]}" "${#CL_PICK[@]}" "$CF_SUM")"
    fi
    act_result "$rc" K_act_apply "$(printf "$(t K_jk_tx_ok)" "${#marked[@]}" "$CF_SUM")"
}

# jk_tx_run <folder>... — the build folders Time Machine backs up, numbered;
# the others shown with why they are not
jk_tx_run() {
    local i st P=() T=() K=() D=() M=()
    cf_wait
    jk_bd_scan "$@"
    JK_XT=(); JK_XD=()
    for i in ${CF_P[@]+"${!CF_P[@]}"}; do
        st=$(jk_tx_state "${CF_P[i]}")
        # A path macopt could not record is never marked.
        jk_tx_ok "0:0"$'\t'"${CF_P[i]}" || st=unk
        if [[ "$st" == in ]]; then
            P[${#P[@]}]="${CF_P[i]}"; T[${#T[@]}]="${CF_T[i]}"; K[${#K[@]}]="${CF_KB[i]}"
            D[${#D[@]}]="${CF_D[i]}"; M[${#M[@]}]=""
        else
            JK_XT[${#JK_XT[@]}]="${CF_T[i]}"
            JK_XD[${#JK_XD[@]}]="$(t "K_jk_tx_st_$st") $G_SEP ${CF_D[i]}"
        fi
    done
    CF_P=(${P[@]+"${P[@]}"}); CF_T=(${T[@]+"${T[@]}"}); CF_KB=(${K[@]+"${K[@]}"})
    CF_D=(${D[@]+"${D[@]}"}); CF_M=(${M[@]+"${M[@]}"})
    if (( ${#CF_P[@]} == 0 )); then
        act_open ""
        jk_f_denied_draw
        if (( ${#JK_XT[@]} == 0 )); then
            jk_f_none "$(t K_jk_bd_none)"
        else
            jk_tx_tail
            act_cancel "$(t K_jk_tx_none)"
        fi
        return 0
    fi
    cf_choose jk_tx_head jk_tx_tail "$(t K_jk_tx_pick)" || return 0
    jk_tx_confirm || return 0
    jk_tx_apply
}

# jk_tx_undo — Time Machine backs up again every folder macopt marked and
# that is still the same folder; Undo on the screen and Put everything back
# (named as in jk_tx_apply)
jk_tx_undo() {
    local i p r rc=0 n=0 gone=() CUR_ITEM=K_jk_tx_ra
    act_open ""
    if ! jk_tx_recs; then
        act_cancel "$(printf "$(t K_jk_tx_e_list)" "$(tilde "$JK_TX_FILE")")"
        return 0
    fi
    if (( ${#JK_RP[@]} + JK_RBAD == 0 )); then
        act_cancel "$(t K_jk_tx_nothing)"
        return 0
    fi
    for (( i = 0; i < ${#JK_RP[@]}; i++ )); do
        task_stopped && { (( rc == 0 )) && rc=130; break; }
        p="${JK_RP[i]}"
        jk_tx_same "$p" "${JK_RI[i]}"
        r=$?
        if (( r != 1 )); then
            task_run "$(jk_tx_step K_jk_tx_s_back "$p")" jk_tx_rm_one "$p" "${JK_RI[i]}"
            r=$?
            if (( r == 0 )); then n=$(( n + 1 )); elif (( rc == 0 )); then rc=$r; fi
        else
            # Moved, renamed, deleted or made again: not the folder macopt
            # marked, so nothing of it is touched.
            gone[${#gone[@]}]="$p"
            jk_tx_rec "$p" || rc=1
        fi
    done
    if (( JK_RBAD > 0 )); then
        jk_tx_rec "" || rc=1
        printf '\n'
        note "$(printf "$(t K_jk_tx_bad)" "$JK_RBAD")"
    fi
    if (( ${#gone[@]} > 0 )); then
        printf '\n'
        note "$(printf "$(t K_jk_tx_gone)" "${#gone[@]}")"
        # Whole, not cut: the list was the only place that had these paths.
        for p in "${gone[@]}"; do finding "$C_MUTED" "$(cf_show "$p")"; done
    fi
    jk_tx_kept && (( rc == 0 )) && rc=1
    act_result "$rc" K_act_undo "$(printf "$(t K_jk_tx_back_ok)" "$n")"
}

jk_build() {
    local r list tx why
    while :; do
        jk_bd_roots
        tx=1; why=""
        item_req "$JK_TX_REQ" || { tx=0; why="$REQ_WHY"; }
        act_open "$(t K_jk_bd_body)"
        list=""
        for r in ${JK_ROOTS[@]+"${JK_ROOTS[@]}"}; do list+="${list:+, }$(cf_show "$r")"; done
        kv "$(t K_jk_bd_where)" "${list:-$(t K_jk_bd_noroot)}"
        printf '\n'
        if (( ${#JK_ROOTS[@]} > 0 )); then
            ui_item 1 "$(t K_jk_bd_o_scan)"
        else
            ui_item_off 1 "$(t K_jk_bd_o_scan)" "$(t K_jk_bd_noroot)"
        fi
        ui_item 2 "$(t K_jk_bd_o_other)"
        printf '\n'
        if (( tx == 1 )); then
            cf_section "$(t K_it_tm)"
            printf '\n'
            if (( ${#JK_ROOTS[@]} > 0 )); then
                ui_item 3 "$(t K_jk_tx_o_scan)"
            else
                ui_item_off 3 "$(t K_jk_tx_o_scan)" "$(t K_jk_tx_noroot)"
            fi
            ui_item 4 "$(t K_jk_tx_o_other)"
            if jk_tx_kept; then
                ui_item 5 "$(t K_jk_tx_o_back)"
            else
                ui_item_off 5 "$(t K_jk_tx_o_back)" "$(t K_jk_tx_nothing)"
            fi
        else
            # One row: the reason (a missing command) would not fit beside three.
            ui_item_off 3 "$(t K_it_tm)" "$why"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) (( ${#JK_ROOTS[@]} > 0 )) && jk_bd_run "${JK_ROOTS[@]}" ;;
            2) jk_bd_other ;;
            3) (( tx == 1 && ${#JK_ROOTS[@]} > 0 )) && jk_tx_run "${JK_ROOTS[@]}" ;;
            4) (( tx == 1 )) && jk_bd_other jk_tx_run ;;
            5) (( tx == 1 )) && jk_tx_kept && jk_tx_undo ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# ---------------------------------------------------------------- large files, old downloads
# The user's own files, by size or by age. Sizes are the space each file
# takes on this disk (st_blocks), not its length: a file kept only in
# iCloud or a sparse disk image takes less, and the Trash frees only that.
# Ages are the creation date: macOS keeps no trustworthy "last opened"
# (Spotlight may be off; reading a file changes its access time). Found
# with find, so Spotlight indexing is not needed.
# docs/research/verification/large_old_files.md
JK_MAX=30

# jk_f_find <folder> [find tests…] — prints the files below <folder>, NUL
# ended, on this volume only. Never entered: ~/Library, hidden folders,
# node_modules, and bundles kept as one item (apps, Photos/Music/TV/iMovie
# libraries, Final Cut, Logic, GarageBand, disk image bundles, virtual
# machines, documents saved as a folder: Keynote, Pages, Numbers, RTFD,
# Lightroom, Capture One, Aperture, DEVONthink; Xcode archives, bundles,
# frameworks, plug-ins, kernel extensions): one file taken out of those
# breaks the whole. The document kinds are pruned only as folders: Keynote,
# Pages and Numbers also save as one plain file, which is listed. ~/Library
# is a -path pattern, so glob characters in the home path are escaped.
jk_f_find() {
    local d="$1" lib
    shift
    lib=$(printf '%s' "$HOME/Library" | sed 's/[][*?\\]/\\&/g')
    jk_find -x "$d" \( -path "$lib" -o \( -type d -name '.?*' \) -o -name node_modules \
        -o -iname '*.app' -o -iname '*.photoslibrary' -o -iname '*.photolibrary' -o -iname '*.musiclibrary' \
        -o -iname '*.tvlibrary' -o -iname '*.imovielibrary' -o -iname '*.fcpbundle' -o -iname '*.logicx' \
        -o -iname '*.band' -o -iname '*.sparsebundle' -o -iname '*.vmwarevm' -o -iname '*.pvm' -o -iname '*.utm' \
        -o \( -type d \( -iname '*.pkg' -o -iname '*.mpkg' -o -iname '*.key' -o -iname '*.pages' \
        -o -iname '*.numbers' -o -iname '*.rtfd' -o -iname '*.lrlibrary' -o -iname '*.cocatalog' \
        -o -iname '*.aplibrary' -o -iname '*.dtBase2' -o -iname '*.xcarchive' -o -iname '*.bundle' \
        -o -iname '*.framework' -o -iname '*.plugin' -o -iname '*.kext' \) \) \) -prune \
        -o -type f ! -name '.*' "$@" -print0
}

# jk_f_denied <folder>... — JK_DENIED: those macOS does not let this
# terminal read; JK_LINKED: those that are a link, which find does not follow
jk_f_denied() {
    local d
    for d in "$@"; do
        if [[ -L "$d" ]]; then
            JK_LINKED[${#JK_LINKED[@]}]="$d"
            continue
        fi
        [[ -d "$d" ]] || continue
        ls "$d" > /dev/null 2>&1 || JK_DENIED[${#JK_DENIED[@]}]="$d"
    done
}

# jk_f_add <path> — a row from one stat: the space it takes, the days since
# it was created, and a mark when moving it frees less than that: only in
# iCloud, another name for the same data (hard link), or sparse. JK_SP and
# JK_SS keep its length and modification time, to see before the Trash that
# it is the same file. JK_SKIP counts the files stat could not read.
jk_f_add() {
    local z b m bt fl nl kb mark=""
    jk_unread "$1" && return 0
    [[ "$1" == *$'\n'* ]] && return 0
    read -r z b m bt fl nl <<< "$(stat -f '%z %b %m %B %Xf %l' "$1" 2>/dev/null)"
    if ! [[ "$z" =~ ^[0123456789]{1,19}$ && "$b" =~ ^[0123456789]{1,19}$ && "$m" =~ ^[0123456789]{1,19}$ \
        && "$bt" =~ ^[0123456789]{1,19}$ && "${fl:-}" =~ ^[0123456789abcdefABCDEF]{1,8}$ \
        && "${nl:-}" =~ ^[0123456789]{1,9}$ ]]; then
        JK_SKIP=$(( JK_SKIP + 1 ))
        return 0
    fi
    kb=$(( b / 2 ))
    # SF_DATALESS (sys/stat.h): the data is only in iCloud.
    if (( (16#$fl & 0x40000000) != 0 )); then
        mark="$(t K_jk_f_cloud)"
    elif (( 10#$nl > 1 )); then
        mark="$(t K_jk_f_hard)"
    elif (( z > b * 512 + 1048576 )); then
        mark="$(printf "$(t K_jk_f_less)" "$(cl_size "$(( z / 1024 ))")")"
    fi
    cf_add "$1" "$(cf_show "$1")" "$kb" "$(cl_size "$kb") $G_SEP $(cf_age "$(cf_days "$bt")")" "$mark"
    JK_SP[${#JK_SP[@]}]="$1"
    JK_SS[${#JK_SS[@]}]="$z $m"
}

jk_f_reset() {
    cf_list_reset
    JK_SP=(); JK_SS=(); JK_DENIED=(); JK_LINKED=(); JK_UNREAD=(); JK_SKIP=0; JK_MORE=0
    CF_NOW=$(date +%s)
}

# jk_f_cap — biggest first, at most JK_MAX rows; JK_MORE: how many were left out
jk_f_cap() {
    cf_sort
    (( ${#CF_P[@]} > JK_MAX )) || return 0
    JK_MORE=$(( ${#CF_P[@]} - JK_MAX ))
    CF_P=("${CF_P[@]:0:JK_MAX}"); CF_T=("${CF_T[@]:0:JK_MAX}"); CF_KB=("${CF_KB[@]:0:JK_MAX}")
    CF_D=("${CF_D[@]:0:JK_MAX}"); CF_M=("${CF_M[@]:0:JK_MAX}")
}

jk_lg_scan() { # jk_lg_scan <MB> — files longer than <MB> million bytes in the home folder
    local f
    jk_f_reset
    jk_f_denied "$HOME/Desktop" "$HOME/Documents" "$HOME/Downloads"
    while IFS= read -r -d '' f; do
        jk_f_add "$f"
    done < <(jk_f_find "$HOME" -size +"${1}000000c")
    jk_f_cap
}

# jk_od_scan — files in Downloads (two folders deep) created more than 90
# days ago; installers are left to their own row. A file unpacked or copied
# here keeps an old creation date, but its status change (ctime) is new: left
# out for a week. Not longer: a new Mac gets every file with a new one.
# Opening a file in Finder is such a change too: macOS writes the time on it
# (com.apple.lastuseddate#PS).
jk_od_scan() {
    local f d="$HOME/Downloads"
    jk_f_reset
    jk_f_denied "$d"
    [[ -d "$d" ]] && (( ${#JK_DENIED[@]} + ${#JK_LINKED[@]} == 0 )) || return 0
    while IFS= read -r -d '' f; do
        jk_f_add "$f"
    done < <(jk_f_find "$d" -maxdepth 2 -Btime +90d -ctime +7d ! -iname '*.dmg' ! -iname '*.pkg' \
        ! -iname '*.mpkg' ! -iname '*.iso' ! -iname '*.xip')
    jk_f_cap
}

jk_f_denied_draw() { # above a list or its "none": where macopt could not look
    local d list=""
    for d in ${JK_DENIED[@]+"${JK_DENIED[@]}"}; do
        finding "$C_YELLOW" "$(printf "$(t K_jk_denied)" "$(cf_show "$d")")"
        printf '\n'
    done
    for d in ${JK_LINKED[@]+"${JK_LINKED[@]}"}; do
        finding "$C_YELLOW" "$(printf "$(t K_jk_f_link)" "$(cf_show "$d")")"
        printf '\n'
    done
    (( ${#JK_UNREAD[@]} > 0 )) || return 0
    for d in "${JK_UNREAD[@]:0:3}"; do list+="${list:+$(t K_tw_list_sep)}$(cf_show "$d")"; done
    (( ${#JK_UNREAD[@]} > 3 )) && list+="$(t K_tw_list_sep)…"
    finding "$C_YELLOW" "$(printf "$(t K_jk_f_unread)" "${#JK_UNREAD[@]}" "$list")"
    printf '\n'
}

jk_lg_head() {
    jk_f_denied_draw
    (( ${#CF_P[@]} > 0 )) || return 0
    note "$(t K_jk_f_note)"
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_jk_lg_title)" "$JK_LG_MB" "${#CF_P[@]}" "$CF_SUM")"
    printf '\n'
}

jk_od_head() {
    jk_f_denied_draw
    (( ${#CF_P[@]} > 0 )) || return 0
    note "$(t K_jk_od_note) $(t K_jk_f_note)"
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_jk_od_title)" "${#CF_P[@]}" "$CF_SUM")"
    printf '\n'
}

jk_f_tail() {
    (( JK_MORE > 0 )) && { printf '\n'; note "$(printf "$(t K_jk_f_more)" "$JK_MORE" "$JK_MAX")"; }
    (( JK_SKIP > 0 )) && { printf '\n'; note "$(printf "$(t K_jk_f_skip)" "$JK_SKIP")"; }
    return 0
}

# jk_f_closed <path> — 0 only when lsof ran and no process of this user has
# it open; lsof missing or failing counts as open. -w drops warnings about
# other file systems (a stale network mount), which are not about this file.
jk_f_closed() {
    local out rc
    command -v lsof > /dev/null 2>&1 || return 1
    out=$(lsof -w -t -- "$1" 2>&1)
    rc=$?
    (( rc == 1 )) && [[ -z "$out" ]]
}

# jk_f_recheck — right before the Trash: each pick has the length and
# modification time it had at the scan, no app has it open, and it is not
# an attached disk image
jk_f_recheck() {
    local k i p sig att=1
    jk_att_read || att=0
    for k in "${CL_PICK[@]}"; do
        p="${CF_P[k]}"
        sig=""
        for i in "${!JK_SP[@]}"; do
            [[ "${JK_SP[i]}" == "$p" ]] && { sig="${JK_SS[i]}"; break; }
        done
        if [[ -z "$sig" || "$(stat -f '%z %m' "$p" 2>/dev/null)" != "$sig" ]]; then
            act_cancel "$(printf "$(t K_jk_changed)" "$(cf_show "$p")")"
            return 1
        fi
        if ! jk_f_closed "$p" || { (( att == 1 )) && jk_attached "$p"; } || { (( att == 0 )) && jk_is_dmg "$p"; }; then
            act_cancel "$(printf "$(t K_jk_f_open)" "$(cf_show "$p")")"
            return 1
        fi
    done
    return 0
}

# jk_f_pick <head fn> <none text> — the list, the picks, the warnings, the Trash
jk_f_pick() {
    local warn
    if (( ${#CF_P[@]} == 0 )); then
        act_open ""
        "$1"
        jk_f_tail
        jk_f_none "$2"
        return 0
    fi
    cf_choose "$1" jk_f_tail || return 0
    warn="$(t K_jk_f_sync)"
    cf_picked_marked && warn+=" $(t K_jk_f_marked)"
    cf_confirm "$warn" || return 0
    cf_trash_run jk_f_recheck
}

jk_lg_run() { # jk_lg_run <MB>
    JK_LG_MB="$1"
    cf_wait
    jk_lg_scan "$1"
    jk_f_pick jk_lg_head "$(printf "$(t K_jk_lg_none)" "$1")"
}

# jk_lg_size — another size, 100 to 10000 MB
jk_lg_size() {
    local bad=0
    while :; do
        act_open "$(t K_jk_lg_ask)"
        (( bad == 1 )) && note "$(t K_jk_bad)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{3,5}$ ]] && (( 10#$REPLY >= 100 && 10#$REPLY <= 10000 )); then
            jk_lg_run "$(( 10#$REPLY ))"
            return 0
        fi
        bad=1
    done
}

jk_large() {
    while :; do
        act_open "$(t K_jk_lg_body)"
        note "$(t K_jk_lg_tcc)"
        printf '\n'
        ui_item 1 "$(printf "$(t K_jk_lg_o_scan)" 500)"
        ui_item 2 "$(t K_jk_lg_o_size)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) jk_lg_run 500 ;;
            2) jk_lg_size ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

jk_old() {
    cf_wait
    jk_od_scan
    jk_f_pick jk_od_head "$(t K_jk_od_none)"
}

screen_junk() {
    while :; do
        act_open "$(t K_jk_body)"
        ui_item 1 "$(t K_jk_o_trash)" "$(t K_jk_o_trash_d)"
        ui_item 2 "$(t K_jk_o_inst)" "$(t K_jk_o_inst_d)"
        ui_item 3 "$(t K_jk_o_build)" "$(t K_jk_o_build_d)"
        ui_item 4 "$(t K_jk_o_large)" "$(t K_jk_o_large_d)"
        ui_item 5 "$(t K_jk_o_old)" "$(t K_jk_o_old_d)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) jk_trash ;;
            2) jk_inst ;;
            3) jk_build ;;
            4) jk_large ;;
            5) jk_old ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# ---------------------------------------------------------------- uninstall
# A bundle ID and an app name become parts of paths: only plain ones pass.
un_id_ok() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$1" != *..* ]]; }

un_name_ok() { [[ -n "$1" && "$1" != .* && "$1" != */* && "$1" != *[[:cntrl:]]* ]]; }

# un_apps_read — UN_P/UN_N/UN_ID: the apps in the top level of /Applications
# and ~/Applications that have a readable bundle ID and are not Apple's,
# by name. UN_SKIP: how many had no readable ID.
un_apps_read() {
    local a n id i P=() N=() I=()
    UN_P=(); UN_N=(); UN_ID=(); UN_SKIP=0
    while IFS= read -r -d '' a; do
        [[ "$a" == *$'\n'* || -L "$a" ]] && continue
        n="${a##*/}"; n="${n%.app}"
        id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$a/Contents/Info.plist" 2>/dev/null)
        if ! un_id_ok "$id" || ! un_name_ok "$n"; then
            UN_SKIP=$(( UN_SKIP + 1 ))
            continue
        fi
        [[ "$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]')" == com.apple.* ]] && continue
        P[${#P[@]}]="$a"; N[${#N[@]}]="$n"; I[${#I[@]}]="$id"
    done < <(find -P "$CF_APPS_DIR" "$HOME/Applications" -mindepth 1 -maxdepth 1 -type d -name '*.app' -print0 2>/dev/null)
    (( ${#P[@]} > 0 )) || return 0
    while IFS=$'\t' read -r _ i; do
        UN_P[${#UN_P[@]}]="${P[i]}"; UN_N[${#UN_N[@]}]="${N[i]}"; UN_ID[${#UN_ID[@]}]="${I[i]}"
    done < <(for i in "${!P[@]}"; do printf '%s\t%s\n' "${N[i]}" "$i"; done | sort -f -t $'\t' -k1,1)
}

# un_try <path> [nosize] — a leftover when it exists and is not a link. Other
# apps' containers are only tested with -d: reading inside them makes macOS
# 14+ ask for "data from other apps".
un_try() {
    local p="$1" kb id
    [[ -L "$p" ]] && return 0
    if [[ "${2:-}" == nosize ]]; then
        [[ -d "$p" ]] || return 0
        cf_parent_ok "$p" || return 0
        cf_add "$p" "$(cf_show "$p")" "" "?"
        return 0
    fi
    [[ -e "$p" ]] || return 0
    cf_parent_ok "$p" || return 0
    # The same folder under two names on a case-insensitive disk counts once.
    id=$(stat -f '%d:%i' "$p" 2>/dev/null)
    [[ -n "$id" && "$UN_SEEN" == *" $id "* ]] && return 0
    UN_SEEN+="$id "
    kb=$(cl_kb "$p")
    cf_add "$p" "$(cf_show "$p")" "$kb" "$(cl_size "$kb")"
}

# With no app path and no name (the app is already deleted) only the files
# named after the bundle ID, never the containers: another app of the same
# developer can share them (docs/research/verification/deleted_app_files.md).
un_collect() { # un_collect <app path> <name> <id> [more] — "more" adds to the list
    local a="$1" n="$2" id="$3" L="$HOME/Library" kb f s sys
    if [[ -z "${4:-}" ]]; then
        cf_list_reset
        UN_SEEN=" "
        UN_SYS=()
    fi
    if [[ -n "$a" ]]; then
        kb=$(cl_kb "$a")
        cf_add "$a" "$(cf_show "$a")" "$kb" "$(t K_un_app) $G_SEP $(cl_size "$kb")"
    fi
    un_try "$L/Application Support/$id"
    [[ -n "$n" ]] && un_try "$L/Application Support/$n"
    un_try "$L/Caches/$id"
    [[ -n "$n" ]] && un_try "$L/Caches/$n"
    un_try "$L/Preferences/$id.plist"
    # ByHost: <id>.<hardware UUID>.plist only, so com.x.App.helper.… stays.
    # Group containers by suffix only for a dotted id ("app" would match X.app).
    if [[ "$id" == *.* ]]; then
        for f in "$L/Preferences/ByHost/$id".*.plist; do
            s="${f##*/}"; s="${s#"$id".}"; s="${s%.plist}"
            [[ "$s" =~ ^[0-9A-Fa-f-]+$ ]] && un_try "$f"
        done
    fi
    if [[ -n "$a" ]]; then
        un_try "$L/Containers/$id" nosize
        if [[ "$id" == *.* ]]; then
            for f in "$L/Group Containers/"*".$id"; do un_try "$f" nosize; done
        fi
    fi
    un_try "$L/Saved Application State/$id.savedState"
    un_try "$L/HTTPStorages/$id"
    un_try "$L/WebKit/$id"
    un_try "$L/Cookies/$id.binarycookies"
    [[ -n "$n" ]] && un_try "$L/Logs/$n"
    un_try "$L/LaunchAgents/$id.plist"
    sys=("$CF_LIB_DIR/LaunchDaemons/$id.plist" "$CF_LIB_DIR/LaunchAgents/$id.plist" \
        "$CF_LIB_DIR/PrivilegedHelperTools/$id")
    [[ -n "$n" ]] && sys[${#sys[@]}]="$CF_LIB_DIR/Application Support/$n"
    for s in "${sys[@]}"; do
        [[ -e "$s" || -L "$s" ]] && UN_SYS[${#UN_SYS[@]}]="$s"
    done
    return 0
}

un_head() {
    note "$(t K_un_pick_body)"
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_un_found)" "$UN_CUR_NAME" "$CF_SUM")"
    printf '\n'
}

un_tail() {
    local s i unk=0
    for i in "${!CF_KB[@]}"; do [[ -n "${CF_KB[i]}" ]] || unk=1; done
    (( ${#CF_P[@]} == 1 )) && [[ -n "$UN_CUR_APP" ]] && { printf '\n'; note "$(t K_un_noleft)"; }
    (( unk == 1 )) && { printf '\n'; note "$(t K_un_q_note)"; }
    (( ${#UN_SYS[@]} > 0 )) || return 0
    cf_section "$(t K_un_sys)"
    printf '\n'
    for s in "${UN_SYS[@]}"; do
        printf '  %s%s%s %s\n' "$C_MUTED" "$G_DOT" "$C_RESET" "$(cf_tail "$(( W - 5 ))" "$(cf_show "$s")")"
    done
    printf '\n'
    note "$(t K_un_sys_note)"
}

# un_runs — 0 when the chosen app or a helper of it (<its ID>.something) runs.
# Call cl_run_read first. Another app of the list is no helper, whatever its
# ID starts with: a beta (com.example.app.beta) and its own helpers do not
# count as the app (com.example.app).
un_runs() {
    local CL_RUN="$CL_RUN"
    CL_RUN=$( { printf '%s\n' "$UN_CUR_ID" "${UN_ID[@]}" ""; printf '%s\n' "$CL_RUN"; } \
        | tr '[:upper:]' '[:lower:]' | awk '
        NR == 1 { me = $0 "."; next }
        !runs   { if ($0 == "") runs = 1; else if (index($0, me) == 1) other[$0] = 1; next }
        { for (o in other) if ($0 == o || index($0, o ".") == 1) next; print }')
    # Nothing else left is not "could not be read" (cl_running).
    [[ -n "$CL_RUN" ]] && cl_running "$UN_CUR_ID"
}

un_recheck() { # right before the Trash: still not running
    if ! cl_run_read; then
        act_cancel "$(t K_un_run_unk)"
        return 1
    fi
    if un_runs; then
        act_cancel "$(printf "$(t K_un_runs)" "$UN_CUR_NAME")"
        return 1
    fi
    return 0
}

un_app() { # un_app <index in UN_P>
    local k j m
    UN_CUR_NAME="${UN_N[$1]}"; UN_CUR_ID="${UN_ID[$1]}"; UN_CUR_APP="${UN_P[$1]}"
    act_open ""
    if ! cl_run_read; then
        act_cancel "$(t K_un_run_unk)"
        return 0
    fi
    if un_runs; then
        act_cancel "$(printf "$(t K_un_runs)" "$UN_CUR_NAME")"
        return 0
    fi
    cf_wait
    un_collect "${UN_P[$1]}" "$UN_CUR_NAME" "$UN_CUR_ID"
    # An app named "<this name> something" may keep its files in the folders
    # with only this name: Firefox Developer Edition has its profiles there.
    for j in "${!UN_N[@]}"; do
        if [[ "${UN_N[j]}" == "$UN_CUR_NAME "* ]]; then
            m="$(printf "$(t K_un_maybe)" "${UN_N[j]}")"
            for (( k = 1; k < ${#CF_P[@]}; k++ )); do
                [[ "${CF_P[k]##*/}" == "$UN_CUR_NAME" ]] && CF_M[k]="$m"
            done
            break
        fi
    done
    # Another copy with the same bundle ID keeps using these files: mark them.
    for j in "${!UN_ID[@]}"; do
        if (( j != $1 )) && [[ "${UN_ID[j]}" == "$UN_CUR_ID" ]]; then
            m="$(t K_un_shared)"
            for (( k = 1; k < ${#CF_P[@]}; k++ )); do CF_M[k]="$m"; done
            break
        fi
    done
    cf_choose un_head un_tail || return 0
    cf_confirm "" || return 0
    CF_APP=""
    for k in "${CL_PICK[@]}"; do (( k == 0 )) && CF_APP="${UN_P[$1]}"; done
    cf_trash_run un_recheck
    CF_APP=""
}

# ---------------------------------------------------------------- an app already deleted
# Never a scan that proposes deletions: the user names one bundle ID that no
# installed app, running app or launchd job has, and macopt lists the files
# named after it, as for an installed app but without the app and without the
# containers. Nothing proves that no other program uses them, so the screens
# say only that no installed app was found
# (docs/research/verification/deleted_app_files.md).

# Folders whose entries are named after a bundle ID, and the ending to drop.
# Containers and Group Containers are never read.
UN_G_DIRS=("Application Support|" "Caches|" "Preferences|.plist" "Saved Application State|.savedState"
    "HTTPStorages|" "WebKit|" "Cookies|.binarycookies")

# un_g_idlike <name> — shaped like a bundle ID (letters, digits, hyphens,
# reverse-DNS with three parts or more: com.example.app), so file names such
# as data.json or 1234.log are not taken for one. Letters spelled out: in a
# UTF-8 locale [A-Za-z] also takes accented ones.
UN_G_AZ=abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ
un_g_idlike() { [[ "$1" =~ ^[$UN_G_AZ][${UN_G_AZ}0123456789-]*(\.[${UN_G_AZ}0123456789-]+){2,}$ ]]; }

# un_gone_apps — UN_G_APPS: the lower-case bundle IDs of the apps in
# /Applications and ~/Applications, three folders deep (an app inside an app
# is not opened), one per line
un_gone_apps() {
    local a id
    UN_G_APPS=""
    while IFS= read -r -d '' a; do
        id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$a/Contents/Info.plist" 2>/dev/null)
        un_id_ok "$id" && UN_G_APPS+="$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]')"$'\n'
    done < <(find -P "$CF_APPS_DIR" "$HOME/Applications" -maxdepth 3 -type d -name '*.app' -prune -print0 2>/dev/null)
    return 0
}

# un_gone_filter <id>... — prints the IDs that nothing found uses: no app
# LaunchServices knows (src/jxa/appids.js), no app of UN_G_APPS, no running
# app, no loaded launchd job of this user (a running app shows there as
# application.<id>.<n>.<n>), no job file in ~/Library/LaunchAgents (one that
# is not loaded still names a program that may exist) and no system job or
# helper file in /Library (launchctl as the user does not see those), whether
# its ID is the same, one under it (<id>.helper) or one it sits under. 1 when
# one of these could not be read; Finder must always come back, so a
# LaunchServices that answers nothing counts as unread.
un_gone_filter() {
    local have jobs
    (( $# > 0 )) || return 0
    have=$(cl_apps_exist com.apple.finder "$@") || return 1
    printf '%s\n' "$have" | grep -qixF com.apple.finder || return 1
    cl_run_read || return 1
    jobs=$(launchctl list 2>/dev/null) || return 1
    awk 'NR == FNR { if ($0 != "") s[$0] = 1; next }
        { lc = tolower($0); ok = 1
          for (k in s) if (lc == k || index(lc, k ".") == 1 || index(k, lc ".") == 1) { ok = 0; break }
          if (ok) print }' \
        <({ printf '%s\n' "$have" | tr '[:upper:]' '[:lower:]'; printf '%s\n' "$UN_G_APPS" "$CL_RUN"
            awk -F '\t' 'NR > 1 { l = tolower($3)
                if (sub(/^application\./, "", l)) sub(/\.[0-9]+\.[0-9]+$/, "", l)
                print l }' <<< "$jobs"
            un_gone_sys; }) \
        <(printf '%s\n' "$@")
}

# un_gone_sys — the lower-case names of the launchd job files of this user
# and of the system jobs and helpers in /Library, ".plist" dropped, one per
# line
un_gone_sys() {
    local f n
    for f in "$HOME/Library/LaunchAgents/"* "$CF_LIB_DIR/LaunchDaemons/"* "$CF_LIB_DIR/LaunchAgents/"* \
        "$CF_LIB_DIR/PrivilegedHelperTools/"*; do
        [[ -e "$f" || -L "$f" ]] || continue
        n="${f##*/}"; n="${n%.plist}"
        printf '%s\n' "$n"
    done | tr '[:upper:]' '[:lower:]'
}

# un_gone_scan — UN_G_ID/UN_G_W/UN_G_M: the IDs under ~/Library that nothing
# uses (un_gone_filter), the folders they are in, and a mark when an
# installed app has the same first two parts (com.example.). Never Apple's,
# app groups, local or printing IDs. UN_G_SP: the other spellings of the ID
# that were found (Com.Example.App): on a case-sensitive disk each one names
# files of its own. UN_G_DENY: folders macOS did not let the terminal read.
# 1 when what is installed or running could not be read.
un_gone_scan() {
    local L="$HOME/Library" e d x f n raw keep id w sp v ids=()
    UN_G_ID=(); UN_G_W=(); UN_G_M=(); UN_G_SP=(); UN_G_DENY=()
    raw=""
    for e in "${UN_G_DIRS[@]}"; do
        d="${e%|*}"; x="${e#*|}"
        [[ -d "$L/$d" && ! -L "$L/$d" ]] || continue
        if ! ls "$L/$d" > /dev/null 2>&1; then
            UN_G_DENY[${#UN_G_DENY[@]}]="~/Library/$d"
            continue
        fi
        while IFS= read -r -d '' f; do
            n="${f##*/}"; n="${n%"$x"}"
            # HTTPStorages also holds <id>.binarycookies: a file, not an ID
            [[ -z "$x" && "$n" == *.binarycookies ]] && continue
            un_g_idlike "$n" || continue
            raw+="$n"$'\t'"$d"$'\n'
        done < <(find -P "$L/$d" -mindepth 1 -maxdepth 1 ! -type l -name "*$x" -print0 2>/dev/null)
    done
    # One line per ID whatever its case: "<id>\t<folder>, <folder>\t<Id> <ID>"
    raw=$(printf '%s' "$raw" | awk -F '\t' '
        { lc = tolower($1) }
        lc ~ /^(com\.apple|group|systemgroup|local|org\.cups)\./ { next }
        !(lc in w) { o[++n] = lc; id[lc] = $1; w[lc] = $2; next }
        index(", " w[lc] ", ", ", " $2 ", ") == 0 { w[lc] = w[lc] ", " $2 }
        index(" " id[lc] sp[lc] " ", " " $1 " ") == 0 { sp[lc] = sp[lc] " " $1 }
        END { for (i = 1; i <= n; i++) print id[o[i]] "\t" w[o[i]] "\t" sp[o[i]] }' | sort -f)
    [[ -n "$raw" ]] || return 0
    while IFS=$'\t' read -r id w sp; do ids[${#ids[@]}]="$id"; done <<< "$raw"
    un_gone_apps
    keep=$(un_gone_filter "${ids[@]}") || return 1
    keep=$'\n'"$keep"$'\n'
    while IFS=$'\t' read -r id w sp; do
        [[ "$keep" == *$'\n'"$id"$'\n'* ]] || continue
        UN_G_ID[${#UN_G_ID[@]}]="$id"; UN_G_W[${#UN_G_W[@]}]="$w"; UN_G_SP[${#UN_G_SP[@]}]="$sp"
        v=$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]' | cut -d. -f1-2).
        if [[ $'\n'"$UN_G_APPS" == *$'\n'"$v"* ]]; then
            UN_G_M[${#UN_G_M[@]}]="$(t K_un_g_vendor)"
        else
            UN_G_M[${#UN_G_M[@]}]=""
        fi
    done <<< "$raw"
    return 0
}

un_g_head() {
    note "$(t K_un_g_pick)"
    cf_sum "${!CF_P[@]}"
    cf_section "$(printf "$(t K_un_found)" "$UN_CUR_NAME" "$CF_SUM")"
    printf '\n'
}

un_g_recheck() { # right before the Trash: still no app, nothing running with that ID
    local left
    un_gone_apps
    if ! left=$(un_gone_filter "$UN_CUR_ID"); then
        act_cancel "$(t K_un_g_unk)"
        return 1
    fi
    if [[ "$left" != "$UN_CUR_ID" ]]; then
        act_cancel "$(printf "$(t K_un_g_now)" "$UN_CUR_ID")"
        return 1
    fi
    return 0
}

un_gone_id() { # un_gone_id <index in UN_G_ID>
    local k sp
    UN_CUR_NAME="${UN_G_ID[$1]}"; UN_CUR_ID="${UN_G_ID[$1]}"; UN_CUR_APP=""
    act_open ""
    cf_wait
    un_collect "" "" "$UN_CUR_ID"
    for sp in ${UN_G_SP[$1]}; do un_collect "" "" "$sp" more; done   # an ID has no spaces
    if (( ${#CF_P[@]} == 0 )); then
        act_cancel "$(printf "$(t K_un_g_gone)" "$UN_CUR_ID")"
        return 0
    fi
    for k in "${!CF_P[@]}"; do CF_M[k]="${UN_G_M[$1]}"; done
    cf_choose un_g_head un_tail || return 0
    cf_confirm "$(t K_un_g_warn)" || return 0
    CF_APP=""
    cf_trash_run un_g_recheck
}

un_gone() {
    local bad=0 i d
    cf_wait
    if ! un_gone_scan; then
        act_open ""
        act_cancel "$(t K_un_g_unk)"
        return 0
    fi
    while :; do
        act_open "$(t K_un_g_body)"
        if (( ${#UN_G_DENY[@]} > 0 )); then
            note "$(printf "$(t K_un_g_deny)" "$(printf '%s, ' "${UN_G_DENY[@]}" | sed 's/, $//')")"
        fi
        if (( ${#UN_G_ID[@]} == 0 )); then
            act_cancel "$(t K_un_g_none)"
            return 0
        fi
        cf_section "$(printf "$(t K_un_g_title)" "${#UN_G_ID[@]}")"
        printf '\n'
        for i in "${!UN_G_ID[@]}"; do
            printf '  %s%3s%s  %s\n' "$C_BOLD" "$(( i + 1 ))" "$C_RESET" "$(trunc_text "$(( W - 8 ))" "${UN_G_ID[i]}")"
            wrap_text "$(( W - 9 ))" "${UN_G_W[i]}"
            for d in "${WRAPPED[@]}"; do printf '       %s%s%s\n' "$C_MUTED" "$d" "$C_RESET"; done
            [[ -n "${UN_G_M[i]}" ]] && printf '       %s%s%s\n' "$C_YELLOW" "${UN_G_M[i]}" "$C_RESET"
        done
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        note "$(t K_un_g_ask)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{1,4}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#UN_G_ID[@]} )); then
            bad=0
            un_gone_id "$(( 10#$REPLY - 1 ))"
            cf_wait
            un_gone_scan || { act_open ""; act_cancel "$(t K_un_g_unk)"; return 0; }
        else
            bad=1
        fi
    done
}

screen_uninstall() {
    local bad=0 i n
    if [[ ! -x /usr/libexec/PlistBuddy ]]; then
        act_open ""
        act_cancel "$(printf "$(t K_why_cmd)" PlistBuddy)"
        return 0
    fi
    cf_wait
    un_apps_read
    while :; do
        act_open "$(t K_un_body)"
        if (( ${#UN_P[@]} == 0 )); then
            note "$(t K_un_none)"
        else
            cf_section "$(printf "$(t K_un_title)" "${#UN_P[@]}")"
            printf '\n'
            for i in "${!UN_P[@]}"; do
                n="${UN_N[i]}"
                [[ "${UN_P[i]}" == "$HOME"/* ]] && n+="  ($(t K_un_home))"
                printf '  %s%3s%s  %s\n' "$C_BOLD" "$(( i + 1 ))" "$C_RESET" "$(trunc_text "$(( W - 8 ))" "$n")"
            done
        fi
        (( UN_SKIP > 0 )) && { printf '\n'; note "$(printf "$(t K_un_skip)" "$UN_SKIP")"; }
        printf '\n'
        (( bad == 1 )) && note "$(t K_jk_bad)"
        (( ${#UN_P[@]} > 0 )) && note "$(t K_un_ask)"
        ui_item d "$(t K_un_o_gone)" "$(t K_un_o_gone_d)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            d|D) bad=0; un_gone; continue ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
        if [[ "$REPLY" =~ ^[0123456789]{1,4}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#UN_P[@]} )); then
            bad=0
            un_app "$(( 10#$REPLY - 1 ))"
            cf_wait
            un_apps_read
        else
            bad=1
        fi
    done
}
