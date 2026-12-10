# kind: write
# Release files: tools/build-release.sh builds them, install.sh puts
# macopt.app in /Applications and the command in /usr/local/bin, the app
# opens macopt in Terminal, a second install updates in place, and
# uninstall.sh removes both (with --purge, the data too).

V=0.0.0-beta.1
DIST="$CASE_OUT/dist"
APP=/Applications/macopt.app
CMD=/usr/local/bin/macopt
# uninstall.sh --purge removes macopt's state (MACOPT_STATE_DIR, which
# tests/lib.sh sets per case) and its config folder.
DATA="$MACOPT_STATE_DIR"
export XDG_CONFIG_HOME="$CASE_OUT/config"
CONF="$XDG_CONFIG_HOME/macopt"

if [[ -e "$APP" || -e "$CMD" ]]; then
    skip "macopt is already installed on this runner"
fi
running() { pgrep -f "macopt.app/Contents/Resources/macopt/bin/macopt" > /dev/null; }
wait_for() { # wait_for <seconds> <command...>
    local n=$(( $1 * 2 ))
    shift
    while (( n-- > 0 )); do "$@" && return 0; sleep 0.5; done
    return 1
}
not() { ! "$@"; }

check "build" tools/build-release.sh "$V" "$DIST"
check "checksum file" eval '(cd "$DIST" && shasum -a 256 -c -s macopt.tar.gz.sha256)'
check "the release's install.sh names the version" grep -q "^MACOPT_INSTALL_VERSION=\"$V\"" "$DIST/install.sh"
check "the tarball's install.sh does not (it updates to the latest)" \
    eval 'tar -xzOf "$DIST/macopt.tar.gz" macopt/install.sh | grep -q "^MACOPT_INSTALL_VERSION=\"\""'

# A damaged download is refused before anything is written.
mkdir -p "$CASE_OUT/bad" && cp "$DIST/macopt.tar.gz" "$CASE_OUT/bad/macopt.tar.gz"
printf '%064d  macopt.tar.gz\n' 0 > "$CASE_OUT/bad/macopt.tar.gz.sha256"
check "wrong checksum refused" eval '! "$DIST/install.sh" --from "$CASE_OUT/bad/macopt.tar.gz" --app-dir "$CASE_OUT/bad" --bin-dir "$CASE_OUT/bad" > "$CASE_OUT/bad/out.txt" 2>&1'
check "it says why" grep -q "does not match its checksum" "$CASE_OUT/bad/out.txt"
check "nothing written" test ! -e "$CASE_OUT/bad/macopt.app"
check "a folder given that cannot be written is not swapped for another" \
    eval '! "$DIST/install.sh" --from "$DIST/macopt.tar.gz" --app-dir /System --bin-dir "$CASE_OUT/bad" > /dev/null 2>&1 && [[ ! -e "$HOME/Applications/macopt.app" ]]'

check "install" "$DIST/install.sh" --from "$DIST/macopt.tar.gz"
check "app id" eq "$(defaults read "$APP/Contents/Info" CFBundleIdentifier 2>&1)" com.github.koding88.macopt
check "app version" eq "$(defaults read "$APP/Contents/Info" CFBundleVersion 2>&1)" "$V"
check "app icon" test -s "$APP/Contents/Resources/macopt.icns"
check "command" eq "$("$CMD" --version 2>&1)" "macopt $V"
check "command is a script, not a link" eval '[[ -f "$CMD" && ! -L "$CMD" ]]'

# Opening the app runs macopt in a Terminal window. On macos-26-intel
# Terminal at times ran nothing for minutes (runs 46570842958,
# 46574503201): when a plain .command file does not run either, the runner
# is at fault and it is a warning, not a failure. Where Terminal works,
# macopt ran within 10.6 s in all 142 passes (slowest: run 47013415598), so
# 30 s is plenty; a macopt that starts while the probe runs still gets 10 s.
terminal_runs() { # terminal_runs — Terminal runs a plain .command file within 30 s
    local f="$CASE_OUT/probe.command" m="$CASE_OUT/probe.ran"
    printf '#!/bin/bash\ntouch %q\n' "$m" > "$f" && chmod 755 "$f" \
        && open -a Terminal "$f" && wait_for 30 test -e "$m"
}
check "open the app" open "$APP"
if wait_for 30 running; then
    check "macopt runs in Terminal" true
elif terminal_runs; then
    check "macopt runs in Terminal (a plain .command file does)" wait_for 10 running
else
    printf 'skip macopt runs in Terminal: Terminal ran nothing, not even a plain .command file\n'
    printf '::warning::%s: macopt runs in Terminal skipped, Terminal ran nothing for 60 s\n' \
        "$CASE" >> "$CASE_OUT/warnings"
fi
pkill -f "macopt.app/Contents/Resources/macopt/bin/macopt"
# A Terminal that ran nothing does not answer either: without a limit
# osascript waits its default 2 minutes (120.2-120.9 s in 39 of 41
# macos-26-intel jobs; at most 2.1 s where Terminal works).
osascript -e 'with timeout of 10 seconds' -e 'tell application "Terminal" to quit' \
    -e 'end timeout' > /dev/null 2>&1
check "macopt stopped" wait_for 10 not running

# A second install replaces the app in one step.
touch "$APP/Contents/Resources/macopt/stale-file"
check "install again" "$DIST/install.sh" --from "$DIST/macopt.tar.gz"
check "the old copy is gone" test ! -e "$APP/Contents/Resources/macopt/stale-file"
check "no temporary copies left" eval '[[ -z "$(ls -A /Applications | grep "^\.macopt\.app")" ]]'

# Refuses to replace what is not macopt's.
mkdir -p "$CASE_OUT/other/macopt.app/Contents"
plist_other="$CASE_OUT/other/macopt.app/Contents/Info.plist"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.other</string></dict></plist>\n' > "$plist_other"
check "another app is not replaced" eval '! "$DIST/install.sh" --from "$DIST/macopt.tar.gz" --app-dir "$CASE_OUT/other" --bin-dir "$CASE_OUT/bin"'
check "another app is still there" grep -q com.example.other "$plist_other"

# Uninstall: app and command go; the data stays without --purge.
mkdir -p "$DATA" "$CONF" && printf 'kept\n' > "$DATA/macopttest-marker" && printf 'lang=en\n' > "$CONF/config"
check "uninstall" "$DIST/uninstall.sh" --yes
check "app removed" test ! -e "$APP"
check "command removed" test ! -e "$CMD"
check "data kept" test -f "$DATA/macopttest-marker"
check "install for purge" "$DIST/install.sh" --from "$DIST/macopt.tar.gz"
check "--yes does not cover --purge" eval '! "$DIST/uninstall.sh" --yes --purge < /dev/null > "$CASE_OUT/purge.txt" 2>&1'
check "it says how" grep -q "run again with --yes-purge" "$CASE_OUT/purge.txt"
check "nothing removed yet" eval '[[ -e "$APP" && -e "$DATA" ]]'
check "uninstall --yes-purge" "$DIST/uninstall.sh" --yes --yes-purge
check "data removed" test ! -e "$DATA"
check "config removed" test ! -e "$CONF"
