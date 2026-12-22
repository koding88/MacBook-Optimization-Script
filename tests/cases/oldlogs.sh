# kind: read
# Cleanup › Old logs, the system area, on a fake sudo and find and made-up
# folders: system logs that could not be read (find failed, or the password
# was refused) are never called "nothing older than 7 days"; the other areas
# picked still go; and what cannot be measured after the delete is not
# counted as freed. The real log folders are never read or changed here;
# tests/cases/logs.sh deletes real files, on GitHub's runners.
. tests/fake.sh

S="$CASE_OUT/st"; SL="$CASE_OUT/root/varlog"; SD="$CASE_OUT/root/diag"
mkdir -p "$S"
export S
# find: in the system folders it fails while $S/fail exists; with
# $S/fail.after it fails from the delete on (the delete itself works).
fake find '
[[ "$*" == *" -delete"* && "$2" != "${CASE_OUT:?}"/* ]] && exit 97
if [[ "$2" == "$CASE_OUT"/root/* ]]; then
    [[ -f "$S/fail" ]] && exit 1
    [[ "$*" == *" -delete" && "$2" == */diag && -f "$S/fail.after" ]] && mv "$S/fail.after" "$S/fail"
fi
exec /usr/bin/find "$@"'

old() { # old <file> — 50,000 bytes, last changed in 2020
    mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1000 count=50 2>/dev/null && touch -t 202001010000 "$1"
}
seed() {
    rm -rf "${CASE_OUT:?}/home/Library/Logs" "${CASE_OUT:?}/root/"{varlog,diag} "${CASE_OUT:?}/st/"*
    old "$HOME/Library/Logs/app.log"; old "$SL/old.log"; mkdir -p "$SD"
}
logs() { app "LG_SYSLOG='$SL'; LG_SYSDIAG='$SD'; CUR_G=4; CUR_ITEM=K_it_logs; $1"; }
txt() { app "t $1" < /dev/null; }
NOTHING=$(txt K_lg_nothing); NOADMIN=$(txt K_auth_fail)
# sys <text> <screen> — a line of the system area with that text
sys() { grep -E "System logs" <<< "$2" | grep -qF "$1"; }

# 1. The password is taken, then find fails.
seed; : > "$S/fail"
out=$(logs screen_logs <<< $'3\n\n0\n')
check "find fails: the list does not call the system logs empty" \
    eval 'sys "needs admin, pick it to count" "$out" || { grep "System logs" <<< "$out"; false; }'
check "find fails: picked, it says they could not be read" sys "could not be read" "$out"
check "find fails: never 'nothing older', and nothing deleted" \
    eval '! sys "nothing older" "$out" && ! grep -F "$NOTHING" <<< "$out" && [[ -f "$SL/old.log" ]]'

# 2. The password is refused: alone, then with the user logs in Quick
# optimize, where that step is then done only in part.
seed
out=$(logs 'sudo() { return 1; }; screen_logs
    QO_PART=(); QO_LEFT=(); QO_FAIL=(); CL_PICK=(0 2); ACT_AUTO=1; ACT_BATCH=1
    qo_do K_it_logs lg_clean; printf "part[%s]\n" "${QO_PART[*]-}"' <<< $'3\n\n0\n')
check "password refused: said" sys "$NOADMIN" "$out"
check "password refused: not 'nothing older' as well" eval '! grep -F "$NOTHING" <<< "$out"'
check "password refused: the user logs picked with it still go" \
    eval '[[ ! -e "$HOME/Library/Logs/app.log" && -f "$SL/old.log" ]] && grep -qF "Freed 50.0 KB." <<< "$out"'
check "password refused: Quick optimize lists the step as done in part" \
    eval 'grep -qF "part[Cleanup › Old logs]" <<< "$out" || { grep -F "part[" <<< "$out"; false; }'

# 3. find fails when the system logs are measured again after the delete.
seed; : > "$S/fail.after"
out=$(logs screen_logs <<< $'1 3\ny\n\n0\n')
check "not measured after the delete: shown as ?" \
    eval '[[ ! -e "$SL/old.log" ]] && grep -qF "1 files, 50.0 KB → ?" <<< "$out"'
check "not measured after the delete: not counted as freed, and said" \
    eval 'grep -F "Freed 50.0 KB. What some steps freed could not be measured" <<< "$out" || { grep -F Freed <<< "$out"; false; }'
