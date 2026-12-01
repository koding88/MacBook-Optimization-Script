# shellcheck shell=bash
# update.sh — is there a newer macopt, and how is this copy updated.
#
# A check reads the GitHub releases, picks the newest one this copy may move
# to and keeps the answer in $STATE_DIR/update.tsv:
#   <epoch> TAB <version that checked> TAB <newest version, or ->
# That file is untrusted: it is read with strict patterns, never sourced, and
# the rules below are applied again to what it says.
# Channel: a beta sees betas and stable releases; a stable release sees only
# stable releases. Nothing is ever updated without asking, and never with sudo.

UPD_REPO=koding88/MacBook-Optimization-Script
# Tests point this at a file:// fixture.
UPD_API="${MACOPT_UPDATE_API:-https://api.github.com/repos/$UPD_REPO/releases?per_page=30}"
UPD_INSTALL_URL="https://github.com/$UPD_REPO/releases/latest/download/install.sh"
UPD_CACHE="$STATE_DIR/update.tsv"
UPD_DAY=86400
# Six digits a part keeps every number far from bash's integer limit.
UPD_VER_RE='^([0-9]{1,6})\.([0-9]{1,6})\.([0-9]{1,6})(-beta\.([0-9]{1,6}))?$'
UPD_KIND=""
UPD_APP_DIR=""
UPD_NEW=""

# upd_kind — how this copy was installed, from where it runs:
#   git    a git checkout: updated with git, never checked
#   dev    not a release version (dev, 2.0.0-beta.1-3-g55a113d…): never checked
#   app    inside macopt.app (install.sh); UPD_APP_DIR is the app's folder
#   brew   Homebrew's Cellar: updated with brew
#   other  anything else: the install line
upd_kind() {
    UPD_APP_DIR=""
    if [[ -e "$MACOPT_ROOT/.git" ]]; then
        UPD_KIND=git
    elif [[ ! "$MACOPT_VERSION" =~ $UPD_VER_RE ]]; then
        UPD_KIND=dev
    else
        case "$MACOPT_ROOT" in
            */macopt.app/Contents/Resources/macopt)
                UPD_KIND=app
                UPD_APP_DIR="${MACOPT_ROOT%/macopt.app/Contents/Resources/macopt}"
                UPD_APP_DIR="${UPD_APP_DIR:-/}" ;;
            */Cellar/macopt/*|*/opt/macopt/libexec) UPD_KIND=brew ;;
            *) UPD_KIND=other ;;
        esac
    fi
}

upd_is_beta() { [[ "$1" == *-beta.* ]]; }

# upd_gt <a> <b> — 0 when version a is newer than b. X.Y.Z-beta.N comes
# before X.Y.Z; each part compares as a number.
upd_gt() {
    local a b
    [[ "$1" =~ $UPD_VER_RE ]] || return 1
    a=( "$(( 10#${BASH_REMATCH[1]} ))" "$(( 10#${BASH_REMATCH[2]} ))" "$(( 10#${BASH_REMATCH[3]} ))" \
        "$(( 10#${BASH_REMATCH[5]:-9999999} ))" )
    [[ "$2" =~ $UPD_VER_RE ]] || return 1
    b=( "$(( 10#${BASH_REMATCH[1]} ))" "$(( 10#${BASH_REMATCH[2]} ))" "$(( 10#${BASH_REMATCH[3]} ))" \
        "$(( 10#${BASH_REMATCH[5]:-9999999} ))" )
    local i
    for i in 0 1 2 3; do
        (( a[i] > b[i] )) && return 0
        (( a[i] < b[i] )) && return 1
    done
    return 1
}

# upd_allowed <new> <current> — new is newer and on current's channel
upd_allowed() {
    upd_gt "$1" "$2" || return 1
    upd_is_beta "$2" || ! upd_is_beta "$1"
}

# upd_pick <current> — reads "<tag> TAB <prerelease 1/0>" lines (releases.js)
# and prints the newest version current may update to, or nothing.
upd_pick() {
    local tag pre v best=""
    while IFS=$'\t' read -r tag pre; do
        [[ "$pre" == 0 || "$pre" == 1 ]] || continue
        v="${tag#v}"
        [[ "$v" =~ $UPD_VER_RE ]] || continue
        # A stable copy also skips anything marked as a pre-release.
        [[ "$pre" == 1 ]] && ! upd_is_beta "$1" && continue
        upd_allowed "$v" "$1" || continue
        [[ -z "$best" ]] || upd_gt "$v" "$best" || continue
        best="$v"
    done
    printf '%s' "$best"
}

# upd_check <seconds> — ask GitHub now and write the cache. 1 when GitHub
# could not be reached or answered something unreadable (the cache stays).
upd_check() {
    local tmp out newest
    tmp=$(mktemp -t macopt-releases) || return 1
    if ! curl -fsSL --max-time "$1" --max-filesize 5000000 \
            -H 'Accept: application/vnd.github+json' -o "$tmp" "$UPD_API"; then
        rm -f "$tmp"
        return 1
    fi
    out=$(osascript -l JavaScript "$MACOPT_ROOT/src/jxa/releases.js" "$tmp" 2>/dev/null) || { rm -f "$tmp"; return 1; }
    rm -f "$tmp"
    newest=$(upd_pick "$MACOPT_VERSION" <<< "$out")
    printf '%s\t%s\t%s\n' "$(date +%s)" "$MACOPT_VERSION" "${newest:--}" | file_write "$UPD_CACHE"
}

# upd_cache — reads the cache into UPD_C_TIME, UPD_C_FOR, UPD_C_NEW ("-" for
# none). 1 when it is missing, malformed, or written by another version.
upd_cache() {
    local line="" re v='[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}(-beta\.[0-9]{1,6})?'
    re="^[0-9]{1,12}"$'\t'"$v"$'\t'"($v|-)\$"
    [[ -f "$UPD_CACHE" ]] || return 1
    # More than any valid line holds: a longer line cannot match once cut.
    IFS= read -r -n 128 line < "$UPD_CACHE" 2>/dev/null
    [[ "$line" =~ $re ]] || return 1
    IFS=$'\t' read -r UPD_C_TIME UPD_C_FOR UPD_C_NEW <<< "$line"
    [[ "$UPD_C_FOR" == "$MACOPT_VERSION" ]]
}

# upd_known — 0, with UPD_NEW, when the last check found a version this copy
# may update to.
upd_known() {
    UPD_NEW=""
    upd_cache || return 1
    [[ "$UPD_C_NEW" != - ]] && upd_allowed "$UPD_C_NEW" "$MACOPT_VERSION" || return 1
    UPD_NEW="$UPD_C_NEW"
}

# upd_auto — at start: check in the background when the last check is a day
# old, so the menu is not kept waiting. Offline, nothing happens.
# MACOPT_NO_UPDATE_CHECK=1 turns it off.
upd_auto() {
    local now
    [[ -n "${MACOPT_NO_UPDATE_CHECK:-}" && "$MACOPT_NO_UPDATE_CHECK" != 0 ]] && return 0
    upd_kind
    [[ "$UPD_KIND" == git || "$UPD_KIND" == dev ]] && return 0
    now=$(date +%s)
    # A time in the future (the clock was changed) counts as old.
    upd_cache && (( now >= UPD_C_TIME && now - UPD_C_TIME < UPD_DAY )) && return 0
    upd_check 5 > /dev/null 2>&1 < /dev/null &
    disown $! 2>/dev/null
    return 0
}

# upd_writable — install.sh can replace macopt.app without admin rights
upd_writable() {
    [[ -w "$UPD_APP_DIR" && -w "$UPD_APP_DIR/macopt.app" && -w "$MACOPT_ROOT" ]]
}

# upd_install <version> — the installed copy's own install.sh (not pinned to
# a version) downloads that release, checks its sha256 and swaps the app.
# The command in /usr/local/bin only holds the app's path, so it is left as
# it is: writing it could need sudo.
upd_install() {
    /bin/bash "$MACOPT_ROOT/install.sh" --version "$1" --app-dir "$UPD_APP_DIR" --no-command
}

# upd_verify <version> — the copy now in place says it is that version
upd_verify() {
    [[ "$("$MACOPT_ROOT/bin/macopt" --version 2>/dev/null)" == "macopt $1" ]]
}

# upd_line — the line that installs the newest release on this copy's channel
upd_line() {
    if upd_is_beta "$MACOPT_VERSION"; then
        printf 'curl -fsSL %s | bash -s -- --beta' "$UPD_INSTALL_URL"
    else
        printf 'curl -fsSL %s | bash' "$UPD_INSTALL_URL"
    fi
}
