# kind: read
# src/core/state.sh: several macopt processes write saved.tsv and
# history.tsv at once (two windows, or uninstall.sh --restore-all while the
# app is open). Each reads the whole file and writes it back, so without the
# lock one would drop the other's lines: an original value lost for undo.

. src/core/state.sh
mkdir -p "$MACOPT_STATE_DIR" || exit 1
# run <command...> — in a process of its own, as another macopt would
run() { /bin/bash -c '. src/core/state.sh; "$@"' run "$@"; }

for i in $(seq 1 20); do run saved_set ds.k$i v$i & done; wait
check "20 parallel saved_set: none lost" eq "$(grep -c '^ds\.k' "$STATE_SAVED")" 20
for i in $(seq 1 10); do run saved_del ds.k$i & done
for i in $(seq 1 10); do run saved_set ds.n$i v$i & done; wait
check "10 saved_del next to 10 saved_set: the right 20 left" \
    eq "$(grep -c '^ds\.k' "$STATE_SAVED") $(grep -c '^ds\.n' "$STATE_SAVED")" "10 10"
for i in $(seq 1 20); do run history_add K_it_dock K_act_apply 0 & done; wait
check "20 parallel history_add: none lost" eq "$(grep -c . "$STATE_HISTORY")" 20
check "no lock left behind" eval '[[ ! -L "$MACOPT_STATE_DIR/.lock" ]]'

# A lock left by a macopt that is gone is taken over, not waited on.
/bin/sh -c 'exit 0' & gone=$!
wait "$gone"
ln -s "$gone" "$MACOPT_STATE_DIR/.lock"
s=$SECONDS
for i in $(seq 1 10); do run saved_set ds.s$i v & done; wait
check "a stale lock is taken over" eq "$(grep -c '^ds\.s' "$STATE_SAVED")" 10
check "a stale lock is taken over at once" eval '(( SECONDS - s <= 8 ))'
