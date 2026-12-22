# kind: read
# A shell error in a step's log fails a walk (TESTS-01), here on a Mac: no
# other read case runs a step, so only the write cases on CI did this.
# task_run (src/core/action.sh) copies what a step prints to the file
# MACOPT_TEST_ERRLOG names, only a plain *.task file that exists; drive()
# (tests/lib.sh) looks there for bash's "<file>: line N: " lines. drive()
# itself runs, on a fake python3 whose drive.py runs one step through the
# real task_run instead of a walk. Then what a failed step's card shows of
# its output (act_result). Last, a reader that leaves a pipe early: no error.

. tests/fake.sh
PY=$(command -v python3) || skip "no python3"
# STEP_OUT: what the step prints. The .task file the fake was given goes
# to $CASE_OUT/errlog; width.py is the real one, and drive.py too when
# DRIVE_BIN is set (5).
fake python3 '
if [[ "${1:-}" != tests/drive.py || -n "${DRIVE_BIN:-}" ]]; then exec '"$PY"' "$@"; fi
printf "%s" "${MACOPT_TEST_ERRLOG:-}" > "$CASE_OUT/errlog"
/bin/bash -c ". tests/fake.sh && app_load && s() { printf \"%s\\n\" \"\$STEP_OUT\"; } && task_run \"a step\" s" \
    > "$2" 2>&1 < /dev/null'
export STEP_OUT

# 1. A step that prints nothing wrong: the walk passes, its output is there.
STEP_OUT="STEP-CLEAN-$$"
check "clean step: drive passes" drive
check "clean step: its output in a plain .task file" \
    eval 'f=$(cat "$CASE_OUT/errlog"); [[ "$f" == *.task && -f "$f" && ! -L "$f" ]] && grep -qx "$STEP_OUT" "$f"'

# 2. A step that prints a shell error, off the screen: the walk fails on it.
STEP_OUT="step.sh: line 7: planted-$$"
check "error in a step: drive fails" eval '! drive > /dev/null'
log=$(cat "$CASE_OUT/errlog"); log="${log%.task}"
check "error in a step: not on the screen" eval '! grep -q "planted-$$" "$log"'
check "error in a step: what drive() fails on" grep -qF "$STEP_OUT" "$log.err"

# 3. Nothing written when the name is not a plain *.task file that exists:
# the step's output is only in macopt's own TASK_LOG.
# run <name> <marker> — a step printing <marker>, with MACOPT_TEST_ERRLOG=<name>
run() {
    if [[ -n "$1" ]]; then
        MACOPT_TEST_ERRLOG="$1" app "s() { echo $2; }; task_run 'a step' s" < /dev/null
    else
        (unset MACOPT_TEST_ERRLOG; app "s() { echo $2; }; task_run 'a step' s" < /dev/null)
    fi
}
only_task_log() { eq "$(grep -rl "$1" "$CASE_OUT")" "$TMPDIR/task.log"; }
: > "$CASE_OUT/plain.txt"; : > "$CASE_OUT/target.txt"
ln -s target.txt "$CASE_OUT/link.task"
for t in unset:'' txt:"$CASE_OUT/plain.txt" missing:"$CASE_OUT/gone.task" link:"$CASE_OUT/link.task"; do
    m="STEP-${t%%:*}-$$"
    check "${t%%:*}: the step ran" eval 'run "${t#*:}" "$m" | grep -q "a step"'
    check "${t%%:*}: nothing written" only_task_log "$m"
done
printf 'EARLIER\n' > "$CASE_OUT/keep.task"
run "$CASE_OUT/keep.task" "STEP-keep-$$" > /dev/null
check "a .task file is added to, not replaced" eq "$(cat "$CASE_OUT/keep.task")" $'EARLIER\n'"STEP-keep-$$"
check "missing: not made" eval '[[ ! -e "$CASE_OUT/gone.task" ]]'
check "link: still a link, its file empty" eval '[[ -L "$CASE_OUT/link.task" && ! -s "$CASE_OUT/target.txt" ]]'

# 4. The card of a failed step: the reason macopt gives, whole, at any width
# and without a line break at its end; a tool's long output takes 6 rows at
# most, its last line first; no output at all: the exit code.
card() { # card <width> <code that prints the output> — its rows, borders off
    app "W=$1; ACT_BATCH=1; { $2; } > \"\$TASK_ERR\"; act_result 7 K_act_run ''" < /dev/null \
        | sed -n 's/^  │  \(.*[^ ]\) *│$/\1/p'
}
why=$(app 't K_tid_e_revert' < /dev/null)
for w in 78 50; do
    out=$(card $w "echo 'cp: /etc/pam.d/sudo_local: Operation not permitted'; t K_tid_e_revert")
    check "card at $w columns: macopt's own reason is whole, after the tool's line" \
        eq "$(tr '\n' ' ' <<< "$out")" "cp: /etc/pam.d/sudo_local: Operation not permitted $why "
done
out=$(card 78 'printf "one %.0s" {1..900}; echo; printf "two %.0s" {1..60}; echo; echo "Error: no space left"')
check "card: long output takes 6 rows, cut with …" eq "$(wc -l <<< "$out" | tr -d ' ') $(grep -c '…$' <<< "$out")" "6 1"
check "card: its last line is there" eq "$(tail -n 1 <<< "$out")" "Error: no space left"
check "card: no output shows the exit code" eq "$(card 78 'printf "\n  \n"')" "exit code 7"

# 5. A reader that leaves before its writer is done (pm_val: printf | awk
# that exits, as on many screens): bash must not say "write error: Broken
# pipe". With bin/macopt's own traps, started by the real drive.py; more text
# than a pipe holds, so that awk always leaves first.
fake macopt '. tests/fake.sh && app_load && eval "$(grep "^trap " bin/macopt)"
    PM_CUSTOM=$(printf "Battery Power:\n powernap 0\n"; printf " x%d 0\n" {1..20000})
    printf "powernap "; pm_val b powernap'
DRIVE_BIN="$FAKE/macopt" check "a reader that leaves first: no line from bash, drive passes" \
    drive <<< "expect powernap 0"
