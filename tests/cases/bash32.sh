# kind: read
# tools/check-bash32.sh: this tree passes; on the lines of bash32.txt (not a
# *.sh, so that the tree's own check does not report them) each "bad" line
# is reported at its own line number and no "ok" line is; every pattern of
# the script has a bad line; a syntax error, a missing file, a NUL byte and a
# run outside git with no file named fail as they should.

G="$PWD/tools/check-bash32.sh"
D="$PWD/tests/cases/bash32.txt"
cd_out=$(cd "$CASE_OUT" && pwd -P)
# CI sets GITHUB_ACTIONS, which adds ::error lines: every run here leaves it
# out, so the verdicts are the same on CI and on a Mac. One call below sets it.
g() { ( unset GITHUB_ACTIONS; cd "$CASE_OUT" && /bin/bash "$G" "$@" ); }

check "this tree has none" eval 'g > "$CASE_OUT/tree.txt" 2>&1 || { cat "$CASE_OUT/tree.txt"; false; }'
check "this tree: the script says it leaves itself out" \
    grep -qx 'check-bash32\.sh: tools/check-bash32\.sh left out of the search: it names every construct' "$CASE_OUT/tree.txt"
check "this tree: nothing else left out" eq "$(grep -c 'left out of the search' "$CASE_OUT/tree.txt")" 1
check "this tree: every tracked file read" grep -qx \
    "check-bash32\\.sh: $(git ls-files '*.sh' bin/macopt | grep -c .) files: /bin/bash -n passes and no bash 4 feature" "$CASE_OUT/tree.txt"

# lines.sh: every line of bash32.txt, in order; ok.sh: the ok lines alone.
: > "$CASE_OUT/lines.sh"; : > "$CASE_OUT/ok.sh"
bad="" ok="" l=0
while IFS= read -r x; do
    case $x in '#'*|'') continue ;; esac
    l=$(( l + 1 ))
    printf '%s\n' "${x#* }" >> "$CASE_OUT/lines.sh"
    case ${x%% *} in
        bad) bad="$bad $l" ;;
        ok) ok="$ok $l"; printf '%s\n' "${x#* }" >> "$CASE_OUT/ok.sh" ;;
        *) check "bash32.txt: \"bad\" or \"ok\" first: $x" false ;;
    esac
done < "$D"
g lines.sh > "$CASE_OUT/lines.txt" 2>&1
check "lines: fails" eq "$?" 1
got=" $(sed -n 's/^lines\.sh:\([0-9]*\): .*/\1/p' "$CASE_OUT/lines.txt" | xargs) "
missed="" extra=""
for n in $bad; do case $got in *" $n "*) ;; *) missed="$missed $n" ;; esac; done
for n in $ok; do case $got in *" $n "*) extra="$extra $n" ;; esac; done
check "bad: every line reported" eq "$missed" ""
check "ok: no line reported" eq "$extra" ""
check "lines: the bash version first" eval 'head -1 "$CASE_OUT/lines.txt" | grep -q "^GNU bash, version 3"'
check "lines: /bin/bash -n passes, nothing but reports" \
    eq "$(sed 1d "$CASE_OUT/lines.txt" | grep -cvE '^(lines\.sh:[0-9]+: .* \(bash 4\+\): |check-bash32\.sh: problems found$)')" 0
check "lines: the line shown is the line found" grep -qxF \
    'lines.sh:1: declare, local, typeset or readonly with -A, -g, -n, -l, -u or -I (bash 4+): declare -A m' "$CASE_OUT/lines.txt"
check "lines: in line order" eval 'sed -n "s/^lines\.sh:\([0-9]*\): .*/\1/p" "$CASE_OUT/lines.txt" | sort -n -c'
check "lines: no annotation off CI" eq "$(grep -c '^::' "$CASE_OUT/lines.txt")" 0
check "ok: passes alone" eval 'g ok.sh > "$CASE_OUT/ok.txt" 2>&1 || { cat "$CASE_OUT/ok.txt"; false; }'

# Every pattern (an "add" line of the script) has a bad line that it reports.
sed -n "s/^add '\\([^']*\\)'.*/\\1/p" "$G" > "$CASE_OUT/patterns.txt"
check "patterns: one name per add line" eq "$(grep -c . "$CASE_OUT/patterns.txt")" "$(grep -c '^add ' "$G")"
none=""
while IFS= read -r w; do
    grep -qF ": $w (bash 4+): " "$CASE_OUT/lines.txt" || none="$none [$w]"
done < "$CASE_OUT/patterns.txt"
check "patterns: each has a bad line" eq "$none" ""

# A ${ command; } split over two lines: its first line is reported.
printf 'x=${\n    echo hi; }\n' > "$CASE_OUT/ml.sh"
g ml.sh > "$CASE_OUT/ml.txt" 2>&1
check "two lines: the first one reported" grep -q '^ml\.sh:1: \${ command; } or ' "$CASE_OUT/ml.txt"

# A syntax error (in the second file named), a missing file, a NUL byte and
# no file named outside git all fail.
printf 'if true; then\n    echo x\n' > "$CASE_OUT/syn.sh"
g ok.sh syn.sh > "$CASE_OUT/syn.txt" 2>&1
check "syntax error: fails" eq "$?" 1
check "syntax error: bash's message" grep -q '^syn\.sh: line [0-9]*: syntax error' "$CASE_OUT/syn.txt"
g missing.sh > "$CASE_OUT/missing.txt" 2>&1
check "missing file: fails" eq "$?" 1
check "missing file: shown" grep -qx 'missing\.sh: not a readable file' "$CASE_OUT/missing.txt"
{ sed -n 's/^bad //p' "$D" | head -1; printf '\0\n'; } > "$CASE_OUT/nul.sh"
g nul.sh > "$CASE_OUT/nul.txt" 2>&1
check "NUL byte: fails" eq "$?" 1
check "NUL byte: reported" grep -q '^nul\.sh:1: declare, ' "$CASE_OUT/nul.txt"
mkdir -p "$CASE_OUT/nogit/tools"; cp "$G" "$CASE_OUT/nogit/tools/"
( unset GITHUB_ACTIONS; cd "$CASE_OUT/nogit" && GIT_CEILING_DIRECTORIES=$cd_out /bin/bash tools/check-bash32.sh ) > "$CASE_OUT/nogit.txt" 2>&1
check "outside git: fails" eq "$?" 1
check "outside git: shown" grep -q 'not in a git checkout' "$CASE_OUT/nogit.txt"

# On CI a report and a syntax error are also annotations; "," and ":" in a
# file name are escaped (the one call that sets GITHUB_ACTIONS).
sed -n 's/^bad //p' "$D" | head -1 > "$CASE_OUT/a,b:c.sh"
( cd "$CASE_OUT" && GITHUB_ACTIONS=true /bin/bash "$G" 'a,b:c.sh' syn.sh ) > "$CASE_OUT/ga.txt" 2>&1
check "ci: the annotation" grep -qx '::error file=a%2Cb%3Ac\.sh,line=1::declare, .*: bash 4+, and macOS ships bash 3\.2' "$CASE_OUT/ga.txt"
check "ci: the syntax error's annotation" grep -q '^::error file=syn\.sh::/bin/bash -n: syn\.sh: line ' "$CASE_OUT/ga.txt"
rm -f "$CASE_OUT/a,b:c.sh"   # CI uploads the output folder, and refuses ":" in a name
