#!/bin/bash
# release-notes.sh <previous tag, or ""> <version> — the GitHub release notes
# for v<version>, from the commits since <previous tag> whose change it does
# not have yet (main and develop hold the same change as different commits):
# breaking changes, features and fixes (Conventional Commits). Tests, docs, CI
# (the type or the ci scope, as in fix(ci): …) and chores are left out unless
# they break something.
set -u

prev="${1:-}"
ver="${2:?usage: release-notes.sh <previous tag> <version>}"
repo="${GITHUB_REPOSITORY:-koding88/MacBook-Optimization-Script}"
range=(HEAD)
[[ -n "$prev" ]] && range=(--cherry-pick --right-only "$prev...HEAD")
# After a beta: without what its stable release had on top of it either.
stable=${prev%%-beta.*}
[[ "$stable" != "$prev" ]] && git rev-parse -q --verify "refs/tags/$stable" > /dev/null \
    && range=(--cherry-pick --right-only "$stable...HEAD" "^$prev")

re='^([a-z]+)(\(([a-z0-9-]+)\))?(!)?: (.*)$'
breaking="" features="" fixes=""
while IFS=$'\t' read -r sha subject; do
    [[ -n "$sha" && "$subject" =~ $re ]] || continue
    type=${BASH_REMATCH[1]} scope=${BASH_REMATCH[3]} bang=${BASH_REMATCH[4]} text=${BASH_REMATCH[5]}
    line="- ${scope:+**$scope:** }$text (${sha:0:7})"
    if [[ -n "$bang" ]] || git log -1 --format=%b "$sha" | grep -q '^BREAKING CHANGE:'; then
        breaking+="$line"$'\n'
    elif [[ "$scope" == ci ]]; then
        continue
    elif [[ "$type" == feat ]]; then
        features+="$line"$'\n'
    elif [[ "$type" == fix || "$type" == perf ]]; then
        fixes+="$line"$'\n'
    fi
done < <(git log --no-merges --reverse --format=$'%H\t%s' "${range[@]}")

[[ -n "$breaking" ]] && printf '## Breaking changes\n\n%s\n' "$breaking"
[[ -n "$features" ]] && printf '## Features\n\n%s\n' "$features"
[[ -n "$fixes" ]] && printf '## Fixes\n\n%s\n' "$fixes"
[[ -z "$breaking$features$fixes" ]] && printf 'Maintenance only.\n\n'

cat <<EOF
## Install

\`\`\`sh
curl -fsSL https://github.com/$repo/releases/download/v$ver/install.sh | bash
\`\`\`

This installs macopt.app in /Applications and the \`macopt\` command in /usr/local/bin. The download is checked against \`macopt.tar.gz.sha256\`; where it was built can be checked with \`gh attestation verify macopt.tar.gz --repo $repo\`. macopt is not signed by Apple.

EOF
[[ -n "$prev" ]] && printf '**Full changelog:** https://github.com/%s/compare/%s...v%s\n' "$repo" "$prev" "$ver"
exit 0
