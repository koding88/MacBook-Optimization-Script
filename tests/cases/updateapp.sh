# kind: read
# macopt.app updates itself, end to end, inside this case's folder and
# without the network: two releases built with tools/build-release.sh are
# served from a fake GitHub by a stand-in for curl; the first is installed
# with --app-dir and then updated to the second by its own copy (the
# functions key U runs). The old copy's install.sh is replaced by one that
# fails: the update must run the new release's own install.sh. On CI, key U
# also does it in the real screen. Last, an account that may not write the
# command: the app is installed all the same, and a command that is there
# already is kept.
# Nothing goes to /Applications or /usr/local/bin. Releases are built from
# HEAD: commit first.

xcode-select -p > /dev/null 2>&1 || skip "building a release needs the Xcode command line tools"
[[ "$CASE_OUT" != *" "* ]] || skip "the fake GitHub is a file:// URL: the output folder must have no spaces"
export HOME="$CASE_OUT/home" XDG_CONFIG_HOME="$CASE_OUT/config"
V1=0.0.1
V2=0.0.2
GH="$CASE_OUT/github"
APPS="$CASE_OUT/Applications"
BIN="$CASE_OUT/bin"
APP="$APPS/macopt.app"
R="$APP/Contents/Resources/macopt"
mkdir -p "$HOME" "$APPS" "$BIN" "$CASE_OUT/shim"

check "build $V1" eval 'tools/build-release.sh "$V1" "$CASE_OUT/r1" > "$CASE_OUT/build1.txt" 2>&1'
check "build $V2" eval 'tools/build-release.sh "$V2" "$GH/download/v$V2" > "$CASE_OUT/build2.txt" 2>&1'
(( FAILS == 0 )) || exit 1

# GitHub's answer, newest first: a draft and a beta that a stable copy
# must not take, the release to update to, the installed one.
cat > "$GH/api.json" <<EOF
[
 {"tag_name": "v0.0.4", "draft": true, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v0.0.3-beta.1", "draft": false, "prerelease": true, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v$V2", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]},
 {"tag_name": "v$V1", "draft": false, "prerelease": false, "assets": [{"name": "macopt.tar.gz"}, {"name": "macopt.tar.gz.sha256"}]}
]
EOF
# curl for this case: GitHub's URLs go to the folder above, anything else on
# the network fails.
cat > "$CASE_OUT/shim/curl" <<EOF
#!/bin/bash
dl=https://github.com/koding88/MacBook-Optimization-Script/releases/download/
a=()
for x in "\$@"; do
    case "\$x" in
        "\$dl"*) x="file://$GH/download/\${x#"\$dl"}" ;;
        https://api.github.com/repos/koding88/MacBook-Optimization-Script/releases*) x="file://$GH/api.json" ;;
        http://*|https://*) echo "no network in this test: \$x" >&2; exit 7 ;;
    esac
    a[\${#a[@]}]="\$x"
done
exec /usr/bin/curl "\${a[@]}"
EOF
# sudo as a standard account meets it; the real one never runs here.
printf '#!/bin/bash\necho "tester is not in the sudoers file." >&2\nexit 1\n' > "$CASE_OUT/shim/sudo"
chmod 755 "$CASE_OUT/shim/curl" "$CASE_OUT/shim/sudo"
export PATH="$CASE_OUT/shim:$PATH"

# upd <version> <code> — run code in the installed copy, with its own update.sh
upd() {
    env MACOPT_ROOT="$R" MACOPT_VERSION="$1" /bin/bash -c \
        'set -u; . "$MACOPT_ROOT/src/core/state.sh"; . "$MACOPT_ROOT/src/core/update.sh"; '"$2"
}
# install_v1 — the old release, whose install.sh must not be used to update
install_v1() {
    "$CASE_OUT/r1/install.sh" --from "$CASE_OUT/r1/macopt.tar.gz" --app-dir "$APPS" --bin-dir "$BIN" \
        > "$CASE_OUT/install1.txt" 2>&1 \
        && printf '#!/bin/bash\ntouch %q\nexit 99\n' "$CASE_OUT/old-installer-ran" > "$R/install.sh"
}
# update <version> — the steps key U runs, in the installed copy
update() {
    rm -rf "${CASE_OUT:?}/dl" && mkdir "$CASE_OUT/dl" \
        && upd "$V1" "upd_kind; upd_download $1 '$CASE_OUT/dl' && upd_sum '$CASE_OUT/dl' && upd_install '$CASE_OUT/dl'"
}

check "install $V1 in the case's folder" install_v1
check "the app is $V1" eq "$("$R/bin/macopt" --version 2>&1)" "macopt $V1"
check "the command runs it" eq "$("$BIN/macopt" --version 2>&1)" "macopt $V1"
cmd_before=$(cat "$BIN/macopt")
cmd_time=$(stat -f %m "$BIN/macopt")

check "it knows it is an app" eq "$(upd "$V1" 'upd_kind; printf "%s %s" "$UPD_KIND" "$UPD_APP_DIR"')" "app $APPS"
check "it finds $V2, not the draft or the beta" \
    eq "$(upd "$V1" 'upd_check 5 && upd_known && printf %s "$UPD_NEW"')" "$V2"
check "it can write the app's folder" upd "$V1" 'upd_kind; upd_writable'
chmod 555 "$APPS"
check "a folder it cannot write is noticed" upd "$V1" 'upd_kind; ! upd_writable'
chmod 755 "$APPS"

check "a release that is not there fails" eval '! update 0.0.9 > "$CASE_OUT/missing.txt" 2>&1'
mkdir -p "$GH/download/v0.0.3"
cp "$GH/download/v$V2/macopt.tar.gz" "$GH/download/v0.0.3/"
printf '%064d  macopt.tar.gz\n' 0 > "$GH/download/v0.0.3/macopt.tar.gz.sha256"
check "a download that does not match its checksum is refused" eval '! update 0.0.3 > "$CASE_OUT/badsum.txt" 2>&1'
check "the app is still $V1" eq "$("$R/bin/macopt" --version 2>&1)" "macopt $V1"

touch "$R/stale-file"
check "update to $V2" eval 'update "$V2" > "$CASE_OUT/update.txt" 2>&1 && upd "$V1" "upd_verify $V2"'
check "with the new release's install.sh, not the old one" test ! -e "$CASE_OUT/old-installer-ran"
check "the app is $V2" eq "$("$R/bin/macopt" --version 2>&1)" "macopt $V2"
check "its Info.plist too" eq "$(defaults read "$APP/Contents/Info" CFBundleVersion 2>&1)" "$V2"
check "the old copy's files are gone" test ! -e "$R/stale-file"
check "no temporary copies left" eval '[[ -z "$(ls -A "$APPS" | grep "^\.macopt\.app")" ]]'
check "the command was left alone" eval '[[ "$(cat "$BIN/macopt")" == "$cmd_before" && "$(stat -f %m "$BIN/macopt")" == "$cmd_time" ]]'
check "and runs $V2" eq "$("$BIN/macopt" --version 2>&1)" "macopt $V2"
check "nothing newer for $V2" eq "$(upd "$V2" 'upd_check 5; upd_known; printf %s "$UPD_NEW"')" ""

# The command's folder is not there and cannot be made without admin rights.
# HOME is not set either: nothing of it is needed with these folders.
mkdir -p "$CASE_OUT/std" "$CASE_OUT/ro"; chmod 555 "$CASE_OUT/ro"
out=$(unset HOME; "$CASE_OUT/r1/install.sh" --from "$CASE_OUT/r1/macopt.tar.gz" --app-dir "$CASE_OUT/std" --bin-dir "$CASE_OUT/ro/bin" 2>&1; echo "rc=$?")
chmod 755 "$CASE_OUT/ro"
printf '%s\n' "$out" | sed 's/^/     /'
check "no rights for the command: installed, exit status 0" eval \
    'grep -qx "rc=0" <<< "$out" && [[ "$("$CASE_OUT/std/macopt.app/Contents/Resources/macopt/bin/macopt" --version 2>&1)" == "macopt $V1" ]]'
check "... it says that the command was not made, and names only the app" eval \
    'grep -q "^The macopt command was not made" <<< "$out" && ! grep -q "type: macopt" <<< "$out"'
# Installed again where the command is there and stays the same: it is kept,
# and no password is asked for it.
chmod 555 "$BIN"
out=$("$CASE_OUT/r1/install.sh" --from "$CASE_OUT/r1/macopt.tar.gz" --app-dir "$APPS" --bin-dir "$BIN" 2>&1)
chmod 755 "$BIN"
printf '%s\n' "$out" | sed 's/^/     /'
check "command there already, folder not writable: no password asked" eval '! grep -qE "password|sudoers" <<< "$out"'
check "... it says to type: macopt, and that runs the new app" eval \
    'grep -q "type: macopt" <<< "$out" && ! grep -q "not made" <<< "$out" && [[ "$("$BIN/macopt" --version 2>&1)" == "macopt $V1" ]]'

# Key U in the real screen: drive.py types into macopt, so on CI only.
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
    rm -f "${CASE_OUT:?}/state/update.tsv"
    check "install $V1 again" install_v1
    export DRIVE_BIN="$R/bin/macopt"
    check "key U updates the app and closes macopt" drive en 78 < <(printf '%s\n' \
        'timeout 120' 'key u' 'expect Newest release' 'key y' 'expect Press Enter to close macopt' 'key')
    unset DRIVE_BIN
    check "the app is $V2 again" eq "$("$R/bin/macopt" --version 2>&1)" "macopt $V2"
    check "the old install.sh was not used" test ! -e "$CASE_OUT/old-installer-ran"
    check "history records the update" eq "$(last_rc K_menu_update)" 0
else
    printf 'skip key U in the real screen: drive.py runs on CI only\n'
fi
