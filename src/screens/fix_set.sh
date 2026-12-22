# shellcheck shell=bash
# fix_set.sh — Troubleshooting group, the parts that run something: restart a
# stuck service, home folder permissions, disk check, purge, open file limit,
# TRIM, periodic. Each says what it does first and reads the result back.
# Research: docs/research/verification/tools_defaults_monitoring.md
# §1, §2, §7; power_boot_intel.md §7; new_features_pain_points.md §8.

MF_DAEMONS=/Library/LaunchDaemons
MF_SYSCTL=/etc/sysctl.conf
VF_VOL=/System/Volumes/Data
PD_LOGS=/var/log
MF_LABEL=com.github.koding88.macopt.maxfiles
HP_WORD=RESET

# ---------------------------------------------------------------- restart a stuck service
# launchd starts each one again. The last two run as root.
RS_KEYS=(dock finder menubar cc nc audio bt)
RS_PROC=(Dock Finder SystemUIServer ControlCenter NotificationCenter coreaudiod bluetoothd)

rs_pid() { # rs_pid <index> — the PID running now, or nothing
    if (( $1 >= 5 )); then
        pgrep -x "${RS_PROC[$1]}" 2>/dev/null | head -n 1
    else
        pgrep -U "$(id -u)" -x "${RS_PROC[$1]}" 2>/dev/null | head -n 1
    fi
}

rs_kill() {
    if (( $1 >= 5 )); then
        sudo -n /usr/bin/pkill -x "${RS_PROC[$1]}"
    else
        pkill -U "$(id -u)" -x "${RS_PROC[$1]}"
    fi
}

# rs_force <index> <old PID> — SIGKILL the old process, and only while that
# PID is still the service (a new one started by launchd is left alone).
rs_force() {
    pgrep -x "${RS_PROC[$1]}" 2>/dev/null | grep -qx "$2" || return 0
    if (( $1 >= 5 )); then
        sudo -n kill -KILL "$2" 2>/dev/null || ! rs_alive "$2"
    else
        kill -KILL "$2" 2>/dev/null || ! rs_alive "$2"
    fi
}

rs_alive() { ps -p "$1" > /dev/null 2>&1; }

# rs_stop <index> <old PID> — ask it to quit and wait up to 5 s. A stuck one
# (its main thread blocked) never handles the request; rs_run then forces it.
rs_stop() {
    local n
    rs_kill "$1" || return
    for (( n = 0; n < 10; n++ )); do
        rs_alive "$2" || return 0
        sleep 0.5
    done
    return 0
}

# rs_back <index> <old PID> — running again under a new PID within 10 s.
# coreaudiod has no KeepAlive: launchd starts it when an app asks for sound.
rs_back() {
    local n p
    for (( n = 0; n < 20; n++ )); do
        sleep 0.5
        p=$(rs_pid "$1")
        [[ -n "$p" && "$p" != "$2" ]] && return 0
    done
    (( $1 == 5 )) && return 0
    printf "$(t K_rs_e_back)\n" "${RS_PROC[$1]}"
    return 1
}

screen_restart() {
    local i
    while :; do
        act_open "$(t K_rs_body)"
        for (( i = 0; i < ${#RS_KEYS[@]}; i++ )); do
            if (( i == 3 && PLAT_OS < 1100 )); then
                ui_item_off "$(( i + 1 ))" "$(t K_rs_cc)" "$(printf "$(t K_why_os_min)" 11)"
            else
                ui_item "$(( i + 1 ))" "$(t "K_rs_${RS_KEYS[i]}")" "$(t "K_rs_${RS_KEYS[i]}_d")"
            fi
        done
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        note "$(t K_rs_note)"
        ui_prompt

        case "$REPLY" in
            [1234567]) (( REPLY == 4 && PLAT_OS < 1100 )) || rs_run "$(( REPLY - 1 ))" ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

rs_run() {
    local i="$1" old new rc text
    act_open ""
    if [[ -z "$(rs_pid "$i")" ]]; then
        act_cancel "$(printf "$(t K_rs_not_running)" "${RS_PROC[i]}")"
        return 0
    fi
    case "${RS_KEYS[i]}" in
        finder|audio|bt)
            finding "$C_YELLOW" "$(t "K_rs_w_${RS_KEYS[i]}")"
            ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; } ;;
    esac
    if (( i >= 5 )); then
        auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    fi
    old=$(rs_pid "$i")   # now: it may have started again while macopt asked
    task_run "$(printf "$(t K_rs_s_stop)" "${RS_PROC[i]}")" rs_stop "$i" "$old"
    rc=$?
    if (( rc == 0 )) && rs_alive "$old"; then
        task_run "$(printf "$(t K_rs_s_kill)" "${RS_PROC[i]}")" rs_force "$i" "$old"
        rc=$?
    fi
    if (( rc == 0 )); then
        task_run "$(t K_rs_s_back)" rs_back "$i" "$old"
        rc=$?
    fi
    new=$(rs_pid "$i")
    if [[ -n "$new" && "$new" != "$old" ]]; then
        text="$(printf "$(t K_rs_ok)" "${RS_PROC[i]}" "$old" "$new")"
    else
        text="$(t K_rs_ok_demand)"
    fi
    act_result "$rc" K_act_run "$text"
}

# ---------------------------------------------------------------- home folder permissions
# diskutil resetUserPermissions is undocumented. Tried on a disk image
# (13.2): it gave the home drwxr-x--- and the standard folders drwx------
# (Public drwxr-xr-x), each with the ACL "group:everyone deny delete"; files
# and other folders kept their modes and flags.
HP_DIRS="Desktop Documents Downloads Library Movies Music Pictures Public"

hp_sig() { # hp_sig <path> — "mode owner group", then ACL when it has one
    local s
    s=$(stat -f '%Sp %Su %Sg' "$1" 2>/dev/null) || return 0
    if (( $(ls -led "$1" 2>/dev/null | wc -l) > 1 )); then
        printf '%s ACL' "$s"
    else
        printf '%s' "$s"
    fi
}

hp_names() { # top-level names from find, one line, without control characters
    sed 's|.*/||' | LC_ALL=C tr -d '\000-\011\013-\037\177' | head -n 5 | tr '\n' ' '
}

hp_collect() {
    local d
    HP_USER=$(id -un)
    HP_NAMES=(); HP_SIGS=()
    for d in "" $HP_DIRS; do
        [[ -e "$HOME${d:+/$d}" ]] || continue
        HP_NAMES[${#HP_NAMES[@]}]="${d:-~}"
        HP_SIGS[${#HP_SIGS[@]}]="$(hp_sig "$HOME${d:+/$d}")"
    done
    HP_ACL=$(ls -led "$HOME" 2>/dev/null | awk 'NR > 1 { sub(/^ *[0-9]+: */, ""); print; exit }')
    HP_LOCKED=$(find "$HOME" -mindepth 1 -maxdepth 1 \( -flags +uchg -o -flags +schg \) 2>/dev/null | hp_names)
    HP_FOREIGN=$(find "$HOME" -mindepth 1 -maxdepth 1 ! -user "$(id -u)" 2>/dev/null | hp_names)
}

hp_rows() {
    local i own bad=""
    for (( i = 0; i < ${#HP_NAMES[@]}; i++ )); do
        read -r _ own _ <<< "${HP_SIGS[i]}"
        if [[ "$own" == "$HP_USER" ]]; then
            mon_row "${HP_NAMES[i]}" "${HP_SIGS[i]}"
        else
            mon_row "${HP_NAMES[i]}" "$(st "$C_YELLOW" "${HP_SIGS[i]:-?}")"
            bad+="${HP_NAMES[i]} "
        fi
    done
    mon_row "$(t K_hp_acl)" "${HP_ACL:-$(t K_hp_noacl)}"
    printf '\n'
    [[ -n "$bad" ]] && finding "$C_YELLOW" "$(printf "$(t K_hp_f_owner)" "${bad% }" "$HP_USER")"
    [[ -n "$HP_FOREIGN" ]] && finding "$C_YELLOW" "$(printf "$(t K_hp_f_foreign)" "${HP_FOREIGN% }")"
    [[ -n "$HP_LOCKED" ]] && finding "$C_YELLOW" "$(printf "$(t K_hp_f_locked)" "${HP_LOCKED% }")"
    [[ -z "$HP_ACL" ]] && note "$(t K_hp_f_noacl)"
    [[ -z "$bad$HP_FOREIGN$HP_LOCKED" ]] && ok "$(t K_hp_ok)"
    return 0
}

screen_homeperm() {
    while :; do
        hp_collect
        act_open "$(t K_hp_body)"
        hp_rows
        printf '\n'
        note "$(t K_hp_advice)"
        printf '\n'
        ui_item 1 "$(t K_hp_o_run)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) hp_run ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

hp_snapshot() { # hp_snapshot <file> — the home folder's permissions now, mode 600
    { ls -led "$HOME"; printf '\n'; ls -le "$HOME"; printf '\n'; ls -leO "$HOME"; } 2>&1 | file_write "$1" && return 0
    printf "$(t K_hp_e_save)\n" "$(tilde "$1")"
    return 1
}

hp_run() {
    local rc file uid i j names=() before=() n=0
    act_open ""
    finding "$C_YELLOW" "$(t K_hp_warn)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'
    note "$(printf "$(t K_hp_type)" "$HP_WORD")"
    ui_prompt
    [[ "$REPLY" == "$HP_WORD" ]] || { act_cancel "$(t K_cancelled)"; return 0; }

    hp_collect
    names=(${HP_NAMES[@]+"${HP_NAMES[@]}"}); before=(${HP_SIGS[@]+"${HP_SIGS[@]}"})
    file="$STATE_DIR/home-permissions-$(date +%Y%m%d-%H%M%S).txt"
    task_run "$(t K_hp_s_save)" hp_snapshot "$file" || { act_result 1 K_act_run ""; return 0; }
    printf '\n'
    note "$(printf "$(t K_hp_saved)" "$(tilde "$file")")"
    printf '\n'
    uid=$(id -u)
    task_run "$(t K_hp_s_run)" diskutil resetUserPermissions / "$uid"
    rc=$?
    # Apple's old note ran it without sudo; the man page wants the disk's owner.
    if (( rc != 0 )); then
        printf '\n'
        note "$(printf "$(t K_hp_retry)" "$rc")"
        if ui_confirm && auth_sudo; then
            : > "$TASK_ERR"
            task_run "$(t K_hp_s_run)" sudo -n diskutil resetUserPermissions / "$uid"
            rc=$?
        fi
    fi

    hp_collect
    section "$(t K_hp_after)" "${C_HUE[CUR_G]}"
    printf '\n'
    hp_rows
    section "$(t K_hp_changed)" "${C_HUE[CUR_G]}"
    printf '\n'
    for (( i = 0; i < ${#names[@]}; i++ )); do
        for (( j = 0; j < ${#HP_NAMES[@]}; j++ )); do
            [[ "${HP_NAMES[j]}" == "${names[i]}" ]] || continue
            if [[ "${HP_SIGS[j]}" != "${before[i]}" ]]; then
                kv "${names[i]}" "${before[i]} → ${HP_SIGS[j]}"
                n=$(( n + 1 ))
            fi
        done
    done
    (( n == 0 )) && note "$(t K_hp_same)"
    act_result "$rc" K_act_run "$(printf "$(t K_hp_done)" "$(tilde "$file")")"
}

# ---------------------------------------------------------------- verify the startup disk
# The Data volume: it holds the user's files and apps, and checking a volume
# checks its APFS container first (seen on a disk image). The system volume
# is a sealed, read-only snapshot from macOS 11 on; Apple's First Aid steps
# say to check the Data volume too.
vf_collect() {
    local info
    info=$(diskutil info "$VF_VOL" 2>/dev/null)
    VF_NAME=$(printf '%s\n' "$info" | awk -F': *' '/^ *Volume Name:/ { print $2; exit }')
    VF_DEV=$(printf '%s\n' "$info" | awk -F': *' '/^ *Device Identifier:/ { print $2; exit }')
}

screen_verify() {
    while :; do
        vf_collect
        act_open "$(t K_vf_body)"
        mon_row "$(t K_vf_vol)" "${VF_NAME:-?}${VF_DEV:+ ($VF_DEV)}"
        mon_row "$(t K_vf_path)" "$VF_VOL"
        printf '\n'
        finding "$C_YELLOW" "$(t K_vf_warn)"
        note "$(t K_vf_why)"
        printf '\n'
        ui_item 1 "$(t K_vf_o_run)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) vf_run ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

vf_run() {
    local rc line n
    act_open ""
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    task_run "$(t K_vf_s_run)" sudo -n diskutil verifyVolume "$VF_VOL"
    rc=$?

    section "$(t K_vf_res)" "${C_HUE[CUR_G]}"
    printf '\n'
    while IFS= read -r line; do
        printf '  %s%s%s\n' "$C_MUTED" "$(trunc_text "$(( W - 4 ))" "$line")" "$C_RESET"
    done < <(LC_ALL=C tr -d '\000-\010\013-\037\177' < "$TASK_LOG" \
        | grep -E 'appears to be OK|could not be|exit code is|^Error|^Underlying error|[Uu]nable|not permitted|must be' | tail -n 5)
    n=$(grep -c '^error' "$TASK_LOG")
    (( n > 0 )) && finding "$C_RED" "$(printf "$(t K_vf_errs)" "$n")"
    (( rc != 0 )) && note "$(t K_vf_repair)"
    act_result "$rc" K_act_run "$(t K_vf_ok)"
}

# ---------------------------------------------------------------- purge
pg_read() { # "<file-backed bytes> <inactive bytes>"
    vm_stat 2>/dev/null | awk '
        /page size of/       { gsub(/[^0-9]/, "", $8); ps = $8 }
        /^Pages inactive/    { gsub(/\./, "", $3); ia = $3 }
        /^File-backed pages/ { gsub(/\./, "", $3); fb = $3 }
        END { if (ps) printf "%.0f %.0f", fb * ps, ia * ps }'
}

screen_purge() {
    local fb ia
    while :; do
        read -r fb ia <<< "$(pg_read)"
        act_open "$(t K_pg_body)"
        mon_row "$(t K_pg_file)" "$(fmt_bytes "${fb:-0}")"
        mon_row "$(t K_pg_inact)" "$(fmt_bytes "${ia:-0}")"
        printf '\n'
        finding "$C_YELLOW" "$(t K_pg_warn)"
        printf '\n'
        ui_item 1 "$(t K_pg_o_run)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) pg_run ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

pg_run() {
    local rc fb ia fb2 ia2
    act_open ""
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    read -r fb ia <<< "$(pg_read)"
    task_run "$(t K_pg_s_run)" sudo -n purge
    rc=$?
    read -r fb2 ia2 <<< "$(pg_read)"
    printf '\n'
    mon_row "$(t K_pg_file)" "$(fmt_bytes "${fb:-0}") → $(fmt_bytes "${fb2:-0}")"
    mon_row "$(t K_pg_inact)" "$(fmt_bytes "${ia:-0}") → $(fmt_bytes "${ia2:-0}")"
    act_result "$rc" K_act_run "$(t K_pg_ok)"
}

# ---------------------------------------------------------------- open file limit
# `launchctl limit maxfiles S H` sets launchd's limit for what it starts
# next and, in launchd itself, kern.maxfilesperproc = S, kern.maxfiles = H
# (launchd-842.92.1 src/ipc.c adjust_rlimits). macopt only raises.
# macopt's daemon holds no numbers: at boot it reads what the kernel just
# computed for this RAM and macOS, so it cannot go stale after a migration,
# a RAM change or an upgrade. The script is a fixed string.
MF_SCRIPT='pp=$(/usr/sbin/sysctl -n kern.maxfilesperproc); mf=$(/usr/sbin/sysctl -n kern.maxfiles); case "$pp" in ""|*[!0-9]*) exit 1;; esac; case "$mf" in ""|*[!0-9]*) exit 1;; esac; s=$pp; [ "$s" -lt 65536 ] && s=65536; h=$mf; [ "$h" -lt $((s*2)) ] && h=$((s*2)); exec /bin/launchctl limit maxfiles "$s" "$h"'

mf_xml() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

mf_plist_ours() {
    cat <<EOP
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$MF_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/sh</string>
        <string>-c</string>
        <string>$(mf_xml "$MF_SCRIPT")</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
EOP
}

# mf_plist_simple <label> <program> <soft> <hard> — the shape of a removed
# foreign file, rebuilt from checked values only
mf_plist_simple() {
    cat <<EOP
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$1</string>
    <key>ProgramArguments</key>
    <array>
        <string>$2</string>
        <string>limit</string>
        <string>maxfiles</string>
        <string>$3</string>
        <string>$4</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
EOP
}

# mf_default — the kernel's values for this RAM and macOS (XNU
# bsd_scale_setup, power_boot_intel.md §7). MF_DM maxfiles, MF_DP per
# process; MF_ES/MF_EH what macopt's daemon should give after a restart.
mf_default() {
    local mem gib=1073741824 base=30720 scale
    mem=$(sysctl -n hw.memsize 2>/dev/null)
    [[ "$mem" =~ ^[0-9]+$ ]] || mem=0
    MF_RAM=$(( (mem + gib / 2) / gib ))
    (( PLAT_OS < 1200 )) && base=12288
    if (( mem < 3 * gib )); then
        scale=0
    elif (( mem < 8 * gib )); then
        scale=2
    else
        scale=$(( mem / (4 * gib) ))
        (( scale > 16 )) && scale=16
    fi
    MF_DM=$base; MF_DP=10240
    if (( scale > 2 )); then
        MF_DM=$(( base * scale )); MF_DP=$(( MF_DM / 2 ))
    fi
    MF_ES=$MF_DP; (( MF_ES < 65536 )) && MF_ES=65536
    MF_EH=$MF_DM; (( MF_EH < 2 * MF_ES )) && MF_EH=$(( 2 * MF_ES ))
    return 0
}

mf_now() { # MF_SOFT MF_HARD (launchd), MF_KM MF_KP (kernel)
    read -r MF_SOFT MF_HARD <<< "$(launchctl limit maxfiles 2>/dev/null | awk '$1 == "maxfiles" { print $2, $3 }')"
    MF_KM=$(sysctl -n kern.maxfiles 2>/dev/null)
    MF_KP=$(sysctl -n kern.maxfilesperproc 2>/dev/null)
}

mf_num() { [[ "$1" =~ ^[0-9]+$ ]] && printf '%s' "$1" || printf 0; }

# mf_target — after mf_now: MF_S/MF_H for right now. Never below the
# expected values, the kernel's current ones or launchd's current ones.
mf_target() {
    local v
    MF_S=$MF_ES
    for v in "$(mf_num "$MF_KP")" "$(mf_num "$MF_SOFT")"; do (( v > MF_S )) && MF_S=$v; done
    MF_H=$MF_EH
    (( MF_H < 2 * MF_S )) && MF_H=$(( 2 * MF_S ))
    for v in "$(mf_num "$MF_KM")" "$(mf_num "$MF_HARD")"; do (( v > MF_H )) && MF_H=$v; done
    return 0
}

mf_pb() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null; }

# mf_parse <file> — read-only. MP_OK 1 when it is exactly Label,
# ProgramArguments = [launchctl|/bin/launchctl limit maxfiles <n> <n>],
# RunAtLoad true (ServiceIPC, an ignored key, is allowed). MP_S/MP_H: the
# two numbers when they can be found at all.
mf_parse() {
    local f="$1" keys a1 a2 rl
    MP_OK=0; MP_LABEL=""; MP_PROG=""; MP_S=""; MP_H=""
    keys=$(/usr/libexec/PlistBuddy -c Print "$f" 2>/dev/null | awk '/^    [^ }]/ { print $1 }' | sort | tr '\n' ' ')
    read -r MP_S MP_H <<< "$(/usr/libexec/PlistBuddy -c Print "$f" 2>/dev/null \
        | awk '{ for (i = 1; i <= NF; i++) {
                   if (found && $i ~ /^[0-9]+$/) { printf "%s ", $i; if (++n == 2) exit }
                   else if ($i == "maxfiles") found = 1 } }')"
    MP_LABEL=$(mf_pb "$f" Label)
    MP_PROG=$(mf_pb "$f" ProgramArguments:0)
    a1=$(mf_pb "$f" ProgramArguments:1); a2=$(mf_pb "$f" ProgramArguments:2)
    rl=$(mf_pb "$f" RunAtLoad)
    case "$keys" in
        "Label ProgramArguments RunAtLoad "|"Label ProgramArguments RunAtLoad ServiceIPC ") ;;
        *) return 0 ;;
    esac
    [[ "$MP_PROG" == launchctl || "$MP_PROG" == /bin/launchctl ]] || return 0
    [[ "$a1" == limit && "$a2" == maxfiles && "$rl" == true ]] || return 0
    [[ "$(mf_pb "$f" ProgramArguments:3)" == "$MP_S" && "$(mf_pb "$f" ProgramArguments:4)" == "$MP_H" ]] || return 0
    mf_pb "$f" ProgramArguments:5 >/dev/null && return 0
    [[ "$MP_S" =~ ^[0-9]{1,7}$ && "$MP_H" =~ ^[0-9]{1,7}$ && "$MP_LABEL" =~ ^[A-Za-z0-9._-]+$ ]] || return 0
    MP_OK=1
}

# mf_is_ours <file> — macopt's daemon, exactly as macopt writes it
mf_is_ours() {
    local keys
    [[ -f "$1" ]] || return 1
    keys=$(/usr/libexec/PlistBuddy -c Print "$1" 2>/dev/null | awk '/^    [^ }]/ { print $1 }' | sort | tr '\n' ' ')
    [[ "$keys" == "Label ProgramArguments RunAtLoad " ]] || return 1
    [[ "$(mf_pb "$1" Label)" == "$MF_LABEL" && "$(mf_pb "$1" RunAtLoad)" == true ]] || return 1
    [[ "$(mf_pb "$1" ProgramArguments:0)" == /bin/sh && "$(mf_pb "$1" ProgramArguments:1)" == -c ]] || return 1
    [[ "$(mf_pb "$1" ProgramArguments:2)" == "$MF_SCRIPT" ]] || return 1
    ! mf_pb "$1" ProgramArguments:3 >/dev/null
}

# mf_scan — MF_F[] "file|kind|soft|hard" with kind lower|raise|odd (not the
# simple shape, or no numbers found); MF_REPL the one simple file that lowers
# (MF_NREPL how many there are); MF_SC[] kern.maxfiles* lines of sysctl.conf;
# MF_UNREAD the names of those it cannot read.
mf_scan() {
    local f="$MF_DAEMONS/$MF_LABEL.plist" name kind
    MF_F=(); MF_SC=(); MF_NREPL=0; MF_UNREAD=""
    MF_REPL=""; MF_RLABEL=""; MF_RPROG=""; MF_RS=""; MF_RH=""
    MF_OURS=0
    if [[ -e "$f" ]]; then MF_OURS=2; [[ -r "$f" ]] || MF_OURS=3; fi
    mf_is_ours "$f" && MF_OURS=1
    while IFS= read -r f; do
        name="${f##*/}"
        [[ "$name" == "$MF_LABEL.plist" ]] && continue
        mf_parse "$f"
        if [[ "$MP_S" =~ ^[0-9]+$ && "$MP_H" =~ ^[0-9]+$ ]]; then
            kind=raise
            (( MP_S < MF_DP || MP_H < MF_DM )) && kind=lower
        else
            kind=odd
        fi
        if (( MP_OK == 1 )) && [[ "$kind" == lower ]] && mf_valid_foreign "$name" "$MP_LABEL" "$MP_S" "$MP_H"; then
            MF_NREPL=$(( MF_NREPL + 1 ))
            MF_REPL="$name"; MF_RLABEL="$MP_LABEL"; MF_RPROG="$MP_PROG"; MF_RS="$MP_S"; MF_RH="$MP_H"
        elif (( MP_OK == 0 )) && [[ "$kind" != odd ]]; then
            kind="$kind odd"
        elif [[ "$kind" == lower ]]; then
            kind="lower keep"   # simple, but not values undo could write back
        fi
        MF_F[${#MF_F[@]}]="$name|$kind|${MP_S:-?}|${MP_H:-?}"
    done < <(grep -l -s maxfiles "$MF_DAEMONS"/*.plist 2>/dev/null)
    if [[ -r "$MF_SYSCTL" ]]; then
        while IFS= read -r f; do
            MF_SC[${#MF_SC[@]}]="$f"
        done < <(grep -E '^[[:space:]]*kern\.maxfiles(perproc)?[[:space:]]*=' "$MF_SYSCTL" 2>/dev/null \
            | tr -d ' \t' | LC_ALL=C tr -d '\000-\011\013-\037\177' | head -n 4)
    fi
    for f in "$MF_DAEMONS" "$MF_DAEMONS"/*.plist "$MF_SYSCTL"; do
        [[ -e "$f" && ! -r "$f" ]] && MF_UNREAD+="${MF_UNREAD:+, }${f##*/}"
    done
    return 0
}

mf_rows() { # mf_rows <launchd soft> <hard> <kern.maxfiles> <kern.maxfilesperproc>
    mon_row "$(t K_mf_launchd)" "$1 / $2  ${C_MUTED}$(t K_mf_sh)${C_RESET}"
    mon_row "$(t K_mf_k_tot)" "$3  ${C_MUTED}kern.maxfiles${C_RESET}"
    mon_row "$(t K_mf_k_app)" "$4  ${C_MUTED}kern.maxfilesperproc${C_RESET}"
}

# mf_valid_foreign <basename> <label> <soft> <hard> — values macopt may write
# into a root daemon: a plain .plist name (not macopt's), a plain label, and
# 256 ≤ soft ≤ hard < 10 000 000
mf_valid_foreign() {
    [[ "$1" =~ ^[A-Za-z0-9_-][A-Za-z0-9._-]*\.plist$ && "$1" != "$MF_LABEL.plist" \
        && "$2" =~ ^[A-Za-z0-9._-]+$ && "$3" =~ ^[1-9][0-9]{0,6}$ && "$4" =~ ^[1-9][0-9]{0,6}$ ]] || return 1
    (( $3 >= 256 && $4 >= $3 ))
}

mf_saved() { saved_get mf.rt.soft >/dev/null || saved_get mf.f.name >/dev/null; }

# mf_boot — this boot: its session UUID (not moved by clock changes), else
# kern.boottime in seconds; empty when neither can be read
mf_boot() {
    local u
    u=$(sysctl -n kern.bootsessionuuid 2>/dev/null)
    [[ "$u" =~ ^[A-Fa-f0-9-]{36}$ ]] && { printf '%s' "$u"; return 0; }
    sysctl -n kern.boottime 2>/dev/null | sed -n 's/^{ *sec = \([0-9][0-9]*\),.*/\1/p'
}

# mf_rt_expire — limits kept "until a restart" (mf.rt.boot) are void once
# the Mac restarted. When the boot cannot be read, they stay; a UUID mark
# read back as seconds counts as a restart (early is harmless: the files are
# back; keeping could last for ever).
mf_rt_expire() {
    local b now
    b=$(saved_get mf.rt.boot) || return 0
    now=$(mf_boot)
    [[ -z "$now" || "$b" == "$now" ]] && return 0
    mf_forget rt.soft rt.hard rt.boot
}

screen_maxfiles() {
    local e name kind s h col why="" ok_new=0 ok_undo=0
    while :; do
        mf_rt_expire
        mf_default; mf_now; mf_scan; mf_target
        act_open "$(t K_mf_body)"
        mf_rows "${MF_SOFT:-?}" "${MF_HARD:-?}" "${MF_KM:-?}" "${MF_KP:-?}"
        section "$(printf "$(t K_mf_def)" "$MF_RAM")" "${C_HUE[CUR_G]}"
        printf '\n'
        mf_rows 256 unlimited "$MF_DM" "$MF_DP"
        note "$(t K_mf_def_note)"

        section "$(t K_mf_by)" "${C_HUE[CUR_G]}"
        printf '\n'
        if (( MF_OURS == 1 )); then
            if [[ "$MF_SOFT" == "$MF_ES" && "$MF_HARD" == "$MF_EH" && "$MF_KP" == "$MF_ES" && "$MF_KM" == "$MF_EH" ]]; then
                finding "$C_GREEN" "$(printf "$(t K_mf_ours_ok)" "$MF_ES" "$MF_EH")"
            else
                finding "$C_YELLOW" "$(printf "$(t K_mf_ours_diff)" "$MF_ES" "$MF_EH")"
            fi
        elif (( MF_OURS == 2 )); then
            finding "$C_YELLOW" "$(printf "$(t K_mf_ours_odd)" "$MF_LABEL.plist" "$(tilde "$STATE_DIR")")"
        fi
        for e in ${MF_F[@]+"${MF_F[@]}"}; do
            IFS='|' read -r name kind s h <<< "$e"
            col="$C_YELLOW"
            case "$kind" in
                lower)     why="$(t K_mf_lower)" ;;
                raise)     why="$(t K_mf_raise)"; col="$C_GREEN" ;;
                "lower odd") why="$(t K_mf_lower) $G_SEP $(t K_mf_odd)" ;;
                "lower keep") why="$(t K_mf_lower) $G_SEP $(t K_mf_keep)" ;;
                *)         why="$(t K_mf_odd)"; col="$C_MUTED" ;;
            esac
            finding "$col" "$name $G_SEP $s / $h $G_SEP $why"
        done
        for e in ${MF_SC[@]+"${MF_SC[@]}"}; do
            finding "$C_MUTED" "$MF_SYSCTL: $e $G_SEP $(t K_mf_sc)"
        done
        [[ -z "$MF_UNREAD" ]] || finding "$C_MUTED" "$(cc_disp "$MF_UNREAD") $G_SEP $(t K_mf_unread)"
        if saved_get mf.rt.boot > /dev/null; then
            # Undone, and still in use until a restart.
            note "$(printf "$(t K_mf_later)" "${MF_SOFT:-?}" "${MF_HARD:-?}")"
        elif (( MF_OURS == 0 )) && mf_saved; then
            note "$(t K_mf_ours_gone)"   # a raise that failed halfway, or deleted by hand
        elif (( MF_OURS == 0 && ${#MF_F[@]} == 0 && ${#MF_SC[@]} == 0 )); then
            # macOS's own only when every file was read and they are its defaults.
            if [[ -z "$MF_UNREAD" && "$MF_SOFT $MF_HARD $MF_KM $MF_KP" == "256 unlimited $MF_DM $MF_DP" ]]; then
                note "$(t K_mf_none)"
            else
                note "$(t K_mf_unknown)"
            fi
        fi

        printf '\n'
        ok_new=0; ok_undo=0; why=""
        if (( MF_NREPL > 1 )); then
            why="$(t K_mf_many)"
        elif [[ -n "$MF_REPL" ]] && saved_get mf.f.name >/dev/null; then
            why="$(t K_mf_undo_first)"
        elif (( MF_OURS == 2 )); then
            why="$(t K_mf_odd)"
        elif (( MF_OURS == 3 )); then
            why="$(t K_mf_unread)"
        elif (( MF_OURS == 1 )) && [[ -z "$MF_REPL" && "$MF_SOFT" == "$MF_S" && "$MF_HARD" == "$MF_H" && "$MF_KP" == "$MF_S" && "$MF_KM" == "$MF_H" ]]; then
            why="$(t K_ds_already)"
        fi
        if [[ -z "$why" ]]; then
            ok_new=1
            if [[ -n "$MF_REPL" ]]; then
                ui_item 1 "$(printf "$(t K_mf_o_set)" "$MF_S" "$MF_H")" "$(printf "$(t K_mf_o_repl)" "$MF_REPL")"
            else
                ui_item 1 "$(printf "$(t K_mf_o_set)" "$MF_S" "$MF_H")"
            fi
        else
            ui_item_off 1 "$(printf "$(t K_mf_o_set)" "$MF_S" "$MF_H")" "$why"
        fi
        if mf_saved || (( MF_OURS != 0 )); then
            ok_undo=1; ui_item 2 "$(t K_ds_opt_undo)"
        else
            ui_item_off 2 "$(t K_ds_opt_undo)" "$(t K_ds_no_undo)"
        fi
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        note "$(t K_mf_n_apps)"
        note "$(t K_mf_n_race)"
        (( PLAT_OS >= 1300 )) && note "$(t K_mf_n_btm)"
        (( PLAT_OS >= 2600 )) && note "$(t K_mf_n_btm26)"
        ui_prompt

        case "$REPLY" in
            1) (( ok_new == 1 )) && mf_apply ;;
            2) (( ok_undo == 1 )) && mf_undo ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# mf_save — the runtime limits before macopt's first change, and the foreign
# file it is about to remove (name, label, program, numbers)
mf_save() {
    local s="$MF_SOFT" h="$MF_HARD"
    if ! saved_get mf.rt.soft >/dev/null; then
        [[ "$s" =~ ^([0-9]{1,10}|unlimited)$ && "$h" =~ ^([0-9]{1,10}|unlimited)$ ]] \
            || { printf '%s\n' "$(t K_mf_e_read)"; return 1; }
        saved_set mf.rt.hard "$h" && saved_set mf.rt.soft "$s" || return 1
    fi
    [[ -n "$MF_REPL" ]] || return 0
    saved_set mf.f.label "$MF_RLABEL" && saved_set mf.f.soft "$MF_RS" && saved_set mf.f.hard "$MF_RH" \
        && saved_set mf.f.prog "$([[ "$MF_RPROG" == /bin/launchctl ]] && printf bin || printf path)" \
        && saved_set mf.f.name "$MF_REPL"
}

mf_rm() { sudo -n /bin/rm -f "$MF_DAEMONS/$1" && [[ ! -e "$MF_DAEMONS/$1" ]]; }

# mf_copy <dest> — the file at macopt's path, kept before it is removed
# Read as root: a file that is not macopt's may be root's alone (mode 600).
mf_copy() {
    local tmp rc=1
    tmp=$(mktemp "${TMPDIR:-/tmp}/macopt.XXXXXX") || return 1
    if sudo -n /bin/cat "$MF_DAEMONS/$MF_LABEL.plist" > "$tmp" \
        && file_write "$1" < "$tmp" && cmp -s "$tmp" "$1"; then
        rc=0
    fi
    rm -f "$tmp"
    return "$rc"
}

# mf_install <content> <basename> — a root daemon from the text macopt
# generated, linted first, then put in place by root_put.
mf_install() {
    local dir rc=1
    chg_root_dir "$MF_DAEMONS" || { printf "$(t K_cl_e_dir)\n" "$MF_DAEMONS"; return 1; }
    dir=$(mktemp -d "${TMPDIR:-/tmp}/macopt.XXXXXX") || return 1
    printf '%s\n' "$1" > "$dir/new.plist" && plutil -lint -s "$dir/new.plist" && rc=0
    rm -rf "$dir"
    (( rc == 0 )) || return 1
    root_put "$MF_DAEMONS/$2" "$1"
}

mf_unwrite() { sudo -n /bin/rm -f "$1"; }

mf_install_ours() {
    mf_install "$(mf_plist_ours)" "$MF_LABEL.plist" || return 1
    mf_is_ours "$MF_DAEMONS/$MF_LABEL.plist" \
        || { mf_unwrite "$MF_DAEMONS/$MF_LABEL.plist"; printf '%s\n' "$(t K_root_e_back)"; return 1; }
}

mf_check() { # mf_check <soft> <hard> — launchd and the kernel hold them
    mf_now
    [[ "$MF_SOFT" == "$1" && "$MF_HARD" == "$2" && "$MF_KP" == "$1" && "$MF_KM" == "$2" ]] && return 0
    printf 'launchctl %s %s, kern.maxfiles %s, kern.maxfilesperproc %s\n' "$MF_SOFT" "$MF_HARD" "$MF_KM" "$MF_KP"
    return 1
}

mf_apply() {
    local rc=0 changed=0 boot="" new="" s="$MF_S" h="$MF_H" shown
    act_open ""
    # Higher than macOS gives this Mac (set by hand?): the daemon does not keep it.
    if (( s > MF_ES || h > MF_EH )); then
        note "$(printf "$(t K_mf_what_boot)" "$s" "$h" "$MF_ES" "$MF_EH")"
    else
        note "$(printf "$(t K_mf_what)" "$s" "$h")"
    fi
    [[ -n "$MF_REPL" ]] && note "$(printf "$(t K_mf_what_repl)" "$MF_REPL")"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    # The questions can take minutes: only the file that was shown goes, with
    # the values undo will write back.
    shown="$MF_REPL|$MF_RLABEL|$MF_RPROG|$MF_RS|$MF_RH"
    mf_scan
    if [[ "$MF_REPL|$MF_RLABEL|$MF_RPROG|$MF_RS|$MF_RH" != "$shown" ]]; then
        act_cancel "$(printf "$(t K_jk_tx_changed)" "${MF_REPL:-${shown%%|*}}")"
        return 0
    fi

    # The undo records this run adds, dropped again when nothing changed.
    saved_get mf.rt.soft > /dev/null || new="rt.soft rt.hard"
    [[ -z "$MF_REPL" ]] || new+=" f.name f.label f.soft f.hard f.prog"
    task_run "$(t K_ds_s_save)" mf_save
    rc=$?
    # An undo kept the limits for this boot only (mf.rt.boot): with the files
    # changed again, they are needed after a restart too. Forgotten before
    # the files change: left behind, a restart would drop the limits to undo.
    if (( rc == 0 )) && saved_get mf.rt.boot > /dev/null; then
        boot="$SAVED_VAL"
        task_run "$(t K_ds_s_save)" saved_del mf.rt.boot
        rc=$?
    fi
    if (( rc == 0 )) && [[ -n "$MF_REPL" ]]; then
        task_run "$(printf "$(t K_mf_s_rm)" "$MF_REPL")" mf_rm "$MF_REPL"
        rc=$?
        [[ -e "$MF_DAEMONS/$MF_REPL" ]] || changed=1   # gone, even if the step failed
    fi
    if (( rc == 0 )); then
        task_run "$(t K_mf_s_install)" mf_install_ours
        rc=$?
        (( rc == 0 )) && changed=1
    fi
    if (( rc == 0 )); then
        task_run "$(printf "$(t K_mf_s_now)" "$s" "$h")" sudo -n /bin/launchctl limit maxfiles "$s" "$h"
        rc=$?
    fi
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" mf_check "$s" "$h"
        rc=$?
    fi
    # The card has no room for launchctl's words: macOS refused, and why.
    (( rc != 0 )) && grep -q "System Integrity Protection" "$TASK_LOG" 2>/dev/null && note "$(t K_mf_e_sip)"
    # A failed step does not take back the ones before it: say so. With
    # nothing changed, the undo still ends at a restart, and the records this
    # run added go.
    (( rc != 0 && changed == 1 )) && note "$(t K_mf_e_left)"
    if (( rc != 0 && changed == 0 )); then
        [[ -z "$boot" ]] || saved_set mf.rt.boot "$boot" || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
        # shellcheck disable=SC2086
        mf_forget $new
    fi
    act_result "$rc" K_act_apply "$(t K_mf_ok)"
}

# mf_restore_foreign — the removed file again, from checked saved values,
# unless something now sits at that path
mf_restore_foreign() {
    local name label s h prog dest
    name=$(saved_get mf.f.name) && label=$(saved_get mf.f.label) && s=$(saved_get mf.f.soft) \
        && h=$(saved_get mf.f.hard) && prog=$(saved_get mf.f.prog) || { printf '%s\n' "$(t K_saved_bad)"; return 1; }
    mf_valid_foreign "$name" "$label" "$s" "$h" || { printf '%s\n' "$(t K_saved_bad)"; return 1; }
    case "$prog" in
        bin)  prog=/bin/launchctl ;;
        path) prog=launchctl ;;
        *)    printf '%s\n' "$(t K_saved_bad)"; return 1 ;;
    esac
    dest="$MF_DAEMONS/$name"
    [[ -e "$dest" ]] && return 0
    mf_install "$(mf_plist_simple "$label" "$prog" "$s" "$h")" "$name" || return 1
    mf_parse "$dest"
    (( MP_OK == 1 )) && [[ "$MP_LABEL" == "$label" && "$MP_PROG" == "$prog" && "$MP_S" == "$s" && "$MP_H" == "$h" ]] \
        || { mf_unwrite "$dest"; printf '%s\n' "$(t K_root_e_back)"; return 1; }
}

mf_forget() { # mf_forget <key>...
    local k
    for k in "$@"; do
        saved_del "mf.$k" || return 1
    done
}

# mf_undo — the files first, each read back; that is the undo. Then the
# runtime limits as they were. macOS can refuse to lower them while SIP is on
# (error 150, bun #37337 on macOS 26): the files are back, so a restart gives
# the old limits, and the runtime values stay saved, marked with this boot
# (mf.rt.boot), until a restart (mf_rt_expire) or a later undo that finds
# them in use. Saving them again on a new change would record macopt's own
# raised values as "before".
mf_undo() {
    local rc=0 name s h b text
    act_open ""
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    if [[ -e "$MF_DAEMONS/$MF_LABEL.plist" ]]; then
        # Not what macopt writes (edited by hand?): a copy first.
        if ! mf_is_ours "$MF_DAEMONS/$MF_LABEL.plist"; then
            task_run "$(printf "$(t K_mf_s_copy)" "$(tilde "$STATE_DIR")")" \
                mf_copy "$STATE_DIR/maxfiles-$(date +%Y%m%d-%H%M%S).plist"
            rc=$?
        fi
        if (( rc == 0 )); then
            task_run "$(printf "$(t K_mf_s_rm)" "$MF_LABEL.plist")" mf_rm "$MF_LABEL.plist"
            rc=$?
        fi
    fi
    if (( rc == 0 )) && saved_get mf.f.name > /dev/null; then
        name="$SAVED_VAL"
        task_run "$(printf "$(t K_mf_s_back)" "$name")" mf_restore_foreign
        rc=$?
    fi
    (( rc == 0 )) || { act_result "$rc" K_act_undo ""; return 0; }
    mf_forget f.name f.label f.soft f.hard f.prog || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"

    text="$(t K_mf_undone)"
    mf_rt_expire || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
    saved_get mf.rt.soft > /dev/null; s="$SAVED_VAL"
    saved_get mf.rt.hard > /dev/null; h="$SAVED_VAL"
    mf_now
    if [[ -z "$s" || -z "$h" || ( "$MF_SOFT" == "$s" && "$MF_HARD" == "$h" ) ]]; then
        mf_forget rt.soft rt.hard rt.boot || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
    elif [[ "$s" =~ ^[0-9]{1,10}$ && "$h" =~ ^[0-9]{1,10}$ ]]; then
        task_run "$(printf "$(t K_mf_s_now)" "$s" "$h")" sudo -n /bin/launchctl limit maxfiles "$s" "$h"
        rc=$?
        if (( rc == 0 )); then
            task_run "$(t K_ds_s_verify)" mf_check "$s" "$h"
            rc=$?
            (( rc == 0 )) && { mf_forget rt.soft rt.hard rt.boot || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"; }
        elif grep -q "System Integrity Protection" "$TASK_LOG" 2>/dev/null; then
            rc=0
            : > "$TASK_ERR"
            # task_run's status line is one row: the skipped step goes over it.
            (( UI_COLOR == 1 )) && printf '\033[1A\r\033[K'
            mf_skip "$s" "$h" "$(t K_mf_refused)"
            text="$(printf "$(t K_mf_later)" "$MF_SOFT" "$MF_HARD")"
        else
            printf '%s\n' "$(t K_mf_e_restart)" >> "$TASK_ERR"
        fi
    else
        # launchctl takes no "unlimited" for maxfiles: only a restart brings it back.
        mf_skip "$s" "$h" "$(t K_mf_restart_only)"
        text="$(printf "$(t K_mf_later)" "$MF_SOFT" "$MF_HARD")"
    fi
    # Still kept: the files are back, so they hold until a restart only.
    if saved_get mf.rt.soft > /dev/null && ! saved_get mf.rt.boot > /dev/null; then
        b=$(mf_boot)
        [[ -z "$b" ]] || saved_set mf.rt.boot "$b" || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
    fi
    act_result "$rc" K_act_undo "$text"
}

mf_skip() { # mf_skip <soft> <hard> <why> — a step that was not done, and why
    local i
    wrap_text "$(( W - 4 ))" "$(printf "$(t K_mf_s_now)" "$1" "$2") ($3)"
    printf '  %s–%s %s\n' "$C_YELLOW" "$C_RESET" "${WRAPPED[0]}"
    for (( i = 1; i < ${#WRAPPED[@]}; i++ )); do
        printf '    %s\n' "${WRAPPED[i]}"
    done
}

# ---------------------------------------------------------------- TRIM (Intel)
# From the XML: its keys are not translated (the text output is, LOCAL 13.2
# SPSerialATAReporter Localizable.loctable). TR_DRIVES[] "model|medium|trim".
tr_read() {
    local line
    TR_DRIVES=()
    while IFS= read -r line; do
        TR_DRIVES[${#TR_DRIVES[@]}]="$line"
    done < <(system_profiler -xml SPSerialATADataType 2>/dev/null | awk '
        /<key>/ { k = $0; gsub(/.*<key>|<\/key>.*/, "", k); next }
        k != "" && /<string>/ {
            v = $0; gsub(/.*<string>|<\/string>.*/, "", v); gsub(/&amp;/, "\\&", v); gsub(/[|]/, "/", v)
            if (k == "_name") { name = v; model = ""; medium = "" }
            else if (k == "device_model") model = v
            else if (k == "spsata_medium_type") medium = v
            else if (k == "spsata_trim_support") print (model != "" ? model : name) "|" medium "|" v
        }
        { k = "" }' | LC_ALL=C tr -d '\000-\011\013-\037\177')
}

screen_trim() {
    local d model medium trim need kind
    while :; do
        tr_read
        act_open "$(t K_tr_body)"
        need=0
        (( ${#TR_DRIVES[@]} == 0 )) && note "$(t K_tr_none)"
        for d in ${TR_DRIVES[@]+"${TR_DRIVES[@]}"}; do
            IFS='|' read -r model medium trim <<< "$d"
            kind="$medium"
            case "$medium" in
                "Solid State") kind=SSD ;;
                Rotational)    kind=HDD ;;
            esac
            model=$(trunc_text "$(( MON_COL - 3 ))" "$model")
            if [[ "$medium" != "Solid State" ]]; then
                mon_row "$model" "$kind"
            elif [[ "$trim" == Yes ]]; then
                mon_row "$model" "$kind $G_SEP TRIM $(t K_st_on)"
            else
                mon_row "$model" "$(st "$C_YELLOW" "$kind $G_SEP TRIM $(t K_st_off)")"
                need=1
            fi
        done
        printf '\n'
        if (( need == 1 )); then
            finding "$C_YELLOW" "$(t K_tr_off)"
            printf '\n'
            ui_item 1 "$(t K_tr_o_on)"
        else
            ok "$(t K_tr_fine)"
            printf '\n'
            ui_item_off 1 "$(t K_tr_o_on)" "$(t K_tr_no_need)"
        fi
        ui_item 0 "$(t K_menu_back)"
        printf '\n'
        note "$(t K_tr_note)"
        ui_prompt

        case "$REPLY" in
            1) (( need == 1 )) && tr_run ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

# tr_run — trimforce asks its own two questions and restarts the Mac, so it
# gets the terminal; Ctrl-C stops trimforce, not macopt.
tr_run() {
    local rc old_int tty
    act_open ""
    finding "$C_YELLOW" "$(t K_tr_warn)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    printf '\n'
    finding "$C_YELLOW" "$(t K_tr_warn2)"
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    printf '\n'
    note "$(t K_tr_hand)"
    printf '\n'
    ui_restore_tty
    tty=$(stty -g 2>/dev/null)
    TR_INT=0
    old_int=$(trap -p INT)
    trap 'TR_INT=1' INT
    sudo -n trimforce enable
    rc=$?
    if [[ -n "$old_int" ]]; then eval "$old_int"; else trap - INT; fi
    [[ -n "$tty" ]] && stty "$tty" 2>/dev/null
    (( TR_INT == 1 && rc == 0 )) && rc=130
    # A no to either question also exits 0. Only a yes to both sets this
    # NVRAM variable, so without it nothing was changed.
    if (( rc == 0 )) && [[ "$(nvram EnableTRIM 2>&1)" == *"not found"* ]]; then
        act_cancel "$(t K_cancelled)"
        return 0
    fi
    act_result "$rc" K_act_run "$(t K_tr_ok)"
}

# ---------------------------------------------------------------- periodic (macOS 14 and earlier)
# launchd runs them as maintenance activities, on power only (LOCAL 13.2:
# com.apple.periodic-*.plist, AllowBattery 0); each writes its .out file.
PD_KINDS="daily weekly monthly"

pd_mtime() { stat -f %m "$PD_LOGS/$1.out" 2>/dev/null; }

pd_rows() {
    local p m
    for p in $PD_KINDS; do
        m=$(pd_mtime "$p")
        if [[ "$m" =~ ^[0-9]+$ ]]; then
            mon_row "$(t "K_pd_$p")" "$(date -r "$m" '+%d/%m/%Y %H:%M')"
        else
            mon_row "$(t "K_pd_$p")" "$(t K_pd_never)"
        fi
    done
}

pd_newer() { # pd_newer <mtime>... — each log was written after the time given for it
    local p m
    for p in $PD_KINDS; do
        m=$(pd_mtime "$p")
        if ! [[ "$m" =~ ^[0-9]+$ ]] || (( m <= ${1:-0} )); then
            printf "$(t K_pd_e_old)\n" "$PD_LOGS/$p.out"
            return 1
        fi
        shift
    done
}

screen_periodic() {
    while :; do
        act_open "$(t K_pd_body)"
        pd_rows
        printf '\n'
        note "$(t K_pd_note)"
        printf '\n'
        ui_item 1 "$(t K_pd_o_run)"
        ui_item 0 "$(t K_menu_back)"
        ui_prompt

        case "$REPLY" in
            1) pd_run ;;
            0|b|B|"") return 0 ;;
            q|Q|__quit__) ui_quit ;;
        esac
    done
}

pd_run() {
    local rc p m before=()
    act_open ""
    ui_confirm || { act_cancel "$(t K_cancelled)"; return 0; }
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }
    for p in $PD_KINDS; do
        m=$(pd_mtime "$p")
        [[ "$m" =~ ^[0-9]+$ ]] || m=0
        before[${#before[@]}]="$m"
    done
    task_run "$(t K_pd_s_run)" sudo -n periodic daily weekly monthly
    rc=$?
    if (( rc == 0 )); then
        task_run "$(t K_ds_s_verify)" pd_newer "${before[@]}"
        rc=$?
    fi
    printf '\n'
    pd_rows
    act_result "$rc" K_act_run "$(t K_pd_ok)"
}
