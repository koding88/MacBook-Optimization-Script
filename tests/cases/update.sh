# kind: read
# The update check without the network: version order, the channel (a beta
# sees betas and stable releases, a stable release only stable ones), the
# releases read from a fixture of the GitHub API, the daily cache (a
# malformed one is ignored), and how each kind of install is told apart.

MACOPT_ROOT="$PWD"
MACOPT_VERSION=2.0.0-beta.2
. src/core/state.sh
. src/core/update.sh
gt() { upd_gt "$1" "$2"; }
not() { ! "$@"; }

check "patch is newer" gt 2.0.1 2.0.0
check "numbers, not text: 2.10.0 > 2.9.0" gt 2.10.0 2.9.0
check "stable after its betas" gt 2.0.0 2.0.0-beta.9
check "beta.10 > beta.9" gt 2.0.0-beta.10 2.0.0-beta.9
check "next version's beta > this stable" gt 2.0.1-beta.1 2.0.0
check "same is not newer" not gt 2.0.0 2.0.0
check "older is not newer" not gt 1.9.9 2.0.0
check "a beta is not newer than its stable" not gt 2.0.0-beta.1 2.0.0
check "leading zeros are not octal" gt 2.0.09 2.0.8
check "not a version" not gt 2.0.0-rc.1 1.0.0
check "git describe is not a version" not gt 2.0.0-beta.1-3-g55a113d 1.0.0

# The API answer: newest first, as GitHub lists them.
FIX="$CASE_OUT/releases.json"
cat > "$FIX" <<'EOF'
[
 {"tag_name": "v2.2.0", "draft": true, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}]},
 {"tag_name": "v2.1.0-beta.1", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v2.0.1", "draft": false, "prerelease": false, "assets": [{"name": "notes.txt"}]},
 {"tag_name": "v2.0.0", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}]},
 {"tag_name": "v2.0.0-beta.10", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}]},
 {"tag_name": "v9.9.9\u001b[31m", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}]},
 {"tag_name": "v1.6", "draft": false, "prerelease": false, "assets": []},
 {"tag_name": "v2.0.0-beta.2", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}]}
]
EOF
lines=$(osascript -l JavaScript src/jxa/releases.js "$FIX" 2>&1)
printf '%s\n' "$lines" > "$CASE_OUT/releases.txt"
check "drafts and releases without macopt.tar.gz are left out" \
    eq "$(cut -f 1 <<< "$lines" | tr '\n' ' ')" "v2.1.0-beta.1 v2.0.0 v2.0.0-beta.10 v9.9.931m v2.0.0-beta.2 "
check "the pre-release flag is kept" eq "$(grep '^v2.1.0-beta.1' <<< "$lines" | cut -f 2)" 1

check "beta: the newest beta or stable" eq "$(upd_pick 2.0.0-beta.2 <<< "$lines")" 2.1.0-beta.1
check "stable: stable releases only" eq "$(upd_pick 1.9.0 <<< "$lines")" 2.0.0
check "stable, nothing newer" eq "$(upd_pick 2.0.0 <<< "$lines")" ""
check "beta after the last stable" eq "$(upd_pick 2.0.1-beta.1 <<< "$lines")" 2.1.0-beta.1
check "a stable tag marked pre-release is not for stable copies" \
    eq "$(printf 'v3.0.0\t1\nv2.0.0\t0\n' | upd_pick 1.0.0)" 2.0.0
check "malformed lines are skipped" \
    eq "$(printf 'v3.0.0\t2\nv3.0.0 \t0\n\nv2.0.0\t0\n' | upd_pick 1.0.0)" 2.0.0

# A check against the fixture writes the cache; the menu reads it.
MACOPT_VERSION=2.0.0-beta.2
UPD_API="file://$FIX"
check "check against the fixture" upd_check 5
check "cache line" eq "$(cut -f 2- "$UPD_CACHE")" "2.0.0-beta.2"$'\t'"2.1.0-beta.1"
check "cache mode 600" eq "$(stat -f %Lp "$UPD_CACHE")" 600
check "the menu knows the new version" upd_known
check "it is 2.1.0-beta.1" eq "$UPD_NEW" 2.1.0-beta.1
check "an unreachable API fails and keeps the cache" \
    eval '(UPD_API="file://$CASE_OUT/missing.json"; ! upd_check 5 2> /dev/null) && upd_known'

# Written by another version (this copy was updated since): not used.
MACOPT_VERSION=2.1.0-beta.1
check "cache of another version is ignored" not upd_known
MACOPT_VERSION=2.0.0-beta.2

# The cache is untrusted: anything off the format means "nothing known".
bad() { printf "$1" > "$UPD_CACHE"; ! upd_known; }
now=$(date +%s)
check "valid by hand" eval 'printf "%s\t2.0.0-beta.2\t2.0.0\n" "$now" > "$UPD_CACHE" && upd_known'
check "no newer version: -" bad "$now\t2.0.0-beta.2\t-\n"
check "extra field" bad "$now\t2.0.0-beta.2\t2.0.0\tx\n"
check "shell in the version" bad "$now\t2.0.0-beta.2\t\$(touch $CASE_OUT/pwned)\n"
check "escape codes" bad "$now\t2.0.0-beta.2\t2.0.0\033[31m\n"
check "older than this copy" bad "$now\t2.0.0-beta.2\t1.0.0\n"
check "too many digits" bad "$now\t2.0.0-beta.2\t2.0.0000000\n"
check "a long line" bad "$now\t2.0.0-beta.2\t2.0.0$(printf '%0200d' 0)\n"
check "empty" bad ""
check "nothing was run" test ! -e "$CASE_OUT/pwned"
MACOPT_VERSION=2.0.0
check "a beta in the cache of a stable copy" bad "$now\t2.0.0\t2.1.0-beta.1\n"

# The automatic check: off with MACOPT_NO_UPDATE_CHECK, and never for a
# checkout; otherwise once a day.
MACOPT_VERSION=2.0.0-beta.2
printf '%s\t2.0.0-beta.2\t-\n' "$now" > "$UPD_CACHE"
before=$(cat "$UPD_CACHE")
MACOPT_ROOT="$CASE_OUT/macopt.app/Contents/Resources/macopt"
mkdir -p "$MACOPT_ROOT/src/jxa" && cp src/jxa/releases.js "$MACOPT_ROOT/src/jxa/"
check "fresh cache: no check" eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; sleep 1; [[ "$(cat "$UPD_CACHE")" == "$before" ]]'
printf '%s\t2.0.0-beta.2\t-\n' "$(( now - 90000 ))" > "$UPD_CACHE"
check "off with MACOPT_NO_UPDATE_CHECK=1" \
    eval 'MACOPT_NO_UPDATE_CHECK=1 upd_auto; sleep 1; ! upd_known'
check "a day old: checks in the background" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; for i in 1 2 3 4 5 6 7 8 9 10; do upd_known && break; sleep 0.5; done; upd_known'
printf '%s\t2.0.0-beta.2\t-\n' "$(( now + 90000 ))" > "$UPD_CACHE"
check "a time in the future counts as old" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; for i in 1 2 3 4 5 6 7 8 9 10; do upd_known && break; sleep 0.5; done; upd_known'
rm -f "$UPD_CACHE"
MACOPT_ROOT="$PWD"
check "a checkout never checks" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; sleep 1; [[ ! -e "$UPD_CACHE" ]]'

# Kinds of install, from where macopt runs.
kind() { MACOPT_ROOT="$1" MACOPT_VERSION="$2"; upd_kind; printf '%s %s' "$UPD_KIND" "$UPD_APP_DIR"; }
mkdir -p "$CASE_OUT/co/.git"
check "git checkout" eq "$(kind "$CASE_OUT/co" 2.0.0)" "git "
check "not a release" eq "$(kind "$CASE_OUT/x" 2.0.0-beta.1-3-g55a113d)" "dev "
check "dev" eq "$(kind "$CASE_OUT/x" dev)" "dev "
check "app" eq "$(kind "/Applications/macopt.app/Contents/Resources/macopt" 2.0.0)" "app /Applications"
check "app in ~/Applications" eq "$(kind "/Users/a b/Applications/macopt.app/Contents/Resources/macopt" 2.0.0)" "app /Users/a b/Applications"
check "Homebrew" eq "$(kind "/opt/homebrew/Cellar/macopt/2.0.0/libexec" 2.0.0)" "brew "
check "Homebrew on Intel" eq "$(kind "/usr/local/Cellar/macopt/2.0.0/libexec" 2.0.0)" "brew "
check "anything else" eq "$(kind "$CASE_OUT/x" 2.0.0)" "other "
MACOPT_VERSION=2.0.0
check "install line, stable" eq "$(upd_line)" \
    "curl -fsSL https://github.com/koding88/MacBook-Optimization-Script/releases/latest/download/install.sh | bash"
MACOPT_VERSION=2.0.0-beta.2
check "install line, beta" eq "$(upd_line)" \
    "curl -fsSL https://github.com/koding88/MacBook-Optimization-Script/releases/latest/download/install.sh | bash -s -- --beta"
