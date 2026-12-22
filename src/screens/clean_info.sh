# shellcheck shell=bash
# clean_info.sh — Cleanup group, the screens that look before anything is
# removed: disk usage (read-only), snapshots and device backups (Time
# Machine local snapshots can be deleted, nothing else), and Spotlight
# indexing (on, off, rebuild).

# The file sd_vols and snp_purg keep diskutil's output in while they read it:
# bin/macopt removes it when Ctrl-C ends macopt meanwhile.
PL_TMP=""

# ================================================================ disk usage
# Folders measured in this visit, so going back is instant. Rows are
# "<KB or ?>\t<d|f|l|v>\t<0|1 part unreadable>\t<name>", biggest first; a row
# of type x has the number of names that cannot be listed.
SPA_CDIR=()
SPA_CDAT=()
SPA_CWHEN=()
SPA_ROWS=""
SPA_WHEN=""
SPA_DENIED=0
SPA_MSG=""

# spa_purg <free KB> — bytes macOS frees on its own beyond df's free space;
# empty when unknown or negligible. Finder's "available" is the volume's
# capacity for important usage; diskutil's container free space is the
# fallback (on 13.2 it equals df's free, so it rarely shows anything).
spa_purg() {
    local avail=$(( $1 * 1024 )) imp d
    imp=$(osascript -l JavaScript -e 'ObjC.import("Foundation"); var v = Ref();
$.NSURL.fileURLWithPath("/").getResourceValueForKeyError(v, $.NSURLVolumeAvailableCapacityForImportantUsageKey, null);
ObjC.unwrap(v[0])' 2>/dev/null)
    [[ "$imp" =~ ^[0-9]+$ ]] \
        || imp=$(diskutil info / 2>/dev/null | sed -n 's/.*Container Free Space:.*(\([0-9]*\) Bytes).*/\1/p' | head -n 1)
    [[ "$imp" =~ ^[0-9]+$ ]] || return 0
    d=$(( imp - avail ))
    (( d >= 100000000 )) && printf '%s' "$d"
}

spa_disk_rows() {
    local vol=/ size="" avail="" used purg
    [[ -d /System/Volumes/Data ]] && vol=/System/Volumes/Data
    read -r _ size _ avail _ <<< "$(df -k "$vol" 2>/dev/null | tail -n 1)"
    if ! [[ "$size" =~ ^[0-9]+$ && "$avail" =~ ^[0-9]+$ ]] || (( size == 0 )); then
        mon_row "$(t K_spa_size)" "$(t K_st_unknown)"
        return 0
    fi
    used=$(( size - avail ))
    mon_row "$(t K_spa_size)" "$(fmt_bytes "$(( size * 1024 ))" 1000)"
    mon_row "$(t K_spa_used)" "$(fmt_bytes "$(( used * 1024 ))" 1000) $C_MUTED($(pct_of "$used" "$size")%)$C_RESET"
    mon_row "$(t K_spa_free)" "$(fmt_bytes "$(( avail * 1024 ))" 1000)"
    purg=$(spa_purg "$avail")
    if [[ -n "$purg" ]]; then
        mon_row "$(t K_spa_purg)" "≈ $(fmt_bytes "$purg" 1000)"
        printf '\n'
        note "$(t K_spa_purg_n)"
    fi
}

screen_space() {
    local home="${HOME%/}"
    # A cleanup may have run since the last visit.
    SPA_CDIR=(); SPA_CDAT=(); SPA_CWHEN=()
    while :; do
        act_open "$(t K_spa_body)"
        spa_disk_rows
        printf '\n'
        ui_item 1 "$(t K_spa_o_home)" "~"
        ui_item 2 "$(t K_spa_o_apps)" "/Applications"
        ui_item 3 "$(t K_spa_o_lib)" "~/Library"
        ui_item 4 "$(t K_sd_o)" "$(t K_sd_o_d)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) spa_browse "$home" ;;
            2) spa_browse /Applications ;;
            3) spa_browse "$home/Library" ;;
            4) view_static sd_collect sd_draw ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# spa_scan_rows <dir> — prints the rows (unsorted). Runs in a subshell: it
# changes folder and globbing. 3 when the folder cannot be read.
spa_scan_rows() {
    local kids=() dirs=() ops=() k i j n odd=0 pdev devs line kb name tmp errs
    cd "$1" 2>/dev/null && [[ -r . && -x . ]] || return 3
    shopt -s nullglob dotglob
    for k in *; do
        # A name with a tab or newline would break the row format.
        if [[ "$k" == *$'\t'* || "$k" == *$'\n'* ]]; then
            odd=$(( odd + 1 ))
        else
            kids[${#kids[@]}]="$k"
        fi
    done
    (( odd > 0 )) && printf '%s\t%s\t%s\t%s\n' "-" x 0 "$odd"
    n=${#kids[@]}
    (( n > 0 )) || return 0

    # Another volume inside (e.g. ~/OrbStack) is listed, never measured.
    pdev=$(stat -f %d . 2>/dev/null)
    for k in "${kids[@]}"; do
        [[ -d "$k" && ! -L "$k" ]] && dirs[${#dirs[@]}]="$k"
    done
    devs=" "
    if (( ${#dirs[@]} > 0 )); then
        i=0
        while IFS= read -r line; do
            [[ "$line" != "$pdev" ]] && devs+="$i "
            i=$(( i + 1 ))
        done < <(printf '%s\0' "${dirs[@]}" | xargs -0 -n 100000 stat -f %d -- 2>/dev/null)
        # A folder that vanished meanwhile shifts the lines: ask one by one.
        if (( i != ${#dirs[@]} )); then
            devs=" "
            for (( i = 0; i < ${#dirs[@]}; i++ )); do
                [[ "$(stat -f %d -- "${dirs[i]}" 2>/dev/null)" == "$pdev" ]] || devs+="$i "
            done
        fi
    fi
    local other=$'\n'
    for (( i = 0; i < ${#dirs[@]}; i++ )); do
        [[ "$devs" == *" $i "* ]] && other+="${dirs[i]}"$'\n'
    done
    for k in "${kids[@]}"; do
        [[ "$other" == *$'\n'"$k"$'\n'* ]] || ops[${#ops[@]}]="$k"
    done

    tmp=$(mktemp "${TMPDIR:-/tmp}/macopt.XXXXXX") || return 1
    # Ctrl-C while du runs: this subshell has no trap of its own otherwise.
    trap 'rm -f "$tmp"; exit 130' INT TERM HUP
    errs=""
    # xargs: tens of thousands of names do not fit in one command. du counts a
    # file with two names (hard links) once per run, so as few runs as fit:
    # without -n xargs starts one for every 5000 names.
    (( ${#ops[@]} > 0 )) && errs=$(printf '%s\0' "${ops[@]}" | xargs -0 -n 100000 du -skPx -- 2>&1 > "$tmp")
    # Folders with something unreadable inside: the first part of each path.
    # What was deleted since it was listed is not unreadable.
    local bad=$'\n' gone=$'\n' twin=""
    while IFS= read -r line; do
        [[ "$line" == "du: "* ]] || continue
        line="${line#du: }"
        name="${line%: *}"
        case "$line" in
            *": No such file or directory") gone+="$name"$'\n' ;;
            *) bad+="${name%%/*}"$'\n' ;;
        esac
    done <<< "$errs"

    # du prints the operands in order and skips the ones it cannot read.
    j=0
    local got=()
    while IFS= read -r line; do
        kb="${line%%$'\t'*}"
        name="${line#*$'\t'}"
        [[ "$kb" =~ ^[0-9]+$ ]] || continue
        for (( i = j; i < ${#ops[@]}; i++ )); do
            if [[ "${ops[i]}" == "$name" ]]; then
                got[i]="$kb"
                j=$(( i + 1 ))
                break
            fi
        done
    done < "$tmp"
    rm -f "$tmp"
    # Nor does it print a second name of a file it already counted.
    (( ${#got[@]} < ${#ops[@]} )) \
        && twin=$'\n'$(find -P . -mindepth 1 -maxdepth 1 ! -type d -links +1 2>/dev/null)$'\n'

    for (( i = 0; i < ${#ops[@]}; i++ )); do
        k="${ops[i]}"
        kb="${got[i]:-?}"
        [[ "$kb" == "?" && "$gone" == *$'\n'"$k"$'\n'* ]] && continue
        [[ "$kb" == "?" && "$twin" == *$'\n./'"$k"$'\n'* ]] && kb=0
        if [[ -L "$k" ]]; then line=l
        elif [[ -d "$k" ]]; then line=d
        else line=f
        fi
        j=0
        [[ -n "${got[i]:-}" && "$bad" == *$'\n'"$k"$'\n'* ]] && j=1
        printf '%s\t%s\t%s\t%s\n' "$kb" "$line" "$j" "$k"
    done
    while IFS= read -r k; do
        [[ -n "$k" ]] && printf '%s\t%s\t%s\t%s\n' "-" v 0 "$k"
    done <<< "${other#$'\n'}"
    return 0
}

# spa_measure <dir> [again] — SPA_ROWS, SPA_WHEN, SPA_DENIED for <dir>, from
# this visit's results unless asked to measure again.
spa_measure() {
    local dir="$1" i out rc
    if [[ -n "${2:-}" ]]; then
        # The folder and everything measured under it.
        for (( i = 0; i < ${#SPA_CDIR[@]}; i++ )); do
            [[ "${SPA_CDIR[i]}" == "$dir" || "${SPA_CDIR[i]}" == "$dir"/* ]] && SPA_CDIR[i]=""
        done
    fi
    for (( i = 0; i < ${#SPA_CDIR[@]}; i++ )); do
        if [[ "${SPA_CDIR[i]}" == "$dir" ]]; then
            SPA_ROWS="${SPA_CDAT[i]}"
            SPA_WHEN="${SPA_CWHEN[i]%%|*}"
            SPA_DENIED="${SPA_CWHEN[i]#*|}"
            return 0
        fi
    done

    act_open ""
    [[ "$dir" == "${HOME%/}" ]] && { note "$(t K_spa_tcc)"; printf '\n'; }
    printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
    printf '  %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$(t K_spa_slow)")" "$C_RESET"
    out=$(spa_scan_rows "$dir")
    rc=$?
    SPA_DENIED=0
    (( rc == 3 )) && SPA_DENIED=1
    # Unknown sizes ("?", "-") sort as 0, so they end up last.
    SPA_ROWS=$(printf '%s\n' "$out" | awk 'NF' | sort -t "$(printf '\t')" -k1,1nr)
    SPA_WHEN=$(date +%H:%M)
    i=${#SPA_CDIR[@]}
    SPA_CDIR[i]="$dir"
    SPA_CDAT[i]="$SPA_ROWS"
    SPA_CWHEN[i]="$SPA_WHEN|$SPA_DENIED"
}

# spa_draw <dir> — the list; SPA_NAMES[] / SPA_TYPES[] / SPA_KBS[] hold the
# numbered rows.
spa_draw() {
    local dir="$1" i n=0 total=0 unk=0 part=0 odd=0 rest=0 restkb=0 kb type pt name size key shown
    local nw=$(( W - 19 )) pts=()
    SPA_NAMES=(); SPA_TYPES=(); SPA_KBS=()
    act_open ""
    shown=$(cc_disp "$(tilde "$dir")")
    [[ "$dir" == "${HOME%/}" ]] && shown="~"
    printf '  %s%s%s\n\n' "$C_BOLD" "$(trunc_text "$(( W - 4 ))" "$shown")" "$C_RESET"

    if (( SPA_DENIED == 1 )); then
        finding "$C_YELLOW" "$(t K_spa_denied)"
    elif [[ -z "$SPA_ROWS" ]]; then
        note "$(t K_spa_empty)"
    else
        while IFS=$'\t' read -r kb type pt name; do
            [[ -n "$name" ]] || continue
            [[ "$type" == x ]] && { odd="$name"; continue; }
            [[ "$kb" =~ ^[0-9]+$ ]] && total=$(( total + kb ))
            [[ "$kb" == "?" ]] && unk=1
            [[ "$pt" == 1 ]] && part=1
            if (( ${#SPA_NAMES[@]} >= 20 )); then
                rest=$(( rest + 1 ))
                [[ "$kb" =~ ^[0-9]+$ ]] && restkb=$(( restkb + kb ))
                continue
            fi
            SPA_NAMES[${#SPA_NAMES[@]}]="$name"
            SPA_TYPES[${#SPA_TYPES[@]}]="$type"
            SPA_KBS[${#SPA_KBS[@]}]="$kb"
            pts[${#pts[@]}]="$pt"
        done <<< "$SPA_ROWS"
        n=$(( ${#SPA_NAMES[@]} + rest ))

        if (( n > 0 )); then
            mon_row "$(t K_spa_total)" "$(cl_size "$total") $C_MUTED$G_SEP $(printf "$(t K_spa_items)" "$n") $G_SEP $SPA_WHEN$C_RESET"
            printf '\n'
        fi
        for (( i = 0; i < ${#SPA_NAMES[@]}; i++ )); do
            kb="${SPA_KBS[i]}"; type="${SPA_TYPES[i]}"; name=$(cc_disp "${SPA_NAMES[i]}")
            case "$kb" in
                "?") size="?" ;;
                "-") size="—" ;;
                *)   size=$(cl_size "$kb") ;;
            esac
            [[ "${pts[i]}" == 1 ]] && size="≥ $size"
            case "$type" in
                d) name="$name/" ;;
                l) name="$name →" ;;
            esac
            name=$(trunc_text "$nw" "$name")
            case "$type" in
                v) shown=$(trunc_text "$nw" "$(cc_disp "${SPA_NAMES[i]}")/  $(t K_spa_vol)")
                   name="$C_MUTED$shown$C_RESET" ;;
                f|l) name="$C_MUTED$name$C_RESET" ;;
            esac
            key=$(kbd "$(printf '%2d' "$(( i + 1 ))")")
            printf '  %s  %*s%s  %s\n' "$key" "$(( 9 - $(disp_width "$size") ))" '' "$size" "$name"
        done
        if (( rest > 0 )); then
            printf '  %s%s%s\n' "$C_MUTED" \
                "$(trunc_text "$(( W - 4 ))" "$(printf "$(t K_spa_others)" "$rest" "$(cl_size "$restkb")")")" "$C_RESET"
        fi
        (( n > 0 && (odd > 0 || unk == 1 || part == 1) )) && printf '\n'
        (( odd > 0 )) && note "$(printf "$(t K_spa_odd)" "$odd")"
        (( unk == 1 || part == 1 )) && note "$(t K_spa_fda)"
    fi

    printf '\n'
    note "$(printf "$(t K_spa_hint)" "$(t K_it_cache)" "$(t K_it_devcache)" "$(t K_it_junk)")"
    printf '\n'
    ui_item r "$(t K_spa_o_re)"
    ui_item 0 "$(t K_spa_o_up)"
    if [[ -n "$SPA_MSG" ]]; then
        printf '\n'
        finding "$C_YELLOW" "$SPA_MSG"
        SPA_MSG=""
    elif (( ${#SPA_NAMES[@]} > 0 )); then
        printf '\n'
        mon_hint "$(t K_spa_pick)"
        printf '\n'
    fi
}

# spa_browse <start> — never above <start>.
spa_browse() {
    local start="$1" dir="$1" again="" i
    SPA_MSG=""
    while :; do
        # Deleted or renamed since it was listed: back to what is still there.
        while [[ ! -d "$dir" && "$dir" != "$start" ]]; do
            dir="${dir%/*}"
            again=1
            SPA_MSG="$(t K_spa_gone)"
        done
        spa_measure "$dir" $again
        again=""
        spa_draw "$dir"
        ui_prompt

        case "$REPLY" in
            r|R) again=1 ;;
            0|b|B|"")
                [[ "$dir" == "$start" ]] && return 0
                dir="${dir%/*}" ;;
            q|Q|__quit__) ui_quit ;;
            *)
                if [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]] && (( 10#$REPLY >= 1 && 10#$REPLY <= ${#SPA_NAMES[@]} )); then
                    i=$(( 10#$REPLY - 1 ))
                    case "${SPA_TYPES[i]}:${SPA_KBS[i]}" in
                        d:"?") SPA_MSG="$(t K_spa_cant)" ;;
                        d:*)   dir="$dir/${SPA_NAMES[i]}" ;;
                        v:*)   SPA_MSG="$(t K_spa_isvol)" ;;
                        l:*)   SPA_MSG="$(t K_spa_link)" ;;
                        *)     SPA_MSG="$(t K_spa_file)" ;;
                    esac
                else
                    SPA_MSG="$(t K_bad_key)"
                fi ;;
        esac
    done
}

# ================================================================ outside your folders
# Disk usage › Outside your folders: big parts of the disk outside the
# user's own folders, with the screen that deals with each. Read only, no
# sudo: what the user cannot read shows "?" or "≥", never 0. Apple's System
# Data cannot be rebuilt from these, so there is no total.
# docs/research/verification/system_data.md
SD_ROOT=""   # the system paths start here (a test moves them)
SD_VOK=0     # 1 when diskutil named the volumes of the container holding /
SD_VOLS=()   # "<role>|<bytes or ?>"
SD_ROWS=()   # "<label key>|<KB or ?>|<1 when part could not be read>"
SD_VMIN=0    # 1 when the sleep image lives on the VM volume (counted there)

# sd_vols — SD_VOK, SD_VOLS from diskutil's plist: its text form leaves out
# the Update volume on 13.2. Other containers (iSCPreboot, xART, Hardware on
# Apple silicon) are not counted by Storage settings' System Data.
sd_vols() {
    local pb=/usr/libexec/PlistBuddy tmp ref j role cap dev root="" ns=0 nd=0
    SD_VOK=0; SD_VOLS=()
    command -v diskutil > /dev/null 2>&1 && [[ -x "$pb" ]] || return 0
    PL_TMP=$(mktemp "${TMPDIR:-/tmp}/macopt.XXXXXX") || return 0
    tmp="$PL_TMP"
    if diskutil info -plist / > "$tmp" 2>/dev/null \
        && ref=$("$pb" -c 'Print :APFSContainerReference' "$tmp" 2>/dev/null < /dev/null) \
        && [[ "$ref" =~ ^disk[0123456789]+$ ]] \
        && { root=$("$pb" -c 'Print :DeviceIdentifier' "$tmp" 2>/dev/null < /dev/null); :; } \
        && diskutil apfs list -plist "$ref" > "$tmp" 2>/dev/null \
        && [[ "$("$pb" -c 'Print :Containers:0:ContainerReference' "$tmp" 2>/dev/null < /dev/null)" == "$ref" ]]; then
        SD_VOK=1
        for (( j = 0; j < 100; j++ )); do
            "$pb" -c "Print :Containers:0:Volumes:$j" "$tmp" > /dev/null 2>&1 < /dev/null || break
            role=$("$pb" -c "Print :Containers:0:Volumes:$j:Roles:0" "$tmp" 2>/dev/null < /dev/null) || continue
            case "$role" in
                System|Preboot|Recovery|VM|Update|Data) ;;
                *) continue ;;
            esac
            cap=$("$pb" -c "Print :Containers:0:Volumes:$j:CapacityInUse" "$tmp" 2>/dev/null < /dev/null)
            [[ "$cap" =~ ^[0123456789]+$ ]] || cap="?"
            dev=$("$pb" -c "Print :Containers:0:Volumes:$j:DeviceIdentifier" "$tmp" 2>/dev/null < /dev/null)
            [[ "$role" == System ]] && ns=$(( ns + 1 ))
            [[ "$role" == Data ]] && nd=$(( nd + 1 ))
            SD_VOLS[${#SD_VOLS[@]}]="$role|$cap|$dev"
        done
        # A second macOS in the same container (a beta, say) has its own
        # System and Data: keep the running one's. / is a snapshot of its
        # System volume (disk7s1s1 of disk7s1) from macOS 11, the volume itself
        # on 10.15. When nothing matches, every volume stays.
        if (( ns > 1 )) && [[ "$root" =~ ^(disk[0123456789]+s[0123456789]+) ]]; then
            sd_keep System "${BASH_REMATCH[1]}"
        fi
        if (( nd > 1 )) && diskutil info -plist /System/Volumes/Data > "$tmp" 2>/dev/null; then
            sd_keep Data "$("$pb" -c 'Print :DeviceIdentifier' "$tmp" 2>/dev/null < /dev/null)"
        fi
    fi
    rm -f "$tmp"; PL_TMP=""
}

# sd_keep <role> <device> — SD_VOLS[] without the other volumes of that role,
# when one of them is <device>
sd_keep() {
    local v found=0 keep=()
    [[ "$2" =~ ^disk[0123456789]+s[0123456789]+$ ]] || return 0
    for v in "${SD_VOLS[@]}"; do
        [[ "$v" == "$1|"*"|$2" ]] && found=1
    done
    (( found == 1 )) || return 0
    for v in "${SD_VOLS[@]}"; do
        [[ "$v" == "$1|"* && "$v" != "$1|"*"|$2" ]] || keep[${#keep[@]}]="$v"
    done
    SD_VOLS=("${keep[@]}")
}

# sd_add <label key> [path]... — one row for the paths that exist; none, or
# all of them read and empty, no row
sd_add() {
    local key="$1" p kb rc have=()
    shift
    for p in "$@"; do
        [[ -e "$p" ]] && have[${#have[@]}]="$p"
    done
    (( ${#have[@]} > 0 )) || return 0
    kb=$(cl_kb_vol "${have[@]}")
    rc=$?
    (( rc == 1 )) && kb="?"
    # Partly read and nothing counted: unknown, never "≥ 0 B".
    [[ "$rc:$kb" == 2:0 ]] && { kb="?"; rc=1; }
    [[ "$rc:$kb" == 0:0 ]] && return 0
    SD_ROWS[${#SD_ROWS[@]}]="$key|$kb|$(( rc == 2 ))"
}

# sd_dirs <glob prefix> <glob suffix> — SD_DIRS[] the folders that match
sd_dirs() {
    local p
    SD_DIRS=()
    for p in "$1"*"$2"; do
        [[ -d "$p" && ! -L "$p" ]] && SD_DIRS[${#SD_DIRS[@]}]="$p"
    done
}

sd_collect() {
    local r="$SD_ROOT" h="${HOME%/}" a vm="$SD_ROOT/private/var/vm"
    sd_vols
    SD_ROWS=(); SD_VMIN=0
    sd_add K_sd_f_sleep "$vm/sleepimage"
    # Before macOS 11 (UNKNOWN which) the VM volume may be mounted there.
    [[ -e "$vm/sleepimage" && "$(stat -f %d "$vm" 2>/dev/null)" != "$(stat -f %d "$vm/.." 2>/dev/null)" ]] && SD_VMIN=1
    sd_add K_sd_f_log "$r/private/var/db/diagnostics" "$r/private/var/db/uuidtext"
    a="$r/System/Volumes/Data/System/Library/AssetsV2"
    [[ -d "$a" ]] || a="$r/System/Library/AssetsV2"
    sd_add K_sd_f_assets "$a"
    # The model folders' names come from a community source (see the note).
    sd_dirs "$a/com_apple_MobileAsset_UAF_FM_" ""
    sd_add K_sd_f_ai ${SD_DIRS[@]+"${SD_DIRS[@]}"}
    sd_add K_sd_f_tmp "$r/private/var/folders"
    sd_add K_sd_f_spot "$r/System/Volumes/Data/.Spotlight-V100"
    sd_dirs "$h/Library/iTunes/" " Software Updates"
    sd_add K_sd_f_ipsw ${SD_DIRS[@]+"${SD_DIRS[@]}"}
    sd_dirs "$h/Library/Developer/Xcode/" " DeviceSupport"
    sd_add K_sd_f_dev ${SD_DIRS[@]+"${SD_DIRS[@]}"}
}

sd_draw() {
    local v role cap key kb pt size unk=0 vm=0 have=" "
    printf '  %s%s%s\n\n' "$C_BOLD" "$(trunc_text "$(( W - 4 ))" "$(t K_sd_o)")" "$C_RESET"
    note "$(t K_sd_body)"

    section "$(t K_sd_vols)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( SD_VOK == 0 || ${#SD_VOLS[@]} == 0 )); then
        snp_list "$C_MUTED" "$(t K_st_unknown)"
    else
        # macOS's own volumes first; Data, which holds the user's files too,
        # last and muted: it is context, never part of anything summed.
        for role in System Preboot Recovery VM Update Data; do
            for v in "${SD_VOLS[@]}"; do
                [[ "${v%%|*}" == "$role" ]] || continue
                cap="${v#*|}"; cap="${cap%%|*}"
                size="?"
                [[ "$cap" == "?" ]] || size=$(fmt_bytes "$cap" 1000)
                case "$role" in
                    System)   key=K_sd_v_sys ;;
                    Preboot)  key=K_sd_v_pre ;;
                    Recovery) key=K_sd_v_rec ;;
                    VM)       key=K_sd_v_vm; vm=1 ;;
                    Update)   key=K_sd_v_upd ;;
                    *)        key=K_sd_v_data ;;
                esac
                if [[ "$role" == Data ]]; then
                    mon_row "$role" "$C_MUTED$size $G_SEP $(t "$key")$C_RESET"
                else
                    mon_row "$role" "$size $C_MUTED$G_SEP $(t "$key")$C_RESET"
                fi
            done
        done
        printf '\n'
        note "$(t K_sd_vols_n)"
    fi

    section "$(t K_sd_dirs)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( ${#SD_ROWS[@]} == 0 )); then
        snp_list "$C_MUTED" "$(t K_st_unknown)"
    fi
    for v in ${SD_ROWS[@]+"${SD_ROWS[@]}"}; do
        IFS='|' read -r key kb pt <<< "$v"
        have+="$key "
        if [[ "$kb" == "?" ]]; then
            size="?"; unk=1
        else
            size=$(cc_kb_size "$kb" "$pt")
            [[ "$pt" == 1 ]] && unk=1
        fi
        [[ "$key" == K_sd_f_sleep ]] && (( SD_VMIN == 1 )) && size+=" $C_MUTED$G_SEP $(t K_sd_in_vm)$C_RESET"
        mon_row "$(t "$key")" "$size"
    done
    if (( unk == 1 )); then
        printf '\n'
        note "$(t K_sd_part)"
    fi

    section "$(t K_sd_what)" "${C_HUE[CUR_G]}"
    printf '\n'
    [[ "$have" == *" K_sd_f_sleep "* ]] && finding "$C_BLUE" "$(printf "$(t K_sd_a_sleep)" "$(t K_g_power)" "$(t K_it_sleep)")"
    (( vm == 1 )) && finding "$C_BLUE" "$(t K_sd_a_vm)"
    [[ "$have" == *" K_sd_f_log "* ]] && finding "$C_BLUE" "$(t K_sd_a_log)"
    [[ "$have" == *" K_sd_f_assets "* ]] && finding "$C_BLUE" "$(t K_sd_a_assets)"
    if [[ "$have" == *" K_sd_f_ai "* ]]; then
        # macOS 27 removed the switch (MacRumors, 23/09/2026): never suggest it.
        v="$(printf "$(t K_sd_a_ai)" "$(t K_it_ai)")"
        (( PLAT_OS >= 2700 )) && v+=" $(t K_sd_a_ai27)"
        finding "$C_BLUE" "$v"
    fi
    [[ "$have" == *" K_sd_f_tmp "* ]] && finding "$C_BLUE" "$(t K_sd_a_tmp)"
    [[ "$have" == *" K_sd_f_spot "* ]] && finding "$C_BLUE" "$(printf "$(t K_sd_a_spot)" "$(t K_it_spot)")"
    [[ "$have" == *" K_sd_f_ipsw "* ]] && finding "$C_BLUE" "$(t K_sd_a_ipsw)"
    [[ "$have" == *" K_sd_f_dev "* ]] && finding "$C_BLUE" "$(printf "$(t K_sd_a_dev)" "$(t K_it_devcache)" "$(t K_dc_xe)")"
    finding "$C_BLUE" "$(printf "$(t K_sd_a_snap)" "$(t K_it_snap)")"
    printf '\n'
    note "$(t K_sd_note)"
}

# ================================================================ snapshots, backups
SNP_BKDIR_REL="Library/Application Support/MobileSync/Backup"

# snp_tm_date <snapshot name> — "2026-11-30 09:15" from
# com.apple.TimeMachine.2026-11-30-091500.local; the name when it differs.
snp_tm_date() {
    printf '%s' "$1" | sed -E 's/^com\.apple\.TimeMachine\.([0-9]{4}-[0-9]{2}-[0-9]{2})-([0-9]{2})([0-9]{2})[0-9]{2}(\.local)?$/\1 \2:\3/'
}

# snp_bk_date <PlistBuddy date> — "Sat Nov 14 10:23:45 +07 2026" becomes
# "2026-11-14 10:23"; anything else is kept as it is.
snp_bk_date() {
    printf '%s' "$1" | awk '{
        m = index("JanFebMarAprMayJunJulAugSepOctNovDec", $2)
        if (NF >= 5 && m % 3 == 1 && $3 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+:[0-9]+/ && $NF ~ /^[0-9][0-9][0-9][0-9]$/)
            printf "%s-%02d-%02d %s", $NF, (m + 2) / 3, $3, substr($4, 1, 5)
        else
            printf "%s", $0
    }'
}

# snp_names — the startup disk's Time Machine local snapshots, one name a
# line; 1 when tmutil does not list them.
snp_names() {
    local out
    out=$(tmutil listlocalsnapshots / 2>/dev/null) || return 1
    printf '%s\n' "$out" | grep '^com\.apple\.TimeMachine\.'
    return 0
}

# snp_purg — SNP_PURG, the Time Machine snapshots diskutil's plist marks
# Purgeable (true), one name a line between newlines. Only a label: macOS
# has misjudged this flag (Eclectic Light), and no Time Machine snapshot's
# value was seen here (docs/research/verification/tm_local_snapshots.md).
SNP_PURG=$'\n'
snp_purg() {
    local pb=/usr/libexec/PlistBuddy tmp vol j name
    SNP_PURG=$'\n'
    (( ${#SNP_TM[@]} > 0 )) && command -v diskutil > /dev/null 2>&1 && [[ -x "$pb" ]] || return 0
    PL_TMP=$(mktemp "${TMPDIR:-/tmp}/macopt.XXXXXX") || return 0
    tmp="$PL_TMP"
    for vol in /System/Volumes/Data /; do
        [[ -d "$vol" ]] && diskutil apfs listSnapshots -plist "$vol" > "$tmp" 2>/dev/null || continue
        for (( j = 0; j < 1000; j++ )); do
            "$pb" -c "Print :Snapshots:$j" "$tmp" > /dev/null 2>&1 < /dev/null || break
            name=$("$pb" -c "Print :Snapshots:$j:SnapshotName" "$tmp" 2>/dev/null < /dev/null) || continue
            [[ "$name" == com.apple.TimeMachine.* \
                && "$("$pb" -c "Print :Snapshots:$j:Purgeable" "$tmp" 2>/dev/null < /dev/null)" == true ]] \
                && SNP_PURG+="$name"$'\n'
        done
    done
    rm -f "$tmp"; PL_TMP=""
}

snp_collect() {
    local out line vol name seen=$'\n' d kb dev when
    SNP_TM_OK=0; SNP_TM=()
    if command -v tmutil > /dev/null 2>&1 && out=$(snp_names); then
        SNP_TM_OK=1
        while IFS= read -r line; do
            [[ -n "$line" ]] && SNP_TM[${#SNP_TM[@]}]="$line"
        done <<< "$out"
    fi

    SNP_AP_OK=0; SNP_SYS=0; SNP_APPLE=(); SNP_THIRD=()
    if command -v diskutil > /dev/null 2>&1; then
        for vol in /System/Volumes/Data /; do
            [[ -d "$vol" ]] || continue
            out=$(diskutil apfs listSnapshots "$vol" 2>/dev/null) || continue
            SNP_AP_OK=1
            while IFS= read -r name; do
                [[ -n "$name" && "$seen" != *$'\n'"$name"$'\n'* ]] || continue
                seen+="$name"$'\n'
                case "$name" in
                    com.apple.TimeMachine.*) ;;
                    com.apple.os.update-*) SNP_SYS=1 ;;
                    com.apple.*) SNP_APPLE[${#SNP_APPLE[@]}]="$name" ;;
                    *) SNP_THIRD[${#SNP_THIRD[@]}]="$name" ;;
                esac
            done < <(printf '%s\n' "$out" | sed -n 's/^[|[:space:]]*Name:[[:space:]]*//p')
        done
    fi
    snp_purg

    # Without Full Disk Access the folder says "Operation not permitted".
    SNP_BK=none; SNP_BKN=(); SNP_BKV=(); SNP_BKKB=0
    d="${HOME%/}/$SNP_BKDIR_REL"
    if [[ ! -e "$d" && -e "${d%/*}" ]] && ! ls "${d%/*}" > /dev/null 2>&1; then
        SNP_BK=fda
    elif [[ -e "$d" ]]; then
        if ! out=$(ls -1 "$d" 2>/dev/null); then
            SNP_BK=fda
        else
            SNP_BK=ok
            while IFS= read -r -d '' dev; do
                kb=$(cl_kb "$dev")
                [[ -n "$kb" ]] && SNP_BKKB=$(( SNP_BKKB + kb ))
                name=""; when=""
                # PlistBuddy offers to create a missing file: never ask it then.
                if [[ -f "$dev/Info.plist" ]]; then
                    name=$(/usr/libexec/PlistBuddy -c "Print :'Device Name'" "$dev/Info.plist" 2>/dev/null) || name=""
                    when=$(/usr/libexec/PlistBuddy -c "Print :'Last Backup Date'" "$dev/Info.plist" 2>/dev/null) || when=""
                    name=$(printf '%s' "$name" | LC_ALL=C tr -d '\000-\037\177')
                    when=$(printf '%s' "$when" | LC_ALL=C tr -d '\000-\037\177')
                fi
                [[ -n "$when" ]] && when=$(snp_bk_date "$when")
                SNP_BKN[${#SNP_BKN[@]}]="${name:-$(t K_snp_bk_noname)}"
                SNP_BKV[${#SNP_BKV[@]}]="$(cl_size "$kb")${when:+ $G_SEP $when}"
            done < <(find -P "$d" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null)
        fi
    fi
}

snp_list() { # snp_list <colour> <text> — one dotted line, cut to the pane
    printf '  %s%s%s %s\n' "$1" "$G_DOT" "$C_RESET" "$(trunc_text "$(( W - 4 ))" "$2")"
}

snp_tm_rows() { # snp_tm_rows <name>... — their dates, the first 12
    local i n=$# d
    for (( i = 1; i <= n && i <= 12; i++ )); do
        d=$(snp_tm_date "${!i}")
        [[ "$SNP_PURG" == *$'\n'"${!i}"$'\n'* ]] && d+="  ($(t K_snp_purg))"
        snp_list "$C_BLUE" "$d"
    done
    (( n > 12 )) && printf '    %s%s%s\n' "$C_MUTED" "$(printf "$(t K_snp_more)" "$(( n - 12 ))")" "$C_RESET"
    return 0
}

snp_draw() {
    local i n v nw
    note "$(t K_snp_body)"

    section "$(t K_snp_tm)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( SNP_TM_OK == 0 )); then
        if command -v tmutil > /dev/null 2>&1; then
            snp_list "$C_MUTED" "$(t K_st_unknown)"
        else
            snp_list "$C_MUTED" "$(printf "$(t K_why_cmd)" tmutil)"
        fi
    elif (( ${#SNP_TM[@]} == 0 )); then
        ok "$(t K_snp_tm_none)"
    else
        snp_tm_rows "${SNP_TM[@]}"
    fi
    printf '\n'
    note "$(t K_snp_tm_note)"

    section "$(t K_snp_apfs)" "${C_HUE[CUR_G]}"
    printf '\n'
    if (( SNP_AP_OK == 0 )); then
        snp_list "$C_MUTED" "$(t K_st_unknown)"
    else
        (( SNP_SYS == 1 )) && snp_list "$C_GREEN" "$(t K_snp_sys)"
        for v in ${SNP_APPLE[@]+"${SNP_APPLE[@]}"}; do
            snp_list "$C_MUTED" "$v  ($(t K_snp_apple))"
        done
        for v in ${SNP_THIRD[@]+"${SNP_THIRD[@]}"}; do
            snp_list "$C_YELLOW" "$v"
        done
        if (( ${#SNP_THIRD[@]} > 0 )); then
            printf '\n'
            finding "$C_YELLOW" "$(t K_snp_third)"
        elif (( SNP_SYS == 0 && ${#SNP_APPLE[@]} == 0 )); then
            ok "$(t K_snp_apfs_none)"
        fi
    fi

    section "$(t K_snp_bk)" "${C_HUE[CUR_G]}"
    printf '\n'
    case "$SNP_BK" in
        none) ok "$(t K_snp_bk_none)" ;;
        fda)  finding "$C_YELLOW" "$(t K_snp_bk_fda)" ;;
        ok)
            if (( ${#SNP_BKN[@]} == 0 )); then
                ok "$(t K_snp_bk_none)"
            else
                for (( i = 0; i < ${#SNP_BKN[@]}; i++ )); do
                    v="${SNP_BKV[i]}"
                    nw=$(( W - 8 - $(disp_width "$v") ))
                    (( nw < 8 )) && nw=8
                    printf '  %s%s%s %s%s%s  %s%s%s\n' "$C_BLUE" "$G_DOT" "$C_RESET" \
                        "$C_BOLD" "$(trunc_text "$nw" "${SNP_BKN[i]}")" "$C_RESET" \
                        "$C_MUTED" "$(trunc_text "$(( W - 6 - nw ))" "$v")" "$C_RESET"
                done
                printf '\n'
                mon_row "$(t K_spa_total)" "$(cl_size "$SNP_BKKB")"
            fi ;;
    esac
    printf '\n'
    note "$(t K_snp_bk_where)"
}

# Not view_static_ask: its hint speaks of details, and this screen offers a
# delete, drawn greyed with its reason when it cannot run.
screen_snap() {
    while :; do
        if (( UI_COLOR == 1 )); then
            act_open ""
            printf '  %s%s%s\n' "$C_MUTED" "$(t K_mon_wait)" "$C_RESET"
        fi
        snp_collect
        act_open ""
        snp_draw
        printf '\n'
        if (( ${#SNP_TM[@]} > 0 )); then
            ui_item 1 "$(t K_snp_o_del)"
        elif ! command -v tmutil > /dev/null 2>&1; then
            ui_item_off 1 "$(t K_snp_o_del)" "$(t K_snp_o_cmd)"
        elif (( SNP_TM_OK == 0 )); then
            ui_item_off 1 "$(t K_snp_o_del)" "$(t K_snp_o_unk)"
        else
            ui_item_off 1 "$(t K_snp_o_del)" "$(t K_snp_o_none)"
        fi
        ui_item 0 "$(t K_menu_back)"
        ui_prompt
        case "$REPLY" in
            1) (( ${#SNP_TM[@]} > 0 )) && snp_tm_delete ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# snp_free — free KB of the startup disk's data volume as df sees it, or
# nothing. The only number shown around a delete: macOS frees the space in
# the background and counts it as available already, so no amount is promised.
snp_free() {
    local vol=/ avail=""
    [[ -d /System/Volumes/Data ]] && vol=/System/Volumes/Data
    read -r _ _ _ avail _ <<< "$(df -k "$vol" 2>/dev/null | tail -n 1)"
    [[ "$avail" =~ ^[0-9]+$ ]] && printf '%s' "$avail"
    return 0
}

snp_kb() { # snp_kb <KB or ""> — a size, or ? when df gave none
    if [[ -n "$1" ]]; then fmt_bytes "$(( $1 * 1024 ))" 1000; else printf '?'; fi
}

# snp_gone <name>... — read-back: 0 when tmutil lists none of them any more.
# Time Machine may add a new one meanwhile: only these names count.
snp_gone() {
    local now s n=0
    now=$(snp_names) || { printf '%s\n' "$(t K_snp_e_list)"; return 1; }
    for s in "$@"; do
        grep -qxF -- "$s" <<< "$now" && n=$(( n + 1 ))
    done
    (( n == 0 )) && return 0
    printf '%s\n' "$(printf "$(t K_snp_e_left)" "$n")"
    return 1
}

# snp_tm_delete — every Time Machine local snapshot of the startup disk, in
# one `tmutil deletelocalsnapshots /` (the date form deletes on every mounted
# disk). Cannot be undone, so never in Quick optimize or Put everything back.
# Whether it needs root is unknown: tried as the user first, then with sudo
# only when the snapshots are still there (docs/research/verification/
# tm_local_snapshots.md).
# snp_tm_idle — 0 when `tmutil status` says no backup runs; otherwise prints
# the key that says why not. Only that answer lets a delete go ahead: an
# unreadable status is not taken for "not running".
snp_tm_idle() {
    local out
    out=$(tmutil status 2>/dev/null) || out=""
    case "$out" in
        *"Running = 0"*) return 0 ;;
        *"Running = 1"*) printf K_snp_del_busy ;;
        *) printf K_snp_del_unk ;;
    esac
    return 1
}

snp_tm_delete() {
    local rc out line names=() free0 why
    act_open "$(t K_snp_del_body)"
    why=$(snp_tm_idle) || { act_cancel "$(t "$why")"; return 0; }
    out=$(snp_names) || { act_cancel "$(t K_snp_e_list)"; return 0; }
    while IFS= read -r line; do
        [[ -n "$line" ]] && names[${#names[@]}]="$line"
    done <<< "$out"
    if (( ${#names[@]} == 0 )); then
        act_cancel "$(t K_snp_tm_none)"
        return 0
    fi
    snp_tm_rows "${names[@]}"
    printf '\n'
    free0=$(snp_free)
    mon_row "$(t K_spa_free)" "$(snp_kb "$free0")"
    printf '\n'
    finding "$C_RED" "$(t K_snp_del_warn)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    # A backup may have started while the question was open: read it again.
    why=$(snp_tm_idle) || { act_cancel "$(t "$why")"; return 0; }
    printf '\n'
    task_run "$(t K_snp_s_del)" tmutil deletelocalsnapshots /
    task_run "$(t K_ds_s_verify)" snp_gone "${names[@]}"
    rc=$?
    if (( rc != 0 && TASK_STOP == 1 )); then
        # Ctrl-C: no second try, so no question for the password either.
        printf '%s\n' "$(t K_snp_e_stop)" >> "$TASK_ERR"
        rc=130
    elif (( rc != 0 )); then
        printf '\n'
        if auth_sudo; then
            # A backup may have started during the first try or the password:
            # read its state again, as before the question.
            if snp_tm_idle > /dev/null; then
                # The card shows why the admin attempt failed, not the first one.
                : > "$TASK_ERR"
                task_run "$(t K_snp_s_root)" sudo -n tmutil deletelocalsnapshots /
                task_run "$(t K_ds_s_verify)" snp_gone "${names[@]}"
                rc=$?
            else
                note "$(t K_snp_e_busy)"
            fi
        elif (( TASK_STOP == 1 )); then
            # Ctrl-C at the question for the password
            printf '%s\n' "$(t K_snp_e_stop)" >> "$TASK_ERR"
            rc=130
        else
            note "$(t K_snp_e_auth)"
        fi
    fi
    # The card keeps the first failing step's output: add the read-back's
    # count of what is still there when a delete step failed before it.
    (( rc != 0 )) && ! grep -qxF -- "$(tail -n 1 "$TASK_LOG")" "$TASK_ERR" && cat "$TASK_LOG" >> "$TASK_ERR"
    printf '\n'
    mon_row "$(t K_snp_free0)" "$(snp_kb "$free0")"
    mon_row "$(t K_snp_free1)" "$(snp_kb "$(snp_free)")"
    act_result "$rc" K_act_run "$(printf "$(t K_snp_ok)" "${#names[@]}")"
}

# ================================================================ Spotlight
SPL_DATA=/System/Volumes/Data

# spl_word <status line> — on, off or unknown. mdutil words vary by version
# ("Indexing enabled.", "Indexing and searching disabled.", "Error: …").
spl_word() {
    case "$1" in
        *"Indexing enabled"*) printf on ;;
        *disabled*)           printf off ;;
        *)                    printf unknown ;;
    esac
}

# spl_parse — reads `mdutil -s` output on stdin: "<path>\t<on|off|unknown>"
# per volume. The status is on the next, indented line (13.2), or after
# "path: " on the same line.
spl_parse() {
    local line vol=""
    while IFS= read -r line; do
        if [[ "$line" == /* ]]; then
            if [[ "$line" == *: ]]; then
                vol="${line%:}"
                continue
            fi
            [[ "$line" == *": "* ]] || continue
            printf '%s\t%s\n' "${line%%: *}" "$(spl_word "${line#*: }")"
            vol=""
        elif [[ -n "$vol" && -n "${line//[[:space:]]/}" ]]; then
            printf '%s\t%s\n' "$vol" "$(spl_word "$line")"
            vol=""
        fi
    done
}

# spl_read — SPL_ROOT, SPL_DST (empty when there is no Data volume), and the
# volumes under /Volumes in SPL_VOLS[] / SPL_VST[].
spl_read() {
    local vol st
    SPL_ROOT=unknown; SPL_DST=""; SPL_VOLS=(); SPL_VST=()
    while IFS="$(printf '\t')" read -r vol st; do
        case "$vol" in
            /) SPL_ROOT="$st" ;;
            "$SPL_DATA") SPL_DST="$st" ;;
            /Volumes/?*)
                [[ -d "$vol" && ! -L "$vol" ]] || continue
                SPL_VOLS[${#SPL_VOLS[@]}]="$vol"
                SPL_VST[${#SPL_VST[@]}]="$st" ;;
        esac
    done < <(mdutil -s -a 2>&1 | spl_parse)
}

# spl_is <on|off> <path>... — 0 when every path reads as <on|off> now.
spl_is() {
    local want="$1" p
    shift
    for p in "$@"; do
        [[ "$(mdutil -s "$p" 2>&1 | spl_parse | awk -F '\t' 'NR == 1 { print $2 }')" == "$want" ]] || return 1
    done
    return 0
}

# spl_are <on|off> <path>... — the read-back after a change, which the
# status can lag by a moment.
spl_are() {
    local try
    for try in 1 2 3; do
        spl_is "$@" && return 0
        (( try < 3 )) && sleep 1
    done
    return 1
}

# spl_startup — the startup disk's paths: / and, on 10.15+, the Data volume
# that holds the user's files (the two can differ).
spl_startup() {
    printf '/\n'
    [[ -n "$SPL_DST" ]] && printf '%s\n' "$SPL_DATA"
}

spl_st() {
    case "$1" in
        on)  st "$C_GREEN" "$(t K_st_on)" ;;
        off) st "$C_YELLOW" "$(t K_st_off)" ;;
        *)   st "$C_MUTED" "$(t K_st_unknown)" ;;
    esac
}

# spl_why <write output> <path>... — the card after a failed read-back: what
# mdutil said when it was asked, then the status it reports now.
spl_why() {
    local out="$1"
    shift
    {
        printf '%s\n' "$out" | spl_flat | grep -i error
        mdutil -s "$@" 2>&1 | spl_flat
    } > "$TASK_ERR"
}

# spl_flat — mdutil's "path:" / indented status pairs as "path: status" lines
spl_flat() {
    awk '/^\// { p = $0; next } NF { sub(/^[ \t]+/, ""); print (p == "" ? "" : p " ") $0 }'
}

spl_on_batt() {
    (( PLAT_BATT == 1 )) && pmset -g ps 2>/dev/null | head -n 1 | grep -q "Battery Power"
}

screen_spot() {
    local i n last name
    if ! command -v mdutil > /dev/null 2>&1; then
        act_open ""
        act_cancel "$(printf "$(t K_why_cmd)" mdutil)"
        return 0
    fi
    while :; do
        spl_read
        act_open "$(t K_spl_body)"
        mon_row "$(t K_spl_startup)" "$(spl_st "$SPL_ROOT")"
        [[ -n "$SPL_DST" && "$SPL_DST" != "$SPL_ROOT" ]] && mon_row "$(t K_spl_data)" "$(spl_st "$SPL_DST")"
        for (( i = 0; i < ${#SPL_VOLS[@]}; i++ )); do
            mon_row "$(trunc_text 17 "${SPL_VOLS[i]#/Volumes/}")" "$(spl_st "${SPL_VST[i]}")"
        done
        if [[ "$SPL_ROOT" == off ]]; then
            printf '\n'
            finding "$C_YELLOW" "$(t K_spl_off_find)"
        fi

        printf '\n'
        if [[ "$SPL_ROOT" == on && "${SPL_DST:-on}" == on ]]; then
            ui_item_off 1 "$(t K_spl_o_on)" "$(t K_tid_is_on)"
        else
            ui_item 1 "$(t K_spl_o_on)"
        fi
        if [[ "$SPL_ROOT" == off && "${SPL_DST:-off}" == off ]]; then
            ui_item_off 2 "$(t K_spl_o_off)" "$(t K_tid_is_off)"
        else
            ui_item 2 "$(t K_spl_o_off)"
        fi
        if [[ "$SPL_ROOT" == on ]]; then
            ui_item 3 "$(t K_spl_o_re)"
        else
            ui_item_off 3 "$(t K_spl_o_re)" "$(t K_spl_why_re)"
        fi
        n=${#SPL_VOLS[@]}
        for (( i = 0; i < n; i++ )); do
            name="${SPL_VOLS[i]#/Volumes/}"
            if [[ "${SPL_VST[i]}" == on ]]; then
                ui_item "$(( i + 4 ))" "$(printf "$(t K_spl_o_voff)" "$name")"
            else
                ui_item "$(( i + 4 ))" "$(printf "$(t K_spl_o_von)" "$name")"
            fi
        done
        last=$(( n + 4 ))
        ui_item "$last" "$(t K_spl_o_set)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) [[ "$SPL_ROOT" == on && "${SPL_DST:-on}" == on ]] || spl_set on ;;
            2) [[ "$SPL_ROOT" == off && "${SPL_DST:-off}" == off ]] || spl_set off ;;
            3) [[ "$SPL_ROOT" == on ]] && spl_rebuild ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
            *)
                if [[ "$REPLY" =~ ^[0123456789]{1,3}$ ]]; then
                    i=$(( 10#$REPLY ))
                    if (( i == last )); then
                        spl_open
                    elif (( i >= 4 && i < last )); then
                        i=$(( i - 4 ))
                        if [[ "${SPL_VST[i]}" == on ]]; then
                            spl_vol off "${SPL_VOLS[i]}"
                        else
                            spl_vol on "${SPL_VOLS[i]}"
                        fi
                    fi
                fi ;;
        esac
    done
}

# spl_set <on|off> — the startup disk. mdutil exits 0 even when it refuses,
# so only the read-back decides.
spl_set() {
    local want="$1" rc paths=() p ok
    act_open ""
    spl_read
    while IFS= read -r p; do paths[${#paths[@]}]="$p"; done < <(spl_startup)
    if spl_is "$want" "${paths[@]}"; then
        act_cancel "$(t K_ds_already)"
        return 0
    fi
    if [[ "$want" == off ]]; then
        finding "$C_RED" "$(t K_spl_off_warn)"
        ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
        ok="$(t K_spl_ok_off)"
    else
        note "$(t K_spl_on_note)"
        ok="$(t K_spl_ok_on)"
    fi
    printf '\n'
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    spl_write "$want" "${paths[@]}"
    rc=$?
    # Set by hand to what it was before Quick optimize: nothing to put back.
    if (( rc == 0 )) && spl_kept \
        && { ! saved_get spl.root > /dev/null || [[ "$SAVED_VAL" == "$want" ]]; } \
        && { ! saved_get spl.data > /dev/null || [[ "$SAVED_VAL" == "$want" ]]; }; then
        saved_del spl.root; saved_del spl.data
    fi
    act_result "$rc" K_act_apply "$ok"
}

# spl_write <on|off> <path>... — mdutil exits 0 even when it refuses, so
# only the read-back decides
spl_write() {
    local want="$1" rc wout
    shift
    task_run "$(t K_ds_s_write)" sudo -n mdutil -i "$want" "$@"
    rc=$?
    if (( rc == 0 )); then
        wout=$(cat "$TASK_LOG" 2>/dev/null)
        task_run "$(t K_ds_s_verify)" spl_are "$want" "$@"
        rc=$?
        (( rc == 0 )) || spl_why "$wout" "$@"
    fi
    return "$rc"
}

# spl_kept — Quick optimize keeps the startup disk's indexing from before
# its change (spl.root, spl.data: either may be alone)
spl_kept() { saved_get spl.root > /dev/null || saved_get spl.data > /dev/null; }

# spl_undo — the startup disk's indexing as it was before Quick optimize
# turned it on, for Put everything back
spl_undo() {
    local rc=0 r d
    act_open ""
    saved_get spl.root > /dev/null; r="$SAVED_VAL"
    saved_get spl.data > /dev/null; d="$SAVED_VAL"
    if [[ -n "$r" && "$r" != on && "$r" != off ]] || [[ -n "$d" && "$d" != on && "$d" != off ]] \
        || [[ -z "$r$d" ]]; then
        # Never usable: dropped, so Put everything back does not fail on it again.
        saved_del spl.root; saved_del spl.data
        printf '%s\n' "$(t K_saved_bad)" > "$TASK_ERR"
        act_result 1 K_act_undo ""
        return 0
    fi
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    spl_read
    [[ -z "$r" ]] || spl_is "$r" / || spl_write "$r" / || rc=$?
    if (( rc == 0 )) && [[ -n "$d" && -d "$SPL_DATA" ]]; then
        spl_is "$d" "$SPL_DATA" || spl_write "$d" "$SPL_DATA" || rc=$?
    fi
    (( rc == 0 )) && { { saved_del spl.root && saved_del spl.data; } || rc=1; }
    act_result "$rc" K_act_undo ""
}

spl_rebuild() {
    local rc
    act_open ""
    finding "$C_YELLOW" "$(t K_spl_re_warn)"
    spl_on_batt && { printf '\n'; finding "$C_RED" "$(t K_spl_batt)"; }
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_spl_s_erase)" spl_erase
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" spl_are on /
        rc=$?
    fi
    act_result "$rc" K_act_run "$(t K_spl_ok_re)"
}

# spl_erase — mdutil -E prints the volume's status; an "Error" there is a failure.
spl_erase() {
    local out
    out=$(sudo -n mdutil -E / 2>&1) || { printf '%s\n' "$out" | spl_flat; return 1; }
    printf '%s\n' "$out" | spl_flat
    [[ "$out" != *Error* ]]
}

spl_vol() { # spl_vol <on|off> <path>
    local want="$1" vol="$2" rc
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    spl_write "$want" "$vol"
    rc=$?
    # Its own action in the history: Quick optimize reads the startup disk's.
    if [[ "$want" == on ]]; then
        act_result "$rc" K_act_vol "$(printf "$(t K_spl_ok_von)" "${vol#/Volumes/}")"
    else
        act_result "$rc" K_act_vol "$(printf "$(t K_spl_ok_voff)" "${vol#/Volumes/}")"
    fi
}

# spl_open — Spotlight settings, where Spotlight Privacy (Search Privacy on
# newer macOS) excludes folders. 13+ uses the System Settings extension ID.
spl_open() {
    local id=com.apple.preference.spotlight
    (( PLAT_OS >= 1300 )) && id=com.apple.Spotlight-Settings.extension
    act_open ""
    open "x-apple.systempreferences:$id" 2>/dev/null || open -b com.apple.systempreferences 2>/dev/null
    act_cancel "$(t K_spl_set_note)"
}
