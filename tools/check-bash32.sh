#!/bin/bash
# check-bash32.sh [file...] — the shell files as the /bin/bash macOS ships,
# 3.2, sees them: by default every tracked *.sh and bin/macopt, else the
# files named. First "/bin/bash -n" on each file: a syntax error, and also
# &>>, |&, ;&, ;;& and [[ -v ]] unless they sit inside $( ) or backticks.
# Then a search for the bash 4 and 5 features that pass "bash -n" under 3.2
# and fail only when the line runs, or give a wrong result with no error
# (${x^^} stops with "bad substitution", {01..03} gives 1 2 3, $EPOCHSECONDS
# is empty). A newer bash, as on Linux, lets all of them through "bash -n".
#
# The search reads one line at a time and knows nothing about quotes or
# here-documents, on purpose: a line it misreads costs that line, never the
# rest of a file. So it can report text that only looks like code (reword
# it) and code gated on a newer bash version (write the 3.2 form alone). It
# misses a construct split over two lines, behind an escaped "$", right after
# a ' quote or built at run time, a negative subscript outside ${ } (a[-1]=x),
# and lines that start with "#", also in a here-document. Of
# ${x:offset:length} it misses a length that is negative only once computed
# (${x:1:0-1}), may miss anything when the subscript of x holds "]" or the
# offset holds a "?", a backtick, a ${ } inside a ${ } or "( )" more than two
# deep, and reports a length that starts with "-" and is not negative
# (${x:0:-1+${#x}}: write ${#x}-1). Behaviour that differs with no new syntax
# (an empty "${a[@]}" under set -u) is not its job. This file is left out of
# the search, and says so: it names them all.

set -u
export LC_ALL=C   # bytes, not characters: no line is skipped for its encoding
me=${0##*/}
dir=$(dirname -- "$0")
self=$(cd "$dir" 2>/dev/null && pwd -P)/$me

note() { # note <file> <line or ""> <message>: an annotation, on GitHub Actions only
    [[ ${GITHUB_ACTIONS:-} == true ]] || return 0
    local f=$1 m=$3
    m=${m//%/%25} m=${m//$'\r'/%0D} m=${m//$'\n'/%0A}
    f=${f//%/%25} f=${f//$'\r'/%0D} f=${f//$'\n'/%0A} f=${f//,/%2C} f=${f//:/%3A}
    printf '::error file=%s%s::%s\n' "$f" "${2:+,line=$2}" "$m"
}

files=()
if (( $# == 0 )); then
    top=$( (cd "$dir" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null) ) \
        || { printf '%s: not in a git checkout: name the files\n' "$me"; exit 1; }
    cd "$top" || exit 1
    while IFS= read -r -d '' f; do
        files[${#files[@]}]=$f
    done < <(git ls-files -z '*.sh' bin/macopt)
else
    for f in "$@"; do files[${#files[@]}]=$f; done
fi
(( ${#files[@]} > 0 )) || { printf '%s: no file to check\n' "$me"; exit 1; }

# c: where a command can start (after ; & | ( ) { ` or a quote, or after a
# word such as then or do), with any VAR=value words before it.
c='(^|[;&|(){`]|(^|[^\\])["'"'"']|(^|[[:space:];&|(){])(then|do|else|elif|if|while|until|time|!|eval|command|builtin|exec)[[:space:]])[[:space:]]*([[:alpha:]_][[:alnum:]_]*=[^[:space:](`;&|]*[[:space:]]+)*'
e='(^|[^\\'"'"'])'   # not after a backslash or a ' quote: that is text
n=0
add() { what[n]=$1 re[n]=$2; n=$(( n + 1 )); }
add 'declare, local, typeset or readonly with -A, -g, -n, -l, -u or -I' \
    "${c}(declare|typeset|local|readonly)([[:space:]]+[-+][[:alnum:]]+)*[[:space:]]+[-+][[:alnum:]]*[AgnluI]"
add '"local -"' "${c}local[[:space:]]+-[[:space:]]*([;&|)#]|\$)"
add 'mapfile or readarray' "${c}(mapfile|readarray)([[:space:]]|\$)"
add 'coproc' "${c}coproc([[:space:]]|\$)"
add 'wait -n, -f or -p' "${c}wait[[:space:]]+-[[:alnum:]]*[nfp]"
add 'read -i or -N' "${c}read([[:space:]]+[^;&|<>()]*)?[[:space:]]-[[:alnum:]]*[iN]"
add 'read -t with a fraction or 0' \
    "${c}read([[:space:]]+[^;&|<>()]*)?[[:space:]]-[[:alnum:]]*t[[:space:]]*[\"']?([0-9]*\\.[0-9]|0+([^.0-9]|\$))"
add 'a shopt option bash 3.2 does not have' \
    "${c}shopt[[:space:]]([^;&|#]*[[:space:]])?(globstar|lastpipe|autocd|checkjobs|dirspell|direxpand|globasciiranges|globskipdots|inherit_errexit|localvar_inherit|localvar_unset|assoc_expand_once|array_expand_once|bash_source_fullpath|compat3[2-9]|compat4[0-9]|progcomp_alias|patsub_replacement|varredir_close|noexpand_translation|complete_fullquote|syslog_history)([^[:alnum:]_.]|\$)"
add 'test -v or -R' \
    "((\\[\\[?|${c}test)[[:space:]]+(![[:space:]]+)?|\\[\\[.*(&&|\\|\\|)[[:space:]]*(![[:space:]]+)?)-[vR][[:space:]]+[^]=![:space:]]"
add '{fd}> (a named file descriptor)' '(^|[[:space:]])\{[[:alpha:]_][[:alnum:]_]*\}[<>]'
add '&>>, |&, ;& or ;;&' '&>>|(\|&|;;?&)([[:space:]]|$)'
add 'a zero-padded or stepped brace range' \
    '\{-?0[0-9]+\.\.-?[0-9]+\}|\{-?[0-9]+\.\.-?0[0-9]+\}|\{-?[[:alnum:]]+\.\.-?[[:alnum:]]+\.\.-?[0-9]+\}'
add '${x^}, ${x^^}, ${x,}, ${x,,} or ${x~~}' "${e}\\\$\\{!?([[:alnum:]_]+|[@*])(\\[[^]]*\\])?[,^~]"
add '${x@Q} and the other @ operators' "${e}\\\$\\{!?([[:alnum:]_]+|[@*])(\\[[^]]*\\])?@[[:alpha:]]"
# v: "${name:" or "${name[i]:". o: a substring offset as far as its ":" or
# "}": empty, or not starting like ${x:-y}; ${ } with no ":" and "( )" up to
# two deep are skipped whole, and a "?" (the next ":" is its own) ends the
# search of that offset. A ${ } holding ":" in an offset, outside "( )":
# bash 3.2 ends the offset at that ":" and stops with "bad substitution".
v='\$\{!?([[:alnum:]_]+|[@*])(\[[^]]*\])?:'
q='\$\{[^:}]*\}|\(([^()]|\([^()]*\))*\)'
o="((${q}|[^-=+?:}({])(${q}|[^?:}({])*)?"
add 'a negative substring length' "${e}${v}${o}:[[:space:]]*-"
add 'a ${ } holding ":" in a substring offset' "${e}${v}${o}"'\$\{[^:}]*:'
add '${ command; } or ${| command; }' "${e}\\\$\\{([[:space:]|]?[[:space:]]*\$|[[:space:]|]([^}]|\\\$\\{[^}]*})*;)"
add 'a negative array subscript' "${e}\\\$\\{!?[[:alpha:]_][[:alnum:]_]*\\[[[:space:]]*-[0-9]"
add 'EPOCHSECONDS, EPOCHREALTIME, SRANDOM, BASHPID, BASH_ARGV0, BASH_MONOSECONDS or BASH_TRAPSIG' \
    '(^|[^[:alnum:]_])(EPOCHSECONDS|EPOCHREALTIME|SRANDOM|BASHPID|BASH_ARGV0|BASH_MONOSECONDS|BASH_TRAPSIG)([^[:alnum:]_]|$)'
add 'a %(...)T time format in printf' "${c}printf[[:space:]](.*[^%])?%[-0-9.]*\\([^)]*\\)T"
add 'printf -v into an array element' \
    "${c}printf[[:space:]]+(-[[:alnum:]]+[[:space:]]+)*-v[[:space:]]*[\"']?[[:alnum:]_]+\\["
add 'a \u or \U escape' \
    "\\\$'[^']*\\\\[uU][[:xdigit:]]|${c}(printf([[:space:]]+-v[[:space:]]+[^[:space:]]+)?[[:space:]]+(--[[:space:]]+)?(\"[^\"]*|'[^']*|[^\"'[:space:]|;&]*)|printf[[:space:]][^|;&]*%b[^|;&]*|echo[[:space:]]+-[[:alnum:]]*e[[:alnum:]]*[[:space:]].*)\\\\[uU][[:xdigit:]][[:xdigit:]][[:xdigit:]][[:xdigit:]]"
add 'a case pattern with no "(" inside $( )' \
    '\$\([[:space:]]*case[[:space:]].*[[:space:]]in[[:space:]]+[^([:space:]]'

tmp=$(mktemp -d "${TMPDIR:-/tmp}/check-bash32.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0 k=0 left=0
printf '%s\n' "$(/bin/bash --version | sed -n 1p)"
for f in "${files[@]}"; do
    if [[ ! -f "$f" || ! -r "$f" ]]; then
        printf '%s: not a readable file\n' "$f"
        note "$f" "" "not a readable file"
        fail=1
        continue
    fi
    if ! out=$(/bin/bash -n -- "$f" 2>&1); then
        printf '%s\n' "$out"
        note "$f" "" "/bin/bash -n: $(printf '%s' "$out" | sed -n 1p)"
        fail=1
    fi
    if [[ "$f" -ef "$self" ]]; then
        printf '%s: %s left out of the search: it names every construct\n' "$me" "$f"
        left=$(( left + 1 ))
        continue
    fi
    k=$(( k + 1 )) name[k]=$f
    # Lines that are only a comment are left out; line numbers stay.
    sed -e 's/^[[:space:]]*#.*//' -- "$f" > "$tmp/$k" \
        || { printf '%s: sed could not read it\n' "$f"; fail=1; }
done

: > "$tmp/hits"
for (( i = 0; i < n && k > 0; i++ )); do
    # grep: 0 found, 1 none, 2 failed.
    (cd "$tmp" && grep -anE -- "${re[i]}" [0-9]* /dev/null) > "$tmp/out"
    (( $? < 2 )) || { printf '%s: grep failed on the pattern for %s\n' "$me" "${what[i]}"; fail=1; }
    sed -e 's/^\([0-9]*\):\([0-9]*\):.*/\1 \2 '"$i"'/' "$tmp/out" >> "$tmp/hits" || fail=1
done
while read -r fk l i; do
    f=${name[fk]}
    printf '%s:%s: %s (bash 4+): %s\n' "$f" "$l" "${what[i]}" "$(sed -n -e "${l}{s/^[[:space:]]*//;p;}" -- "$f")"
    note "$f" "$l" "${what[i]}: bash 4+, and macOS ships bash 3.2"
    fail=1
done < <(sort -n -k1,1 -k2,2 -k3,3 "$tmp/hits")

if (( fail == 0 )); then
    # The files searched and the ones said to be left out, not the files named.
    printf '%s: %d files: /bin/bash -n passes and no bash 4 feature\n' "$me" "$(( k + left ))"
else
    printf '%s: problems found\n' "$me"
fi
exit "$fail"
