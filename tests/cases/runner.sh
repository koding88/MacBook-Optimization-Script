# kind: read
# tests/run.sh itself, on small cases in a folder of its own: with TEST_JOBS
# the read cases run side by side, a write case and one marked "# alone:" run
# with nothing beside them, and the count, the names and the exit status are
# the same as one at a time. A case whose process is gone counts as failed.

D="$CASE_OUT/tree"
mkdir -p "$D/tests/cases" "$D/on"
cp tests/run.sh tests/lib.sh "$D/tests/"
new() { cat > "$D/tests/cases/$1.sh"; }
# Each case leaves a file in on/ while it runs. meet1 and meet2 only pass when
# both run at once; solo and wr only when nothing else does.
for n in 1 2; do
    new "meet$n" <<EOS
# kind: read
: > on/meet$n
for (( i = 0; i < 200; i++ )); do [[ -e on/meet$(( 3 - n )) ]] && break; sleep 0.1; done
check "met the other one" test "\$i" -lt 200
sleep 1; rm -f on/meet$n
EOS
done
new skipped <<< $'# kind: read\nskip "not here"'
new part <<< $'# kind: read\ncheck "one" true\nprintf "skip  the rest\\n"'
new solo <<< $'# kind: read\n# alone: a reason\ncheck "nothing beside it" eq "$(ls on)" ""\n: > on/solo; sleep 1; rm on/solo'
new wr <<< $'# kind: write\ncheck "nothing beside it" eq "$(ls on)" ""\n: > on/wr; sleep 1; rm on/wr'
r() { # r <jobs> [case...] — run them there as on a CI runner; rc in $rc
    local j="$1"; shift
    rm -f "$D"/on/*
    ( unset TEST_OUT TEST_SKIP; export GITHUB_ACTIONS=true RUNNER_ENVIRONMENT=github-hosted TEST_JOBS="$j"
      cd "$D" && /bin/bash tests/run.sh "$@" ) > "$CASE_OUT/out" 2>&1 < /dev/null
    rc=$?
    out=$(cat "$CASE_OUT/out")
}
has() { grep -qxF -- "$1" <<< "$out" || { printf '%s\n' "$out" | sed 's/^/     /'; false; }; }

r 3
check "side by side: exit status 0" eq "$rc" 0
check "side by side: every case counted" has "5 passed, 0 failed, 1 skipped"
check "side by side: the skipped one named" has "skipped here: skipped"
check "side by side: the partly skipped one named" has "passed with a part skipped: part"
check "side by side: each case's checks shown under its name" \
    eval '[[ "$(grep -A1 -x -- "── meet1" <<< "$out" | tail -1)" == *"ok   met the other one" ]]'

new bad <<< $'# kind: read\ncheck "wrong" false'
r 3 bad part skipped
check "a failure side by side: exit status 1" eq "$rc" 1
check "a failure side by side: counted" has "1 passed, 1 failed, 1 skipped"
check "a failure side by side: named" has "failed: bad"
want=$(grep -v '^… ' <<< "$out" | tail -4)
r 1 bad part skipped
check "one at a time: the same end" eq "$(tail -4 <<< "$out")" "$want"
check "one at a time: exit status 1" eq "$rc" 1

# $$ is the process that runs the case: killed, it leaves no status behind,
# and the cases that wait behind it must still run (xargs starts no more once
# a process of its own is killed). The biggest file starts first.
new gone <<< $'# kind: read\n# more bytes than any late case, so it starts first\nkill -9 $$'
for n in 1 2 3 4; do new "late$n" <<< $'# kind: read\ncheck "one" true'; done
r 2 gone late1 late2 late3 late4
check "a case that is gone: exit status 1" eq "$rc" 1
check "a case that is gone: the ones behind it still run" has "4 passed, 1 failed, 0 skipped"
check "a case that is gone: the only one named as failed" has "failed: gone"
check "a case that is gone: its output says so" has "   FAIL gone did not run to its end"

r 1 part
check "no TEST_JOBS side effect: one case, exit status 0" eq "$rc" 0
r x part
check "TEST_JOBS that is no number: refused" eq "$rc" 2
r 3 nosuch
check "a name with no case file: refused" eq "$rc" 2
