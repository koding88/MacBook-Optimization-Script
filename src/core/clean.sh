# shellcheck shell=bash
# clean.sh — shared pieces of the Cleanup group: sizes, the "1 3 5-7 / a"
# picker, the running-app check, and the only two ways macopt removes files.
#
# Decisions (30/11): caches and logs are deleted for good (they come back on
# their own; what does not stays, see cc_keep); the user's own files
# (installers, build folders, apps and their leftovers) go to the Trash
# through Finder, so Put Back works. Nothing is selected until the user types
# it. No sudo, except the age-limited find in the system log folders.

# ---------------------------------------------------------------- sizes
# cl_kb <path> — size in KB, without following symlinks; empty (1) when
# unreadable. 2 when du could not read all of it: the size is a minimum.
cl_kb() {
    local out rc kb
    out=$(du -skP "$1" 2>/dev/null)
    rc=$?
    kb="${out%%[!0-9]*}"
    [[ -n "$kb" ]] || return 1
    printf '%s' "$kb"
    (( rc == 0 )) || return 2
}

# cl_kb_vol <path>... — the same for several paths, summed, and without
# crossing into another volume mounted inside one of them (du -x). One du
# per path: a name with a newline in it would read as another line of sizes.
cl_kb_vol() {
    local p out kb sum="" part=0
    for p in "$@"; do
        out=$(du -skPx -- "$p" 2>/dev/null) || part=1
        kb="${out%%[!0-9]*}"
        if [[ -n "$kb" ]]; then sum=$(( ${sum:-0} + kb )); else part=1; fi
    done
    [[ -n "$sum" ]] || return 1
    printf '%s' "$sum"
    (( part == 0 )) || return 2
}

# cl_size <KB> — "1.2 GB" in Finder's units (1000), like the disk rows; "?"
# when unknown. du's KB are 1024 bytes.
cl_size() {
    [[ "$1" =~ ^[0-9]+$ ]] || { printf '?'; return 0; }
    fmt_bytes "$(( $1 * 1024 ))" 1000
}

# ---------------------------------------------------------------- picking
# cl_pick <count> <answer> — CL_PICK[] the 0-based indexes the answer names:
# numbers, ranges (5-7), separated by spaces or commas, or a / all for every
# row. 1 when the answer is empty or names anything outside 1..count.
cl_pick() {
    local n="$1" ans tok a b i seen=" "
    CL_PICK=()
    local -a toks
    ans=$(printf '%s' "$2" | tr ',' ' ')
    case "$ans" in
        a|A|all|ALL)
            for (( i = 0; i < n; i++ )); do CL_PICK[i]=$i; done
            (( n > 0 ))
            return $? ;;
    esac
    # read -a, not an unquoted $ans: "?" or "*" must not match file names.
    read -r -a toks <<< "$ans"
    # Digits spelled out: in a UTF-8 locale [0-9] also takes ½, ¹, ² and ³,
    # and 10# of those ends macopt.
    for tok in ${toks[@]+"${toks[@]}"}; do
        if [[ "$tok" =~ ^([0123456789]{1,4})-([0123456789]{1,4})$ ]]; then
            a=$(( 10#${BASH_REMATCH[1]} )); b=$(( 10#${BASH_REMATCH[2]} ))
        elif [[ "$tok" =~ ^[0123456789]{1,4}$ ]]; then
            a=$(( 10#$tok )); b=$a
        else
            CL_PICK=(); return 1
        fi
        (( a >= 1 && b <= n && a <= b )) || { CL_PICK=(); return 1; }
        for (( i = a; i <= b; i++ )); do
            [[ "$seen" == *" $i "* ]] && continue
            seen+="$i "
            CL_PICK[${#CL_PICK[@]}]=$(( i - 1 ))
        done
    done
    (( ${#CL_PICK[@]} > 0 ))
}

# ---------------------------------------------------------------- running apps
# cl_run_read — CL_RUN: the bundle IDs of running apps, lower case, one per
# line. 1 when they could not be read: callers then treat every app as running.
cl_run_read() {
    local out
    CL_RUN=""
    out=$(lsappinfo list 2>/dev/null) || return 1
    CL_RUN=$(printf '%s\n' "$out" | sed -n 's/.*bundleID="\([^"]*\)".*/\1/p' | tr '[:upper:]' '[:lower:]' | sort -u)
    [[ -n "$CL_RUN" ]]
}

# cl_running <bundle id> — 0 when that app, or a helper of it
# (<id>.something), runs. Call cl_run_read first; unknown counts as running.
cl_running() {
    local id
    [[ -n "$CL_RUN" ]] || return 0
    id=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    printf '%s\n' "$CL_RUN" | awk -v id="$id" '$0 == id || index($0, id ".") == 1 { f = 1 } END { exit !f }'
}

# cl_apps_exist <bundle id>... — prints those an app is installed for. Asks
# LaunchServices (src/jxa/appids.js), which works with Spotlight indexing
# off; ids that are not plain are never looked up.
cl_apps_exist() {
    local id ids=()
    for id in "$@"; do
        [[ "$id" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] && ids[${#ids[@]}]="$id"
    done
    (( ${#ids[@]} > 0 )) || return 0
    osascript -l JavaScript "$MACOPT_ROOT/src/jxa/appids.js" "${ids[@]}" 2>/dev/null
}

# ---------------------------------------------------------------- deleting for good
# Only below these folders, never the folders themselves, never through a
# symlink. Callers add nothing at run time.
cl_roots() {
    printf '%s\n' "$HOME/Library/Caches" "$HOME/Library/Logs" \
        "$HOME/Library/Developer/Xcode/DerivedData"
}

# cl_parent_ok <path> — its real parent folder is where the path says it is,
# so nothing on the way is a symlink
cl_parent_ok() {
    local parent="${1%/*}" real
    real=$(cd -P "$parent" 2>/dev/null && pwd -P) || return 1
    [[ "$real" == "$parent" || "$real" == "/private$parent" ]]
}

# cl_safe <path> — 0 when <path> may be deleted for good: strictly inside one
# of cl_roots, no "." or ".." parts, and its real parent folder is where the
# path says it is (no symlink on the way). <path> itself may be a symlink:
# cl_rm then removes only the link.
cl_safe() {
    local p="$1" r ok=1
    [[ "$p" == /* ]] || return 1
    case "$p/" in */../*|*/./*|*//*) return 1 ;; esac
    while IFS= read -r r; do
        [[ "$p" == "$r"/?* ]] && ok=0
    done < <(cl_roots)
    (( ok == 0 )) || return 1
    cl_parent_ok "$p"
}

# cl_mount <path> — a volume is mounted right there: it is on another device
# than the folder it is in. What cannot be read counts as one.
cl_mount() {
    local a="" b=""
    [[ -d "$1" && ! -L "$1" ]] || return 1
    { read -r a; read -r b; } < <(/usr/bin/stat -f %d "$1" "${1%/*}" 2>/dev/null)
    [[ -z "$b" || "$a" != "$b" ]]
}

# cl_rm <path>... — delete for good after cl_safe; a folder is removed with
# its contents, a symlink alone (its target is never touched). A mounted
# volume is refused: -x below only keeps out of one further inside. Prints
# what it refused. 1 when anything was refused or failed.
cl_rm() {
    local p rc=0
    for p in "$@"; do
        if ! cl_safe "$p" || cl_mount "$p"; then
            printf '%s: %s\n' "$(t K_clx_refused)" "$p"
            rc=1
            continue
        fi
        if [[ -L "$p" || ! -d "$p" ]]; then
            /bin/rm -f -- "$p" || rc=1
        # -x: a disk image mounted somewhere inside is left alone.
        elif (( PLAT_OS >= 1203 )); then
            /bin/rm -rfx -- "$p" || rc=1
        else
            # rm has -x only since macOS 12.3. find can do the same, and rmdir
            # fails when something stayed.
            /usr/bin/find -P "$p" -xdev -mindepth 1 -delete
            /bin/rmdir -- "$p" || rc=1
        fi
    done
    return "$rc"
}

# cl_rm_inside <folder> [names] — delete everything inside <folder> (kept, so
# its owner and permissions stay), each entry through cl_rm. <names>, one or
# two with a space between ("fuzz", "mcp-* daemon"), stay as well, in upper or
# lower case. 1 when the folder cannot be listed.
cl_rm_inside() {
    local e a="${2:-}" b rc=0
    b="${a##* }"; a="${a%% *}"
    if [[ -L "$1" ]] || ! cl_safe "$1"; then
        printf '%s: %s\n' "$(t K_clx_refused)" "$1"
        return 1
    fi
    [[ -d "$1" ]] || return 0
    ls -f "$1" > /dev/null || return 1
    while IFS= read -r -d '' e; do
        cl_rm "$e" || rc=1
    done < <(find -P "$1" -mindepth 1 -maxdepth 1 ! -iname "$a" ! -iname "$b" -print0 2>/dev/null)
    return "$rc"
}

# ---------------------------------------------------------------- to the Trash
# cl_trash <path>... — Finder moves them to the Trash (Put Back works). The
# first time, macOS asks to let the terminal control Finder; refused (-1743)
# means nothing moved. Then each path is checked to be gone.
# A symlink is refused: Finder's alias would resolve it and trash its target.
cl_trash() {
    local p out rc
    (( $# > 0 )) || return 0
    for p in "$@"; do
        if [[ "$p" != /* || "$p" == *$'\n'* || -L "$p" || ! -e "$p" ]] || ! cl_parent_ok "$p"; then
            printf '%s: %s\n' "$(t K_clx_refused)" "$p"
            return 1
        fi
    done
    out=$(osascript \
        -e 'on run argv' \
        -e 'set L to {}' \
        -e 'repeat with p in argv' \
        -e 'set end of L to (POSIX file (p as text)) as alias' \
        -e 'end repeat' \
        -e 'tell application "Finder" to delete L' \
        -e 'return' \
        -e 'end run' "$@" 2>&1)
    rc=$?
    if (( rc != 0 )); then
        case "$out" in
            *-1743*) printf '%s\n' "$(t K_clx_e_auto)" ;;
            *)       printf '%s\n' "$out" ;;
        esac
        return "$rc"
    fi
    for p in "$@"; do
        if [[ -e "$p" || -L "$p" ]]; then
            printf '%s: %s\n' "$(t K_clx_e_left)" "$p"
            rc=1
        fi
    done
    return "$rc"
}
