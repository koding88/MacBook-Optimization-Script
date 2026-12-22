#!/bin/bash
# uninstall.sh — removes what install.sh put on this Mac: macopt.app and the
# `macopt` command. First it lists what macopt changed and has not put back
# (each screen's Undo does that) and offers macopt's Put everything back
# first, then asks before going on: what is not put back stays after macopt
# is gone.
#
# options: --purge          also remove macopt's history and saved values
#                           (asked on its own, even with --yes)
#          --yes            do not ask before removing the app and command
#          --yes-purge      --purge without asking: Undo loses what it needs
#          --app-dir DIR    where macopt.app is (default: /Applications, then
#                           ~/Applications)
#          --bin-dir DIR    where the command is (default /usr/local/bin)
set -u
[[ -n "${HOME:-}" ]] || { unset HOME; export HOME=~; }   # not set: the account's home

APP_ID=com.github.koding88.macopt
MARK="# macopt command, written by install.sh"
STATE_DIR="${MACOPT_STATE_DIR:-$HOME/Library/Application Support/macopt}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/macopt"

say() { printf '%s\n' "$*"; }
die() { printf 'uninstall.sh: %s\n' "$*" >&2; exit 1; }
# quote <text> — in single quotes, for a line to copy (%q garbles accents)
quote() { local q="'"; printf '%s' "$q${1//$q/$q\\$q$q}$q"; }

purge=0 yes=0 yes_purge=0 app_dir="""" bin_dir=/usr/local/bin
while (( $# > 0 )); do
    case "$1" in
        --purge) purge=1 ;;
        --yes) yes=1 ;;
        --yes-purge) purge=1 yes_purge=1 ;;
        --app-dir) app_dir="${2:-}"; shift ;;
        --bin-dir) bin_dir="${2:-}"; shift ;;
        -h|--help) say "usage: uninstall.sh [--purge] [--yes] [--yes-purge] [--app-dir DIR] [--bin-dir DIR]"; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
    shift
done

ours() { [[ "$(defaults read "$1/Contents/Info" CFBundleIdentifier 2>/dev/null)" == "$APP_ID" ]]; }
app=""
dirs=(/Applications "$HOME/Applications")
[[ -n "$app_dir" ]] && dirs=("$app_dir")
for d in "${dirs[@]}"; do
    if [[ -d "$d/macopt.app" ]] && ours "$d/macopt.app"; then app="$d/macopt.app"; break; fi
done
# An old app install.sh could not remove completely stays beside it (and
# install.sh said so): it goes with the app.
olds=()
if [[ -n "$app" ]]; then
    for f in "${app%/macopt.app}"/.macopt.app.old.[0-9]*; do
        case "${f##*/.macopt.app.old.}" in *[!0-9]*) continue ;; esac   # install.sh's .<pid> only
        [[ -d "$f" ]] && olds[${#olds[@]}]="$f"
    done
fi
cmd="$bin_dir/macopt"
grep -qF "$MARK" "$cmd" 2>/dev/null || cmd=""

# ---------------------------------------------------------------- what is still changed
# From the values macopt keeps to undo a change (saved.tsv), and its own
# background services.
add() { local x; for x in ${left[@]+"${left[@]}"}; do [[ "$x" == "$1" ]] && return 0; done; left[${#left[@]}]="$1"; }
# fixable: how many of them macopt's Put everything back can do (not a
# resolution: that one is a trial to look at, on its own screen).
inventory() {
    local boot secs mfb tcp_now=1 mf_now=1
    left=(); fixable=0; unread=0
    # A file or folder of another owner (a home folder copied back as root) is
    # not "nothing changed".
    if [[ -e "$STATE_DIR/saved.tsv" && ! -r "$STATE_DIR/saved.tsv" ]] || [[ -d "$STATE_DIR" && ! -x "$STATE_DIR" ]]; then
        unread=1
    elif [[ -r "$STATE_DIR/saved.tsv" ]]; then
        # delayed_ack goes back to macOS's value at every restart: a record
        # from another boot (or without one) is not a change any more.
        # The boot's session UUID, as macopt keeps it (the boot time moves
        # each time the clock is set); the boot time when there is none,
        # and in a record from an older version.
        secs=$(sysctl -n kern.boottime 2>/dev/null | sed -n 's/^{ *sec = \([0-9][0-9]*\),.*/\1/p')
        boot=$(sysctl -n kern.bootsessionuuid 2>/dev/null)
        [[ "$boot" =~ ^[A-Fa-f0-9-]{36}$ ]] || boot="$secs"
        [[ -z "$boot" ]] || awk -F '\t' -v b="$boot" -v s="$secs" \
            '$1 == "tcp.boot" && ($2 "" == b || (s != "" && $2 "" == s)) { f = 1 } END { exit !f }' \
            "$STATE_DIR/saved.tsv" || tcp_now=0
        # Open file limits kept until a restart (mf.rt.*) are void after one,
        # as macopt counts them.
        mfb=$(awk -F '\t' '$1 == "mf.rt.boot" { print $2; exit }' "$STATE_DIR/saved.tsv")
        [[ -z "$mfb" || -z "$boot" || "$mfb" == "$boot" ]] || mf_now=0
        while IFS=$'\t' read -r k _; do
            case "$k" in
                tcp.boot|mf.rt.boot) continue ;;
                tcp.*)    (( tcp_now == 1 )) || continue ;;
                mf.rt.*)  (( mf_now == 1 )) || continue ;;
            esac
            [[ -n "$k" && "$k" != res.* ]] && fixable=$(( fixable + 1 ))
            case "$k" in
                tw.*)                           add "Interface: animations, Dock, Finder, typing, windows, menu bar or Liquid Glass" ;;
                pm.*.hibernatemode|pm.*.standby|pm.*.autopoweroff) add "Power & battery › Sleep mode" ;;
                pm.*.womp|pm.*.powernap|pm.*.tcpkeepalive|pm.*.ttyskeepawake|pm.*.proximitywake) add "Power & battery › Wake settings" ;;
                pm.*)                           add "Power & battery › Energy mode" ;;
                fw.*)                           add "Security › Firewall" ;;
                tid.*)                          add "Security › Touch ID for sudo" ;;
                chg.*)                          add "Power & battery › Charge limit" ;;
                ds.*)                           add "Cleanup › .DS_Store on network drives" ;;
                spl.*)                          add "Cleanup › Spotlight" ;;
                tcp.*)                          add "Network › TCP settings" ;;
                sms.*)                          add "Power & battery › Hard drive protection" ;;
                mf.*)                           add "Troubleshooting › Open file limit" ;;
                res.*)                          add "Displays › Change resolution" ;;
                hidpi.*)                        add "Displays › HiDPI on external displays" ;;
                ?*)                             add "$k (saved value)" ;;
            esac
        done < "$STATE_DIR/saved.tsv"
    fi
    # Build folders macopt left out of Time Machine (an attribute on each
    # folder, listed in tm-excluded.txt): Put everything back removes them.
    if [[ -s "$STATE_DIR/tm-excluded.txt" ]]; then
        add "Cleanup › Trash, large and old files › Build folders left out of Time Machine"
        fixable=$(( fixable + 1 ))
    fi
    if pmset -g 2>/dev/null | awk '$1 == "SleepDisabled" && $2 == 1 { f = 1 } END { exit !f }'; then
        add "Power & battery › Keep awake (sleep is turned off for the whole system)"
        fixable=$(( fixable + 1 ))
    fi
    for f in /Library/LaunchDaemons/com.github.koding88.macopt.*.plist; do
        [[ -e "$f" ]] || continue
        fixable=$(( fixable + 1 ))
        case "$f" in
            *.charge.plist)   add "Power & battery › Charge limit (background service)" ;;
            *.maxfiles.plist) add "Troubleshooting › Open file limit (background service)" ;;
            *)                add "background service ${f##*/}" ;;
        esac
    done
}
inventory

# ask <question> <option that answers it> — 0 on y or Y
ask() {
    local answer=""
    printf '\n%s [y/N] ' "$1"
    { read -r answer < /dev/tty; } 2>/dev/null || { say ""; die "cannot ask (no terminal); run again with $2"; }
    [[ "$answer" == [yY] ]]
}

if [[ -z "$app" && -z "$cmd" ]]; then
    say "macopt.app and the macopt command are not installed here."
else
    say "This removes:"
    [[ -n "$app" ]] && say "  $app"
    for f in ${olds[@]+"${olds[@]}"}; do say "  $f"; done
    [[ -n "$cmd" ]] && say "  $cmd"
fi
if (( ${#left[@]} > 0 )); then
    say ""
    say "macopt changed these and has not put them back. They stay as they are"
    say "after macopt is removed. To undo them, open macopt first and press R"
    say "(Put everything back), or use Undo on each screen:"
    for x in "${left[@]}"; do say "  • $x"; done
fi
if (( unread )); then
    say ""
    say "macopt cannot read the values it kept to undo its changes:"
    say "  $STATE_DIR/saved.tsv"
    say "What it changed may be missing here, and stays as it is after macopt is"
    say "removed. To undo it, your account needs access to that file first."
fi
say ""
say "macopt keeps no record of these, so check them yourself in macopt first:"
say "  • Power & battery › Start up on lid open"
say "  • Cleanup › Spotlight, when turned on or off on its own screen"
say "  • Security › Touch ID for sudo, on macOS 13 and older"
say "  • Troubleshooting › TRIM for SATA SSDs, on Intel Macs"
if (( purge )); then
    say ""
    say "--purge: also removes $STATE_DIR and $CONFIG_DIR."
    if (( ${#left[@]} > 0 || unread )); then
        say "Undo needs what is in there: put macopt's changes back first."
        say "After --purge macopt cannot undo them, even if installed again."
    fi
fi
# macopt can put them back itself first (Put everything back): it lists
# what it will do and asks again.
mbin=""
if [[ -n "$app" ]]; then
    mbin="$app/Contents/Resources/macopt/bin/macopt"
elif [[ "$0" == *uninstall.sh ]]; then
    mbin="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/bin/macopt"
fi
if (( fixable > 0 && ! yes && ! unread )) && [[ -x "$mbin" ]] && { : < /dev/tty; } 2>/dev/null; then
    if ask "Put them back first with macopt? (it lists them and asks again)" --yes; then
        "$mbin" --restore-all < /dev/tty > /dev/tty 2>&1
        inventory
        say ""
        if (( ${#left[@]} > 0 )); then
            say "Still not put back:"
            for x in "${left[@]}"; do say "  • $x"; done
        else
            say "Everything macopt keeps track of is put back."
        fi
    fi
fi
# Copies macopt made of the user's own files, and settings profiles Export
# could not put on the Desktop, go too: name them, after Put everything back,
# which can make one (an edited open file limit daemon).
if (( purge )); then
    n=0
    for x in "$STATE_DIR"/maxfiles-*.plist "$STATE_DIR"/home-permissions-*.txt \
        "$STATE_DIR"/macopt-profile-*.txt; do
        [[ -e "$x" ]] || continue
        (( n == 0 )) && { say ""; say "--purge also deletes these copies; move them elsewhere first to keep them:"; }
        say "  • $x"
        n=$(( n + 1 ))
    done
    # Time Machine's mark stays on each build folder macopt left out, and
    # the list of them goes: name them, with the command that undoes each.
    # Only while it is the folder recorded (same inode): a mark on one made
    # again at that path is not macopt's.
    # docs/research/verification/tm_build_exclusion.md
    if [[ -s "$STATE_DIR/tm-excluded.txt" ]]; then
        marked=() moved=()
        while IFS=$'\t' read -r id x || [[ -n "$x" ]]; do
            [[ "$x" == /?* && "$x" != *[[:cntrl:]]* ]] || continue
            if [[ -d "$x" && ! -L "$x" && "$(stat -f %i "$x" 2>/dev/null)" == "${id#*:}" ]]; then
                marked[${#marked[@]}]="$x"
            else
                moved[${#moved[@]}]="$x"
            fi
        done < "$STATE_DIR/tm-excluded.txt"
        if (( ${#marked[@]} > 0 )); then
            say ""
            say "--purge also deletes the list of build folders macopt left out of Time"
            say "Machine. They stay left out; to back one up again, run its line:"
            for x in "${marked[@]}"; do say "  tmutil removeexclusion $(quote "$x")"; done
        fi
        if (( ${#moved[@]} > 0 )); then
            say ""
            say "These build folders macopt left out of Time Machine are not there now, or"
            say "were made again. One that was moved stays left out; to back it up again,"
            say "run tmutil removeexclusion with its new path:"
            for x in "${moved[@]}"; do say "  • $x"; done
        fi
    fi
fi
if command -v brew > /dev/null 2>&1 && brew list --formula macopt > /dev/null 2>&1; then
    say ""
    say "macopt is also installed with Homebrew: brew uninstall macopt"
fi
[[ -z "$app" && -z "$cmd" ]] && (( ! purge )) && exit 0

if (( ! yes )); then
    ask "Continue?" --yes || { say "Nothing removed."; exit 0; }
fi
# Deleting the saved values cannot be undone, so --yes does not cover it.
if (( purge && ! yes_purge )); then
    if ! ask "Delete $STATE_DIR and $CONFIG_DIR too?" --yes-purge; then
        purge=0
        say "macopt's data is kept."
        [[ -z "$app" && -z "$cmd" ]] && exit 0
    fi
fi

# rm_path <path> — with the password only when the folder needs it
rm_path() {
    rm -rf "$1" 2>/dev/null && [[ ! -e "$1" ]] && return 0
    say "Removing $1 needs your password:"
    sudo rm -rf "$1"
}
[[ -n "$app" ]] && { rm_path "$app" || die "cannot remove $app"; }
[[ -n "$cmd" ]] && { rm_path "$cmd" || die "cannot remove $cmd"; }
# A leftover that stays does not keep the command.
for f in ${olds[@]+"${olds[@]}"}; do
    rm_path "$f" || { say "Could not remove $f"; say "Remove it with: sudo rm -rf $(quote "$f")"; }
done
if (( purge )); then
    rm -rf "$STATE_DIR" "$CONFIG_DIR" || die "cannot remove macopt's data"
fi
say "macopt is removed."
