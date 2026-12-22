#!/bin/bash
# install.sh — installs macopt: macopt.app in /Applications (it holds all of
# macopt; opening it runs macopt in Terminal) and the `macopt` command in
# /usr/local/bin. Run the same command again to update. Needs macOS 10.15+.
#
#   curl -fsSL https://github.com/koding88/MacBook-Optimization-Script/releases/latest/download/install.sh | bash
#
# (that link works once there is a stable release; before, use the link in
# a beta's release notes, or add --beta)
#
# options: --beta           the newest release, betas included
#          --version X      that release (2.0.0-beta.1)
#          --from FILE      a macopt.tar.gz already downloaded (checked
#                           against FILE.sha256 when it is there)
#          --app-dir DIR    instead of /Applications
#          --bin-dir DIR    instead of /usr/local/bin
#          --no-command     leave the command alone (macopt's own update:
#                           the command only holds the app's path)
# Without --beta or --version: the release this copy came from (a release
# attaches a copy naming its version), else the latest stable release.
# The download is checked against the release's macopt.tar.gz.sha256.
# Everything runs from main() at the end, so a download cut short does
# nothing.
set -u
[[ -n "${HOME:-}" ]] || { unset HOME; export HOME=~; }   # not set: the account's home

REPO=koding88/MacBook-Optimization-Script
MACOPT_INSTALL_VERSION=""   # a release's own copy names its version here
APP_ID=com.github.koding88.macopt
MARK="# macopt command, written by install.sh"

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }
# quote <text> — in single quotes, for a line to copy: printf %q writes
# $'...' with UTF-8 letters cut into octal bytes the terminal shows as junk
quote() { local q="'"; printf '%s' "$q${1//$q/$q\\$q$q}$q"; }

# tag_for <beta 0|1> — the newest release with macopt.tar.gz, from the GitHub
# API (the JSON is read with JavaScript for Automation: nothing to install).
# The highest version wins, as in macopt's update check: GitHub does not
# promise an order, and a stable hotfix can come after a higher beta. Tags
# are untrusted: only a version's tag counts.
tag_for() {
    local json
    json=$(curl -fsSL --retry 3 "https://api.github.com/repos/$REPO/releases?per_page=30") \
        || die "cannot reach GitHub to find the release"
    osascript -l JavaScript - "$json" "$1" <<'EOF' || die "cannot read GitHub's list of releases"
function run(a) {
    var list = JSON.parse(a[0]), beta = a[1] === "1", best = "", top = null;
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (r.draft || (r.prerelease && !beta)) continue;
        if (!r.assets.some(function (x) { return x.name === "macopt.tar.gz"; })) continue;
        var m = /^v(\d{1,6})\.(\d{1,6})\.(\d{1,6})(-beta\.(\d{1,6}))?$/.exec(r.tag_name);
        if (!m || (m[5] !== undefined && !beta)) continue;
        // X.Y.Z-beta.N comes before X.Y.Z; each part compares as a number.
        var v = [+m[1], +m[2], +m[3], m[5] === undefined ? 9999999 : +m[5]], j = 0;
        while (top && j < 3 && v[j] === top[j]) j++;
        if (!top || v[j] > top[j]) { best = r.tag_name; top = v; }
    }
    return best;
}
EOF
}

main() {
    local beta=0 want="" from="" app_dir=/Applications bin_dir=/usr/local/bin app_dir_set=0 no_cmd=0
    while (( $# > 0 )); do
        case "$1" in
            --beta) beta=1 ;;
            --version) [[ -n "${2:-}" ]] || die "--version needs a version"; want="$2"; shift ;;
            --from) [[ -n "${2:-}" ]] || die "--from needs a file"; from="$2"; shift ;;
            --app-dir) [[ -n "${2:-}" ]] || die "--app-dir needs a folder"; app_dir="$2"; app_dir_set=1; shift ;;
            --bin-dir) [[ -n "${2:-}" ]] || die "--bin-dir needs a folder"; bin_dir="$2"; shift ;;
            --no-command) no_cmd=1 ;;
            -h|--help) say "usage: install.sh [--beta] [--version X] [--from FILE] [--app-dir DIR] [--bin-dir DIR] [--no-command]"; exit 0 ;;
            *) die "unknown option: $1 (see --help)" ;;
        esac
        shift
    done
    # The command keeps the app's path: it must work from any folder.
    [[ "$app_dir" == /* ]] || app_dir="$PWD/$app_dir"
    [[ "$bin_dir" == /* ]] || bin_dir="$PWD/$bin_dir"

    [[ "$(uname -s)" == Darwin ]] || die "macopt runs on macOS only"
    local os os_ma os_mi
    os=$(sw_vers -productVersion)
    IFS=. read -r os_ma os_mi _ <<< "$os"
    (( os_ma > 10 || (os_ma == 10 && os_mi >= 15) )) || die "macopt needs macOS 10.15 or later (this Mac: $os)"

    TMP=$(mktemp -d) || die "cannot make a temporary folder"
    NEW="" OLD=""
    # On the way out: the half-made app goes; the old app comes back unless
    # the new one is already in place.
    trap 'rm -rf "$TMP" ${NEW:+"$NEW"}; if [[ -n "$OLD" && -e "$OLD" ]]; then [[ -e "$APP" ]] && rm -rf "$OLD" || mv "$OLD" "$APP"; fi' EXIT
    trap 'exit 130' INT TERM

    # ---------------------------------------------------------------- download
    local tag base
    if [[ -n "$from" ]]; then
        [[ -f "$from" ]] || die "no such file: $from"
        cp "$from" "$TMP/macopt.tar.gz" || die "cannot read $from"
        if [[ -f "$from.sha256" ]]; then
            cp "$from.sha256" "$TMP/macopt.tar.gz.sha256" || die "cannot read $from.sha256"
        else
            say "No $from.sha256 next to it: the file is not checked."
        fi
    else
        if [[ -n "$want" ]]; then tag="v${want#v}"
        elif (( beta )); then tag=$(tag_for 1) || exit 1
        elif [[ -n "$MACOPT_INSTALL_VERSION" ]]; then tag="v$MACOPT_INSTALL_VERSION"
        else tag=$(tag_for 0) || exit 1
        fi
        [[ -n "$tag" ]] || die "no macopt release found$( (( beta )) || printf ' (only betas so far? add --beta)')"
        say "Downloading macopt ${tag#v}…"
        base="https://github.com/$REPO/releases/download/$tag"
        curl -fsSL --retry 3 -o "$TMP/macopt.tar.gz" "$base/macopt.tar.gz" \
            && curl -fsSL --retry 3 -o "$TMP/macopt.tar.gz.sha256" "$base/macopt.tar.gz.sha256" \
            || die "cannot download $tag (does that release exist?)"
    fi
    if [[ -f "$TMP/macopt.tar.gz.sha256" ]]; then
        (cd "$TMP" && shasum -a 256 -c -s macopt.tar.gz.sha256) || die "the download does not match its checksum"
    fi
    tar -xzf "$TMP/macopt.tar.gz" -C "$TMP" || die "cannot unpack macopt.tar.gz"
    local src="$TMP/macopt" f version
    for f in bin/macopt macos/Info.plist macos/launcher macos/macopt.command macos/macopt.icns; do
        [[ -f "$src/$f" ]] || die "the archive has no $f"
    done
    version=$("$src/bin/macopt" --version 2>/dev/null) || die "the downloaded macopt does not run"

    # ---------------------------------------------------------------- macopt.app
    # /Applications needs no password for an admin; a standard user gets
    # ~/Applications instead. A folder given with --app-dir is used as is.
    if [[ ! -w "$app_dir" ]]; then
        (( app_dir_set )) && die "cannot write in $app_dir"
        say "$app_dir is not writable for you: using ~/Applications."
        app_dir="$HOME/Applications"
        mkdir -p "$app_dir" || die "cannot make $app_dir"
    fi
    APP="$app_dir/macopt.app"
    if [[ -e "$APP" ]]; then
        [[ "$(defaults read "$APP/Contents/Info" CFBundleIdentifier 2>/dev/null)" == "$APP_ID" ]] \
            || die "$APP exists and is not macopt's; move it away first"
    fi
    NEW="$app_dir/.macopt.app.new.$$"
    rm -rf "$NEW"
    { mkdir -p "$NEW/Contents/MacOS" "$NEW/Contents/Resources" \
        && cp "$src/macos/Info.plist" "$NEW/Contents/Info.plist" \
        && cp "$src/macos/launcher" "$NEW/Contents/MacOS/macopt" \
        && cp "$src/macos/macopt.command" "$NEW/Contents/Resources/macopt.command" \
        && cp "$src/macos/macopt.icns" "$NEW/Contents/Resources/macopt.icns" \
        && cp -R "$src" "$NEW/Contents/Resources/macopt" \
        && rm -rf "$NEW/Contents/Resources/macopt/macos" \
        && chmod 755 "$NEW/Contents/MacOS/macopt" "$NEW/Contents/Resources/macopt.command"; } \
        || die "cannot write the new macopt.app in $app_dir (the installed one is untouched)"
    xattr -cr "$NEW" 2>/dev/null
    # Swap: the old app moves aside and comes back if the new one cannot go in.
    if [[ -e "$APP" ]]; then
        OLD="$app_dir/.macopt.app.old.$$"
        mv "$APP" "$OLD" || die "cannot replace $APP"
    fi
    mv "$NEW" "$APP" || die "cannot install $APP"
    NEW=""
    # The new app is in place either way; a leftover is named, not hidden.
    if [[ -n "$OLD" ]] && ! rm -rf "$OLD" 2>/dev/null; then
        say "The old app could not be removed completely: $OLD"
        say "Remove what is left with: sudo rm -rf $(quote "$OLD")"
    fi
    OLD=""
    touch "$APP"

    # ---------------------------------------------------------------- the command
    # A small script, not a symlink: bin/macopt finds its files next to itself.
    # The app is in place by now: a command that may not be written (a standard
    # account, a password not given) is said at the end, it is no error.
    local cmd="$bin_dir/macopt" made=""
    if (( no_cmd )); then
        :
    elif [[ -e "$cmd" || -L "$cmd" ]] && ! grep -qF "$MARK" "$cmd" 2>/dev/null; then
        say "$cmd exists and was not written by install.sh (Homebrew?); left as it is."
        say "Run macopt with: \"$APP/Contents/Resources/macopt/bin/macopt\""
    else
        printf '#!/bin/bash\n%s: runs the copy inside macopt.app.\nexec %q "$@"\n' \
            "$MARK" "$APP/Contents/Resources/macopt/bin/macopt" > "$TMP/macopt.cmd" \
            && chmod 755 "$TMP/macopt.cmd" || die "cannot write the command"
        made=0
        if [[ -x "$cmd" ]] && cmp -s "$TMP/macopt.cmd" "$cmd"; then
            made=1   # from an earlier install, for this app: no password for nothing
        elif [[ -d "$bin_dir" && -w "$bin_dir" ]]; then
            # Beside it, then renamed over it: the folder is enough, even when
            # the old command belongs to root (an earlier install with sudo).
            cp "$TMP/macopt.cmd" "$bin_dir/.macopt.$$" && chmod 755 "$bin_dir/.macopt.$$" \
                && mv -f "$bin_dir/.macopt.$$" "$cmd" && made=1 \
                || rm -f "$bin_dir/.macopt.$$"
        else
            say "Writing $cmd needs your password (once):"
            sudo mkdir -p "$bin_dir" && sudo cp "$TMP/macopt.cmd" "$cmd" && sudo chmod 755 "$cmd" && made=1
        fi
    fi

    say ""
    say "Installed $version:"
    say "  $APP"
    if [[ "$made" == 1 ]]; then
        say "  $cmd"
        say "Open macopt from Applications, or type: macopt"
    else
        [[ -z "$made" ]] || say "The macopt command was not made: $cmd could not be written."
        say "Open the app to start macopt, or run: open $(quote "$APP")"
    fi
    local un=""
    [[ "$app_dir" != /Applications && "$app_dir" != "$HOME/Applications" ]] && un+=" --app-dir $(quote "$app_dir")"
    [[ "$bin_dir" != /usr/local/bin ]] && un+=" --bin-dir $(quote "$bin_dir")"
    say "Remove it with: bash \"$APP/Contents/Resources/macopt/uninstall.sh\"$un"
}

APP=""
main "$@"
