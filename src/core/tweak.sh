# shellcheck shell=bash
# tweak.sh — Interface switches: one `defaults` key each, the value macopt
# wants, and the value it had before, kept for undo. No sudo and no UI, so
# other screens (Quick optimize) can use it too.
#
#   tw_get <id>          the current value: 1|0, a number, a word, absent
#                        (never set), or ? (not understood: left alone)
#   tw_ok <id>           0 when this Mac can use the switch, else REQ_WHY
#   tw_needed <id>       0 when usable and not yet as wanted; 1 when not
#                        (a duration already at or under the wanted value
#                        counts as done); 2 when the value is not understood
#   tw_set <id> [value]  keep the original (first change only), write the
#                        wanted value (or <value>; absent = delete), read it
#                        back. Prints why it failed. Safe inside task_run.
#   tw_saved <id>        0 when an original is kept
#   tw_restore <id>      put the original back (delete it when it was
#                        absent), read it back, forget it
#   tw_pend <id>         after a change, in the main shell (not task_run):
#                        what has to restart goes to TW_PENDING (killall
#                        names), what the user has to do to TW_LATER
#                        (apps: reopen them, logout, ua: may need a logout;
#                        also window tiling, whose effect is not known), and
#                        the label of a switch a configuration profile sets
#                        too to TW_MANAGED
#   TW_REC               the recommended ids: Dock and animation speed-ups
#   tw_ids <part>...     the ids of those parts, in screen order
# Changes are run through screens/ui.sh: tw_steps <set|default|restore|to>
# <id>... runs one task_run step per switch, then each TW_PENDING restart
# (killall) once, also as a task_run step. Nothing here restarts anything.
#
# Each row: part|id|domain|key|type|wanted|allow|requires|after|rec|label
#   type    bool | float (seconds) | int | string
#   allow   int: "min max [from-min from-max]"; float: "from-min from-max";
#           string: every value understood. from-: the narrower range a
#           value from a settings profile must keep to (tw_valid_from)
#   after   Dock | Finder | SystemUIServer (restarted) | apps | logout | ua
#   rec     q: recommended here and in Quick optimize; s: on its screen only
# The original is saved as tw.<id>: absent, or the value as tw_get prints it.
# A domain written host:<domain> is that domain for this Mac only (ByHost),
# read and written with `defaults -currentHost`. Such a value is tied to the
# Mac's hardware UUID, so it never belongs in a file made for another Mac.
TW_ROWS=(
    "anim|dock.expose-animation-duration|com.apple.dock|expose-animation-duration|float|0.1|0 5|upto:15|Dock|-|K_an_expose"
    "anim|dock.springboard-show-duration|com.apple.dock|springboard-show-duration|float|0.1|0 5|upto:15|Dock|q|K_an_lp_show"
    "anim|dock.springboard-hide-duration|com.apple.dock|springboard-hide-duration|float|0.1|0 5|upto:15|Dock|q|K_an_lp_hide"
    "anim|g.NSAutomaticWindowAnimationsEnabled|NSGlobalDomain|NSAutomaticWindowAnimationsEnabled|bool|0||upto:15|apps|q|K_an_win"
    "anim|g.NSWindowResizeTime|NSGlobalDomain|NSWindowResizeTime|float|0.001|0 5|upto:15|apps|q|K_an_resize"
    "anim|ua.reduceMotion|com.apple.universalaccess|reduceMotion|bool|1|||ua|-|K_an_motion"
    "anim|ua.reduceTransparency|com.apple.universalaccess|reduceTransparency|bool|1|||ua|-|K_an_transp"

    "dock|dock.autohide|com.apple.dock|autohide|bool|1|||Dock|-|K_dk_autohide"
    "dock|dock.autohide-delay|com.apple.dock|autohide-delay|float|0|0 5||Dock|q|K_dk_delay"
    "dock|dock.autohide-time-modifier|com.apple.dock|autohide-time-modifier|float|0.15|0 5||Dock|q|K_dk_speed"
    "dock|dock.mineffect|com.apple.dock|mineffect|string|scale|genie scale suck||Dock|q|K_dk_min"
    "dock|dock.launchanim|com.apple.dock|launchanim|bool|0|||Dock|q|K_dk_launch"
    "dock|dock.show-recents|com.apple.dock|show-recents|bool|0|||Dock|-|K_dk_recents"

    "glass|g.com.apple.SwiftUI.DisableSolarium|NSGlobalDomain|com.apple.SwiftUI.DisableSolarium|bool|1||min:2600|apps|-|K_gl_flag"

    "finder|g.AppleShowAllExtensions|NSGlobalDomain|AppleShowAllExtensions|bool|1|||Finder|s|K_fd_ext"
    "finder|finder.FXEnableExtensionChangeWarning|com.apple.finder|FXEnableExtensionChangeWarning|bool|0|||Finder|-|K_fd_extwarn"
    "finder|finder.ShowPathbar|com.apple.finder|ShowPathbar|bool|1|||Finder|s|K_fd_path"
    "finder|finder.ShowStatusBar|com.apple.finder|ShowStatusBar|bool|1|||Finder|s|K_fd_status"
    "finder|finder._FXSortFoldersFirst|com.apple.finder|_FXSortFoldersFirst|bool|1|||Finder|s|K_fd_folders"
    "finder|finder.FXDefaultSearchScope|com.apple.finder|FXDefaultSearchScope|string|SCcf|SCcf SCsp SCev||Finder|s|K_fd_search"
    "finder|finder.AppleShowAllFiles|com.apple.finder|AppleShowAllFiles|bool|1|||Finder|-|K_fd_hidden"
    "shot|shot.disable-shadow|com.apple.screencapture|disable-shadow|bool|1|||SystemUIServer|-|K_fd_shadow"
    "shot|shot.show-thumbnail|com.apple.screencapture|show-thumbnail|bool|0|||SystemUIServer|-|K_fd_thumb"
    "shot|shot.type|com.apple.screencapture|type|string|jpg|png jpg jpeg pdf tiff gif heic bmp PNG JPG JPEG||SystemUIServer|-|K_fd_jpg"
    "kb|g.KeyRepeat|NSGlobalDomain|KeyRepeat|int|2|0 300 2 120||logout|-|K_fd_repeat"
    "kb|g.InitialKeyRepeat|NSGlobalDomain|InitialKeyRepeat|int|15|0 300 15 120||logout|-|K_fd_delay"
    "kb|g.ApplePressAndHoldEnabled|NSGlobalDomain|ApplePressAndHoldEnabled|bool|0|||logout|-|K_fd_hold"
    # Typing and windows: preferences, never recommended. Research:
    # docs/research/verification/text_windows.md. Absent = on, except
    # expose-group-apps (absent = off). Tiling keys came with macOS 15 (top
    # edge 15.1); expose-group-apps has no source before 11. Whether macOS
    # applies a tiling key at once is not known (ua: log out if not seen).
    "text|g.NSAutomaticQuoteSubstitutionEnabled|NSGlobalDomain|NSAutomaticQuoteSubstitutionEnabled|bool|0|||apps|-|K_tx_quote"
    "text|g.NSAutomaticDashSubstitutionEnabled|NSGlobalDomain|NSAutomaticDashSubstitutionEnabled|bool|0|||apps|-|K_tx_dash"
    "text|g.NSAutomaticSpellingCorrectionEnabled|NSGlobalDomain|NSAutomaticSpellingCorrectionEnabled|bool|0|||apps|-|K_tx_spell"
    "text|g.NSAutomaticCapitalizationEnabled|NSGlobalDomain|NSAutomaticCapitalizationEnabled|bool|0|||apps|-|K_tx_caps"
    "text|g.NSAutomaticPeriodSubstitutionEnabled|NSGlobalDomain|NSAutomaticPeriodSubstitutionEnabled|bool|0|||apps|-|K_tx_period"

    "windows|wm.EnableTilingByEdgeDrag|com.apple.WindowManager|EnableTilingByEdgeDrag|bool|0||min:1500|ua|-|K_wn_edge"
    "windows|wm.EnableTopTilingByEdgeDrag|com.apple.WindowManager|EnableTopTilingByEdgeDrag|bool|0||min:1501|ua|-|K_wn_top"
    "windows|wm.EnableTilingOptionAccelerator|com.apple.WindowManager|EnableTilingOptionAccelerator|bool|0||min:1500|ua|-|K_wn_alt"
    "windows|wm.EnableTiledWindowMargins|com.apple.WindowManager|EnableTiledWindowMargins|bool|0||min:1500|ua|-|K_wn_margins"
    "windows|dock.expose-group-apps|com.apple.dock|expose-group-apps|bool|1||min:1100|Dock|-|K_wn_group"
    "windows|dock.mru-spaces|com.apple.dock|mru-spaces|bool|0|||Dock|-|K_wn_mru"
    # Menu bar icon spacing: undocumented, per host, read at login. Gated to
    # macOS 14, the only version a source names for these two keys; on 27
    # (menu bar rewritten) the apps that used them say they no longer work.
    # Smaller is tighter, so a
    # value at or under 8 counts as done. Research:
    # docs/research/verification/menubar_spacing.md.
    "menubar|host.NSStatusItemSpacing|host:NSGlobalDomain|NSStatusItemSpacing|int|8|0 16|min:1400 upto:14|logout|-|K_wn_mb_space"
    "menubar|host.NSStatusItemSelectionPadding|host:NSGlobalDomain|NSStatusItemSelectionPadding|int|8|0 16|min:1400 upto:14|logout|-|K_wn_mb_pad"
)

TW_PENDING=""
TW_LATER=""
TW_MANAGED=""
# What configuration profiles set: <domain>.plist for every user, and
# <user>/<domain>.plist. Apps follow these files; `defaults` reads and writes
# the user's own value and does not see them.
TW_MANAGED_DIR="/Library/Managed Preferences"

# tw_row <id> — sets TW_PART TW_DOM TW_KEY TW_TYPE TW_WANT TW_ALLOW TW_REQ
# TW_AFTER TW_RECF TW_LABEL; 1 when there is no such switch
tw_row() {
    local r id
    for r in "${TW_ROWS[@]}"; do
        id="${r#*|}"; id="${id%%|*}"
        [[ "$id" == "$1" ]] || continue
        IFS='|' read -r TW_PART _ TW_DOM TW_KEY TW_TYPE TW_WANT TW_ALLOW TW_REQ TW_AFTER TW_RECF TW_LABEL <<< "$r"
        return 0
    done
    return 1
}

tw_ids() { # tw_ids <part>...
    local r p part id
    for r in "${TW_ROWS[@]}"; do
        part="${r%%|*}"
        for p in "$@"; do
            [[ "$part" == "$p" ]] || continue
            id="${r#*|}"
            printf '%s\n' "${id%%|*}"
        done
    done
}

TW_REC=()
for _tw in "${TW_ROWS[@]}"; do
    IFS='|' read -r _ _twid _ _ _ _ _ _ _ _twrec _ <<< "$_tw"
    [[ "$_twrec" == q ]] && TW_REC[${#TW_REC[@]}]="$_twid"
done
unset _tw _twid _twrec

# tw_norm <raw> — the raw `defaults read` text as tw_get prints it (needs tw_row)
tw_norm() {
    local v="$1" w
    case "$TW_TYPE" in
        bool)
            case "$v" in
                1|true|TRUE|True|yes|YES|Yes) printf '1' ;;
                0|false|FALSE|False|no|NO|No) printf '0' ;;
                *) printf '?' ;;
            esac ;;
        float)
            if [[ "$v" =~ ^[0-9]+(\.[0-9]+)?$ && ${#v} -le 16 ]]; then
                printf '%s' "$v"
            elif [[ "$v" =~ ^[0-9.]+e[-+]?[0-9]+$ ]]; then
                # defaults prints tiny numbers as 1e-05
                awk -v v="$v" 'BEGIN { s = sprintf("%.6f", v + 0); sub(/0+$/, "", s); sub(/\.$/, "", s); print s }'
            else
                printf '?'
            fi ;;
        int)
            if [[ "$v" =~ ^[0-9]{1,6}$ ]]; then
                printf '%s' "$(( 10#$v ))"
            else
                printf '?'
            fi ;;
        string)
            for w in $TW_ALLOW; do
                [[ "$v" == "$w" ]] && { printf '%s' "$v"; return 0; }
            done
            printf '?' ;;
        *) printf '?' ;;
    esac
}

# tw_defaults <verb> <domain> [args...] — `defaults`, with -currentHost for
# a host: domain
tw_defaults() {
    local verb="$1" dom="$2"
    shift 2
    case "$dom" in
        host:*) defaults -currentHost "$verb" "${dom#host:}" "$@" ;;
        *)      defaults "$verb" "$dom" "$@" ;;
    esac
}

tw_get() { # tw_get <id>
    local out rc
    tw_row "$1" || { printf '?'; return 0; }
    out=$(tw_defaults read "$TW_DOM" "$TW_KEY" 2>&1)
    rc=$?
    if (( rc == 0 )); then
        tw_norm "$out"
        return 0
    fi
    # A key never set, or a domain macOS would not let macopt read.
    if [[ "$out" == *"does not exist"* ]] || tw_defaults read "$TW_DOM" > /dev/null 2>&1; then
        printf 'absent'
    else
        printf '?'
    fi
}

# tw_snap <id>... — for a screen that shows many switches: one `defaults read`
# per domain instead of one per key (each costs about 0.08 s). tw_cur then
# answers from it; tw_get stays the reference for writes and read-backs.
TW_SNAP=""
TW_SNAP_DOMS=" "
tw_snap() {
    local id d doms="" keys out
    TW_SNAP=""; TW_SNAP_DOMS=" "
    for id in "$@"; do
        tw_row "$id" || continue
        [[ " $doms " == *" $TW_DOM "* ]] || doms+=" $TW_DOM"
    done
    for d in $doms; do
        keys=" "
        for id in "$@"; do
            tw_row "$id" && [[ "$TW_DOM" == "$d" ]] && keys+="$TW_KEY "
        done
        out=$(tw_defaults read "$d" 2>/dev/null) || continue
        # Top-level entries only (4 spaces in); a dict or array becomes "{".
        TW_SNAP+=$(printf '%s\n' "$out" | awk -v d="$d" -v want="$keys" '
            /^    [^ }]/ {
                line = substr($0, 5)
                if (match(line, /^"[^"]*" = /)) k = substr(line, 2, RLENGTH - 5)
                else if (match(line, /^[^ ]+ = /)) k = substr(line, 1, RLENGTH - 3)
                else next
                if (index(want, " " k " ") == 0) next
                v = substr(line, RLENGTH + 1)
                if (v !~ /;$/) v = "{"
                else {
                    v = substr(v, 1, length(v) - 1)
                    if (v ~ /^".*"$/) v = substr(v, 2, length(v) - 2)
                }
                print d "\t" k "\t" v
            }')$'\n'
        TW_SNAP_DOMS+="$d "
    done
}

tw_cur() { # tw_cur <id> — as tw_get, from the snapshot when it has the domain
    local d k v
    tw_row "$1" || { printf '?'; return 0; }
    [[ "$TW_SNAP_DOMS" == *" $TW_DOM "* ]] || { tw_get "$1"; return 0; }
    while IFS=$'\t' read -r d k v; do
        [[ "$d" == "$TW_DOM" && "$k" == "$TW_KEY" ]] && { tw_norm "$v"; return 0; }
    done <<< "$TW_SNAP"
    printf 'absent'
}

tw_ok() { tw_row "$1" && item_req "$TW_REQ"; }

# tw_valid <value> — a value macopt may write for the current row
tw_valid() {
    local v="$1" w lo hi
    [[ "$v" == absent ]] && return 0
    case "$TW_TYPE" in
        bool)  [[ "$v" == 0 || "$v" == 1 ]] ;;
        float) [[ "$v" =~ ^[0-9]+(\.[0-9]+)?$ && ${#v} -le 16 ]] ;;
        int)
            read -r lo hi _ <<< "$TW_ALLOW"
            # Only as tw_norm prints it: tw_norm reads any int back without
            # leading zeros, so "0005" would never compare equal to what was
            # written (a hand-edited profile; docs/research/verification/
            # settings_profile.md).
            [[ "$v" =~ ^[0-9]{1,6}$ ]] && (( 10#$v >= lo && 10#$v <= hi )) && [[ "$(( 10#$v ))" == "$v" ]] ;;
        string)
            for w in $TW_ALLOW; do [[ "$v" == "$w" ]] && return 0; done
            return 1 ;;
        *) return 1 ;;
    esac
}

# tw_valid_from <value> — a value macopt may take from a settings profile,
# a file from anywhere, for the current row: tw_valid, and a number inside
# the row's from- range (the System Settings sliders for the key rows, 0 to
# 5 s for the durations). An original kept for undo needs only tw_valid, so
# a Dock hidden behind a long delay still goes back as it was. Research:
# docs/research/verification/settings_profile.md.
tw_valid_from() {
    local v="$1" a b c d
    tw_valid "$v" || return 1
    [[ "$v" == absent ]] && return 0
    read -r a b c d <<< "$TW_ALLOW"
    case "$TW_TYPE" in
        float) [[ -n "$b" ]] && awk -v v="$v" -v lo="$a" -v hi="$b" 'BEGIN { exit !(v + 0 >= lo + 0 && v + 0 <= hi + 0) }' ;;
        int)   [[ -z "$d" ]] || (( 10#$v >= c && 10#$v <= d )) ;;
        *)     return 0 ;;
    esac
}

# tw_same <a> <b> — equal for the current row; floats compare as numbers
tw_same() {
    [[ "$1" == "$2" ]] && return 0
    [[ "$TW_TYPE" == float && "$1" =~ ^[0-9.]+$ && "$2" =~ ^[0-9.]+$ ]] || return 1
    awk -v a="$1" -v b="$2" 'BEGIN { d = a - b; exit !(d < 1e-9 && d > -1e-9) }'
}

# tw_same_word <a> <b> — equal but for upper and lower case (JPG is jpg).
# Not for a write or its undo: those stay exact.
tw_same_word() {
    [[ "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" \
        == "$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')" ]]
}

tw_is() { # tw_is <id> <value>
    local c
    c=$(tw_get "$1")
    tw_same "$c" "$2"
}

# tw_good <value> — already as good as macopt's value for the current row.
# Floats and ints are durations (ints: KeyRepeat, InitialKeyRepeat): anything
# at or under the wanted value is at least as fast, so it is never made
# slower; the menu bar spacing ints the same way (smaller is tighter). Absent
# always counts as not good: the macOS defaults known here (autohide-delay
# 0.2, autohide-time-modifier 0.5) are slower, and the others are not known.
tw_good() {
    tw_same "$1" "$TW_WANT" && return 0
    if [[ "$TW_TYPE" == string ]]; then
        tw_same_word "$1" "$TW_WANT"
        return
    fi
    [[ "$TW_TYPE" == float || "$TW_TYPE" == int ]] || return 1
    [[ "$1" =~ ^[0-9.]+$ && "$TW_WANT" =~ ^[0-9.]+$ ]] || return 1
    awk -v a="$1" -v b="$TW_WANT" 'BEGIN { exit !(a - b < 1e-9) }'
}

tw_needed() { # tw_needed <id>
    local c
    tw_ok "$1" || return 1
    c=$(tw_get "$1")
    [[ "$c" == "?" ]] && return 2
    tw_good "$c" && return 1
    return 0
}

tw_saved() { saved_get "tw.$1" > /dev/null; }

tw_write() { # tw_write <value> — for the current row, value already checked
    case "$1:$TW_TYPE" in
        absent:*)  tw_defaults delete "$TW_DOM" "$TW_KEY" ;;
        1:bool)    tw_defaults write "$TW_DOM" "$TW_KEY" -bool true ;;
        0:bool)    tw_defaults write "$TW_DOM" "$TW_KEY" -bool false ;;
        *:float)   tw_defaults write "$TW_DOM" "$TW_KEY" -float "$1" ;;
        *:int)     tw_defaults write "$TW_DOM" "$TW_KEY" -int "$1" ;;
        *:string)  tw_defaults write "$TW_DOM" "$TW_KEY" -string "$1" ;;
    esac
}

tw_set() { # tw_set <id> [value]
    local id="$1" want cur rc new=0
    tw_row "$id" || return 1
    want="${2:-$TW_WANT}"
    tw_valid "$want" || return 1
    cur=$(tw_get "$id")
    if [[ "$cur" == "?" ]]; then
        printf '%s\n' "$(t K_tw_e_unknown)"
        return 1
    fi
    tw_same "$cur" "$want" && return 0
    # Keep only the first value, so undo always returns to the original.
    if ! tw_saved "$id"; then
        # An original macopt could not write back is not kept: nothing changes.
        tw_valid "$cur" || { printf '%s\n' "$(t K_tw_e_unknown)"; return 1; }
        saved_set "tw.$id" "$cur" || { printf '%s\n' "$(t K_tw_e_save)"; return 1; }
        new=1
    fi
    tw_write "$want"
    rc=$?
    if (( rc == 0 )) && ! tw_is "$id" "$want"; then
        printf '%s\n' "$(t K_tw_e_verify)"
        rc=1
    fi
    # Refused (no Full Disk Access…) and still as it was: nothing to undo.
    (( rc != 0 && new == 1 )) && tw_is "$id" "$cur" && saved_del "tw.$id"
    return "$rc"
}

tw_restore() { # tw_restore <id>
    local id="$1" prev
    tw_row "$id" || return 1
    prev=$(saved_get "tw.$id") || return 0
    tw_valid "$prev" || { printf '%s\n' "$(t K_saved_bad)"; return 1; }
    if ! tw_is "$id" "$prev"; then
        tw_write "$prev" || return $?
        tw_is "$id" "$prev" || { printf '%s\n' "$(t K_tw_e_verify)"; return 1; }
    fi
    saved_del "tw.$id" || { printf "$(t K_state_warn)\n" "$(tilde "$STATE_DIR")"; return 1; }
}

# tw_managed <domain> <key> — 0 when a configuration profile sets this key too,
# so a value written with `defaults` may have no effect
tw_managed() {
    local d="${1#host:}" f
    [[ -d "$TW_MANAGED_DIR" ]] || return 1
    [[ "$d" == NSGlobalDomain ]] && d=.GlobalPreferences
    for f in "$TW_MANAGED_DIR/$d.plist" "$TW_MANAGED_DIR/$(id -un)/$d.plist"; do
        [[ -f "$f" ]] && /usr/libexec/PlistBuddy -c "Print :$2" "$f" > /dev/null 2>&1 && return 0
    done
    return 1
}

tw_pend() { # tw_pend <id>
    tw_row "$1" || return 0
    case "$TW_AFTER" in
        Dock|Finder|SystemUIServer)
            [[ " $TW_PENDING " == *" $TW_AFTER "* ]] || TW_PENDING="${TW_PENDING:+$TW_PENDING }$TW_AFTER" ;;
        apps|logout|ua)
            [[ " $TW_LATER " == *" $TW_AFTER "* ]] || TW_LATER="${TW_LATER:+$TW_LATER }$TW_AFTER" ;;
    esac
    tw_managed "$TW_DOM" "$TW_KEY" && TW_MANAGED+="${TW_MANAGED:+$(t K_tw_list_sep)}$(t "$TW_LABEL")"
    return 0
}
