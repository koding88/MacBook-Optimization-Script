# kind: read
# tools/next-version.sh and tools/release-notes.sh on a throwaway git
# repository: the version a release gets from its tags and commits, and the
# notes it lists.

NV="$PWD/tools/next-version.sh"
RN="$PWD/tools/release-notes.sh"
R="$CASE_OUT/repo"
rm -rf "$R" && mkdir -p "$R" || exit 1
g() { git -C "$R" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
c() { g commit -q --allow-empty -m "$1" ${2:+-m "$2"}; }
nv() { (cd "$R" && "$NV" "$@" 2>&1); }
ver() { nv "$@" | sed -n 's/^version=//p'; }
prev() { nv "$@" | sed -n 's/^previous=//p'; }

g init -q
c "first"

# No release tag at all: the first version is given by hand.
check "no tag: asks for a version" eval 'nv beta | grep -q "give the first version by hand"'
check "first beta by hand" eq "$(ver beta 2.0.0-beta.1)" 2.0.0-beta.1
check "beta shape enforced" eval 'nv beta 2.0.0 | grep -q "looks like 2.0.0-beta.1"'
check "stable shape enforced" eval 'nv stable 2.0.0-beta.1 | grep -q "looks like 2.0.0"'

# Old two-part and odd tags (v1.6, v1.5-intel) as in this repository.
g tag v1.5-intel && c "old" && g tag v1.6
check "nothing new since v1.6" eval 'nv beta | grep -q "nothing to release"'
c "docs: words" && c "test: more"
check "docs and tests only: nothing to release" eval 'nv stable | grep -q "nothing to release"'
c "fix(core): a bug"
check "fix: patch beta" eq "$(ver beta)" 1.6.1-beta.1
check "fix: patch stable" eq "$(ver stable)" 1.6.1
c "feat(ui): a thing"
check "feat: minor" eq "$(ver beta)" 1.7.0-beta.1
c "refactor!: drop an option"
check "bang: major" eq "$(ver beta)" 2.0.0-beta.1
check "previous for a beta: newest tag" eq "$(prev beta)" v1.6

# Betas count up; a later fix does not lower the target.
g tag v2.0.0-beta.1
check "by hand: not newer is refused" eval 'nv beta 1.9.0-beta.1 | grep -q "not newer"'
check "by hand: existing tag is refused" eval 'nv beta 2.0.0-beta.1 | grep -q "already exists"'
c "fix: after beta 1"
check "next beta" eq "$(ver beta)" 2.0.0-beta.2
check "previous: the last beta" eq "$(prev beta)" v2.0.0-beta.1
g tag v2.0.0-beta.2
check "stable after betas" eq "$(ver stable)" 2.0.0
check "previous for stable: last stable" eq "$(prev stable)" v1.6
g tag v2.0.0
c "fix: after 2.0.0"
check "patch after 2.0.0" eq "$(ver stable)" 2.0.1
c "chore: x" "BREAKING CHANGE: the config moved"
check "BREAKING CHANGE footer: major" eq "$(ver beta)" 3.0.0-beta.1

# Release notes since v2.0.0: breaking, features and fixes; no chores.
notes=$(cd "$R" && "$RN" v2.0.0 3.0.0-beta.1 2>&1)
printf '%s\n' "$notes" > "$CASE_OUT/notes.md"
check "notes: breaking section" eval 'grep -q "^## Breaking changes" <<< "$notes"'
check "notes: the footer counts as breaking" eval 'sed -n "/^## Breaking/,/^## [A-Z]/p" <<< "$notes" | grep -q "^- x ("'
check "notes: fix listed" eval 'grep -q "^- after 2.0.0" <<< "$notes"'
check "notes: no test or docs lines" eval '! grep -qE "^- (more|words)" <<< "$notes"'
check "notes: compare link" eval 'grep -q "compare/v2.0.0...v3.0.0-beta.1" <<< "$notes"'
