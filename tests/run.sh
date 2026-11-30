#!/bin/bash
# run.sh [case...] — run the cases in tests/cases (all of them, or the ones
# named). A case marked "# kind: write" changes the Mac for real, so it only
# runs on a CI runner (GITHUB_ACTIONS=true) or with MACOPT_TEST_WRITES=1.
# Output goes to tests/out (or $TEST_OUT); exit status 1 when a case failed.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
OUT="${TEST_OUT:-$ROOT/tests/out}"
rm -rf "$OUT"
mkdir -p "$OUT"

pass=0
skip=0
failed=()
for f in tests/cases/*.sh; do
    name=$(basename "$f" .sh)
    if (( $# > 0 )) && ! printf '%s\n' "$@" | grep -qx "$name"; then
        continue
    fi
    kind=$(sed -n 's/^# kind: //p' "$f" | head -1)
    if [[ "$kind" == write && "${GITHUB_ACTIONS:-}" != true && "${MACOPT_TEST_WRITES:-}" != 1 ]]; then
        printf 'skip %s (changes the Mac: CI only)\n' "$name"
        skip=$(( skip + 1 ))
        continue
    fi
    mkdir -p "$OUT/$name"
    printf '── %s\n' "$name"
    # shellcheck source=/dev/null
    # Shown as it runs (a case can take minutes) and kept in <name>.txt.
    ( CASE="$name" CASE_OUT="$OUT/$name"; . tests/lib.sh; . "$f"; exit $(( FAILS > 0 )) ) 2>&1 \
        | tee "$OUT/$name.txt" | sed -u 's/^/   /'
    rc=${PIPESTATUS[0]}
    if (( rc == 0 )); then
        pass=$(( pass + 1 ))
    else
        failed[${#failed[@]}]="$name"
    fi
done

printf '\n%d passed, %d failed, %d skipped\n' "$pass" "${#failed[@]}" "$skip"
(( ${#failed[@]} == 0 )) && exit 0
printf 'failed: %s\n' "${failed[*]}"
exit 1
