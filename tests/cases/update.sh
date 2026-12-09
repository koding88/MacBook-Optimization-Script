# kind: read
# The update check without the network: version order, the channel (a beta
# sees betas and stable releases, a stable release only stable ones), the
# releases read from a fixture of the GitHub API, the daily cache (a
# malformed one is ignored), the main menu's line, the install line, the
# checksum step, and how each kind of install is told apart.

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
 {"tag_name": "v2.2.0", "draft": true, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v2.1.0-beta.1", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v2.0.2", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}]},
 {"tag_name": "v2.0.1", "draft": false, "prerelease": false, "assets": [{"name": "notes.txt"}]},
 {"tag_name": "v2.0.0", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz.sha256"}, {"name": "macopt.tar.gz"}]},
 {"tag_name": "v2.0.0-beta.10", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v2.0.1+2", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v9.9.9\u001b[31m", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v1.6", "draft": false, "prerelease": false, "assets": []},
 {"tag_name": "v2.0.0-beta.2", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]}
]
EOF
lines=$(osascript -l JavaScript src/jxa/releases.js "$FIX" 2>&1)
printf '%s\n' "$lines" > "$CASE_OUT/releases.txt"
check "drafts and releases without macopt.tar.gz and its .sha256 are left out" \
    eq "$(cut -f 1 <<< "$lines" | tr '\n' ' ')" "v2.1.0-beta.1 v2.0.0 v2.0.0-beta.10 v2.0.0-beta.2 "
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
check "fetch: the newest for this copy" eq "$(upd_fetch 5)" 2.1.0-beta.1
check "check against the fixture" upd_check 5
check "cache line" eq "$(cut -f 2- "$UPD_CACHE")" "2.0.0-beta.2"$'\t'"2.1.0-beta.1"
check "cache mode 600" eq "$(stat -f %Lp "$UPD_CACHE")" 600
check "the menu knows the new version" upd_known
check "it is 2.1.0-beta.1" eq "$UPD_NEW" 2.1.0-beta.1
check "an unreachable API fails (1) and keeps the cache" \
    eval '(UPD_API="file://$CASE_OUT/missing.json"; upd_check 5 2> /dev/null; (( $? == 1 ))) && upd_known'
# A state folder macopt cannot write (owned by root after an old `sudo
# macopt`): not mistaken for "no network", and the automatic check does not
# run for nothing on every start.
mkdir -p "$CASE_OUT/ro" && chmod 500 "$CASE_OUT/ro"
check "a cache it cannot write fails differently (2)" \
    eval '(UPD_CACHE="$CASE_OUT/ro/update.tsv"; upd_check 5; (( $? == 2 )))'
check "and the automatic check is not started" \
    eval '(UPD_CACHE="$CASE_OUT/ro/update.tsv"; MACOPT_ROOT="$CASE_OUT/macopt.app/Contents/Resources/macopt"; MACOPT_NO_UPDATE_CHECK= upd_auto; [[ -z "$UPD_PID" ]])'
chmod 700 "$CASE_OUT/ro"

# Written by another version (this copy was updated since): not used.
MACOPT_VERSION=2.1.0-beta.1
check "cache of another version is ignored" not upd_known
MACOPT_VERSION=2.0.0-beta.2

# The cache is untrusted: anything off the format means "nothing known",
# without an error.
bad() { printf "$1" > "$UPD_CACHE"; ! upd_known 2> "$CASE_OUT/bad.err" && [[ ! -s "$CASE_OUT/bad.err" ]]; }
now=$(date +%s)
check "valid by hand" eval 'printf "%s\t2.0.0-beta.2\t2.0.0\n" "$now" > "$UPD_CACHE" && upd_known'
check "no newer version: -" bad "$now\t2.0.0-beta.2\t-\n"
check "extra field" bad "$now\t2.0.0-beta.2\t2.0.0\tx\n"
check "shell in the version" bad "$now\t2.0.0-beta.2\t\$(touch $CASE_OUT/pwned)\n"
check "escape codes" bad "$now\t2.0.0-beta.2\t2.0.0\033[31m\n"
check "older than this copy" bad "$now\t2.0.0-beta.2\t1.0.0\n"
check "too many digits" bad "$now\t2.0.0-beta.2\t2.0.0000000\n"
check "a long line" bad "$now\t2.0.0-beta.2\t2.0.0$(printf '%0200d' 0)\n"
check "a time with a leading zero (octal to bash)" bad "0999\t2.0.0-beta.2\t2.0.0\n"
check "empty" bad ""
check "nothing was run" test ! -e "$CASE_OUT/pwned"
MACOPT_VERSION=2.0.0
check "a beta in the cache of a stable copy" bad "$now\t2.0.0\t2.1.0-beta.1\n"

# The main menu's line, from the cache.
MACOPT_VERSION=2.0.0-beta.2
. src/core/theme.sh
. src/core/log.sh
. src/core/i18n.sh
. src/screens/update.sh
i18n_load en
theme_init > /dev/null
W=78
printf '%s\t2.0.0-beta.2\t2.1.0-beta.1\n' "$now" > "$UPD_CACHE"
check "the menu says a new version is out" eq "$(upd_notice)" $'\n  macopt 2.1.0-beta.1 is available: press U'
printf '%s\t2.0.0-beta.2\t-\n' "$now" > "$UPD_CACHE"
check "and nothing when there is none" eq "$(upd_notice)" ""
check "the main menu prints it" grep -q '^ *upd_notice$' src/menu.sh

# The automatic check: off with MACOPT_NO_UPDATE_CHECK, never for a
# checkout, otherwise once a day. A stand-in for curl records each call;
# UPD_PID is the background check upd_auto started.
mkdir -p "$CASE_OUT/shim"
printf '#!/bin/bash\necho "$*" >> %q\nexec /usr/bin/curl "$@"\n' "$CASE_OUT/curl.calls" > "$CASE_OUT/shim/curl"
chmod 755 "$CASE_OUT/shim/curl"
PATH="$CASE_OUT/shim:$PATH"
calls() { if [[ -f "$CASE_OUT/curl.calls" ]]; then wc -l < "$CASE_OUT/curl.calls" | tr -d ' '; else echo 0; fi; }
# finished — the background check has ended (at most 10 s)
finished() {
    local n=100
    while kill -0 "$UPD_PID" 2>/dev/null && (( n-- > 0 )); do sleep 0.1; done
    ! kill -0 "$UPD_PID" 2>/dev/null
}
MACOPT_ROOT="$CASE_OUT/macopt.app/Contents/Resources/macopt"
mkdir -p "$MACOPT_ROOT/src/jxa" && cp src/jxa/releases.js "$MACOPT_ROOT/src/jxa/"
printf '%s\t2.0.0-beta.2\t-\n' "$now" > "$UPD_CACHE"
check "fresh cache: no check" eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; [[ -z "$UPD_PID" ]] && eq "$(calls)" 0'
printf '%s\t2.0.0-beta.2\t-\n' "$(( now - 90000 ))" > "$UPD_CACHE"
check "off with MACOPT_NO_UPDATE_CHECK=1" \
    eval 'MACOPT_NO_UPDATE_CHECK=1 upd_auto; [[ -z "$UPD_PID" ]] && eq "$(calls)" 0'
check "a day old: checks in the background" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; [[ -n "$UPD_PID" ]] && finished && eq "$(calls)" 1 && upd_known'
check "the start of that check is kept" eval '(( $(cat "$UPD_TRIED") >= now ))'
# Offline or refused, the cache stays old: not tried again within a day.
printf '%s\t2.0.0-beta.2\t-\n' "$(( now - 90000 ))" > "$UPD_CACHE"
check "a failed check is not tried again the same day" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; [[ -z "$UPD_PID" ]] && eq "$(calls)" 1'
printf '%s\n' "$(( now - 90000 ))" > "$UPD_TRIED"
printf '%s\t2.0.0-beta.2\t-\n' "$(( now + 90000 ))" > "$UPD_CACHE"
check "a time in the future counts as old" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; [[ -n "$UPD_PID" ]] && finished && eq "$(calls)" 2 && upd_known'
rm -f "$UPD_CACHE"
MACOPT_ROOT="$PWD"
check "a checkout never checks" \
    eval 'MACOPT_NO_UPDATE_CHECK= upd_auto; [[ -z "$UPD_PID" ]] && eq "$(calls)" 2'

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

# The install line: pinned to the release when it is known (that release's
# install.sh names its version), into the same folder when one is given.
GHR=https://github.com/koding88/MacBook-Optimization-Script/releases
check "install line for a known release" eq "$(upd_line 2.1.0-beta.1)" \
    "curl -fsSL $GHR/download/v2.1.0-beta.1/install.sh | bash"
check "install line into the app's folder" eq "$(upd_line 2.0.0 "/Users/a b/Applications")" \
    "curl -fsSL $GHR/download/v2.0.0/install.sh | bash -s -- --app-dir '/Users/a b/Applications'"
check "install line keeps the folder's letters" eq "$(upd_line 2.0.0 "/Users/Ánh/Tài liệu/it's")" \
    "curl -fsSL $GHR/download/v2.0.0/install.sh | bash -s -- --app-dir '/Users/Ánh/Tài liệu/it'\\''s'"
MACOPT_VERSION=2.0.0
check "no release known, stable" eq "$(upd_line)" "curl -fsSL $GHR/latest/download/install.sh | bash"
MACOPT_VERSION=2.0.0-beta.2
check "no release known, beta" eq "$(upd_line)" "curl -fsSL $GHR/latest/download/install.sh | bash -s -- --beta"

# The checksum file may only name macopt.tar.gz.
S="$CASE_OUT/sum"
mkdir -p "$S" && printf 'x\n' > "$S/macopt.tar.gz" && printf 'y\n' > "$S/other"
(cd "$S" && shasum -a 256 macopt.tar.gz > macopt.tar.gz.sha256)
check "checksum matches" upd_sum "$S"
printf '%064d  macopt.tar.gz\n' 0 > "$S/macopt.tar.gz.sha256"
check "checksum does not match" not upd_sum "$S"
(cd "$S" && shasum -a 256 other > macopt.tar.gz.sha256)
check "a checksum file naming another file" not upd_sum "$S"
