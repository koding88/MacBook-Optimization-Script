#!/bin/bash
# uninstall.sh — removes what install.sh put on this Mac: macopt.app and the
# `macopt` command. First it lists what macopt changed and has not put back
# (each screen's Undo does that), and asks before going on: those changes
# stay after macopt is gone.
#
# options: --purge          also remove macopt's history and saved values
#          --yes            do not ask
#          --app-dir DIR    where macopt.app is (default: /Applications, then
#                           ~/Applications)
#          --bin-dir DIR    where the command is (default /usr/local/bin)
set -u

APP_ID=com.github.koding88.macopt
MARK="# macopt command, written by install.sh"
STATE_DIR="${MACOPT_STATE_DIR:-$HOME/Library/Application Support/macopt}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/macopt"

say() { printf '%s\n' "$*"; }
die() { printf 'uninstall.sh: %s\n' "$*" >&2; exit 1; }

purge=0 yes=0 app_dir="" bin_dir=/usr/local/bin
while (( $# > 0 )); do
    case "$1" in
        --purge) purge=1 ;;
        --yes) yes=1 ;;
        --app-dir) app_dir="${2:-}"; shift ;;
        --bin-dir) bin_dir="${2:-}"; shift ;;
        -h|--help) say "usage: uninstall.sh [--purge] [--yes] [--app-dir DIR] [--bin-dir DIR]"; exit 0 ;;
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
cmd="$bin_dir/macopt"
grep -qF "$MARK" "$cmd" 2>/dev/null || cmd=""

# ---------------------------------------------------------------- what is still changed
# From the values macopt keeps to undo a change (saved.tsv), and its own
# background services.
left=()
add() { local x; for x in ${left[@]+"${left[@]}"}; do [[ "$x" == "$1" ]] && return 0; done; left[${#left[@]}]="$1"; }
if [[ -r "$STATE_DIR/saved.tsv" ]]; then
    while IFS=$'\t' read -r k _; do
        case "$k" in
            tw.*)                           add "Interface: animations, Dock, Finder or Liquid Glass" ;;
            pm.*.hibernatemode|pm.*.standby|pm.*.autopoweroff) add "Power & battery › Sleep mode" ;;
            pm.*.sms)                       add "Power & battery › Hard drive protection" ;;
            pm.*)                           add "Power & battery › Energy mode" ;;
            fw.*)                           add "Security › Firewall" ;;
            tid.*)                          add "Security › Touch ID for sudo" ;;
            chg.*)                          add "Power & battery › Charge limit" ;;
            ds.*)                           add "Cleanup › .DS_Store on network drives" ;;
            mf.*)                           add "Troubleshooting › Open file limit" ;;
            res.*)                          add "Displays › Change resolution" ;;
            hidpi.*)                        add "Displays › HiDPI on external displays" ;;
            ?*)                             add "$k (saved value)" ;;
        esac
    done < "$STATE_DIR/saved.tsv"
fi
for f in /Library/LaunchDaemons/com.github.koding88.macopt.*.plist; do
    [[ -e "$f" ]] || continue
    case "$f" in
        *.charge.plist)   add "Power & battery › Charge limit (background service)" ;;
        *.maxfiles.plist) add "Troubleshooting › Open file limit (background service)" ;;
        *)                add "background service ${f##*/}" ;;
    esac
done

if [[ -z "$app" && -z "$cmd" ]]; then
    say "macopt.app and the macopt command are not installed here."
else
    say "This removes:"
    [[ -n "$app" ]] && say "  $app"
    [[ -n "$cmd" ]] && say "  $cmd"
fi
if (( ${#left[@]} > 0 )); then
    say ""
    say "macopt changed these and has not put them back. They stay as they are"
    say "after macopt is removed. To undo them, open macopt first and use Undo"
    say "(or Put back) on each screen:"
    for x in "${left[@]}"; do say "  • $x"; done
fi
(( purge )) && say "" && say "--purge: also removes $STATE_DIR and $CONFIG_DIR."
if command -v brew > /dev/null 2>&1 && brew list --formula macopt > /dev/null 2>&1; then
    say ""
    say "macopt is also installed with Homebrew: brew uninstall macopt"
fi
[[ -z "$app" && -z "$cmd" ]] && (( ! purge )) && exit 0

if (( ! yes )); then
    [[ -r /dev/tty ]] || die "cannot ask (no terminal); run again with --yes"
    printf '\nContinue? [y/N] '
    answer=""
    { read -r answer < /dev/tty; } 2>/dev/null || die "cannot ask (no terminal); run again with --yes"
    [[ "$answer" == [yY] ]] || { say "Nothing removed."; exit 0; }
fi

# rm_path <path> — with the password only when the folder needs it
rm_path() {
    rm -rf "$1" 2>/dev/null && [[ ! -e "$1" ]] && return 0
    say "Removing $1 needs your password:"
    sudo rm -rf "$1"
}
[[ -n "$app" ]] && { rm_path "$app" || die "cannot remove $app"; }
[[ -n "$cmd" ]] && { rm_path "$cmd" || die "cannot remove $cmd"; }
if (( purge )); then
    rm -rf "$STATE_DIR" "$CONFIG_DIR" || die "cannot remove macopt's data"
fi
say "macopt is removed."
