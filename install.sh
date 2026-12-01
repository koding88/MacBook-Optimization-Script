#!/bin/bash
# install.sh — installs macopt: macopt.app in /Applications (it holds all of
# macopt; opening it runs macopt in Terminal) and the `macopt` command in
# /usr/local/bin. Run it again to update. Needs macOS 10.15 or later.
#
#   curl -fsSL https://github.com/koding88/MacBook-Optimization-Script/releases/latest/download/install.sh | bash
#
# options: --beta           the newest release, betas included
#          --version X      that release (2.0.0-beta.1)
#          --from FILE      a macopt.tar.gz already downloaded (checked
#                           against FILE.sha256 when it is there)
#          --app-dir DIR    instead of /Applications
#          --bin-dir DIR    instead of /usr/local/bin
# The download is checked against the release's macopt.tar.gz.sha256.
set -u

REPO=koding88/MacBook-Optimization-Script
MACOPT_INSTALL_VERSION=""   # a release's own copy names its version here
APP_ID=com.github.koding88.macopt
MARK="# macopt command, written by install.sh"

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }

beta=0 want="" from="" app_dir=/Applications bin_dir=/usr/local/bin
while (( $# > 0 )); do
    case "$1" in
        --beta) beta=1 ;;
        --version) want="${2:-}"; shift ;;
        --from) from="${2:-}"; shift ;;
        --app-dir) app_dir="${2:-}"; shift ;;
        --bin-dir) bin_dir="${2:-}"; shift ;;
        -h|--help) say "usage: install.sh [--beta] [--version X] [--from FILE] [--app-dir DIR] [--bin-dir DIR]"; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
    shift
done

[[ "$(uname -s)" == Darwin ]] || die "macopt runs on macOS only"
os=$(sw_vers -productVersion)
IFS=. read -r os_ma os_mi _ <<< "$os"
(( os_ma > 10 || (os_ma == 10 && os_mi >= 15) )) || die "macopt needs macOS 10.15 or later (this Mac: $os)"

tmp=$(mktemp -d) || die "cannot make a temporary folder"
trap 'rm -rf "$tmp"' EXIT

# tag_for — the release tag to install, from the GitHub API (JSON read with
# JavaScript for Automation: nothing to install first).
tag_for() {
    local json
    json=$(curl -fsSL --retry 3 "https://api.github.com/repos/$REPO/releases?per_page=30") \
        || die "cannot reach GitHub to find the release"
    osascript -l JavaScript - "$json" "$beta" <<'EOF'
function run(a) {
    var list = JSON.parse(a[0]), beta = a[1] === "1";
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (r.draft || (r.prerelease && !beta)) continue;
        if (r.assets.some(function (x) { return x.name === "macopt.tar.gz"; })) return r.tag_name;
    }
    return "";
}
EOF
}

if [[ -n "$from" ]]; then
    [[ -f "$from" ]] || die "no such file: $from"
    cp "$from" "$tmp/macopt.tar.gz"
    if [[ -f "$from.sha256" ]]; then
        cp "$from.sha256" "$tmp/macopt.tar.gz.sha256"
    else
        say "No $from.sha256 next to it: the file is not checked."
    fi
else
    if [[ -n "$want" ]]; then tag="v${want#v}"
    elif [[ -n "$MACOPT_INSTALL_VERSION" ]]; then tag="v$MACOPT_INSTALL_VERSION"
    else
        tag=$(tag_for)
        [[ -n "$tag" ]] || die "no macopt release found$( (( beta )) || printf ' (only betas so far? add --beta)')"
    fi
    say "Downloading macopt ${tag#v}…"
    base="https://github.com/$REPO/releases/download/$tag"
    curl -fsSL --retry 3 -o "$tmp/macopt.tar.gz" "$base/macopt.tar.gz" \
        && curl -fsSL --retry 3 -o "$tmp/macopt.tar.gz.sha256" "$base/macopt.tar.gz.sha256" \
        || die "cannot download $tag (does that release exist?)"
fi
if [[ -f "$tmp/macopt.tar.gz.sha256" ]]; then
    (cd "$tmp" && shasum -a 256 -c -s macopt.tar.gz.sha256) || die "the download does not match its checksum"
fi
tar -xzf "$tmp/macopt.tar.gz" -C "$tmp" || die "cannot unpack macopt.tar.gz"
src="$tmp/macopt"
for f in bin/macopt macos/Info.plist macos/launcher macos/macopt.command macos/macopt.icns; do
    [[ -f "$src/$f" ]] || die "the archive has no $f"
done
version=$("$src/bin/macopt" --version 2>/dev/null) || die "the downloaded macopt does not run"

# ---------------------------------------------------------------- macopt.app
# /Applications needs no password for an admin; a standard user gets
# ~/Applications instead.
if [[ ! -w "$app_dir" ]]; then
    say "$app_dir is not writable for you: using ~/Applications."
    app_dir="$HOME/Applications"
    mkdir -p "$app_dir" || die "cannot make $app_dir"
fi
app="$app_dir/macopt.app"
if [[ -e "$app" ]]; then
    id=$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null)
    [[ "$id" == "$APP_ID" ]] || die "$app exists and is not macopt's; move it away first"
fi
new="$app_dir/.macopt.app.new.$$"
rm -rf "$new"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources" || die "cannot write in $app_dir"
cp "$src/macos/Info.plist" "$new/Contents/Info.plist"
cp "$src/macos/launcher" "$new/Contents/MacOS/macopt"
cp "$src/macos/macopt.command" "$new/Contents/Resources/macopt.command"
cp "$src/macos/macopt.icns" "$new/Contents/Resources/macopt.icns"
cp -R "$src" "$new/Contents/Resources/macopt"
rm -rf "$new/Contents/Resources/macopt/macos"
chmod 755 "$new/Contents/MacOS/macopt" "$new/Contents/Resources/macopt.command"
xattr -cr "$new" 2>/dev/null
# Swap in one step so a failed copy never leaves half an app.
old="$app_dir/.macopt.app.old.$$"
[[ -e "$app" ]] && { mv "$app" "$old" || die "cannot replace $app"; }
mv "$new" "$app" || { [[ -e "$old" ]] && mv "$old" "$app"; die "cannot install $app"; }
rm -rf "$old"
touch "$app"

# ---------------------------------------------------------------- the command
# A small script, not a symlink: bin/macopt finds its files next to itself.
cmd="$bin_dir/macopt"
if [[ -e "$cmd" || -L "$cmd" ]] && ! grep -qF "$MARK" "$cmd" 2>/dev/null; then
    say "$cmd exists and was not written by install.sh (Homebrew?); left as it is."
    say "Run macopt with: \"$app/Contents/Resources/macopt/bin/macopt\""
else
    printf '#!/bin/bash\n%s: runs the copy inside macopt.app.\nexec "%s/Contents/Resources/macopt/bin/macopt" "$@"\n' \
        "$MARK" "$app" > "$tmp/macopt.cmd"
    chmod 755 "$tmp/macopt.cmd"
    if [[ -d "$bin_dir" && -w "$bin_dir" ]]; then
        cp "$tmp/macopt.cmd" "$cmd" || die "cannot write $cmd"
    else
        say "Writing $cmd needs your password (once):"
        sudo mkdir -p "$bin_dir" && sudo cp "$tmp/macopt.cmd" "$cmd" && sudo chmod 755 "$cmd" \
            || die "cannot write $cmd; run macopt from the app instead"
    fi
fi

say ""
say "Installed $version:"
say "  $app"
[[ -f "$cmd" ]] && grep -qF "$MARK" "$cmd" && say "  $cmd"
say "Open macopt from Applications, or type: macopt"
say "Remove it with: bash \"$app/Contents/Resources/macopt/uninstall.sh\""
