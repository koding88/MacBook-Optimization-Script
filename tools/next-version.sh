#!/bin/bash
# next-version.sh <beta|stable> [<version>] — the version the next release
# gets, and the tag its notes start from. Prints two lines:
#   version=2.1.0-beta.1
#   previous=v2.0.0            (empty when there is no earlier release)
#
# Release tags are vX.Y.Z and vX.Y.Z-beta.N (older tags such as v1.6 count as
# 1.6.0; others like v1.5-intel are ignored). The commits since the last
# stable tag decide the step (Conventional Commits): a "!" or a
# "BREAKING CHANGE:" footer → major, feat → minor, fix or perf → patch.
#   stable: that step from the last stable version, or the version of the
#           newest beta when it is already that far.
#   beta:   the same target with -beta.N, N one more than the last beta of
#           that version.
# A version given by hand must have the channel's shape and be newer than
# every release tag.
set -u

die() { printf 'next-version: %s\n' "$*" >&2; exit 1; }

chan="${1:-}"
want="${2:-}"
[[ "$chan" == beta || "$chan" == stable ]] || die "usage: next-version.sh <beta|stable> [<version>]"

TAG_RE='^v([0-9]+)\.([0-9]+)(\.([0-9]+))?(-beta\.([0-9]+))?$'

# key <major> <minor> <patch> <beta N, or empty for stable> — sorts like semver
key() { printf '%06d%06d%06d%06d' "$1" "$2" "$3" "${4:-999999}"; }

last_stable="" last_stable_key=""
last_any="" last_any_key=""
beta_base="" beta_n=0 beta_key=""
while read -r t; do
    [[ "$t" =~ $TAG_RE ]] || continue
    ma=${BASH_REMATCH[1]} mi=${BASH_REMATCH[2]} pa=${BASH_REMATCH[4]:-0} n=${BASH_REMATCH[6]}
    k=$(key "$ma" "$mi" "$pa" "$n")
    if [[ -z "$last_any_key" || "$k" > "$last_any_key" ]]; then
        last_any=$t last_any_key=$k
    fi
    if [[ -z "$n" ]]; then
        if [[ -z "$last_stable_key" || "$k" > "$last_stable_key" ]]; then
            last_stable=$t last_stable_key=$k
            s_ma=$ma s_mi=$mi s_pa=$pa
        fi
    elif [[ -z "$beta_key" || "$k" > "$beta_key" ]]; then
        beta_key=$k beta_base="$ma.$mi.$pa" beta_n=$n
    fi
done < <(git tag -l 'v*')

if [[ -n "$want" ]]; then
    if [[ "$chan" == beta ]]; then
        [[ "$want" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[1-9][0-9]*$ ]] || die "a beta version looks like 2.0.0-beta.1, not $want"
    else
        [[ "$want" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "a stable version looks like 2.0.0, not $want"
    fi
    [[ "v$want" =~ $TAG_RE ]]
    k=$(key "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[4]}" "${BASH_REMATCH[6]}")
    git rev-parse -q --verify "refs/tags/v$want" > /dev/null && die "tag v$want already exists"
    [[ -z "$last_any_key" || "$k" > "$last_any_key" ]] || die "$want is not newer than $last_any"
    version=$want
else
    [[ -n "$last_stable" ]] || die "no stable release tag yet: give the first version by hand"
    range="$last_stable..HEAD"
    subjects=$(git log --no-merges --format='%s' "$range")
    bodies=$(git log --no-merges --format='%b' "$range")
    if grep -qE '^[a-z]+(\([a-z0-9-]+\))?!:' <<< "$subjects" || grep -q '^BREAKING CHANGE:' <<< "$bodies"; then
        t_ma=$(( s_ma + 1 )) t_mi=0 t_pa=0
    elif grep -qE '^feat(\([a-z0-9-]+\))?:' <<< "$subjects"; then
        t_ma=$s_ma t_mi=$(( s_mi + 1 )) t_pa=0
    elif grep -qE '^(fix|perf)(\([a-z0-9-]+\))?:' <<< "$subjects"; then
        t_ma=$s_ma t_mi=$s_mi t_pa=$(( s_pa + 1 ))
    else
        die "no feat, fix or perf commit since $last_stable: nothing to release"
    fi
    # A beta already further along (say 2.0.0-beta.3 after 1.6) sets the target.
    if [[ -n "$beta_base" ]]; then
        IFS=. read -r b_ma b_mi b_pa <<< "$beta_base"
        if [[ "$(key "$b_ma" "$b_mi" "$b_pa")" > "$(key "$t_ma" "$t_mi" "$t_pa")" ]]; then
            t_ma=$b_ma t_mi=$b_mi t_pa=$b_pa
        fi
    fi
    version="$t_ma.$t_mi.$t_pa"
    if [[ "$chan" == beta ]]; then
        n=1
        [[ "$beta_base" == "$version" ]] && n=$(( beta_n + 1 ))
        version="$version-beta.$n"
    fi
fi

# Notes start at the newest release for a beta, at the last stable for a
# stable release (so 2.0.0 lists everything since 1.6, betas included).
if [[ "$chan" == beta ]]; then previous=$last_any; else previous=$last_stable; fi
printf 'version=%s\nprevious=%s\n' "$version" "$previous"
