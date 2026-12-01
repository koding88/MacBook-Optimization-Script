#!/bin/bash
# check-commits.sh [<base>] — every commit after <base> (default
# origin/develop) follows Conventional Commits: "type(scope): summary",
# lower-case summary, at most 72 characters, no full stop at the end. Merge
# commits are skipped. See CONTRIBUTING.md.

set -u
base="${1:-origin/develop}"
types='feat|fix|docs|test|ci|build|refactor|perf|style|chore|revert'
re="^($types)(\([a-z0-9-]+\))?!?: [a-z0-9\"\`.]"
fail=0

# Read the range first: a missing or mistyped base must fail, not pass.
if ! log=$(git log --no-merges --format=$'%H\t%s' "$base..HEAD"); then
    printf 'cannot read the commits after %s\n' "$base"
    exit 1
fi

while IFS=$'\t' read -r sha subject; do
    [[ -z "$sha" ]] && continue
    why=""
    if [[ ! "$subject" =~ $re ]]; then
        why="not \"type(scope): summary\" with a lower-case summary"
    elif (( ${#subject} > 72 )); then
        why="longer than 72 characters (${#subject})"
    elif [[ "$subject" == *. ]]; then
        why="ends with a full stop"
    fi
    if [[ -n "$why" ]]; then
        printf '%s  %s\n    %s\n' "${sha:0:7}" "$subject" "$why"
        fail=1
    fi
done <<< "$log"

(( fail == 0 )) && printf 'commit messages OK\n'
exit "$fail"
