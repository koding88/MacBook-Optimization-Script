# kind: read
# Undo when macopt's own saved.tsv is broken, gone or cannot be written, on
# a fake `defaults` (tests/fake.sh), with .DS_Store on network drives: a
# garbled or unknown saved value is never written back; a deleted file
# leaves nothing to undo; a state folder macopt cannot write (as after an
# old `sudo macopt`), a saved.tsv it cannot read or a folder of that name
# stops Apply before it changes anything. What cannot be read is not taken
# for nothing to undo, by the screens or by uninstall.sh. And a list screen
# with nothing in it says so.

. tests/fake.sh
D="$CASE_OUT/defaults/com.apple.desktopservices"
S="$MACOPT_STATE_DIR"
val() { if [[ -f "$D/DSDontWriteNetworkStores" ]]; then cat "$D/DSDontWriteNetworkStores"; else printf absent; fi; }
ds() { app "CUR_G=4; CUR_ITEM=K_it_ds; $1"; }
txt() { app "t $1" < /dev/null; }
# Whatever fails below, the folder is left so that tests/run.sh can delete it.
trap 'chmod 700 "$S" 2>/dev/null; chmod 600 "$S/saved.tsv" 2>/dev/null' EXIT

# 1. A garbled value for the right key: Undo is not offered, nothing written.
printf 'ds.network\tx y\n' > "$S/saved.tsv"
out=$(ds screen_dsstore <<< $'2\n0\n')
check "garbled: Undo greyed out" eval 'grep -qF "$(txt K_ds_no_undo)" <<< "$out"'
out=$(ds ds_undo <<< $'\n')
check "garbled: undo stops" eval 'grep -qF "$(txt K_ds_no_undo)" <<< "$out"'
check "garbled: nothing written" eval '! called "^defaults (write|delete)"'
check "garbled: value untouched" eq "$(val)" absent

# 2. A well-formed value macopt never saves: refused, not written.
printf 'ds.network\t1\n' > "$S/saved.tsv"
out=$(ds ds_undo <<< $'\n')
check "unknown value: says it looks wrong" eval 'grep -qF "$(txt K_saved_bad)" <<< "$out"'
check "unknown value: nothing written" eval '! called "^defaults (write|delete)"'

# 3. Applied, then saved.tsv deleted: nothing to undo, the value stays.
rm -f "$S/saved.tsv"
ds ds_apply <<< $'\n' > /dev/null
check "apply: written" eq "$(val)" 1
check "apply: the original kept" eq "$(cat "$S/saved.tsv")" $'ds.network\tabsent'
rm -f "$S/saved.tsv"; : > "$CALLS"
out=$(ds ds_undo <<< $'\n')
check "deleted: nothing to undo" eval 'grep -qF "$(txt K_ds_no_undo)" <<< "$out"'
check "deleted: value left as it is" eq "$(val)" 1
check "deleted: nothing written" eval '! called "^defaults (write|delete)"'
rm -f "$D/DSDontWriteNetworkStores"

# A folder of that name would swallow what is kept: Apply stops too.
mkdir "$S/saved.tsv"; : > "$CALLS"
out=$(ds ds_apply <<< $'\n')
check "a folder in its place: did not work, nothing written" \
    eval 'grep -qF "$(txt K_failed)" <<< "$out" && ! called "^defaults write"'
check "a folder in its place: nothing put into it" eval '[[ -z "$(ls -A "$S/saved.tsv")" ]]'
rm -rf "$S/saved.tsv" "$D/DSDontWriteNetworkStores"

if (( EUID == 0 )); then
    printf '     skip the folder and file modes: root writes anything\n'
else
    # 4. The state folder cannot be written: Apply stops before the change.
    chmod 500 "$S"
    : > "$CALLS"
    out=$(ds ds_apply <<< $'\n')
    chmod 700 "$S"
    # The history cannot be written either: the result card tells.
    check "folder not writable: did not work" eval 'grep -qF "$(txt K_failed)" <<< "$out"'
    check "folder not writable: nothing written" eval '! called "^defaults write"'
    check "folder not writable: value untouched" eq "$(val)" absent

    # 5. saved.tsv cannot be read: Apply stops, the file is not replaced.
    printf 'tw.dock.launchanim\t1\n' > "$S/saved.tsv"
    chmod 000 "$S/saved.tsv"
    : > "$CALLS"
    ds ds_apply <<< $'\n' > /dev/null
    chmod 600 "$S/saved.tsv"
    check "file not readable: rc not 0" eval '[[ "$(last_rc K_it_ds)" != 0 ]]'
    check "file not readable: nothing written" eval '! called "^defaults write"'
    check "file not readable: other keys kept" eq "$(cat "$S/saved.tsv")" $'tw.dock.launchanim\t1'

    # What is kept is not taken for "nothing to undo": the Undo row, Put
    # everything back and uninstall.sh say that it cannot be read. The same
    # for a folder that cannot be entered.
    flat() { tr -d ' \n│'; }   # the text, however it was wrapped
    fake brew 'exit 1'
    # --purge asks before it deletes: without a terminal it stops there, on
    # one it would wait for an answer.
    how=--purge; { : < /dev/tty; } 2>/dev/null && how=--yes
    for what in "$S/saved.tsv" "$S"; do
        n="${what##*/} not readable"
        chmod 000 "$what"
        row=$(ds screen_dsstore <<< $'0\n' 2>&1)
        ra=$(ds 'screen_restore_all; echo; echo "RA_RC=$RA_RC"' <<< $'\n' 2>&1)
        un=$(bash uninstall.sh --yes "$how" --app-dir "$CASE_OUT/none" --bin-dir "$CASE_OUT/none" < /dev/null 2>&1)
        chmod 700 "$S"; chmod 600 "$S/saved.tsv"
        check "$n: the Undo row says so" eval 'grep -qF "$(txt K_ds_opt_undo)  $(txt K_mf_unread)" <<< "$row"'
        check "$n: Put everything back names it, RA_RC 1" \
            eval '[[ "$(flat <<< "$ra")" == *"$(printf "$(txt K_ra_unread)" "$S/saved.tsv" | flat)"*"RA_RC=1" ]]'
        check "$n: Put everything back does not say all is undone" eval '! grep -qF "$(txt K_ra_none)" <<< "$ra"'
        check "$n: uninstall.sh names it" eval 'grep -qxF "  $S/saved.tsv" <<< "$un"'
        [[ "$how" == --yes ]] || check "$n: --purge says what it takes away" eval 'grep -q "^After --purge macopt cannot undo" <<< "$un"'
        check "$n: no shell error in between" eval '! grep -q "Permission denied" <<< "$row$ra$un"'
    done
fi

# 6. A list with nothing in it: App caches in an empty home folder.
mkdir -p "$HOME/Library/Caches"
out=$(app 'CUR_G=4; CUR_ITEM=K_it_cache; screen_cache' <<< $'0\n')
check "no cache: says so" eval 'grep -qF "$(txt K_cc_empty)" <<< "$out"'
check "no cache: nothing to pick" eval '! grep -q "\[1\]" <<< "$out"'
