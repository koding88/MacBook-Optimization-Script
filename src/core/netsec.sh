# shellcheck shell=bash
# netsec.sh — firewall, Touch ID for sudo, DHCP renewal, TCP parameters:
# readers (no sudo) and the writers the Network and Security screens run
# after auth_sudo. Sources: docs/research/feature-review.md
# (Mạng và bảo mật) and docs/research/verification/security_mdm_auth.md §4.

# ---------------------------------------------------------------- firewall
# socketfilterfw is the only way from macOS 15 (Apple 121011); its --get*
# options need no sudo. Wording differs between versions (13: "Block all
# DISABLED!", 26: "Firewall has block all state set to disabled."), so only
# the words that carry the state are matched.
FW_BIN=/usr/libexec/ApplicationFirewall/socketfilterfw
FW_KEYS="global stealth block signed signedapp"

# fw_read — FW_global FW_stealth FW_block FW_signed FW_signedapp: on | off | ""
fw_read() {
    local out line v
    FW_global=""; FW_stealth=""; FW_block=""; FW_signed=""; FW_signedapp=""
    [[ -x "$FW_BIN" ]] || return 1
    out=$("$FW_BIN" --getglobalstate 2>/dev/null)
    if [[ "$out" =~ State\ =\ ([0-2]) ]]; then
        (( BASH_REMATCH[1] > 0 )) && FW_global=on || FW_global=off
    fi
    out=$("$FW_BIN" --getstealthmode 2>/dev/null | tr '[:upper:]' '[:lower:]')
    case "$out" in
        *disabled*|*" off"*) FW_stealth=off ;;
        *enabled*|*" on"*)   FW_stealth=on ;;
    esac
    out=$("$FW_BIN" --getblockall 2>/dev/null | tr '[:upper:]' '[:lower:]')
    case "$out" in
        *disabled*)                    FW_block=off ;;
        *non-essential*|*enabled*)     FW_block=on ;;
    esac
    while IFS= read -r line; do
        v=""
        case "$line" in *disabled*) v=off ;; *enabled*) v=on ;; esac
        case "$line" in
            *built-in*)   FW_signed="$v" ;;
            *downloaded*) FW_signedapp="$v" ;;
        esac
    done < <("$FW_BIN" --getallowsigned 2>/dev/null | tr '[:upper:]' '[:lower:]')
    return 0
}

# fw_apps_read — FW_APPS[] "<path>|allow" or "<path>|block"
fw_apps_read() {
    local line path=""
    FW_APPS=()
    [[ -x "$FW_BIN" ]] || return 0
    while IFS= read -r line; do
        if [[ "$line" =~ ^[0-9]+\ :\ +(.*[^[:space:]]) ]]; then
            path="${BASH_REMATCH[1]}"
        elif [[ -n "$path" ]]; then
            case "$line" in
                *"Block incoming"*) FW_APPS[${#FW_APPS[@]}]="$path|block"; path="" ;;
                *"Allow incoming"*) FW_APPS[${#FW_APPS[@]}]="$path|allow"; path="" ;;
            esac
        fi
    done < <("$FW_BIN" --listapps 2>/dev/null)
}

fw_val() { local n="FW_$1"; printf '%s' "${!n:-}"; }

# fw_ok <key> <value> — what macopt may write, also from a saved file
fw_ok() {
    case "$1" in global|stealth|block|signed|signedapp) ;; *) return 1 ;; esac
    [[ "$2" == on || "$2" == off ]]
}

fw_opt() {
    case "$1" in
        global)    printf -- --setglobalstate ;;
        stealth)   printf -- --setstealthmode ;;
        block)     printf -- --setblockall ;;
        signed)    printf -- --setallowsigned ;;
        signedapp) printf -- --setallowsignedapp ;;
    esac
}

# fw_set <key> <on|off> — write one switch and read it back. 3 when macOS
# refuses because the Mac is managed (MDM).
fw_set() {
    local out rc
    fw_ok "$1" "$2" || return 1
    out=$(sudo -n "$FW_BIN" "$(fw_opt "$1")" "$2" 2>&1)
    rc=$?
    [[ -n "$out" ]] && printf '%s\n' "$out"
    case "$out" in *"managed Mac"*) return 3 ;; esac
    (( rc == 0 )) || return "$rc"
    fw_read
    [[ "$(fw_val "$1")" == "$2" ]] && return 0
    printf '%s\n' "$(t K_e_old_value)"
    return 1
}

# fw_preset <name> — the pairs a preset sets, in writing order: the firewall
# on first, block all off early and on last (System Settings greys the
# other options while it is on); "apple" leaves the on/off state as it is.
fw_preset() {
    case "$1" in
        basic)    printf 'global on block off stealth off signed on signedapp on' ;;
        public)   printf 'global on block off stealth on signed on signedapp on' ;;
        lockdown) printf 'global on stealth on signed on signedapp on block on' ;;
        apple)    printf 'block off stealth off signed on signedapp on' ;;
    esac
}

# fw_are <key> <value>... — 0 when every switch already has its value
fw_are() {
    while (( $# >= 2 )); do
        [[ "$(fw_val "$1")" == "$2" ]] || return 1
        shift 2
    done
    return 0
}

# fw_save <key> <value>... — keep each switch's value the first time macopt
# changes it; only the switches this run changes, so Undo never writes back
# one the user changed later outside macopt. Up to 14 block all is State 2 of
# the main switch: the two are kept as a pair.
fw_save() {
    local k v keys=""
    while (( $# >= 2 )); do
        if [[ "$(fw_val "$1")" != "$2" ]]; then
            case "$1" in
                global|block) keys+=" global block" ;;
                *)            keys+=" $1" ;;
            esac
        fi
        shift 2
    done
    for k in $keys; do
        saved_get "fw.$k" > /dev/null && continue
        v=$(fw_val "$k")
        fw_ok "$k" "$v" || continue
        saved_set "fw.$k" "$v" || return 1
    done
    return 0
}

fw_saved() {
    local k
    for k in $FW_KEYS; do saved_get "fw.$k" > /dev/null && return 0; done
    return 1
}

# fw_forget <switches kept before> — after a change that failed: what this
# very change kept goes again where the switch still reads as kept, so Undo
# and Put everything back offer no change that never happened. The main
# switch and block all stay as the pair fw_save keeps.
fw_forget() {
    local k v keep=""
    fw_read
    for k in $FW_KEYS; do
        [[ " $1 " == *" $k "* ]] && continue
        saved_get "fw.$k" > /dev/null || continue
        v="$SAVED_VAL"
        [[ "$(fw_val "$k")" == "$v" ]] && continue
        case "$k" in
            global|block) keep+=" global block" ;;
            *)            keep+=" $k" ;;
        esac
    done
    for k in $FW_KEYS; do
        [[ " $1 $keep " == *" $k "* ]] && continue
        saved_get "fw.$k" > /dev/null && saved_del "fw.$k"
    done
    return 0
}

# fw_restore — write back the kept values, check them, forget them. Same
# order as fw_preset: the firewall on first and off last, block all off
# early and on last.
fw_restore() {
    local k v order="stealth signed signedapp" g b
    g=$(saved_get fw.global) || g=""
    b=$(saved_get fw.block) || b=""
    [[ "$b" == off ]] && order="block $order"
    [[ "$b" == on ]] && order="$order block"
    [[ "$g" == on ]] && order="global $order"
    [[ "$g" == off ]] && order="$order global"
    fw_read
    for k in $order; do
        v=$(saved_get "fw.$k") || continue
        fw_ok "$k" "$v" || { printf '%s\n' "$(t K_saved_bad)"; return 1; }
        [[ "$(fw_val "$k")" == "$v" ]] && continue
        fw_set "$k" "$v" || return $?
    done
    for k in $FW_KEYS; do saved_del "fw.$k" || return 1; done
    return 0
}

# ---------------------------------------------------------------- Touch ID for sudo
# 14+: /etc/pam.d/sudo includes sudo_local, which survives updates (Apple
# 109030). Up to 13 the line goes into /etc/pam.d/sudo itself, which every
# macOS update replaces. Undo never restores a copy kept by macopt: its
# files belong to the user, and a PAM file built from them could be made to
# let anyone in. It only turns the pam_tid lines off again.
TID_DIR=/etc/pam.d
TID_MOD=/usr/lib/pam/pam_tid.so.2
TID_LINE='auth       sufficient     pam_tid.so'
# Only "sufficient" rules are macopt's to turn on or off; any other active
# pam_tid rule (an admin's "required", or one in the other file) is left alone.
TID_RE_ON='^[[:space:]]*auth[[:space:]]+sufficient[[:space:]]+([^[:space:]]*/)?pam_tid\.so'
TID_RE_ANY='^[[:space:]]*auth[[:space:]]+[^[:space:]]+[[:space:]]+([^[:space:]]*/)?pam_tid\.so'
TID_RE_TPL='^#[[:space:]]*auth[[:space:]]+sufficient[[:space:]]+pam_tid\.so[[:space:]]*$'
# pam_reattach lets Touch ID work inside tmux and screen, when it runs before
# pam_tid.
TID_RE_MUX='^[[:space:]]*auth[[:space:]]+[^[:space:]]+[[:space:]]+([^[:space:]]*/)?pam_reattach\.so([[:space:]]|$)'

# tid_read — TID_MODERN (1: sudo_local), TID_FILE, TID_ON, TID_ODD (1: a
# pam_tid rule macopt does not manage), TID_FINGERS (enrolled for this user,
# "" unknown), TID_MUX (1: inside tmux or screen; 2: pam_reattach is in use
# but comes too late, as macopt 2.1.1 and older left it)
tid_read() {
    local out on mux
    TID_MODERN=0; TID_FILE="$TID_DIR/sudo"
    if grep -Eq '^[[:space:]]*auth[[:space:]]+include[[:space:]]+sudo_local([[:space:]]|$)' "$TID_DIR/sudo" 2>/dev/null; then
        TID_MODERN=1; TID_FILE="$TID_DIR/sudo_local"
    fi
    TID_ON=0
    grep -Eq "$TID_RE_ON" "$TID_FILE" 2>/dev/null && TID_ON=1
    TID_ODD=0
    grep -E "$TID_RE_ANY" "$TID_FILE" 2>/dev/null | grep -Evq "$TID_RE_ON" && TID_ODD=1
    (( TID_MODERN == 1 )) && grep -Eq "$TID_RE_ANY" "$TID_DIR/sudo" 2>/dev/null && TID_ODD=1
    TID_FINGERS=""
    if command -v bioutil >/dev/null 2>&1; then
        out=$(bioutil -c 2>/dev/null)
        [[ "$out" =~ :[[:space:]]*([0-9]+)\ fingerprint ]] && TID_FINGERS="${BASH_REMATCH[1]}"
    fi
    TID_MUX=0
    [[ -n "${TMUX:-}${STY:-}" ]] && TID_MUX=1
    if (( TID_ODD == 0 )); then
        on=$(grep -nE "$TID_RE_ON" "$TID_FILE" 2>/dev/null | tail -n 1)
        mux=$(tid_mux "$TID_FILE" | head -n 1)
        [[ -n "$on" && -n "$mux" ]] && (( ${on%%:*} < mux )) && TID_MUX=2
    fi
    return 0
}

# tid_mux <file> — the line numbers of its pam_reattach rules. Not of one
# with a "\": PAM reads the next line as part of it.
tid_mux() { grep -nE "$TID_RE_MUX" "$1" 2>/dev/null | grep -v '\\' | cut -d: -f1; }

tid_is() {
    tid_read
    [[ "$TID_ON" == "$1" && "$TID_ODD" == 0 ]] && return 0
    printf '%s\n' "$(t K_e_old_value)"
    return 1
}

# tid_text_on — the file with Touch ID on, on stdout. The line goes after the
# last pam_reattach rule. Without one, sudo_local: the template's commented
# line is turned on, else the line is added at the end; /etc/pam.d/sudo: the
# line goes before the first rule.
tid_text_on() {
    local src="$TID_FILE" line put=0 n=0 mux
    if [[ ! -e "$src" ]]; then
        # /etc/pam.d/sudo is never built from nothing: it holds the password rules.
        (( TID_MODERN == 1 )) || return 1
        if [[ -r "$TID_DIR/sudo_local.template" ]]; then
            src="$TID_DIR/sudo_local.template"
        else
            printf '# sudo_local: local config file which survives system update and is included for sudo\n%s\n' "$TID_LINE"
            return 0
        fi
    fi
    [[ -r "$src" ]] || return 1
    mux=$(tid_mux "$src" | tail -n 1)
    while IFS= read -r line || [[ -n "$line" ]]; do
        n=$(( n + 1 ))
        if [[ -z "$mux" ]] && (( put == 0 )); then
            if (( TID_MODERN == 1 )) && [[ "$line" =~ $TID_RE_TPL ]]; then
                printf '%s\n' "$TID_LINE"; put=1; continue
            fi
            if (( TID_MODERN == 0 )) && [[ -n "$line" && "$line" != \#* ]]; then
                printf '%s\n' "$TID_LINE"; put=1
            fi
        fi
        printf '%s\n' "$line"
        [[ "$n" == "$mux" ]] && { printf '%s\n' "$TID_LINE"; put=1; }
    done < "$src"
    (( put == 1 )) || printf '%s\n' "$TID_LINE"
}

# tid_text_off — the file with every pam_tid rule off: commented out in
# sudo_local (the template's shape), removed from /etc/pam.d/sudo. The line
# tid_text_on puts after a pam_reattach rule is removed from both.
tid_text_off() {
    local line prev=""
    [[ -r "$TID_FILE" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        if ! [[ "$line" =~ $TID_RE_ON ]]; then
            printf '%s\n' "$line"
        elif (( TID_MODERN == 1 )) && ! [[ "$line" == "$TID_LINE" && "$prev" =~ $TID_RE_MUX ]]; then
            printf '#%s\n' "$line"
        fi
        prev="$line"
    done < "$TID_FILE"
}

# tid_install <file> <mode> — stdin becomes <file>, root:wheel, all at once
# (temp file in the same root-only folder, then mv).
tid_install() {
    # shellcheck disable=SC2016
    sudo -n /bin/sh -c '
f=$1; m=$2
t=$(/usr/bin/mktemp "${f%/*}/.macopt.XXXXXX") || exit 1
trap "/bin/rm -f \"$t\"" EXIT
/bin/cat > "$t" && /usr/sbin/chown root:wheel "$t" && /bin/chmod "$m" "$t" && /bin/mv -f "$t" "$f"' sh "$1" "$2"
}

tid_mode() { # the file's mode, 444 for a new one
    local m
    m=$(stat -f %Lp "$1" 2>/dev/null)
    [[ "$m" =~ ^[0-7]{3}$ ]] && printf '%s' "$m" || printf '444'
}

# tid_same <new text> — the guard before any PAM write: every line that is
# not about pam_tid stays exactly as it was (a new sudo_local holds only
# comments), and /etc/pam.d/sudo keeps its account rules. Anything else is
# refused, so a write can never take the password path away.
tid_same() {
    local old new
    new=$(grep -v pam_tid <<< "$1")
    # A symlink or anything but a plain file is not macopt's to replace.
    [[ -L "$TID_FILE" ]] && return 1
    if [[ -e "$TID_FILE" ]]; then
        [[ -f "$TID_FILE" && -r "$TID_FILE" ]] || return 1
        old=$(grep -v pam_tid "$TID_FILE")
        (( $? <= 1 )) || return 1
        [[ "$old" == "$new" ]] || return 1
    else
        grep -Eq '^[[:space:]]*[^#[:space:]]' <<< "$new" && return 1
    fi
    if (( TID_MODERN == 0 )); then
        grep -Eq '^[[:space:]]*account[[:space:]]' <<< "$1" || return 1
    fi
    return 0
}

tid_write_on() {
    local text
    tid_read
    [[ -e "$TID_MOD" ]] || { printf '%s\n' "$(t K_tid_e_mod)"; return 1; }
    (( TID_ODD == 0 )) || { printf '%s\n' "$(t K_tid_odd)"; return 1; }
    text=$(tid_text_on) && grep -Eq "$TID_RE_ON" <<< "$text" && tid_same "$text" \
        || { printf '%s\n' "$(t K_tid_e_guard)"; return 1; }
    printf '%s\n' "$text" | tid_install "$TID_FILE" "$(tid_mode "$TID_FILE")"
}

# tid_write_off — and when macopt created sudo_local and it holds no rule
# any more, the file goes, as before.
tid_write_off() {
    local text
    tid_read
    text=$(tid_text_off) && ! grep -Eq "$TID_RE_ON" <<< "$text" && tid_same "$text" \
        || { printf '%s\n' "$(t K_tid_e_guard)"; return 1; }
    if (( TID_MODERN == 1 )) && [[ "$(saved_get tid.created)" == 1 ]] \
        && ! grep -Eq '^[[:space:]]*[^#[:space:]]' <<< "$text"; then
        sudo -n /bin/rm -f "$TID_FILE"
        return $?
    fi
    printf '%s\n' "$text" | tid_install "$TID_FILE" "$(tid_mode "$TID_FILE")"
}

# tid_save — on 14+, whether sudo_local was there before macopt first wrote it
tid_save() {
    (( TID_MODERN == 1 )) || return 0
    saved_get tid.created > /dev/null && return 0
    if [[ -e "$TID_FILE" ]]; then saved_set tid.created 0; else saved_set tid.created 1; fi
}

# ---------------------------------------------------------------- DHCP
# Renewal asks the system for it (scutil --renew, which calls
# SCNetworkInterfaceForceConfigurationRefresh, like the Renew DHCP Lease
# button; configd source since 10.15), not `ipconfig set`, a debug tool that
# drops the connection and replaces a manual address.

# dh_read — one entry per port that holds a DHCP lease:
# DH_DEV[] DH_PORT[] DH_IP[] DH_ROUTER[]; DH_MAIN the default route's device
dh_read() {
    local line port="" dev ip
    DH_DEV=(); DH_PORT=(); DH_IP=(); DH_ROUTER=()
    while IFS= read -r line; do
        case "$line" in
            "Hardware Port: "*) port="${line#Hardware Port: }" ;;
            "Device: "*)
                dev="${line#Device: }"
                [[ "$dev" =~ ^[a-z]+[0-9]+$ ]] || continue
                [[ -n "$(ipconfig getoption "$dev" server_identifier 2>/dev/null)" ]] || continue
                ip=$(ipconfig getifaddr "$dev" 2>/dev/null)
                DH_DEV[${#DH_DEV[@]}]="$dev"
                DH_PORT[${#DH_PORT[@]}]="$port"
                DH_IP[${#DH_IP[@]}]="$ip"
                DH_ROUTER[${#DH_ROUTER[@]}]="$(ipconfig getoption "$dev" router 2>/dev/null)" ;;
        esac
    done < <(networksetup -listallhardwareports 2>/dev/null)
    DH_MAIN=$(route -n get default 2>/dev/null | awk '/interface:/ { print $2; exit }')
}

# dh_stamp <dev> — when the lease started (ipconfig getsummary, macOS 13+),
# empty where it is not reported
dh_stamp() {
    ipconfig getsummary "$1" 2>/dev/null | awk -F' : ' '/LeaseStartTime/ { print $2; exit }'
}

# dh_wait <dev> <old stamp> — up to 15 s for an address, and a new lease
# when the start time is reported
dh_wait() {
    local i ip st
    for (( i = 0; i < 15; i++ )); do
        sleep 1
        ip=$(ipconfig getifaddr "$1" 2>/dev/null)
        [[ -n "$ip" ]] || continue
        [[ -z "$2" ]] && return 0
        st=$(dh_stamp "$1")
        [[ -n "$st" && "$st" != "$2" ]] && return 0
    done
    printf '%s\n' "$(t K_dh_e_wait)"
    return 1
}

# ---------------------------------------------------------------- TCP
# Values macOS starts with (xnu; LOCAL on 13.2). macOS tunes them itself;
# only delayed_ack is offered, for SMB/NAS, and sysctl -w lasts until restart.
TCP_OIDS="net.inet.tcp.delayed_ack net.inet.tcp.mssdflt net.inet.tcp.blackhole net.inet.udp.blackhole net.inet.tcp.path_mtu_discovery net.inet.tcp.always_keepalive"

tcp_def() {
    case "$1" in
        net.inet.tcp.delayed_ack)        printf 3 ;;
        net.inet.tcp.mssdflt)            printf 512 ;;
        net.inet.tcp.path_mtu_discovery) printf 1 ;;
        *)                               printf 0 ;;
    esac
}

# tcp_read — TCP_VAL[] in the order of TCP_OIDS ("" when unknown)
tcp_read() {
    local oid i=0 out
    TCP_VAL=()
    # shellcheck disable=SC2086
    out=$(sysctl $TCP_OIDS 2>/dev/null)
    for oid in $TCP_OIDS; do
        TCP_VAL[i]=$(awk -F': ' -v k="$oid" '$1 == k { print $2; exit }' <<< "$out")
        i=$(( i + 1 ))
    done
}

# tcp_boot — this boot's start in epoch seconds (kern.boottime); empty when
# it cannot be read
tcp_boot() { sysctl -n kern.boottime 2>/dev/null | sed -n 's/^{ *sec = \([0-9][0-9]*\),.*/\1/p'; }

# tcp_bootid — this boot, for tcp.boot: its session UUID (10.15+, new at every
# start). Not kern.boottime, which moves each time the clock is set; that is
# the stand-in only when the UUID cannot be read.
tcp_bootid() {
    local u
    u=$(sysctl -n kern.bootsessionuuid 2>/dev/null)
    if [[ "$u" =~ ^[A-Fa-f0-9-]{36}$ ]]; then printf '%s' "$u"; else tcp_boot; fi
}

# tcp_kept — 0 when Quick optimize keeps a delayed_ack from before its change
# in this boot. delayed_ack goes back to macOS's value at every restart, so a
# record from another boot (or without tcp.boot) is dropped. When the boot
# cannot be read, the record counts.
tcp_kept() {
    local now b
    saved_get tcp.delayed_ack > /dev/null || return 1
    now=$(tcp_bootid)
    b=$(saved_get tcp.boot)
    [[ -z "$now" || "$b" == "$now" ]] && return 0
    # A UUID kept, and only the boot time read now (the UUID read failed
    # once): nothing says this is another boot, so the record stays.
    [[ "$now" =~ ^[0123456789]+$ && "$b" =~ ^[0123456789ABCDEFabcdef-]{36}$ ]] && return 0
    # Older versions kept the boot time: still this boot, so keep the
    # record and tie it to the UUID from now on.
    if [[ "$b" =~ ^[0123456789]+$ && "$b" == "$(tcp_boot)" ]]; then
        saved_set tcp.boot "$now" || true
        return 0
    fi
    # Nor after a Ctrl-C, which may have ended one of these reads (saved_get).
    (( TASK_STOP == 1 )) && return 0
    saved_del tcp.delayed_ack; saved_del tcp.boot
    return 1
}

# tcp_conf_ack — /etc/sysctl.conf sets delayed_ack, at every start
tcp_conf_ack() {
    [[ -r /etc/sysctl.conf ]] && grep -Eq '^[[:space:]]*net\.inet\.tcp\.delayed_ack[[:space:]]*=' /etc/sysctl.conf
}

tcp_ack_is() {
    [[ "$(sysctl -n net.inet.tcp.delayed_ack 2>/dev/null)" == "$1" ]] && return 0
    printf '%s\n' "$(t K_e_old_value)"
    return 1
}
