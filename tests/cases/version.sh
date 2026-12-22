# kind: read
# tools/next-version.sh and tools/release-notes.sh on a throwaway git
# repository shaped like this one: betas tagged on develop, stable releases
# on main, and develop reaching main by rebase (new commits, same changes).

NV="$PWD/tools/next-version.sh"
RN="$PWD/tools/release-notes.sh"
R="$CASE_OUT/repo"
rm -rf "$R" && mkdir -p "$R" || exit 1
g() { git -C "$R" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
# c <subject> [body] — a commit with a change of its own: git knows a rebased
# commit by its change, and an empty one has none.
CN=0
c() {
    CN=$(( CN + 1 ))
    printf '%s\n' "$1" > "$R/f$CN" && g add "f$CN" && g commit -q -m "$1" ${2:+-m "$2"}
}
nv() { (cd "$R" && "$NV" "$@" 2>&1); }
ver() { nv "$@" | sed -n 's/^version=//p'; }
prev() { nv "$@" | sed -n 's/^previous=//p'; }
# to_main — "Rebase and merge" develop into main: the same changes as new
# commits (another committer date, so other SHAs)
to_main() {
    local base
    base=$(g rev-parse main)
    g checkout -q -B main develop \
        && GIT_COMMITTER_DATE="2030-01-01T00:00:00Z" g rebase -q --force-rebase --keep-empty "$base" > /dev/null 2>&1
}

g init -q -b main
c "first"

check "no tag: asks for a version" eval 'nv beta | grep -q "give the first version by hand"'
check "first beta by hand" eq "$(ver beta 2.0.0-beta.1)" 2.0.0-beta.1
check "beta shape enforced" eval 'nv beta 2.0.0 | grep -q "looks like 2.0.0-beta.1"'
check "stable shape enforced" eval 'nv stable 2.0.0-beta.1 | grep -q "looks like 2.0.0"'
check "no leading zeros" eval 'nv beta 02.0.0-beta.1 | grep -q "looks like"'
check "no beta.0" eval 'nv beta 2.0.0-beta.0 | grep -q "looks like"'

# Old tags as in this repository; develop starts from main.
g tag v1.5-intel && c "old" && g tag v1.6
g checkout -q -b develop
check "nothing new since v1.6" eval 'nv beta | grep -q "nothing to release"'
c "docs: words" && c "test: more"
check "docs and tests only: nothing to release" eval 'nv beta | grep -q "nothing to release"'
c "fix(core): a bug"
check "fix: patch" eq "$(ver beta)" 1.6.1-beta.1
c "feat(ui): a thing"
check "feat: minor" eq "$(ver beta)" 1.7.0-beta.1
check "previous: v1.6" eq "$(prev beta)" v1.6

# The first beta is given by hand (2.0.0, not the computed 1.7.0).
g tag v2.0.0-beta.1
check "same commit again: nothing to release" eval 'nv beta | grep -q "nothing to release"'
check "by hand: existing tag refused" eval 'nv beta 2.0.0-beta.1 | grep -q "already exists"'
check "by hand: older beta refused" eval 'nv beta 1.9.0-beta.1 | grep -q "not newer"'
c "fix: after beta 1"
check "a fix after beta.1: beta.2 of the same version" eq "$(ver beta)" 2.0.0-beta.2
check "previous: the last beta" eq "$(prev beta)" v2.0.0-beta.1
g tag v2.0.0-beta.2

# Stable from main after the betas, by rebase.
check "develop copied to main" to_main
check "main has other commits than develop" eval '! g merge-base --is-ancestor develop main'
check "stable on main after the betas" eq "$(ver stable)" 2.0.0
check "stable notes start at the last stable" eq "$(prev stable)" v1.6
g tag v2.0.0

# Back on develop: the 2.0.0 tag is not in develop's history.
g checkout -q develop
check "develop after 2.0.0: nothing new" eval 'nv beta | grep -q "nothing to release"'
c "fix: after 2.0.0" && c "fix(ci): the pipeline"
check "a fix after 2.0.0: 2.0.1-beta.1" eq "$(ver beta)" 2.0.1-beta.1
check "notes start at the last beta" eq "$(prev beta)" v2.0.0-beta.2
c "chore: x" "BREAKING CHANGE: the config moved"
check "BREAKING CHANGE footer: major" eq "$(ver beta)" 3.0.0-beta.1
g tag v3.0.0-beta.1

# A hotfix on main while 3.0.0-beta.1 is out: given by hand.
g checkout -q main
c "fix: hotfix"
check "hotfix by hand is accepted" eq "$(ver stable 2.0.1)" 2.0.1
check "stable by hand: existing tag refused" eval 'nv stable 2.0.0 | grep -q "already exists"'
check "stable by hand: older than the last stable refused" eval 'nv stable 1.9.0 | grep -q "not newer"'
check "auto stable warns when a beta sets it" eval 'nv stable | grep -q "comes from the newest beta"'

# Release notes on develop since v2.0.0-beta.2: breaking, fixes; no chores.
g checkout -q develop
notes=$(cd "$R" && "$RN" v2.0.0-beta.2 3.0.0-beta.2 2>&1)
printf '%s\n' "$notes" > "$CASE_OUT/notes.md"
check "notes: breaking section" eval 'grep -q "^## Breaking changes" <<< "$notes"'
check "notes: the footer counts as breaking" eval 'sed -n "/^## Breaking/,/^## [A-Z]/p" <<< "$notes" | grep -q "^- x ("'
check "notes: fix listed" eval 'grep -q "^- after 2.0.0" <<< "$notes"'
check "notes: earlier changes not repeated" eval '! grep -qE "^- (a thing|a bug|after beta 1)" <<< "$notes"'
check "notes: no test or docs lines" eval '! grep -qE "^- (more|words)" <<< "$notes"'
check "notes: no ci-scoped lines" eval '! grep -qE "^- \*\*ci:\*\*" <<< "$notes"'
check "notes: compare link" eval 'grep -q "compare/v2.0.0-beta.2...v3.0.0-beta.2" <<< "$notes"'

# A stable release cut from main without a beta before it: its tag is not in
# develop's history, and develop holds its changes as other commits.
R="$CASE_OUT/repo2"
rm -rf "$R" && mkdir -p "$R" || exit 1
g init -q -b main
c "first" && g tag v2.0.0
g checkout -q -b develop
c "feat(ui): a thing" && c "fix(core): one"
check "develop copied to main again" to_main
check "stable without a beta: minor" eq "$(ver stable)" 2.1.0
g tag v2.1.0
g checkout -q develop
check "no beta before it: nothing new on develop" eval 'nv beta | grep -q "nothing to release"'
c "fix(ci): the pipeline"
check "only a ci fix: nothing to release" eval 'nv beta | grep -q "nothing to release"'
c "fix(core): two" && c "feat(ci): another job"
check "no beta before it: one fix is a patch, a ci feature does not count" eq "$(ver beta)" 2.1.1-beta.1
check "no beta before it: notes start at the stable release" eq "$(prev beta)" v2.1.0
notes=$(cd "$R" && "$RN" v2.1.0 2.1.1-beta.1 2>&1)
check "no beta before it: the new fix is in the notes" eval 'grep -q "^- \*\*core:\*\* two" <<< "$notes"'
check "no beta before it: released changes are not" eval '! grep -qE "(a thing|one) \(" <<< "$notes"'
g checkout -q main
check "main after its stable release: nothing new" eval 'nv stable | grep -q "nothing to release"'

# A beta, one more fix, then the stable release without another beta: that
# fix is in the stable release, not in the beta the next notes start from.
g checkout -q develop && g tag v2.1.1-beta.1 && c "fix(core): three"
check "develop copied to main after the beta" to_main
check "one more fix after the beta: the same stable version" eq "$(ver stable)" 2.1.1
g tag v2.1.1
g checkout -q develop && c "fix(core): four"
check "one more fix after the beta: the next beta" eq "$(ver beta)" 2.1.2-beta.1
notes=$(cd "$R" && "$RN" "$(prev beta)" 2.1.2-beta.1 2>&1)
check "one more fix after the beta: the next notes do not repeat it" \
    eq "$(grep '^- ' <<< "$notes" | sed 's/ ([0-9a-f]*)$//')" "- **core:** four"
