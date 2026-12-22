# shellcheck shell=bash
# checks.sh — read-only collectors for Overview and Security. No sudo.
# Sources: docs/research/feature-review.md (security status,
# N4, N11) and docs/research/verification/new_features_pain_points.md.

# ---------------------------------------------------------------- security
# sec_boot_key <text> — the English name of a startup security level that
# macOS gave in its own language, from the table it takes the text from
# (LOCAL 13.2: both helpers of this report, Apple silicon and T2, use it), or
# nothing. One file holds every language, or each language has its own.
SEC_BOOT_DIR=/System/Library/SystemProfiler/SPiBridgeReporter.spreporter/Contents/Resources
sec_boot_key() {
    local f
    for f in "$SEC_BOOT_DIR/Localizable.loctable" "$SEC_BOOT_DIR"/*.lproj/Localizable.strings; do
        [[ -f "$f" ]] && plutil -convert xml1 -o - "$f" 2>/dev/null
    done | TEXT="$1" awk '
        /<key>/    { k = $0; gsub(/^[[:space:]]*<key>|<\/key>.*$/, "", k) }
        /<string>/ { v = $0; gsub(/^[[:space:]]*<string>|<\/string>.*$/, "", v)
                     if (v == ENVIRON["TEXT"]) { print k; exit } }'
}

# SEC_FV SEC_GK          on | off | "" (unknown)
# SEC_SIP                 on | off | custom (some protections off) | ""
# SEC_FW                  0 off, 1 on, 2 block all, "" unknown
# SEC_STEALTH             on | off | ""
# SEC_XP_VER SEC_XP_DATE  XProtect version and the day its bundle last changed
# SEC_AU_<key>            com.apple.SoftwareUpdate: 1, 0, or "" when unset
#                         (unset means the macOS default, which is on)
# SEC_MANAGED             1 when an organisation manages this Mac (enrolled in
#                         MDM), or a profile sets software update: what it
#                         sets is not in SEC_AU_<key>
# SEC_ALOCK               on | off | "" (only Apple silicon and T2 report it)
# SEC_BOOT                the startup security level as macOS words it, or ""
# SEC_BOOT_EN             "Full Security" / "Reduced Security" / … or ""
# SEC_T2                  1 on an Intel Mac with the T2 chip
SEC_MANAGED_PREFS="/Library/Managed Preferences"
sec_read() {
    local out fw=/usr/libexec/ApplicationFirewall/socketfilterfw xp key v

    out=$(fdesetup status 2>/dev/null)
    case "$out" in
        *"FileVault is On"*)  SEC_FV=on ;;
        *"FileVault is Off"*) SEC_FV=off ;;
        *)                    SEC_FV="" ;;
    esac
    out=$(spctl --status 2>/dev/null)
    case "$out" in
        *enabled*)  SEC_GK=on ;;
        *disabled*) SEC_GK=off ;;
        *)          SEC_GK="" ;;
    esac
    out=$(csrutil status 2>/dev/null)
    case "$out" in
        # "enabled (Custom Configuration)" can hide protections that are off.
        *"Custom Configuration"*) SEC_SIP=custom ;;
        *"status: enabled."*)     SEC_SIP=on ;;
        *"status: disabled."*)    SEC_SIP=off ;;
        *)                        SEC_SIP="" ;;
    esac

    SEC_FW=""; SEC_STEALTH=""
    if [[ -x "$fw" ]]; then
        out=$("$fw" --getglobalstate 2>/dev/null)
        [[ "$out" =~ State\ =\ ([0-2]) ]] && SEC_FW="${BASH_REMATCH[1]}"
        out=$("$fw" --getstealthmode 2>/dev/null | tr '[:upper:]' '[:lower:]')
        case "$out" in
            *disabled*|*" off"*) SEC_STEALTH=off ;;
            *enabled*|*" on"*)   SEC_STEALTH=on ;;
        esac
    fi

    # From macOS 15 the rules XProtect uses live in /var/protected/xprotect and
    # `xprotect version` (no sudo) reports them; 0 means that copy is missing
    # and the CoreServices bundle is used (Eclectic Light, 25/09/2024).
    SEC_XP_VER=""; SEC_XP_DATE=""
    if command -v xprotect >/dev/null 2>&1; then
        out=$(xprotect version 2>/dev/null)
        [[ "$out" =~ [Vv]ersion:?\ *([0-9]+) ]] && (( 10#${BASH_REMATCH[1]} > 0 )) \
            && SEC_XP_VER="${BASH_REMATCH[1]}"
        SEC_XP_DATE=$(stat -f %m /var/protected/xprotect/XProtect.bundle/Contents/Info.plist 2>/dev/null)
    fi
    [[ -n "$SEC_XP_VER" ]] || for xp in /Library/Apple/System/Library/CoreServices/XProtect.bundle \
              /System/Library/CoreServices/XProtect.bundle; do
        [[ -f "$xp/Contents/Info.plist" ]] || continue
        SEC_XP_VER=$(defaults read "$xp/Contents/Info" CFBundleShortVersionString 2>/dev/null)
        SEC_XP_DATE=$(stat -f %m "$xp/Contents/Info.plist" 2>/dev/null)
        break
    done

    for key in AutomaticCheckEnabled ConfigDataInstall CriticalUpdateInstall; do
        v=$(defaults read /Library/Preferences/com.apple.SoftwareUpdate "$key" 2>/dev/null)
        [[ "$v" == 0 || "$v" == 1 ]] || v=""
        printf -v "SEC_AU_$key" '%s' "$v"
    done
    SEC_MANAGED=0
    if [[ -e "$SEC_MANAGED_PREFS/com.apple.SoftwareUpdate.plist" ]] \
        || grep -q '^MDM enrollment: *Yes' <<< "$(profiles status -type enrollment 2>/dev/null)"; then
        SEC_MANAGED=1
    fi

    # system_profiler prints its text in the Mac's language ("Trạng thái của
    # Khóa kích hoạt: Bị vô hiệu"); -json keeps the raw keys and, here, a raw
    # value (LOCAL 13.2). The English text is the fallback.
    v=$(system_profiler -json SPHardwareDataType 2>/dev/null \
        | sed -nE 's/.*"activation_lock_status" *: *"activation_lock_([a-z]+)".*/\1/p' | head -1)
    [[ -n "$v" ]] || v=$(system_profiler SPHardwareDataType 2>/dev/null \
        | awk -F': ' '/Activation Lock Status:/ { print $2; exit }')
    case "$v" in
        enabled|Enabled)   SEC_ALOCK=on ;;
        disabled|Disabled) SEC_ALOCK=off ;;
        *)                 SEC_ALOCK="" ;;
    esac

    # The security chip ("iBridge"): the startup security policy, readable
    # without sudo (LOCAL, Apple silicon 13.2), and whether an Intel Mac has a T2.
    SEC_BOOT=$(system_profiler -json SPiBridgeDataType 2>/dev/null \
        | sed -nE 's/.*"ibridge_secure_boot" *: *"([^"]*)".*/\1/p' | head -1)
    SEC_T2=0
    if [[ -z "$SEC_BOOT" || "$PLAT_ARCH" == intel ]]; then
        out=$(system_profiler SPiBridgeDataType 2>/dev/null)
        [[ -n "$SEC_BOOT" ]] || SEC_BOOT=$(awk -F': *' '/Secure Boot:/ { print $2; exit }' <<< "$out")
        [[ "$PLAT_ARCH" == intel ]] && grep -q 'T2' <<< "$out" && SEC_T2=1
    fi
    # This value is translated in -json too.
    SEC_BOOT_EN="$SEC_BOOT"
    [[ -z "$SEC_BOOT" || "$SEC_BOOT" == *" Security" ]] || SEC_BOOT_EN=$(sec_boot_key "$SEC_BOOT")
    return 0
}

# ---------------------------------------------------------------- MDM
# Read-only and local. `profiles status -type enrollment` reads the local
# state without root. Not used: `profiles show -type enrollment` (asks Apple's
# servers, rate-limited) and `profiles renew` (can start an enrollment prompt).
# MDM_DEP MDM_ENROLLED   yes | no | "" ; MDM_APPROVED 1 when "User Approved"
# MDM_TRACE[]            marker files found in ConfigurationProfiles/Settings
# MDM_HOSTS              /etc/hosts lines pointing Apple's enrollment hosts away
#                        (gdmf.apple.com is not one: it lists software updates,
#                        Apple 101555)
# MDM_USER_PROFILES      configuration profiles of this user
mdm_read() {
    local out f dir=/var/db/ConfigurationProfiles/Settings

    out=$(profiles status -type enrollment 2>/dev/null)
    MDM_DEP=""; MDM_ENROLLED=""; MDM_APPROVED=0
    case "$(awk -F': ' '/Enrolled via DEP/ { print $2; exit }' <<< "$out")" in
        Yes*) MDM_DEP=yes ;;
        No*)  MDM_DEP=no ;;
    esac
    case "$(awk -F': ' '/MDM enrollment/ { print $2; exit }' <<< "$out")" in
        Yes*) MDM_ENROLLED=yes
              grep -q 'User Approved' <<< "$out" && MDM_APPROVED=1 ;;
        No*)  MDM_ENROLLED=no ;;
    esac

    MDM_TRACE=()
    for f in .cloudConfigHasActivationRecord .cloudConfigRecordFound \
             .cloudConfigRecordNotFound .cloudConfigProfileInstalled \
             com.apple.mdm.depnag.plist; do
        [[ -e "$dir/$f" ]] && MDM_TRACE[${#MDM_TRACE[@]}]="$f"
    done

    MDM_HOSTS=$(grep -ciE '^[[:space:]]*(0\.0\.0\.0|127\.0\.0\.1|::1?)[[:space:]]+([^#]*[[:space:]])?(deviceenrollment|mdmenrollment|iprofiles|acmdm)\.apple\.com([[:space:]#]|$)' /etc/hosts 2>/dev/null)
    [[ "$MDM_HOSTS" =~ ^[0-9]+$ ]] || MDM_HOSTS=0

    out=$(profiles list 2>/dev/null)
    MDM_USER_PROFILES=$(grep -c 'profileIdentifier:' <<< "$out")
    return 0
}

mdm_has_trace() { # mdm_has_trace <file>
    local f
    for f in ${MDM_TRACE[@]+"${MDM_TRACE[@]}"}; do
        [[ "$f" == "$1" ]] && return 0
    done
    return 1
}

# ---------------------------------------------------------------- launchd items
# lb_prog_exists <program> — 0 found, 1 gone, 2 cannot tell (a folder this
# user may not enter), 3 a bare name not in launchd's standard paths, 4 on a
# disk that is not connected. A full path is checked up to the nearest folder
# this user may enter; a bare name ("launchctl") is looked up in launchd's
# standard paths, and when it is not there the job may set its own PATH, so
# that is "cannot tell" too.
lb_prog_exists() {
    local p="$1" disk at way
    [[ -n "$p" ]] || return 2
    if [[ "$p" != /* ]]; then
        PATH=/usr/bin:/bin:/usr/sbin:/sbin command -v "$p" >/dev/null 2>&1 && return 0
        return 3
    fi
    [[ -e "$p" ]] && return 0
    lb_way "$p" && p="$at"          # a link may lead to the disk
    if [[ "$p" == /Volumes/*/* ]]; then
        disk="${p#/Volumes/}"
        [[ -e "/Volumes/${disk%%/*}" ]] || return 4
    fi
    while p="${p%/*}"; [[ -n "$p" ]]; do
        if [[ -d "$p" ]]; then
            [[ -x "$p" ]] && return 1
            return 2
        fi
    done
    return 1
}

# lb_way <path> — sets the caller's $at, the path with its links followed, and
# way[], it and all folders on the way there, those a link is in too. 1 when
# the links go round in a circle.
lb_way() {
    local rest="${1#/}/" name to n=0
    at=""; way=(/)
    while [[ -n "$rest" ]]; do
        name="${rest%%/*}"; rest="${rest#*/}"
        case "$name" in
            ""|.) ;;
            ..) at="${at%/*}" ;;
            *)
                if [[ -L "$at/$name" ]]; then
                    (( ++n <= 32 )) || return 1
                    to=$(readlink "$at/$name")
                    [[ "$to" == /* ]] && at=""
                    rest="${to#/}/$rest"
                else
                    at="$at/$name"
                    way[${#way[@]}]="$at"
                fi ;;
        esac
    done
    return 0
}

# lb_open <program> — 0 when an account other than root can change what runs
# there: it lies under /Users, or it or a folder on the way to it (lb_way)
# belongs to another account or is writable by everyone, or by staff (20), the
# group of every account. A folder that only the admin group may also write
# does not count: every Mac has them (/Applications).
lb_open() {
    local at way
    lb_way "$1" || return 1
    [[ "$at" == "$LB_ROOT/Users/"* ]] && return 0
    stat -f '%u %g %Lp' "${way[@]}" 2>/dev/null \
        | awk '$1 != 0 || $3 ~ /[2367]$/ || ($2 == 20 && $3 ~ /[2367].$/) { f = 1 } END { exit !f }'
}

# Third-party launchd jobs, read from their plists: fast, no prompt, 10.15+.
# `sfltool dumpbtm` lists more (Login Items of apps) but took ~3 minutes on
# macOS 13.2, too slow for a screen.
# LB_DOM[] daemon|agent|user  LB_LABEL[]  LB_PROG[]  LB_FILE[]
# LB_STATE[] ok | open (runs as root, and lb_open) | off (turned off)
#            | missing (program gone) | away (its disk is not connected)
#            | unknown (cannot look: a root-only folder) | path (a bare name
#            found only through the job's own PATH) | empty (no keys) | bad
#            (unreadable or not a plist)
# LB_ROOT moves the two system folders and /Users (the tests point it into
# their folder).
LB_ROOT=""
lb_read() {
    local dom dir f label prog off on off_sys off_gui on_sys on_gui pd_sys pd_gui state user
    LB_DOM=(); LB_LABEL=(); LB_PROG=(); LB_FILE=(); LB_STATE=()
    # 13+ prints "=> disabled" / "=> enabled", 10.15–12 print "=> true" / "=> false".
    pd_sys=$(launchctl print-disabled system 2>/dev/null)
    pd_gui=$(launchctl print-disabled "gui/$(id -u)" 2>/dev/null)
    off_sys=$(sed -nE 's/^[[:space:]]*"(.*)" => (disabled|true)$/\1/p' <<< "$pd_sys")
    off_gui=$(sed -nE 's/^[[:space:]]*"(.*)" => (disabled|true)$/\1/p' <<< "$pd_gui")
    # An override set by `launchctl enable` beats the plist's Disabled key.
    on_sys=$(sed -nE 's/^[[:space:]]*"(.*)" => (enabled|false)$/\1/p' <<< "$pd_sys")
    on_gui=$(sed -nE 's/^[[:space:]]*"(.*)" => (enabled|false)$/\1/p' <<< "$pd_gui")

    for dom in daemon agent user; do
        case "$dom" in
            daemon) dir="$LB_ROOT/Library/LaunchDaemons" ;;
            agent)  dir="$LB_ROOT/Library/LaunchAgents" ;;
            user)   dir="$HOME/Library/LaunchAgents" ;;
        esac
        for f in "$dir"/*.plist; do
            [[ -f "$f" ]] || continue
            if ! plutil -lint -s "$f" >/dev/null 2>&1; then
                LB_DOM[${#LB_DOM[@]}]="$dom"; LB_LABEL[${#LB_LABEL[@]}]=""
                LB_PROG[${#LB_PROG[@]}]=""; LB_FILE[${#LB_FILE[@]}]="$f"
                LB_STATE[${#LB_STATE[@]}]=bad
                continue
            fi
            label=$(/usr/libexec/PlistBuddy -c 'Print :Label' "$f" 2>/dev/null)
            prog=$(/usr/libexec/PlistBuddy -c 'Print :Program' "$f" 2>/dev/null) \
                || prog=$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "$f" 2>/dev/null)
            LB_DOM[${#LB_DOM[@]}]="$dom"
            LB_LABEL[${#LB_LABEL[@]}]="$label"
            LB_PROG[${#LB_PROG[@]}]="$prog"
            LB_FILE[${#LB_FILE[@]}]="$f"
            off="$off_gui"; on="$on_gui"
            [[ "$dom" == daemon ]] && { off="$off_sys"; on="$on_sys"; }
            if [[ -z "$label" && -z "$prog" ]]; then
                state=empty
            elif [[ -n "$label" ]] && grep -qxF -- "$label" <<< "$off"; then
                state=off
            elif [[ "$(/usr/libexec/PlistBuddy -c 'Print :Disabled' "$f" 2>/dev/null)" == true ]] \
                && ! { [[ -n "$label" ]] && grep -qxF -- "$label" <<< "$on"; }; then
                state=off
            elif [[ -n "$prog" ]]; then
                lb_prog_exists "$prog"
                case $? in
                    0) state=ok ;;
                    2) state=unknown ;;
                    3) state=path ;;
                    4) state=away ;;
                    *) state=missing ;;
                esac
                # A job of the whole Mac runs as root unless it names a user, an
                # agent only at the login window (man launchctl, LoginWindow).
                # A bare name was found in macOS's own folders.
                if [[ "$state" == ok && "$prog" == /* ]]; then
                    user="$dom"
                    case "$dom" in
                        daemon) user=$(/usr/libexec/PlistBuddy -c 'Print :UserName' "$f" 2>/dev/null) ;;
                        agent)  [[ "$(/usr/libexec/PlistBuddy -c 'Print :LimitLoadToSessionType' "$f" 2>/dev/null)" == *LoginWindow* ]] && user=root ;;
                    esac
                    [[ "${user:-root}" == root ]] && lb_open "$prog" && state=open
                fi
            else
                state=ok
            fi
            LB_STATE[${#LB_STATE[@]}]="$state"
        done
    done
    return 0
}

# days_since <epoch seconds> — whole days until now
days_since() {
    local now
    now=$(date +%s)
    printf '%s' $(( (now - $1) / 86400 ))
}

# fmt_day <epoch seconds> — "27/11/2026"
fmt_day() { date -r "$1" '+%d/%m/%Y' 2>/dev/null; }

# ---------------------------------------------------------------- Time Machine
# TM_DEST[] "kind|name" per destination; TM_AUTO 1/0/""; TM_RUNNING 1/0;
# TM_FDA 0 when the preferences exist but macOS refuses to let us read them
# (the terminal has no Full Disk Access and cfprefsd did not give them either):
# the last date is then unknown.
# TM_PCT; TM_LAST epoch of the newest backup in SnapshotDates (the list
# Time Machine keeps in its preferences), "" when none; TM_LOCAL local snapshots.
# `tmutil latestbackup` is not used: it tries to mount the destination and
# needs root and Full Disk Access.
TM_PLIST=/Library/Preferences/com.apple.TimeMachine.plist
tm_read() {
    local out line name="" kind="" xml d e

    TM_DEST=()
    out=$(tmutil destinationinfo 2>/dev/null)
    while IFS= read -r line; do
        line="${line#> }"               # the destination in use may be marked
        case "$line" in
            Name*:*) name="${line#*: }" ;;
            Kind*:*) kind="${line#*: }" ;;
            ====*)
                [[ -n "$name$kind" ]] && TM_DEST[${#TM_DEST[@]}]="$kind|$name"
                name=""; kind="" ;;
        esac
    done <<< "$out"
    [[ -n "$name$kind" ]] && TM_DEST[${#TM_DEST[@]}]="$kind|$name"

    out=$(tmutil status 2>/dev/null)
    TM_RUNNING=0
    grep -q 'Running = 1' <<< "$out" && TM_RUNNING=1
    # Percent is -1 while a backup is being prepared.
    TM_PCT=$(awk -F' = ' '/ Percent = / { gsub(/[";]/, "", $2); if ($2 >= 0) printf "%d", $2 * 100; exit }' <<< "$out")

    # The preferences are readable by everyone, but macOS privacy protection
    # refuses the file to a terminal without Full Disk Access. cfprefsd reads
    # it for us (`defaults export`, LOCAL 13.2); plutil is the fallback when
    # that fails or a destination exists but the dates did not come through.
    # When that is refused, settings that list the destinations count as read:
    # without dates, no finished backup is recorded in them.
    TM_FDA=1; TM_AUTO=""; TM_LAST=""; xml=""
    if [[ -e "$TM_PLIST" ]]; then
        xml=$(defaults export "${TM_PLIST%.plist}" - 2>/dev/null)
        if [[ "$xml" != *"<plist"* ]] \
            || { (( ${#TM_DEST[@]} > 0 )) && [[ "$xml" != *"<key>SnapshotDates</key>"* ]]; }; then
            if d=$(plutil -convert xml1 -o - "$TM_PLIST" 2>/dev/null); then
                xml="$d"
            elif [[ "$xml" != *"<key>Destinations</key>"* ]]; then
                xml=""; TM_FDA=0
            fi
        fi
    fi
    if [[ -n "$xml" ]]; then
        TM_AUTO=$(awk '/<key>AutoBackup<\/key>/ { getline; if (/<true\/>/) print 1; else if (/<false\/>/) print 0; exit }' <<< "$xml")
        # Dates are ISO 8601 in UTC, so the largest string is the newest.
        d=$(awk '
            /<key>SnapshotDates<\/key>/ { in_list = 1; next }
            in_list && /<\/array>|<array\/>/ { in_list = 0 }
            in_list && /<date>/ {
                gsub(/.*<date>|<\/date>.*/, "")
                if ($0 > best) best = $0
            }
            END { print best }' <<< "$xml")
        if [[ "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]]; then
            e=$(TZ=UTC date -j -f '%Y-%m-%dT%H:%M:%SZ' "$d" +%s 2>/dev/null)
            [[ "$e" =~ ^[0-9]+$ ]] && TM_LAST="$e"
        fi
    fi

    TM_LOCAL=$(tmutil listlocalsnapshots / 2>/dev/null | grep -c 'com.apple.TimeMachine')
    return 0
}

# ---------------------------------------------------------------- app architectures
# Research: docs/research/verification/rosetta_readiness.md.
# arch_kind <file> — uni | arm | intel | old, or nothing when it is not a
# Mach-O program; 1 when it cannot be opened or `file` printed nothing at all
# (it failed). `file -bL` follows a link (Homebrew links into its
# Cellar). `file` is used, not `lipo`: lipo is an xcrun shim that asks to
# install the Command Line Tools on a Mac without them.
arch_kind() {
    local desc
    { : < "$1"; } 2>/dev/null || return 1
    desc=$(file -bL "$1" 2>/dev/null | head -1)
    [[ -n "$desc" ]] || return 1
    case "$desc" in
        Mach-O*arm64*x86_64*|Mach-O*x86_64*arm64*) printf uni ;;
        Mach-O*arm64*)                             printf arm ;;
        Mach-O*x86_64*)                            printf intel ;;
        Mach-O*i386*|Mach-O*ppc*)                  printf old ;;
    esac
}

# apps_find [dir...] — APP_ALL[] the app bundles in the folders (/Applications
# and ~/Applications), down to three sub-folders, links followed, an app
# reached twice only once. Bundles are not descended into. SCAN_DENIED[] gets
# what could not be read.
apps_find() {
    local d p a dirs=()
    (( $# > 0 )) || set -- /Applications "$HOME/Applications"
    APP_ALL=()
    for d in "$@"; do
        if ! scan_dir_ok "$d"; then SCAN_DENIED[${#SCAN_DENIED[@]}]="$d"
        elif [[ -d "$d" ]]; then dirs[${#dirs[@]}]="$d"
        fi
    done
    (( ${#dirs[@]} > 0 )) || return 0
    while IFS= read -r -d '' p; do
        if [[ ! -d "$p" ]]; then      # a broken link
            scan_dir_ok "$p" || SCAN_DENIED[${#SCAN_DENIED[@]}]="$p"
            continue
        fi
        for a in ${APP_ALL[@]+"${APP_ALL[@]}"}; do [[ "$a" -ef "$p" ]] && continue 2; done
        APP_ALL[${#APP_ALL[@]}]="$p"
    done < <(find -L "${dirs[@]}" -maxdepth 4 \( -type d -name '*.app' -prune -o -type l \) -print0 2>/dev/null | sort -zf)
    # Once more for the folders find could not read: "find: <path>: <reason>".
    while IFS= read -r p; do
        p="${p#find: }"; SCAN_DENIED[${#SCAN_DENIED[@]}]="${p%: *}"
    done < <(find -L "${dirs[@]}" -maxdepth 4 -type d -name '*.app' -prune 2>&1 > /dev/null)
    return 0
}

# apps_scan [dir...] — of the apps in apps_find's folders: APP_INTEL[] those
# with Intel code only, APP_OLD[] 32-bit apps that cannot run since 10.15,
# APP_UNI / APP_ARM counts.
apps_scan() {
    local app exe k
    APP_INTEL=(); APP_OLD=(); APP_UNI=0; APP_ARM=0
    apps_find "$@"
    for app in ${APP_ALL[@]+"${APP_ALL[@]}"}; do
        # PlistBuddy prints some of its errors on stdout.
        exe=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist" 2>/dev/null) || exe=""
        if [[ -z "$exe" || ! -f "$app/Contents/MacOS/$exe" ]]; then
            bundle_ok "$app" "$exe" || SCAN_DENIED[${#SCAN_DENIED[@]}]="$app"
            continue
        fi
        k=$(arch_kind "$app/Contents/MacOS/$exe") || SCAN_NOREAD=$(( SCAN_NOREAD + 1 ))
        case "$k" in
            uni)   APP_UNI=$(( APP_UNI + 1 )) ;;
            arm)   APP_ARM=$(( APP_ARM + 1 )) ;;
            intel) APP_INTEL[${#APP_INTEL[@]}]="$app" ;;
            old)   APP_OLD[${#APP_OLD[@]}]="$app" ;;
        esac
    done
    return 0
}

# A folder with more entries than this is not read to the end (SCAN_CUT).
# SCAN_NOREAD counts programs that could not be read.
SCAN_MAX=2000
SCAN_DENIED=(); SCAN_CUT=0; SCAN_NOREAD=0

# scan_dir_ok <path> — 0 when the folder can be read or is truly missing;
# 1 when it is there but cannot be read (permissions, privacy settings), or
# when that is not known: a folder above it cannot be searched, or a link
# leads to a disk that is not attached.
scan_dir_ok() {
    local p="$1" t n=0
    [[ -e "$p" ]] && { [[ -x "$p" ]] && ls "$p" > /dev/null 2>&1; return; }
    # Up to the nearest folder that is there; a broken link goes on from where
    # it points (8 times at most: links can form a ring).
    while [[ "$p" == */* && ! -e "$p" ]]; do
        if [[ -L "$p" ]] && (( n++ < 8 )); then
            t=$(readlink "$p")
            [[ "$t" == /* ]] || t="${p%/*}/$t"
            p="$t"
        else
            p="${p%/*}"
        fi
    done
    [[ "$p" -ef /Volumes ]] && return 1
    [[ -z "$p" || ! -d "$p" || -x "$p" ]]
}

# bundle_ok <bundle> [program] — why no program was found in a bundle: 0 when
# it has none, 1 when its Info.plist, or the program named there, cannot be
# read, or when that is not known (scan_dir_ok).
bundle_ok() {
    local p="$1/Contents/Info.plist"
    [[ -n "$2" ]] && p="$1/Contents/MacOS/$2"
    if [[ -f "$p" ]]; then { : < "$p"; } 2>/dev/null; else scan_dir_ok "$p"; fi
}

# plugins_scan <dir...> — the bundles in each folder and in its sub-folders
# one level down (a maker's folder, as in VST3/<maker>/x.vst3), links
# followed (a plug-in folder moved to another disk): PLUG_INTEL[] those
# with Intel code only, PLUG_N how many have a program. SCAN_DENIED[]
# what could not be read, SCAN_CUT=1 when a folder held more than
# SCAN_MAX entries. A bundle's own Contents is not descended into.
plugins_scan() {
    local d b exe k n
    PLUG_INTEL=(); PLUG_N=0
    for d in "$@"; do
        scan_dir_ok "$d" || { SCAN_DENIED[${#SCAN_DENIED[@]}]="$d"; continue; }
        n=0
        while IFS= read -r -d '' b; do
            n=$(( n + 1 ))
            (( n > SCAN_MAX )) && { SCAN_CUT=1; break; }
            if [[ ! -e "$b/Contents" ]]; then
                scan_dir_ok "$b" || SCAN_DENIED[${#SCAN_DENIED[@]}]="$b"
                continue
            fi
            exe=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$b/Contents/Info.plist" 2>/dev/null) || exe=""
            if [[ -z "$exe" || "$exe" == */* || ! -f "$b/Contents/MacOS/$exe" ]]; then
                bundle_ok "$b" "$exe" || SCAN_DENIED[${#SCAN_DENIED[@]}]="$b"
                continue
            fi
            PLUG_N=$(( PLUG_N + 1 ))
            k=$(arch_kind "$b/Contents/MacOS/$exe") || SCAN_NOREAD=$(( SCAN_NOREAD + 1 ))
            [[ "$k" == intel ]] && PLUG_INTEL[${#PLUG_INTEL[@]}]="$b"
        done < <(find -L "$d" -mindepth 1 -maxdepth 2 -type d -name Contents -prune -o \( -type d -o -type l \) -print0 2>/dev/null)
    done
    return 0
}

# tools_scan <dir> — the programs directly in a folder such as
# /usr/local/bin, links followed (the folder itself too): TOOL_INTEL[] those with Intel code only,
# TOOL_N how many are Mach-O programs. Shares SCAN_DENIED and SCAN_CUT.
tools_scan() {
    local p k n=0
    TOOL_INTEL=(); TOOL_N=0
    scan_dir_ok "$1" || { SCAN_DENIED[${#SCAN_DENIED[@]}]="$1"; return 0; }
    while IFS= read -r -d '' p; do
        n=$(( n + 1 ))
        (( n > SCAN_MAX )) && { SCAN_CUT=1; break; }
        if [[ ! -e "$p" ]]; then      # a broken link
            scan_dir_ok "$p" || SCAN_DENIED[${#SCAN_DENIED[@]}]="$p"
            continue
        fi
        [[ -f "$p" && -x "$p" ]] || continue
        k=$(arch_kind "$p") || { SCAN_NOREAD=$(( SCAN_NOREAD + 1 )); continue; }
        [[ -n "$k" ]] || continue
        TOOL_N=$(( TOOL_N + 1 ))
        [[ "$k" == intel ]] && TOOL_INTEL[${#TOOL_INTEL[@]}]="$p"
    done < <(find -H "$1" -mindepth 1 -maxdepth 1 \( -type f -o -type l \) -print0 2>/dev/null)
    return 0
}

# rosetta_installed — 0 when Rosetta 2 is installed (Apple silicon)
ROSETTA_LIB=/Library/Apple/usr/libexec/oah/libRosettaRuntime
rosetta_installed() { [[ -e "$ROSETTA_LIB" ]]; }

# ---------------------------------------------------------------- network details
# ni_read — after net_read. NI_DNS[] the servers macOS uses for the main
# connection (the scoped resolver of NET_IF: the first resolvers can be a VPN's
# "Supplemental" ones, which only answer for some domains); NI_PORTS[]
# "device|port|ip" for every port with an address; NI_VPN[] connected VPNs;
# NI_PROXY "HTTP HTTPS …" or ""; NI_HOSTS lines added to /etc/hosts.
ni_read() {
    local line dev port ip k v
    NI_DNS=(); NI_PORTS=(); NI_VPN=(); NI_PROXY=""
    if [[ -n "${NET_IF:-}" ]]; then
        while read -r v; do
            NI_DNS[${#NI_DNS[@]}]="$v"
        done < <(scutil --dns 2>/dev/null | awk -v ifn="($NET_IF)" '
            /^DNS configuration \(for scoped queries\)/ { scoped = 1 }
            scoped && /^resolver #/ { n = 0; delete ns }
            scoped && /nameserver\[/ { ns[++n] = $3 }
            scoped && /if_index/ && index($0, ifn) { for (i = 1; i <= n; i++) print ns[i]; exit }')
    fi
    # A full-tunnel VPN has no scoped resolver: use the first default one.
    if (( ${#NI_DNS[@]} == 0 )); then
        while read -r v; do
            NI_DNS[${#NI_DNS[@]}]="$v"
        done < <(scutil --dns 2>/dev/null | awk '
            /^resolver #/ { if (n && !supp) exit; n = 0; supp = 0; delete ns }
            /nameserver\[/ { ns[++n] = $3 }
            /flags.*Supplemental/ { supp = 1 }
            /^$/ && n && !supp { for (i = 1; i <= n; i++) print ns[i]; exit }')
    fi

    while IFS='|' read -r dev port; do
        ip=$(ipconfig getifaddr "$dev" 2>/dev/null)
        [[ -n "$ip" ]] && NI_PORTS[${#NI_PORTS[@]}]="$dev|$port|$ip"
    done < <(networksetup -listallhardwareports 2>/dev/null \
        | awk '/^Hardware Port:/ { p = substr($0, 16) } /^Device:/ { print $2 "|" p }')

    while IFS= read -r line; do
        [[ "$line" =~ \"([^\"]+)\" ]] && NI_VPN[${#NI_VPN[@]}]="${BASH_REMATCH[1]}"
    done < <(scutil --nc list 2>/dev/null | grep '(Connected)')

    while read -r k _ v; do
        [[ "$v" == 1 ]] || continue
        case "$k" in
            HTTPEnable)               NI_PROXY+=" HTTP" ;;
            HTTPSEnable)              NI_PROXY+=" HTTPS" ;;
            SOCKSEnable)              NI_PROXY+=" SOCKS" ;;
            ProxyAutoConfigEnable)    NI_PROXY+=" PAC" ;;
            ProxyAutoDiscoveryEnable) NI_PROXY+=" WPAD" ;;
        esac
    done < <(scutil --proxy 2>/dev/null)
    NI_PROXY="${NI_PROXY# }"

    # Lines other than the three macOS ships with.
    NI_HOSTS=$(grep -vE '^[[:space:]]*(#|$)' /etc/hosts 2>/dev/null \
        | grep -vcE '^[[:space:]]*(127\.0\.0\.1[[:space:]]+localhost|255\.255\.255\.255[[:space:]]+broadcasthost|::1[[:space:]]+localhost|fe80::1%lo0[[:space:]]+localhost)[[:space:]]*$')
    [[ "$NI_HOSTS" =~ ^[0-9]+$ ]] || NI_HOSTS=0
    return 0
}

# nq_parse <file> — networkQuality's own summary: NQ_UP NQ_DOWN (Mbps),
# NQ_RPM, NQ_LEVEL (Low/Medium/High), NQ_IDLE (ms). Parsed from the text
# summary because its level is the only rating Apple gives (Apple 101942
# publishes no thresholds).
nq_parse() {
    local text d=0123456789
    text=$(sed $'s/\033\\[[0-9;]*[A-Za-z]//g' "$1" | tr '\r' '\n')
    # Progress lines come first; the summary holds the final numbers.
    [[ "$text" == *"==== SUMMARY ===="* ]] && text="${text##*==== SUMMARY ====}"
    # Capacity in Mbps whatever unit is printed (newer releases use Gbps).
    NQ_UP=$(awk -F': *' '/^(Uplink|Upload) capacity:/ { nq_mbps($2) } function nq_mbps(s,  v) {
        v = s + 0; if (s ~ /Gbps/) v *= 1000; else if (s ~ /Kbps/) v /= 1000; printf (v < 10 ? "%.1f" : "%.0f"), v; exit }' <<< "$text")
    NQ_DOWN=$(awk -F': *' '/^(Downlink|Download) capacity:/ { nq_mbps($2) } function nq_mbps(s,  v) {
        v = s + 0; if (s ~ /Gbps/) v *= 1000; else if (s ~ /Kbps/) v /= 1000; printf (v < 10 ? "%.1f" : "%.0f"), v; exit }' <<< "$text")
    NQ_LEVEL=""; NQ_RPM=""; NQ_IDLE=""
    # 13: "Responsiveness: Low (189 RPM)"; 15.6: "… High 53.144 milliseconds | 1129 RPM".
    # A time over 1000 ms is printed in seconds: "Low (15.000 seconds | 4 RPM)".
    [[ "$text" =~ Responsiveness:\ ([A-Za-z]+)[^$d]*([$d.]+\ (milli)?seconds\ \|\ *)?([$d]+)\ RPM ]] \
        && { NQ_LEVEL="${BASH_REMATCH[1]}"; NQ_RPM="${BASH_REMATCH[4]}"; }
    # Cut, not printf: printf follows the locale's decimal comma. Seconds have
    # three decimals: without the point they are milliseconds.
    if [[ "$text" =~ Idle\ Latency:\ ([$d]+)\.([$d]{3})\ seconds ]]; then
        NQ_IDLE=$(( 10#${BASH_REMATCH[1]}${BASH_REMATCH[2]} ))
    elif [[ "$text" =~ Idle\ Latency:\ ([$d]+)[$d.]*\ milliseconds ]]; then
        NQ_IDLE="${BASH_REMATCH[1]}"
    fi
    return 0
}

# ---------------------------------------------------------------- diagnostic reports
# cr_kind <path> — "kind process", or nothing for reports we skip. File names
# carry the user name, so only the process part is kept, and nothing when the
# name has no recognisable date. On 13 disk-write and other resource reports
# are plain .diag files: their "Event:" line says which. .ips files say what
# they are in bug_type (309 and 109 crashes, 210 panic).
cr_kind() {
    local base="${1##*/}" kind="" proc ev bt
    case "$base" in
        *.panic|panic-*|Kernel*.ips) kind=panic ;;
        JetsamEvent*)                kind=memory ;;
        *.cpu_resource.diag)         kind=cpu ;;
        *.wakeups_resource.diag)     kind=wakeups ;;
        *.diskwrites_resource.diag)  kind=disk ;;
        *.hang|*.spin)               kind=hang ;;
        *.crash)                     kind=crash ;;
        *.ips)
            bt=$(head -n 1 "$1" 2>/dev/null | grep -o '"bug_type":"[0-9]*"' | head -1)
            case "$bt" in
                *'"309"'|*'"109"') kind=crash ;;
                *'"210"')          kind=panic ;;
            esac ;;
        *.diag)
            ev=$(head -n 60 "$1" 2>/dev/null | awk -F': *' '/^Event:/ { print $2; exit }')
            case "$ev" in
                "disk writes") kind=disk ;;
                "cpu usage")   kind=cpu ;;
                wakeups)       kind=wakeups ;;
            esac ;;
    esac
    [[ -n "$kind" ]] || return 0
    [[ "$base" =~ ^(.+)[-_][0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6} ]] || return 0
    proc="${BASH_REMATCH[1]}"
    printf '%s %s\n' "$kind" "$proc"
}

# cr_read [days] — reports from the last N days (default 30) in the system and
# user DiagnosticReports folders, read without sudo. CR_LINES[] "kind count
# process", most frequent first; kinds: panic crash hang memory cpu wakeups
# disk. CR_PANIC[] "epoch|reason" per kernel panic, newest first.
# CR_SYS_OK 0 when the system folder cannot be read (it is admin-only).
cr_read() {
    local days="${1:-30}" f line
    local -a dirs=(/Library/Logs/DiagnosticReports "$HOME/Library/Logs/DiagnosticReports")
    CR_LINES=(); CR_PANIC=(); CR_SYS_OK=1
    [[ -r "${dirs[0]}" && -x "${dirs[0]}" ]] || CR_SYS_OK=0
    while IFS= read -r line; do
        CR_LINES[${#CR_LINES[@]}]="$line"
    done < <(find "${dirs[@]}" -maxdepth 1 -type f -mtime "-$days" 2>/dev/null \
        | while IFS= read -r f; do cr_kind "$f"; done \
        | sort | uniq -c | sort -rn \
        | awk '{ c = $1; k = $2; $1 = ""; $2 = ""; sub(/^ +/, ""); print k, c, $0 }')

    while IFS= read -r line; do
        CR_PANIC[${#CR_PANIC[@]}]="$line"
    done < <(find "${dirs[@]}" -maxdepth 1 -type f -mtime "-$days" \
        \( -name '*.panic' -o -name 'panic-*' -o -name '*.ips' \) 2>/dev/null \
        | while IFS= read -r f; do
            [[ "$(cr_kind "$f")" == panic\ * ]] || continue
            # What follows "panic(cpu 0 caller 0x…): ", often in quotes. In a
            # JSON report the line ends at a literal \n, with \" and \/ in it.
            # No more than 255 characters: a report without a \n is one line.
            printf '%s|%s\n' "$(stat -f %m "$f" 2>/dev/null)" \
                "$(LC_ALL=C grep -ao 'panic(cpu.\{0,255\}' "$f" 2>/dev/null | head -1 \
                    | LC_ALL=C sed -e 's/\\n.*//' -e 's|\\\(["/]\)|\1|g' -e 's/^panic([^)]*): *//')"
        done | LC_ALL=C sort -t'|' -k1,1nr)
    return 0
}

# ---------------------------------------------------------------- Electron on macOS 26
# el_scan [dir...] — Electron apps whose framework still overrides AppKit's
# private _cornerMask, which makes WindowServer use the GPU heavily on macOS
# 26.0 and 26.1 (electron#48311). Checked by content: the version alone gives
# false alarms (an old Electron 22 app has no _cornerMask, LOCAL). EL_BAD[]
# "name|version", EL_FIXED (Electron apps without it).
el_scan() {
    local app fw ver
    EL_BAD=(); EL_FIXED=0
    # The folders apps_scan reads; what cannot be read goes to SCAN_DENIED and
    # SCAN_NOREAD.
    SCAN_DENIED=(); SCAN_CUT=0; SCAN_NOREAD=0
    apps_find "$@"
    for app in ${APP_ALL[@]+"${APP_ALL[@]}"}; do
        fw="$app/Contents/Frameworks/Electron Framework.framework"
        if [[ ! -f "$fw/Electron Framework" ]]; then
            scan_dir_ok "$fw/Electron Framework" || SCAN_DENIED[${#SCAN_DENIED[@]}]="$app"
            continue
        fi
        grep -aqF _cornerMask "$fw/Electron Framework" 2>/dev/null
        case $? in
            0)  ver=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$fw/Resources/Info.plist" 2>/dev/null) || ver=""
                app="${app##*/}"
                EL_BAD[${#EL_BAD[@]}]="${app%.app}|$ver" ;;
            1)  EL_FIXED=$(( EL_FIXED + 1 )) ;;
            *)  SCAN_NOREAD=$(( SCAN_NOREAD + 1 )) ;;
        esac
    done
    return 0
}

# ---------------------------------------------------------------- Wi-Fi (wdutil)
# wf_parse <file> — the WIFI section of `sudo wdutil info` only: the other
# sections hold Bluetooth device names (often with the user's name) and MAC
# addresses, which are never read. WF_POWER WF_SSID WF_SEC WF_PHY WF_BAND
# (2.4 / 5 / 6) WF_CH WF_WIDTH (MHz) WF_RSSI WF_NOISE (dBm) WF_RATE (Mbps)
# WF_NSS; empty when absent.
wf_parse() {
    local k v ch
    WF_POWER=""; WF_SSID=""; WF_SEC=""; WF_PHY=""; WF_BAND=""; WF_CH=""; WF_WIDTH=""
    WF_RSSI=""; WF_NOISE=""; WF_RATE=""; WF_NSS=""
    while IFS='|' read -r k v; do
        v="${v//[[:cntrl:]]/?}"   # as in net_read
        case "$k" in
            Power)      WF_POWER="${v%% *}" ;;
            SSID)       WF_SSID="$v" ;;
            Security)   WF_SEC="$v" ;;
            "PHY Mode") WF_PHY="$v" ;;
            RSSI)       [[ "$v" =~ ^(-?[0-9]+) ]] && WF_RSSI="${BASH_REMATCH[1]}" ;;
            Noise)      [[ "$v" =~ ^(-?[0-9]+) ]] && WF_NOISE="${BASH_REMATCH[1]}" ;;
            "Tx Rate")  [[ "$v" =~ ^([0-9]+) ]] && WF_RATE="${BASH_REMATCH[1]}" ;;
            NSS)        [[ "$v" =~ ^([0-9]+)$ ]] && WF_NSS="$v" ;;
            Channel)    ch="$v" ;;
        esac
    done < <(awk '
        /^[A-Z][A-Z0-9 ]*$/ { sec = $0; next }
        sec == "WIFI" && /^ +[^ :][^:]*: / {
            k = $0; sub(/^ +/, "", k); sub(/ *: .*/, "", k)
            v = $0; sub(/^[^:]*: */, "", v); sub(/ +$/, "", v)
            print k "|" v }' "$1")
    # "5g48 (160 MHz, Active)"
    if [[ "${ch:-}" =~ ^([0-9])g([0-9]+)(\ \(([0-9]+)\ MHz)? ]]; then
        WF_BAND="${BASH_REMATCH[1]}"; WF_CH="${BASH_REMATCH[2]}"; WF_WIDTH="${BASH_REMATCH[4]}"
        [[ "$WF_BAND" == 2 ]] && WF_BAND=2.4
    fi
    return 0
}
