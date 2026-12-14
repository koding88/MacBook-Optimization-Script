# kind: read
# Ctrl-C while an action runs (Cleanup › Developer caches, on fake uv and
# bun): the step that is running ends (it is not cut halfway), no new item
# starts, the result card and the History line say it was stopped, and then
# macopt quits with 130. With colours and without (NO_COLOR); with a step
# that would catch Ctrl-C itself (as node and docker do); and with Ctrl-C
# between two steps (while macopt measures a folder).
unset DOCKER_HOST DOCKER_CONTEXT BUILDX_BUILDER HF_HOME HF_HUB_CACHE \
    HUGGINGFACE_HUB_CACHE XDG_CACHE_HOME BUN_INSTALL_CACHE_DIR BUN_INSTALL \
    HOMEBREW_CACHE GOMODCACHE GOPATH npm_config_cache NPM_CONFIG_CACHE
. tests/fake.sh
# This Mac's Docker engine is not asked.
fake docker 'exit 1'

S="$CASE_OUT/st"
mkdir -p "$S"
UVD="$HOME/.cache/uv"
BUND="$HOME/.bun/install/cache"
export S UVD BUND
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1024 count="$2" 2>/dev/null; }

# uv's prune ($S/mode): plain, 3 s; catch, 3 s that a Ctrl-C reaching it
# would end (130); gap, at once, then du measuring uv's folder takes 3 s.
fake uv '
case "$1 $2" in
    "cache dir")   printf "%s\n" "$UVD" ;;
    "cache prune")
        : > "$S/uv.started"
        case "$(cat "$S/mode")" in
            plain) sleep 3 ;;
            catch) python3 -c "import signal, sys, time
signal.signal(signal.SIGINT, lambda *a: sys.exit(130))
time.sleep(3)" || exit $? ;;
        esac
        rm -f "$UVD/old.bin"; : > "$S/uv.done" ;;
    *) exit 2 ;;
esac'
fake du '
if [[ "$(cat "$S/mode")" == gap && -f "$S/uv.done" && "${*: -1}" == "$UVD" ]]; then
    : > "$S/du.started"; sleep 3
fi
exec /usr/bin/du "$@"'
fake bun '
case "$*" in
    --version)        echo 1.4.5 ;;
    "pm cache")       printf "%s\n" "$BUND" ;;
    "pm cache prune") rm -f "$BUND/old.tgz" ;;
    *) exit 2 ;;
esac'

seed() {
    rm -rf "$HOME/.cache" "$HOME/.bun" "$MACOPT_STATE_DIR"
    blob "$UVD/old.bin" 300
    blob "$BUND/old.tgz" 200
    rm -f "$S/uv.done" "$S/uv.started" "$S/du.started"
    printf 'plain\n' > "$S/mode"
    : > "$CALLS"
}
no() { sed -nE "s/^ +\[?([0-9]+)\]? +$1( .*)?\$/\1/p" <<< "$2" | head -n 1; }

# The group and item numbers of Developer caches, as the menu has them.
grp=$(sed -n 's/^[[:space:]]*"\([1-9]\)|K_it_devcache|.*/\1/p' src/menu.sh)
item=$(sed -n 's/^[[:space:]]*"\([1-9]\)|\(K_it_[A-Za-z_]*\)|.*/\1 \2/p' src/menu.sh \
    | awk -v g="$grp" '$1 == g { n++ } $1 == g && $2 == "K_it_devcache" { print n; exit }')
seed
out=$(app "CUR_G=$(( grp - 1 )); CUR_ITEM=K_it_devcache; screen_devcache" <<< $'0\n')
n_uv=$(no "uv cache" "$out"); n_bun=$(no "bun cache" "$out")
printf '     menu %s.%s, rows uv=%s bun=%s\n' "$grp" "$item" "$n_uv" "$n_bun"
check "Developer caches found in the menu" test -n "$grp" -a -n "$item"
check "uv and bun numbered" test -n "$n_uv" -a -n "$n_bun"

ctrlc() { # ctrlc <what> <1: no colours> <mode> — pick uv then bun, y, Ctrl-C
    local what="$1" at=uv.started said="expect quits once this action is done"
    seed
    if [[ "$2" == 1 ]]; then export NO_COLOR=1; else unset NO_COLOR; fi
    printf '%s\n' "$3" > "$S/mode"
    # Between steps no step is running to say it on its status line.
    [[ "$3" == gap ]] && { at=du.started; said="expect left as they were"; }
    check "$what: driven" drive en 78 <<EOF
timeout 60
key $grp
key $item
key $n_uv $n_bun
key y
wait $S/$at
sleep 0.5
intr
$said
exitcode 130
EOF
    unset NO_COLOR
    check "$what: the running step ended (not cut halfway)" test -f "$S/uv.done"
    check "$what: no new item started (bun not pruned)" eval '! grep -qx "bun pm cache prune" "$CALLS"'
    check "$what: bun's cache left as it was" test -f "$BUND/old.tgz"
    check "$what: History line, stopped" eq "$(last_rc K_it_devcache)" 130
    check "$what: the result card says the rest was left" \
        eval 'LC_ALL=C sed "s/\x1b\[[0-9;?]*[A-Za-z]//g" "$CASE_OUT"/drive*.log | tr -d "\r" | tr "\n" " " | tr -s " │" " " | grep -qF "the items after this one were left as they were"'
    rm -f "$CASE_OUT"/drive*.log
}
ctrlc "colours" 0 plain
ctrlc "no colours" 1 plain
ctrlc "a step that catches Ctrl-C" 0 catch
ctrlc "between two steps" 0 gap

# Keep awake with the lid closed (Power › Keep awake, 5): Ctrl-C while sleep
# is being turned off. The write ends, sleep is given back, the run is
# recorded, then macopt quits.
SD="$CASE_OUT/sd"
cp "$FAKE/pmset" "$FAKE/pmset0"
fake pmset '
case "$*" in
    "-g")      printf " SleepDisabled\t\t%s\n" "$(cat "$SD")"; exit 0 ;;
    "-g batt") printf "Now drawing from '"'"'AC Power'"'"'\n -InternalBattery-0 (id=1)\t80%%; charged;\n"; exit 0 ;;
    "-a disablesleep 1") : > "$SD.started"; sleep 3; echo 1 > "$SD"; exit 0 ;;
    "-a disablesleep 0") echo 0 > "$SD"; : > "$SD.back"; exit 0 ;;
esac
exec "$FAKE/pmset0" "$@"'
export SD
grp=$(sed -n 's/^[[:space:]]*"\([1-9]\)|K_it_caff|.*/\1/p' src/menu.sh)
item=$(sed -n 's/^[[:space:]]*"\([1-9]\)|\(K_it_[A-Za-z_]*\)|.*/\1 \2/p' src/menu.sh \
    | awk -v g="$grp" '$1 == g { n++ } $1 == g && $2 == "K_it_caff" { print n; exit }')
echo 0 > "$SD"; rm -f "$SD.started" "$SD.back"; rm -rf "$MACOPT_STATE_DIR"
check "keep awake: driven" drive en 78 <<EOF
timeout 60
key $grp
key $item
key 5
wait $SD.started
sleep 0.5
intr
expect quits once this action is done
exitcode 130
EOF
check "keep awake: sleep given back" eval '[[ -f "$SD.back" && "$(cat "$SD")" == 0 ]]'
check "keep awake: History line, stopped" eq "$(last_rc K_it_caff)" 130

# Put everything back, two actions to undo (the .DS_Store setting and a Dock
# switch): Ctrl-C in the first. It ends and is recorded, the second does
# not start and is named as not started, then macopt quits with 130.
unset NO_COLOR
rm -rf "$MACOPT_STATE_DIR" "$CASE_OUT/defaults"; mkdir -p "$MACOPT_STATE_DIR"
mkdir -p "$CASE_OUT/defaults/com.apple.desktopservices" "$CASE_OUT/defaults/com.apple.dock"
printf 1 > "$CASE_OUT/defaults/com.apple.desktopservices/DSDontWriteNetworkStores"
printf 0 > "$CASE_OUT/defaults/com.apple.dock/mru-spaces"
printf 'ds.network\tabsent\ntw.dock.mru-spaces\t1\n' > "$MACOPT_STATE_DIR/saved.tsv"
chmod 600 "$MACOPT_STATE_DIR/saved.tsv"
rm -f "$S/first"
mv "$FAKE/defaults" "$FAKE/defaults0"
fake defaults '
case "$1" in write|delete) [ -f "$S/first" ] || { : > "$S/first"; sleep 2; } ;; esac
exec "$FAKE/defaults0" "$@"'
# Ctrl-C as from the terminal: SIGINT to macopt, not ignored by it.
python3 -c 'import signal, os, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' \
    /bin/bash -c '. tests/fake.sh && app_load && screen_restore_all' ra < <(printf 'y\n\n\n') > "$S/ra.out" 2>&1 &
p=$!
for (( i = 0; i < 300; i++ )); do [[ -f "$S/first" ]] && break; sleep 0.1; done
sleep 0.5
kill -INT "$p"
for (( i = 0; i < 300; i++ )); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
kill -0 "$p" 2>/dev/null && { pkill -P "$p"; kill -KILL "$p"; }
wait "$p"; rc=$?
check "Put back: quits with 130" eq "$rc" 130
check "Put back: one action ran and was recorded" eq "$(grep -c 'K_act_ra' "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null)" 1
check "Put back: one record left, the other's" eq "$(cut -f1 "$MACOPT_STATE_DIR/saved.tsv" | wc -l | tr -d ' ')" 1
check "Put back: the summary names what did not start" eval 'grep -qF "Not started (Ctrl-C):" "$S/ra.out"'
mv "$FAKE/defaults0" "$FAKE/defaults"

# A step that waits for an answer in the terminal is stopped by macOS (its
# own process group is not the terminal's): it is ended, with KILL when it
# ignores TERM, and the card says why. Under script(1), for a terminal.
cat > "$S/tty.sh" <<'EOP'
. tests/fake.sh
app 'task_run "asks the terminal" sh -c "trap \"\" TERM; read x < /dev/tty"; echo "rc=$?"; cat "$TASK_ERR"' < /dev/null
EOP
( script -q /dev/null /bin/bash -c ". tests/lib.sh; . '$S/tty.sh'" < /dev/null > "$S/tty.out" 2>&1 ) &
p=$!
for (( i = 0; i < 100; i++ )); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
kill -0 "$p" 2>/dev/null && { pkill -P "$p"; kill "$p"; }
wait "$p" 2>/dev/null
check "a step asking the terminal: ended within 10 s" eval '(( i < 100 ))'
check "a step asking the terminal: failed" eval 'grep -aq "rc=137" "$S/tty.out"'
check "a step asking the terminal: the card says why" eval 'grep -aqF "waited for an answer in the terminal" "$S/tty.out"'
check "a step asking the terminal: no shell job line on the screen" eval '! grep -aq "Killed: 9\|Terminated: 15" "$S/tty.out"'
