#!/bin/bash
# run.sh [case...] — run the cases in tests/cases (all of them, or the ones
# named). A case marked "# kind: write" changes the Mac for real (and some
# clean up more than they seed), so it only runs on a GitHub-hosted runner
# (GITHUB_ACTIONS=true, RUNNER_ENVIRONMENT=github-hosted), which is thrown
# away afterwards; never on a self-hosted one.
# Output goes to tests/out (or $TEST_OUT); exit status 1 when a case failed.
# A case that exits 77 was skipped; cases that skipped a part say so.
# TEST_SKIP: case names to leave out (CI's quick tier leaves out the walk).

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
OUT="${TEST_OUT:-$ROOT/tests/out}"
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

pass=0
skip=0
failed=()
skipped=()
partial=()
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
    # A read case may run on anyone's Mac: its HOME is a folder of its own, so
    # that nothing it writes or deletes there is the user's. walk, which only
    # opens the screens, goes back to $REAL_HOME.
    home="$HOME"
    [[ "$kind" == read ]] && home="$OUT/$name/home"
    mkdir -p "$OUT/$name" "$home"
    printf '── %s\n' "$name"
    # shellcheck source=/dev/null
    # Shown as it runs (a case can take minutes) and kept in <name>.txt.
    ( CASE="$name" CASE_OUT="$OUT/$name"; export REAL_HOME="$HOME" HOME="$home"; . tests/lib.sh; . "$f"; exit $(( FAILS > 0 )) ) 2>&1 \
        | tee "$OUT/$name.txt" | sed -u 's/^/   /'
    rc=${PIPESTATUS[0]}
    if (( rc == 0 )); then
        pass=$(( pass + 1 ))
        grep -q '^ *skip ' "$OUT/$name.txt" && partial[${#partial[@]}]="$name"
    elif (( rc == 77 )); then
        skip=$(( skip + 1 ))
        skipped[${#skipped[@]}]="$name"
    else
        failed[${#failed[@]}]="$name"
    fi
done

printf '\n%d passed, %d failed, %d skipped\n' "$pass" "${#failed[@]}" "$skip"
cat "$OUT"/*/warnings 2>/dev/null   # GitHub annotations (::warning::)
(( ${#skipped[@]} > 0 )) && printf 'skipped here: %s\n' "${skipped[*]}"
(( ${#partial[@]} > 0 )) && printf 'passed with a part skipped: %s\n' "${partial[*]}"
(( ${#failed[@]} == 0 )) && exit 0
printf 'failed: %s\n' "${failed[*]}"
exit 1
