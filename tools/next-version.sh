#!/bin/bash
# next-version.sh <beta|stable> [<version>] — the version the next release
# gets, and the tag its notes start from. Prints two lines:
#   version=2.1.0-beta.1
#   previous=v2.0.0            (empty when there is no earlier release)
#
# Release tags are vX.Y.Z and vX.Y.Z-beta.N (older tags such as v1.6 count as
# 1.6.0; others like v1.5-intel are ignored). Betas are tagged on develop and
# stable releases on main; develop reaches main by rebase, so a stable tag is
# not in develop's history. Hence:
#   - the new commits are those since the newest release tag in HEAD's own
#     history (on develop the last beta, on main the last stable release),
#     without those whose change the last stable release already has (a
#     stable release cut without a beta before it leaves no tag on develop);
#     with none among them a feat, fix or perf, there is nothing to release
#     (the ci scope does not count: release-notes.sh does not list it);
#   - their Conventional Commits pick the step from the last stable version:
#     a "!" or a "BREAKING CHANGE:" footer → major, feat → minor, fix or
#     perf → patch; a beta already further along (2.0.0-beta.2 after 1.6)
#     sets the target instead;
#   - beta: that target with -beta.N, one more than the last beta of it.
# A hotfix on main while a later beta exists (2.0.1 while 3.0.0-beta.1 is
# out) is given by hand. A version given by hand must have the channel's
# shape, not exist yet, and be newer than the last stable release (a beta:
# also newer than the last beta).
set -u

die() { printf 'next-version: %s\n' "$*" >&2; exit 1; }

chan="${1:-}"
want="${2:-}"
[[ "$chan" == beta || "$chan" == stable ]] || die "usage: next-version.sh <beta|stable> [<version>]"

N='(0|[1-9][0-9]*)'
TAG_RE="^v$N\\.$N(\\.$N)?(-beta\\.([1-9][0-9]*))?\$"

# key <major> <minor> <patch> <beta N, or empty for stable> — sorts like semver
key() { printf '%06d%06d%06d%06d' "$1" "$2" "$3" "${4:-999999}"; }

# parse <tag> — P_MA P_MI P_PA P_N P_KEY; 1 when it is not a release tag
parse() {
    [[ "$1" =~ $TAG_RE ]] || return 1
    P_MA=${BASH_REMATCH[1]} P_MI=${BASH_REMATCH[2]} P_PA=${BASH_REMATCH[4]:-0} P_N=${BASH_REMATCH[6]}
    P_KEY=$(key "$P_MA" "$P_MI" "$P_PA" "$P_N")
}

last_stable="" s_key="" s_ma=0 s_mi=0 s_pa=0
beta_base="" beta_key=""
while read -r t; do
    parse "$t" || continue
    if [[ -z "$P_N" ]]; then
        if [[ -z "$s_key" || "$P_KEY" > "$s_key" ]]; then
            last_stable=$t s_key=$P_KEY s_ma=$P_MA s_mi=$P_MI s_pa=$P_PA
        fi
    elif [[ -z "$beta_key" || "$P_KEY" > "$beta_key" ]]; then
        beta_key=$P_KEY beta_base="$P_MA.$P_MI.$P_PA"
    fi
done < <(git tag -l 'v*')

# The newest release tag in HEAD's history: where the new commits start.
since="" since_key=""
while read -r t; do
    parse "$t" || continue
    if [[ -z "$since_key" || "$P_KEY" > "$since_key" ]]; then since=$t since_key=$P_KEY; fi
done < <(git tag -l 'v*' --merged HEAD)

# Where the notes start: there too, or at a newer stable release that is not
# in HEAD's history, unless that tag is a beta of it.
previous=$since
[[ -n "$since" && "$s_key" > "$since_key" && "${since%%-beta.*}" != "$last_stable" ]] && previous=$last_stable

# betas_of <X.Y.Z> — the highest N among vX.Y.Z-beta.N (0 when none)
betas_of() {
    local t n=0
    while read -r t; do
        parse "$t" && [[ -n "$P_N" ]] && (( P_N > n )) && n=$P_N
    done < <(git tag -l "v$1-beta.*")
    printf '%d' "$n"
}

if [[ -n "$want" ]]; then
    if [[ "$chan" == beta ]]; then
        [[ "v$want" =~ $TAG_RE && -n "${BASH_REMATCH[6]}" && -n "${BASH_REMATCH[3]}" ]] \
            || die "a beta version looks like 2.0.0-beta.1, not $want"
    else
        [[ "v$want" =~ $TAG_RE && -z "${BASH_REMATCH[6]}" && -n "${BASH_REMATCH[3]}" ]] \
            || die "a stable version looks like 2.0.0, not $want"
    fi
    parse "v$want"
    git rev-parse -q --verify "refs/tags/v$want" > /dev/null && die "tag v$want already exists"
    [[ -z "$s_key" || "$P_KEY" > "$s_key" ]] || die "$want is not newer than $last_stable"
    if [[ -n "$P_N" && -n "$beta_key" && ! "$P_KEY" > "$beta_key" ]]; then
        die "$want is not newer than the last beta"
    fi
    version=$want
else
    [[ -n "$last_stable" ]] || die "no stable release tag yet: give the first version by hand"
    range=(--cherry-pick --right-only "$last_stable...HEAD")
    [[ -n "$since" ]] && range[${#range[@]}]="^$since"
    subjects=$(git log --no-merges --format='%s' "${range[@]}")
    bodies=$(git log --no-merges --format='%b' "${range[@]}")
    listed=$(grep -vE '^[a-z]+\(ci\):' <<< "$subjects")
    if grep -qE '^[a-z]+(\([a-z0-9-]+\))?!:' <<< "$subjects" || grep -q '^BREAKING CHANGE:' <<< "$bodies"; then
        t_ma=$(( s_ma + 1 )) t_mi=0 t_pa=0
    elif grep -qE '^feat(\([a-z0-9-]+\))?:' <<< "$listed"; then
        t_ma=$s_ma t_mi=$(( s_mi + 1 )) t_pa=0
    elif grep -qE '^(fix|perf)(\([a-z0-9-]+\))?:' <<< "$listed"; then
        t_ma=$s_ma t_mi=$s_mi t_pa=$(( s_pa + 1 ))
    else
        die "no feat, fix or perf commit since ${previous:-the start}: nothing to release"
    fi
    if [[ -n "$beta_base" ]]; then
        IFS=. read -r b_ma b_mi b_pa <<< "$beta_base"
        if [[ "$(key "$b_ma" "$b_mi" "$b_pa")" > "$(key "$t_ma" "$t_mi" "$t_pa")" \
              && "$(key "$b_ma" "$b_mi" "$b_pa")" > "$s_key" ]]; then
            t_ma=$b_ma t_mi=$b_mi t_pa=$b_pa
            [[ "$chan" == stable ]] && printf 'next-version: the version comes from the newest beta (%s); for a hotfix give it by hand\n' \
                "$b_ma.$b_mi.$b_pa" >&2
        fi
    fi
    version="$t_ma.$t_mi.$t_pa"
    if [[ "$chan" == beta ]]; then
        version="$version-beta.$(( $(betas_of "$version") + 1 ))"
    fi
fi

# Notes start where the new commits start (for a stable release on main,
# the last stable release: it lists everything the betas brought).
printf 'version=%s\nprevious=%s\n' "$version" "$previous"
