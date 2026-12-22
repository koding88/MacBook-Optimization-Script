# shellcheck shell=bash
# power.sh — read-only collectors for the Power & battery group. No sudo.
# Sources: docs/research/verification/aldente_tgpro.md (battery fields,
# SMC charge keys) and new_features_pain_points.md §1 (sleep).

# ---------------------------------------------------------------- power flow
# io_top <ioreg text> <key> — a top-level value ("Voltage" = 12648 → 12648)
# printf |, not <<<: bash 3.2 writes here-strings to a temp file, and the
# battery text holds its serial number.
io_top() { printf '%s\n' "$1" | awk -v k="\"$2\"" '$1 == k && $2 == "=" { print $3; exit }'; }

# batt_io [ioreg option...] — the battery's ioreg text. macOS 27 moved
# detail (cycle count, temperature, design capacity) to AppleSmartBatteryPack
# (tools_defaults_monitoring.md: try both); its text comes after, so a key is
# read from AppleSmartBattery while that still has it.
batt_io() {
    ioreg -rn AppleSmartBattery "$@" 2>/dev/null
    (( PLAT_OS >= 2700 )) && ioreg -rc AppleSmartBatteryPack "$@" 2>/dev/null
    return 0
}

# io_sub <ioreg text> <dict> <key> — a value inside a one-line dict
io_sub() {
    awk -v d="\"$2\"" -v k="\"$3\"=" '$1 == d && $2 == "=" {
        i = index($0, k); if (!i) exit
        s = substr($0, i + length(k)); sub(/[,}].*/, "", s); print s; exit }' <(printf '%s\n' "$1")
}

# flow_read — FL_EXT (1 on power), FL_CHG (1 charging), FL_HW (% from the raw
# capacity, what the battery itself reports), FL_BATT_W (signed: + charging,
# − discharging), FL_ADAPTER_W (rating), FL_IN_W / FL_LOAD_W (Apple silicon,
# empty elsewhere), FL_NCR (NotChargingReason, 0 = none).
# Never reads BatteryData: it holds the battery serial number.
# Live numbers first (LOCAL, M2 Pro 13.2, 30/11): PowerTelemetryData is a
# snapshot refreshed now and then, its fields out of step with each other
# (SystemLoad 25.5 W against SystemPowerIn 12.3 W with the battery at 0 A),
# and Amperage is an average; the SMC's PDTR (DC in) and PSTR (system total)
# and InstantAmperage are read at the moment.
flow_read() {
    local io v a cur max
    io=$(batt_io -w0 | sed 's/^[ |+-]*//')
    FL_EXT=0; FL_CHG=0
    [[ "$(io_top "$io" ExternalConnected)" == Yes ]] && FL_EXT=1
    [[ "$(io_top "$io" IsCharging)" == Yes ]] && FL_CHG=1

    cur=$(io_top "$io" AppleRawCurrentCapacity); max=$(io_top "$io" AppleRawMaxCapacity)
    # Intel: these are mAh; on Apple silicon they are % (no hardware level).
    if [[ -z "$cur" && "$PLAT_ARCH" == intel ]]; then
        cur=$(io_top "$io" CurrentCapacity); max=$(io_top "$io" MaxCapacity)
    fi
    FL_HW=""
    [[ "$cur" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ ]] && (( max > 0 )) && FL_HW=$(( (cur * 100 + max / 2) / max ))
    (( ${FL_HW:-0} > 100 )) && FL_HW=100

    # Amperage is a 64-bit unsigned field; bash arithmetic gives it its sign.
    v=$(io_top "$io" Voltage); a=$(io_top "$io" InstantAmperage)
    [[ "$a" =~ ^[0-9]+$ ]] || a=$(io_top "$io" Amperage)
    FL_BATT_W=""
    if [[ "$v" =~ ^[0-9]+$ && "$a" =~ ^[0-9]+$ ]]; then
        a=$(( a ))
        FL_BATT_W=$(awk -v v="$v" -v a="$a" 'BEGIN { printf "%.1f", v * a / 1000000 }')
    fi

    FL_ADAPTER_W=$(io_sub "$io" AdapterDetails Watts)
    [[ "$FL_ADAPTER_W" =~ ^[0-9]+$ ]] || FL_ADAPTER_W=""
    FL_IN_W=""; FL_LOAD_W=""
    if [[ "$PLAT_ARCH" == as ]]; then
        smc_read PDTR PSTR
        v=$(smc_get PDTR)
        [[ "$v" =~ ^[0-9.]+$ ]] && FL_IN_W=$(awk -v w="$v" 'BEGIN { printf "%.1f", w }')
        v=$(smc_get PSTR)
        [[ "$v" =~ ^[0-9.]+$ ]] && FL_LOAD_W=$(awk -v w="$v" 'BEGIN { printf "%.1f", w }')
    fi
    if [[ -z "$FL_IN_W" ]]; then
        v=$(io_sub "$io" PowerTelemetryData SystemPowerIn)
        [[ "$v" =~ ^[0-9]+$ ]] && FL_IN_W=$(awk -v m="$v" 'BEGIN { printf "%.1f", m / 1000 }')
    fi
    if [[ -z "$FL_LOAD_W" ]]; then
        v=$(io_sub "$io" PowerTelemetryData SystemLoad)
        [[ "$v" =~ ^[0-9]+$ ]] && FL_LOAD_W=$(awk -v m="$v" 'BEGIN { printf "%.1f", m / 1000 }')
    fi
    FL_NCR=$(io_sub "$io" ChargerData NotChargingReason)
    [[ "$FL_NCR" =~ ^[0-9]+$ ]] || FL_NCR=0
    return 0
}

# ---------------------------------------------------------------- charge limit
# CHG_LIMIT     a limit below 100 that is set, empty, or "?" when macOS has a
#               battlimit report we could not read
# CHG_BY        native (macOS Charge Limit, 26.4+) | bclm (Intel BCLM) |
#               chwa (the 80 % flag bclm sets on Apple silicon)
# CHG_BLOCKED   1 when charging is switched off in the SMC (CH0B/CH0C/CHTE),
#               which is what AlDente-style tools do on Apple silicon
# CHG_NOAC      1 when the adapter input is switched off (CHIE), what those
#               tools use on firmware where the CH0B/CHTE keys are gone
# CHG_LED       green | orange | "" (MagSafe light: ACLC 3 / 4)
chg_read() {
    local out v
    CHG_LIMIT=""; CHG_BY=""; CHG_BLOCKED=0; CHG_NOAC=0; CHG_LED=""

    # Exists from macOS 26.4 (FACT for 27, aldente_tgpro §2.3); "unhandled
    # argument" before. The field name and "No battery level limits set" come
    # from battery PR #480; any other answer is "unknown", never "no limit".
    # Charge Limit exists only on Apple silicon (Apple 102338); Intel uses BCLM.
    if [[ "$PLAT_ARCH" == as ]] && out=$(pmset -g battlimit 2>/dev/null); then
        if [[ "$out" =~ chargeSocLimitSoc[^0-9]*([0-9]+) ]]; then
            (( 10#${BASH_REMATCH[1]} < 100 )) && { CHG_LIMIT="${BASH_REMATCH[1]}"; CHG_BY=native; }
        elif [[ "$out" != *nhandled* && "$out" != *"No battery level limits"* ]]; then
            CHG_LIMIT="?"
        fi
    fi

    smc_read CH0B CH0C CHTE CHIE CHWA BCLM BFCL ACLC
    v=$(smc_get BCLM)
    if [[ -z "$CHG_LIMIT" && "$v" =~ ^[0-9]+$ ]] && (( v > 0 && v < 100 )); then
        CHG_LIMIT="$v"; CHG_BY=bclm
    fi
    if [[ -z "$CHG_LIMIT" && "$(smc_get CHWA)" == 01 ]]; then
        CHG_LIMIT=80; CHG_BY=chwa
    fi
    v="$(smc_get CH0B)$(smc_get CH0C)"
    [[ -n "${v//0/}" ]] && CHG_BLOCKED=1
    v=$(smc_get CHTE)
    [[ "$v" =~ ^[0-9]+$ ]] && (( v != 0 )) && CHG_BLOCKED=1
    v=$(smc_get CHIE)
    [[ -n "${v//0/}" ]] && CHG_NOAC=1
    case "$(smc_get ACLC)" in
        3) CHG_LED=green ;;
        4) CHG_LED=orange ;;
    esac
    return 0
}

# ---------------------------------------------------------------- sleep
# aw_read — what keeps the Mac (or its display) awake, from `pmset -g
# assertions` (no sudo). AW_KIND[] sys|disp, AW_PROC[], AW_DUR[], AW_WHAT[],
# AW_FOR[] (the app coreaudiod holds it for, when named). powerd's own
# "display is on" assertion and UserIsActive are normal and left out. AW_OK is
# 0 when pmset could not be read. Any app names its own assertion: control
# characters are taken out before a name reaches the screen.
AW_OK=0
aw_read() {
    local out line kind proc dur what n pid name kept=0
    AW_OK=0; AW_KIND=(); AW_PROC=(); AW_DUR=(); AW_WHAT=(); AW_FOR=()
    out=$(pmset -g assertions 2>/dev/null) && [[ -n "$out" ]] && AW_OK=1
    # pmset prints an assertion's name in MacRoman, and a program's name may be
    # cut inside a letter: such a line is no text to bash, and no pattern
    # matches it. Read here as bytes.
    local LC_ALL=C
    while IFS= read -r line; do
        if [[ "$line" =~ ^[[:space:]]*pid\ [0-9]+\((.+)\):\ \[[^]]*\]\ ([0-9:]+)\ ([A-Za-z]+)\ named:\ \"(.*)\" ]]; then
            # U+0080 to U+009F are control characters too, of two bytes.
            proc="${BASH_REMATCH[1]//$'\302'[$'\200'-$'\237']/?}"; dur="${BASH_REMATCH[2]}"
            kind="${BASH_REMATCH[3]}"; what="${BASH_REMATCH[4]//[! -~]/?}"
            case "$kind" in
                PreventUserIdleSystemSleep|PreventSystemSleep|NoIdleSleepAssertion) kind=sys ;;
                PreventUserIdleDisplaySleep|NoDisplaySleepAssertion)                kind=disp ;;
                *) kind="" ;;
            esac
            [[ "$proc" == powerd && "$what" == *"display is on"* ]] && kind=""
            kept=0
            [[ -n "$kind" ]] || continue
            kept=1
            n=${#AW_PROC[@]}
            AW_KIND[n]="$kind"; AW_PROC[n]="$proc"; AW_DUR[n]="$dur"
            AW_WHAT[n]="$what"; AW_FOR[n]=""
        elif [[ "$line" =~ Created\ for\ PID:\ ([0-9]+) ]] && (( kept == 1 )); then
            pid="${BASH_REMATCH[1]}"
            name=$(ps -o comm= -p "$pid" 2>/dev/null | LC_ALL=C tr -d '\000-\037\177')
            AW_FOR[${#AW_PROC[@]} - 1]="${name##*/}"
        fi
    done < <(printf '%s\n' "$out" | LC_ALL=C tr -d '\000-\011\013-\037\177')

    # The last wake, straight from the kernel (no log search).
    WAKE_REASON=$(sysctl -n kern.wakereason 2>/dev/null)
    WAKE_AT=""; SLEEP_AT=""
    # 0 means it has not happened since startup.
    [[ "$(sysctl -n kern.waketime 2>/dev/null)" =~ \{\ sec\ =\ ([0-9]+), ]] \
        && (( 10#${BASH_REMATCH[1]} > 0 )) && WAKE_AT="${BASH_REMATCH[1]}"
    [[ "$(sysctl -n kern.sleeptime 2>/dev/null)" =~ \{\ sec\ =\ ([0-9]+), ]] \
        && (( 10#${BASH_REMATCH[1]} > 0 )) && SLEEP_AT="${BASH_REMATCH[1]}"
    return 0
}

# wake_explain <reason> — an i18n key for the usual wake sources, or nothing.
# Matched by the words in the kernel string; not every code is documented.
wake_explain() {
    case "$1" in
        *[Ll]id*)                                printf K_wk_lid ;;
        *USB-C_plug*)                            printf K_wk_usbc ;;
        *AC*[Aa]ttach*|*ACAttach*)               printf K_wk_power ;;
        *[Pp][Ww][Rr][Bb]*|*[Bb]utton*)          printf K_wk_button ;;
        *wifi*|*[Ww]i[Ff]i*|*[Bb]luetooth*)       printf K_wk_net ;;
        *[Rr][Tt][Cc]*|*[Mm]aintenance*)         printf K_wk_timer ;;
        *[Kk]eyboard*|*HID*|*[Tt]rackpad*)       printf K_wk_input ;;
        # Seen in powerd's log on Apple silicon (docs/research/verification/
        # sleep_history.md); Apple documents none of them.
        *AOP.*|*spu_queue_overflow*)             printf K_wk_aop ;;
        *Notification*)                          printf K_wk_notif ;;
        *UserActivity*)                          printf K_wk_user ;;
    esac
}

# ---------------------------------------------------------------- pmset settings
# Research: docs/research/verification/power_boot_intel.md §1, §2, §6.
# PM_CUSTOM  `pmset -g custom`, read once per screen
# PM_SECS    the sections it has: "b c" on laptops (battery, adapter), "c" on desktops
# PM_KEY     powermode (Macs with High Power Mode) | lowpowermode | "" (none, 10.15/11)
# PM_HPM     1 when High Power Mode exists on this Mac
pm_read() {
    PM_CUSTOM=$(pmset -g custom 2>/dev/null)
    PM_SECS=$(printf '%s\n' "$PM_CUSTOM" | awk '/^Battery Power:/ { printf "b " } /^AC Power:/ { printf "c " }')
    PM_SECS="${PM_SECS% }"
    PM_KEY=""
    if printf '%s\n' "$PM_CUSTOM" | grep -Eq '^[[:space:]]*powermode[[:space:]]'; then
        PM_KEY=powermode
    elif printf '%s\n' "$PM_CUSTOM" | grep -Eq '^[[:space:]]*lowpowermode[[:space:]]'; then
        PM_KEY=lowpowermode
    fi
    PM_HPM=0
    [[ "$PM_KEY" == powermode ]] && PM_HPM=1
    pmset -g cap 2>/dev/null | grep -qw highpowermode && PM_HPM=1
    return 0
}

# pm_val <b|c> <key> — a value from PM_CUSTOM; "mode" means PM_KEY
pm_val() {
    local key="$2"
    [[ "$key" == mode ]] && key="$PM_KEY"
    [[ -n "$key" ]] || return 0
    printf '%s\n' "$PM_CUSTOM" | awk -v s="$1" -v k="$key" '
        /^Battery Power:/ { in_s = (s == "b"); next }
        /^AC Power:/      { in_s = (s == "c"); next }
        /^[^ ]/           { in_s = 0 }
        in_s && $1 == k   { print $2; exit }'
}

# pm_has <key> — the key exists in some section
pm_has() { [[ -n "$(pm_val "${PM_SECS%% *}" "$1")" ]]; }

# pm_are_in <sections|""> <key> <value> [<key> <value>…] — after a fresh
# pm_read, the sections (all of them when "") hold every pair
pm_are_in() {
    local secs="$1" s i
    shift
    pm_read
    [[ -n "$secs" ]] || secs="$PM_SECS"
    [[ -n "$secs" ]] || return 1
    for s in $secs; do
        for (( i = 1; i < $#; i += 2 )); do
            [[ "$(pm_val "$s" "${!i}")" == "${@:i+1:1}" ]] || return 1
        done
    done
    return 0
}

pm_are() { pm_are_in "" "$@"; }

# pm_ok <key> <value> — the values macopt itself may write back from a saved file
pm_ok() {
    case "$1:$2" in
        mode:0|mode:1|mode:2|hibernatemode:0|hibernatemode:3|hibernatemode:25) return 0 ;;
        standby:0|standby:1|autopoweroff:0|autopoweroff:1) return 0 ;;
        womp:[01]|powernap:[01]|tcpkeepalive:[01]|ttyskeepawake:[01]|proximitywake:[01]) return 0 ;;
    esac
    return 1
}

# pm_save <key>... — keep each section's value the first time macopt changes it
pm_save() {
    local s k v
    for s in $PM_SECS; do
        for k in "$@"; do
            saved_get "pm.$s.$k" > /dev/null && continue
            v=$(pm_val "$s" "$k")
            # A value macopt would refuse to write back is not kept: its undo could never work.
            pm_ok "$k" "$v" || continue
            saved_set "pm.$s.$k" "$v" || return 1
        done
    done
    return 0
}

# pm_kept <key>... — the pm.<section>.<key> records kept now, for pm_forget
pm_kept() {
    local s k
    for s in b c; do
        for k in "$@"; do saved_get "pm.$s.$k" > /dev/null && printf ' pm.%s.%s' "$s" "$k"; done
    done
    return 0
}

# pm_forget <records kept before> <key>... — after a change that failed:
# what this very change kept goes again where the setting still reads as
# kept, so Undo and Put everything back offer no change that never happened.
pm_forget() {
    local had="$1" s k v
    shift
    pm_read
    for s in $PM_SECS; do
        for k in "$@"; do
            [[ " $had " == *" pm.$s.$k "* ]] && continue
            v=$(saved_get "pm.$s.$k") || continue
            [[ "$(pm_val "$s" "$k")" == "$v" ]] && saved_del "pm.$s.$k"
        done
    done
    return 0
}

# pm_unsaved <key>... — after pm_read: "key value, …" for the keys pm_save
# would not keep (a value pm_ok refuses, nothing kept yet), so the screen can
# say first that the change cannot be undone. Absent keys are left out.
pm_unsaved() {
    local s k v name out=""
    for k in "$@"; do
        for s in $PM_SECS; do
            saved_get "pm.$s.$k" > /dev/null && continue
            v=$(pm_val "$s" "$k")
            [[ -n "$v" ]] && ! pm_ok "$k" "$v" || continue
            name="$k"; [[ "$k" == mode ]] && name="$PM_KEY"
            out+="${out:+, }$name $v"
            break
        done
    done
    printf '%s' "$out"
}

# pm_saved <key>... — 0 when some value is kept for undo
pm_saved() {
    local s k
    for s in b c; do
        for k in "$@"; do
            saved_get "pm.$s.$k" > /dev/null && return 0
        done
    done
    return 1
}

# pm_write <key> <value> [<key> <value>…] — (sudo) for every power source of
# PM_SECS, in one command. Never -a: with a UPS attached it changes the UPS
# settings too, which macopt neither shows nor keeps for undo.
pm_write() {
    local s args=()
    for s in $PM_SECS; do args+=("-$s" "$@"); done
    (( ${#args[@]} > 0 )) || { printf '%s\n' "$(t K_ws_noread)"; return 1; }
    sudo -n pmset "${args[@]}"
}

# pm_restore <key>... — write back the kept values (sudo), check them, forget them
pm_restore() {
    local s k v name
    # pmset read nothing: a kept value is never dropped unwritten.
    [[ -n "$PM_SECS" ]] || return 1
    for s in $PM_SECS; do
        for k in "$@"; do
            v=$(saved_get "pm.$s.$k") || continue
            pm_ok "$k" "$v" || { printf '%s\n' "$(t K_saved_bad)"; return 1; }
            name="$k"; [[ "$k" == mode ]] && name="$PM_KEY"
            [[ -n "$name" ]] || return 1
            [[ "$(pm_val "$s" "$k")" == "$v" ]] && continue
            sudo -n pmset "-$s" "$name" "$v" || return 1
        done
    done
    pm_read
    # What is not read back is not proven: the records stay. pmset leaves the
    # battery out while the Mac reports none, and nothing was written for it.
    [[ -n "$PM_SECS" ]] || return 1
    for s in b c; do
        for k in "$@"; do
            v=$(saved_get "pm.$s.$k") || continue
            [[ "$(pm_val "$s" "$k")" == "$v" ]] && continue
            [[ " $PM_SECS " == *" $s "* ]] || printf '%s: %s\n' "$(t "K_pm_sec_$s")" "$(t K_ws_absent)"
            return 1
        done
    done
    for s in b c; do
        for k in "$@"; do saved_del "pm.$s.$k" || return 1; done
    done
    return 0
}

# ---------------------------------------------------------------- start on lid open
# power_boot_intel.md §4: Apple silicon 15+ BootPreference (%00 lid and power,
# %01 lid, %02 power; deleted = Apple default), Intel 2016+ AutoBoot (%00 off,
# %03 on). Never the auto-boot variable: it can leave Apple silicon unbootable.
ab_var() { [[ "$PLAT_ARCH" == as ]] && printf BootPreference || printf AutoBoot; }

# ab_read — AB_VAL: %00…%03, or "absent"
ab_read() {
    local v
    v=$(nvram "$(ab_var)" 2>/dev/null) || { AB_VAL=absent; return 0; }
    AB_VAL="${v##*$'\t'}"
    [[ "$AB_VAL" =~ ^%0[0-3]$ ]] || AB_VAL="?"
    return 0
}

ab_is() { ab_read; [[ "$AB_VAL" == "$1" ]]; }

# ---------------------------------------------------------------- charge limit service
# One root launchd job runs src/jxa/charge.js every minute (Apple silicon
# before 26.4, and Intel to put BCLM back after an SMC reset). Its files
# belong to root and sit in folders only root can write, so a user process
# cannot change what root runs.
CHG_LABEL=com.github.koding88.macopt.charge
CHG_PLIST="/Library/LaunchDaemons/$CHG_LABEL.plist"
CHG_DIR=/Library/PrivilegedHelperTools
CHG_JS="$CHG_DIR/$CHG_LABEL.js"
CHG_JS_SRC="$MACOPT_ROOT/src/jxa/charge.js"
CHG_MIN=50
CHG_MAX=95

# chg_route — after chg_read. CHG_ROUTE: native (macOS Charge Limit, Apple
# silicon 26.4+) | service | nokeys (this firmware has no switch macopt may use)
chg_route() {
    if [[ "$PLAT_ARCH" == as ]] && (( PLAT_OS >= 2604 )); then
        CHG_ROUTE=native
    elif [[ "$PLAT_ARCH" == as && -n "$(smc_get CHTE)$(smc_get CH0B)" ]]; then
        CHG_ROUTE=service
    elif [[ "$PLAT_ARCH" == intel && -n "$(smc_get BCLM)" ]]; then
        CHG_ROUTE=service
    else
        CHG_ROUTE=nokeys
    fi
}

# chg_svc_read — CHG_SVC 1 when the service is installed, CHG_SVC_LIMIT its %,
# CHG_SVC_STATE ok | off (not loaded) | fail (CHG_SVC_CODE: its last exit
# code). launchctl print needs no root for this.
chg_svc_read() {
    local v out
    CHG_SVC=0; CHG_SVC_LIMIT=""; CHG_SVC_STATE=""; CHG_SVC_CODE=""
    [[ -f "$CHG_PLIST" ]] || return 0
    CHG_SVC=1
    v=$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:5' "$CHG_PLIST" 2>/dev/null)
    [[ "$v" =~ ^[0-9]+$ ]] && (( v >= CHG_MIN && v <= 100 )) && CHG_SVC_LIMIT="$v"
    out=$(launchctl print "system/$CHG_LABEL" 2>/dev/null)
    v=$?
    if (( v == 113 )); then          # "Could not find service"
        CHG_SVC_STATE=off
    elif (( v != 0 )); then          # not allowed to look: say nothing
        CHG_SVC_STATE=""
    elif [[ "$out" =~ last\ exit\ code\ =\ ([0-9]+) ]] && [[ "${BASH_REMATCH[1]}" != 0 ]]; then
        CHG_SVC_STATE=fail; CHG_SVC_CODE="${BASH_REMATCH[1]}"
    else
        CHG_SVC_STATE=ok
    fi
    return 0
}

# chg_others — other charge tools that would fight over the same switches
chg_others() {
    local f
    for f in /Library/LaunchDaemons/*[Aa]l[Dd]ente* /Library/PrivilegedHelperTools/*[Aa]l[Dd]ente* \
             /Library/LaunchDaemons/*bclm* "$HOME/Library/LaunchAgents/battery.plist"; do
        [[ -e "$f" ]] && printf '%s\n' "${f##*/}"
    done
}

chg_plist() { # chg_plist <limit>
    cat <<EOP
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$CHG_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/osascript</string>
        <string>-l</string>
        <string>JavaScript</string>
        <string>$CHG_JS</string>
        <string>tick</string>
        <string>$1</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>StartInterval</key>
    <integer>60</integer>
    <key>ProcessType</key>
    <string>Background</string>
</dict>
</plist>
EOP
}

# chg_root_dir <dir> — owned by root and writable by nobody else
chg_root_dir() {
    local s
    [[ -d "$1" && ! -L "$1" ]] || return 1
    s=$(stat -f '%u %Lp' "$1" 2>/dev/null) || return 1
    [[ "${s%% *}" == 0 && "${s##* }" =~ [0-7][0145][0145]$ ]]
}

# root_put <dest> <text> — <dest> holds exactly <text>, root:wheel 644. The
# text passes through a temp file the user could swap before install reads
# it, so the root copy stays 600 until it reads back equal to <text>; any
# mismatch removes it. Nothing is touched when the install itself fails.
root_put() {
    local dir rc=1
    dir=$(mktemp -d "${TMPDIR:-/tmp}/macopt.XXXXXX") || return 1
    printf '%s\n' "$2" > "$dir/f" \
        && sudo -n /usr/bin/install -o root -g wheel -m 600 "$dir/f" "$1" && rc=0
    rm -rf "$dir"
    (( rc == 0 )) || return 1
    if [[ "$(sudo -n /bin/cat "$1" 2>/dev/null)" != "$2" ]]; then
        sudo -n /bin/rm -f "$1"; printf '%s\n' "$(t K_root_e_back)"; return 1
    fi
    if sudo -n /bin/chmod 644 "$1" && [[ "$(stat -f '%u %g %Lp' "$1" 2>/dev/null)" == "0 0 644" ]]; then
        return 0
    fi
    sudo -n /bin/rm -f "$1"; printf '%s\n' "$(t K_root_e_owner)"; return 1
}

# chg_copy <limit> — put the service files in place, owned by root
chg_copy() {
    local d js
    # /Library is root's, so a folder made here by sudo is root's too.
    [[ -e "$CHG_DIR" ]] || sudo -n /bin/mkdir -m 755 "$CHG_DIR" || return 1
    for d in "$CHG_DIR" "${CHG_PLIST%/*}"; do
        chg_root_dir "$d" || { printf "$(t K_cl_e_dir)\n" "$d"; return 1; }
    done
    js=$(cat "$CHG_JS_SRC") && [[ -n "$js" ]] || return 1
    root_put "$CHG_JS" "$js" && root_put "$CHG_PLIST" "$(chg_plist "$1")"
}

# chg_start <limit> <limit until now, or ""> — (re)load the job. Right after a
# bootout launchd can still be busy with it, so the bootstrap is tried a few
# times. On Apple silicon a first or a higher limit starts from charging: left
# paused (by the lower limit, or by another tool), the job would only resume it
# 5% below the new limit. The old job has to be gone by then, or its next run
# could pause it again.
chg_start() {
    local i
    if [[ "$PLAT_ARCH" == as ]] && (( $1 > ${2:-0} )); then
        chg_stop && chg_normal || return 1
    else
        sudo -n /bin/launchctl bootout "system/$CHG_LABEL" 2>/dev/null
    fi
    for i in 1 2 3 4 5; do
        sudo -n /bin/launchctl bootstrap system "$CHG_PLIST" && return 0
        sleep 1
    done
    return 1
}

# chg_check <limit> — the job is loaded and its first run did not fail; on
# Intel BCLM holds the limit, on Apple silicon charging stopped if the
# battery is already past it.
chg_check() {
    local i out code pct
    for i in 1 2 3 4 5 6 7 8; do
        out=$(sudo -n /bin/launchctl print "system/$CHG_LABEL" 2>/dev/null) || return 1
        code=""
        [[ "$out" =~ last\ exit\ code\ =\ ([0-9]+) ]] && code="${BASH_REMATCH[1]}"
        [[ -n "$code" ]] && break
        sleep 1
    done
    if [[ -n "$code" && "$code" != 0 ]]; then
        printf "$(t K_cl_e_code)\n" "$code"
        return 1
    fi
    chg_read
    if [[ "$PLAT_ARCH" == intel ]]; then
        [[ "$(smc_get BCLM)" == "$1" ]] || { printf "$(t K_cl_e_bclm)\n" "$(smc_get BCLM)"; return 1; }
    else
        # The level the service itself reads (CurrentCapacity), not pmset's.
        pct=$(io_top "$(ioreg -rn AppleSmartBattery -w0 2>/dev/null | sed 's/^[ |+-]*//')" CurrentCapacity)
        if [[ "$pct" =~ ^[0-9]+$ ]] && (( pct >= $1 && CHG_BLOCKED == 0 )); then
            printf '%s\n' "$(t K_cl_e_stop)"; return 1
        fi
    fi
    return 0
}

# chg_normal [bclm] [bfcl] — charge normally now (root). The installed,
# root-owned copy when there is one; macopt's own copy otherwise.
chg_normal() {
    local js="$CHG_JS_SRC"
    [[ -f "$CHG_JS" ]] && js="$CHG_JS"
    sudo -n /usr/bin/osascript -l JavaScript "$js" normal "$@" >/dev/null \
        || { printf '%s\n' "$(t K_cl_e_normal)"; return 1; }
}

# chg_rollback — an install that did not finish leaves nothing behind; it
# stops at the first step that fails and says so.
chg_rollback() {
    chg_stop || return 1
    chg_normal "$@" || return 1
    chg_unfiles
}

# chg_back <limit> <limit that failed> — the one it had replaced, in force
# again and checked like any install.
chg_back() { chg_copy "$1" && chg_start "$1" "$2" && chg_check "$1"; }

# chg_stop — unload the job; not loaded is fine. Like chg_start: launchd can
# still be busy with it right after the bootout, so it is checked a few times.
chg_stop() {
    local i
    sudo -n /bin/launchctl bootout "system/$CHG_LABEL" 2>/dev/null
    for i in 1 2 3 4 5; do
        sudo -n /bin/launchctl print "system/$CHG_LABEL" >/dev/null 2>&1 || return 0
        sleep 1
    done
    return 1
}

# chg_unfiles — remove the service files
chg_unfiles() {
    sudo -n /bin/rm -f "$CHG_PLIST" "$CHG_JS" || return 1
    [[ ! -e "$CHG_PLIST" && ! -e "$CHG_JS" ]]
}

# chg_is_normal [bclm] — charging is no longer held back
chg_is_normal() {
    chg_read
    if [[ "$PLAT_ARCH" == intel ]]; then
        [[ "$(smc_get BCLM)" == "${1:-100}" ]]
    else
        (( CHG_BLOCKED == 0 ))
    fi
}

# ---------------------------------------------------------------- keep awake
CAFF_PID=""
CAFF_LID=0
CAFF_WRITING=0   # 1 while caff_run's disablesleep 1 write runs

# sleep_disabled — 1 when sleep is off system-wide (pmset disablesleep), 0
# when it is on (pmset lists the switch only once it was set), nothing when
# pmset could not be read
sleep_disabled() {
    local out
    out=$(pmset -g 2>/dev/null) && [[ -n "$out" ]] || return 0
    awk '$1 == "SleepDisabled" { v = $2 } END { print v + 0 }' <<< "$out"
}

# caff_sleep_on — sleep back on, and the root watcher caff_run started
# (CAFF_GUARD, its PID) stopped: left running, it would turn sleep back on
# when macopt ends, over whoever turned it off since. Only an orphan /bin/sh
# started with caff_run's script, as the watcher is, is taken for it: the
# pattern below is that script's first line (power_set.sh), keep them equal.
caff_sleep_on() {
    sudo -n /bin/sh -c '/usr/bin/pmset -a disablesleep 0 || exit 1
        [ "$1" -gt 1 ] 2>/dev/null || exit 0
        p=$1; set -- $(/bin/ps -o ppid= -o comm= -p "$p" 2>/dev/null)
        [ "${1:-} ${2:-}" = "1 /bin/sh" ] || exit 0
        case "$(/bin/ps -o command= -p "$p" 2>/dev/null)" in
            "/bin/sh -c /usr/bin/pmset -a disablesleep 1 "*) ;;
            *) exit 0 ;;
        esac
        /bin/kill "$p" &&
            for i in 1 2 3 4 5 6 7 8 9 10; do /bin/kill -0 "$p" 2>/dev/null || break; /bin/sleep 0.1; done
        exit 0' sh "${CAFF_GUARD:-0}"
}

# caff_end — on exit: stop caffeinate and give sleep back if macopt took it
caff_end() {
    [[ -n "$CAFF_PID" ]] && kill "$CAFF_PID" 2>/dev/null
    CAFF_PID=""
    if (( CAFF_LID == 1 )); then
        # A disablesleep 1 write cut short by Ctrl-C still runs: let it end
        # before this one. Any other task is left to be stopped as before.
        (( CAFF_WRITING == 1 )) && [[ -n "$TASK_PID" ]] && wait "$TASK_PID" 2>/dev/null
        caff_sleep_on 2>/dev/null
        CAFF_LID=0
    fi
    return 0
}
