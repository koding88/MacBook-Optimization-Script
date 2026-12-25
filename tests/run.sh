#!/bin/bash
# run.sh [case...] — run the cases in tests/cases (all of them, or the ones
# named). A case marked "# kind: write" changes the Mac for real (and some
# clean up more than they seed), so it only runs on a GitHub-hosted runner
# (GITHUB_ACTIONS=true, RUNNER_ENVIRONMENT=github-hosted), which is thrown
# away afterwards; never on a self-hosted one.
# Output goes to tests/out (or $TEST_OUT); exit status 1 when a case failed.
# A case that exits 77 was skipped; cases that skipped a part say so.
# TEST_SKIP: case names to leave out (CI's quick tier leaves out the walk).
# TEST_JOBS: how many read cases run side by side (default 1: one at a time,
# shown as they run). Side by side, a line says when each is done, and their
# output follows once all are. Write cases, and read cases marked "# alone:
# <why>", then run one at a time with nothing beside them.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
OUT="${TEST_OUT:-$ROOT/tests/out}"
jobs="${TEST_JOBS:-1}"
if [[ "$jobs" != [1-9] ]]; then
    printf 'TEST_JOBS is 1 to 9, not %s\n' "$jobs"
    exit 2
fi
# The output folder is deleted first: never one that holds anything else.
if [[ "$OUT" != "$ROOT/tests/out" && -e "$OUT" && ! -e "$OUT/.macopt-test-out" ]]; then
    printf 'TEST_OUT %s exists and is not a test output folder\n' "$OUT"
    exit 2
fi
rm -rf "$OUT"
mkdir -p "$OUT" && : > "$OUT/.macopt-test-out"

# A name with no case file is an error: a typo must not pass as "nothing ran".
for n in "$@"; do
    if [[ ! -f "tests/cases/$n.sh" ]]; then
        printf 'no such case: %s (see tests/cases)\n' "$n"
        exit 2
    fi
done

# run_case <name> — the case, its output on stdout; returns its status
run_case() {
    local f="tests/cases/$1.sh" home="$HOME"
    # A read case may run on anyone's Mac: its HOME is a folder of its own, so
    # that nothing it writes or deletes there is the user's. walk, which only
    # opens the screens, goes back to $REAL_HOME.
    grep -q '^# kind: read' "$f" && home="$OUT/$1/home"
    mkdir -p "$OUT/$1" "$home"
    # shellcheck source=/dev/null
    ( CASE="$1" CASE_OUT="$OUT/$1"; export REAL_HOME="$HOME" HOME="$home"; . tests/lib.sh; . "$f"; exit $(( FAILS > 0 )) ) 2>&1
}

# run_aside <name> — the case beside others: its output into <name>.txt and
# its status into <name>.rc, which a case that is killed never writes.
run_aside() {
    local rc t=$SECONDS
    # In a shell of its own: xargs starts no more cases once a process that it
    # started is killed by a signal. A case killed so leaves no .rc.
    /bin/bash -uc 'run_case "$1"' run_case "$1" > "$OUT/$1.txt"
    rc=$?
    (( rc > 128 )) || printf '%d\n' "$rc" > "$OUT/$1.rc"
    printf 'done %s (%d s)\n' "$1" "$(( SECONDS - t ))"
}

pass=0
skip=0
failed=()
skipped=()
partial=()
count() { # count <name> <status>
    if (( $2 == 0 )); then
        pass=$(( pass + 1 ))
        grep -q '^ *skip ' "$OUT/$1.txt" && partial[${#partial[@]}]="$1"
    elif (( $2 == 77 )); then
        skip=$(( skip + 1 ))
        skipped[${#skipped[@]}]="$1"
    else
        failed[${#failed[@]}]="$1"
    fi
}

aside=()
alone=()
for f in tests/cases/*.sh; do
    name=$(basename "$f" .sh)
    if (( $# > 0 )) && ! printf '%s\n' "$@" | grep -qx "$name"; then
        continue
    fi
    if [[ " ${TEST_SKIP:-} " == *" $name "* ]]; then
        printf 'skip %s (TEST_SKIP)\n' "$name"
        skip=$(( skip + 1 ))
        continue
    fi
    kind=$(sed -n 's/^# kind: //p' "$f" | head -1)
    if [[ "$kind" == write && ( "${GITHUB_ACTIONS:-}" != true || "${RUNNER_ENVIRONMENT:-}" != github-hosted ) ]]; then
        printf 'skip %s (changes the Mac: GitHub-hosted runners only)\n' "$name"
        skip=$(( skip + 1 ))
        continue
    fi
    if (( jobs > 1 )) && [[ "$kind" == read ]] && ! grep -q '^# alone: ' "$f"; then
        aside[${#aside[@]}]="$name"
    else
        alone[${#alone[@]}]="$name"
    fi
done

if (( ${#aside[@]} > 0 )); then
    printf '── %d read cases, %d side by side\n' "${#aside[@]}" "$jobs"
    export OUT
    export -f run_case run_aside
    # The biggest files first: they take longest, and one started last would
    # run on by itself.
    for name in "${aside[@]}"; do
        printf '%d %s\n' "$(wc -c < "tests/cases/$name.sh")" "$name"
    done | sort -rn | cut -d' ' -f2 | xargs -P "$jobs" -n 1 /bin/bash -uc 'run_aside "$1"' run_aside
    for name in "${aside[@]}"; do
        printf '── %s\n' "$name"
        sed 's/^/   /' "$OUT/$name.txt" 2>/dev/null
        rc=$(cat "$OUT/$name.rc" 2>/dev/null) || printf '   FAIL %s did not run to its end\n' "$name"
        count "$name" "${rc:-99}"
    done
fi

for name in ${alone[@]+"${alone[@]}"}; do
    printf '── %s\n' "$name"
    # Shown as it runs (a case can take minutes) and kept in <name>.txt.
    run_case "$name" | tee "$OUT/$name.txt" | sed -u 's/^/   /'
    count "$name" "${PIPESTATUS[0]}"
done

printf '\n%d passed, %d failed, %d skipped\n' "$pass" "${#failed[@]}" "$skip"
cat "$OUT"/*/warnings 2>/dev/null   # GitHub annotations (::warning::)
(( ${#skipped[@]} > 0 )) && printf 'skipped here: %s\n' "${skipped[*]}"
(( ${#partial[@]} > 0 )) && printf 'passed with a part skipped: %s\n' "${partial[*]}"
(( ${#failed[@]} == 0 )) && exit 0
printf 'failed: %s\n' "${failed[*]}"
exit 1
