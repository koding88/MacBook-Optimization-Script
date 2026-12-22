# kind: read
# Cleanup › Trash, large and old files › Build folders › Time Machine, on a
# fake home folder and fake tmutil and xattr (tests/fake.sh): only build
# folders Time Machine backs up are numbered (a folder another tool marked,
# one inside an excluded folder and one whose state cannot be read are shown
# without a number), nothing is picked until typed, the record is written
# before the mark and the mark is read back, Undo removes only the marks
# macopt recorded for that very folder (same inode, whatever the device
# number), names the ones it drops and keeps the ones it cannot check, two
# windows recording at once keep both lines, a name with a
# control character is never marked, and Put everything back and
# uninstall.sh see the record. Refused: a "no", a record that cannot be
# saved, a tmutil that fails (for all picks or one) or says 0 without
# marking, a folder changed or swapped for a link since the scan; greyed
# out when tmutil is missing.

. tests/fake.sh
junk() { app "CUR_G=4; CUR_ITEM=K_it_junk; $1"; }
txt() { app "t $1" < /dev/null; }
# has <output> <text> — the text is there, lines of a wrapped note joined
has() { [[ "$(printf '%s' "$1" | tr '\n' ' ' | tr -s ' ')" == *"$(printf '%s' "$2" | tr -s ' ')"* ]]; }
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }
mark() { [[ -e "$1/.fake-tm-excluded" ]]; }
id() { stat -f '%d:%i' "$1"; }
L="${CASE_OUT:?}/state/tm-excluded.txt"
last_act() { awk -F '\t' '$2 == "K_jk_tx_ra" { a = $3 } END { print a }' "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null; }

# ~/dev is a usual project folder. Real paths, as macopt finds them.
mkdir -p "${CASE_OUT:?}/home/dev"
DEV=$(cd -P "$CASE_OUT/home/dev" && pwd -P)
A="$DEV/app one/node_modules"            # 3 MB: 1
B="$DEV/it's ệ 中/target"                # 2 MB: 2
C="$DEV/swift/.build"                    # 1 MB: 3
O="$DEV/other/node_modules"              # marked by another tool
P="$DEV/parked/web/node_modules"         # inside a folder Time Machine skips
blob "$A/x.bin" 3; touch "$DEV/app one/package.json"
blob "$B/x.bin" 2; touch "$DEV/it's ệ 中/Cargo.toml"
blob "$C/x.bin" 1; touch "$DEV/swift/Package.swift"
mkdir -p "$O"; touch "$DEV/other/package.json" "$O/.fake-tm-excluded"
mkdir -p "$P"; touch "$DEV/parked/web/package.json"
printf '%s\n' "$DEV/parked" > "$CASE_OUT/tm.excluded"

# 1. The screen: three new rows; opening it changes nothing.
out=$(junk jk_build <<< $'0\n')
check "rows: skip builds here, elsewhere, back up again" eval \
    'has "$out" "[3] $(txt K_jk_tx_o_scan)" && has "$out" "[4] $(txt K_jk_tx_o_other)" && has "$out" "5 $(txt K_jk_tx_o_back)"'
check "Undo greyed: nothing left out by macopt" eval 'has "$out" "$(txt K_jk_tx_nothing)"'
check "opening it ran no tmutil" eval '! called "^tmutil"'

# 2. The list: A, B, C numbered by size; O and P shown with why, never numbered.
out=$(junk jk_build <<< $'3\n0\n0\n')
check "A numbered 1" eval 'grep -qE "^ +1  ~/dev/app one$" <<< "$out"'
check "B numbered 2 (apostrophe, Vietnamese, Chinese)" eval "grep -qE \"^ +2  ~/dev/it's ệ 中\$\" <<< \"\$out\""
check "C numbered 3" eval 'grep -qE "^ +3  ~/dev/swift$" <<< "$out"'
check "another tool's mark: shown with a dash" eval \
    'grep -qE "^ +-  ~/dev/other$" <<< "$out" && has "$out" "$(txt K_jk_tx_st_other)"'
row=$(grep -A1 -E "^ +-  ~/dev/parked/web$" <<< "$out")
check "inside an excluded folder: shown with a dash, not as macopt's" eval \
    'has "$row" "$(txt K_jk_tx_st_parent)" && ! has "$row" "$(txt K_jk_tx_st_ours)"'
check "nothing picked by default" eval 'has "$out" "$(txt K_jk_tx_pick)"'
check "listing marked nothing" eval '! called "^tmutil (add|remove)exclusion"'

# 3. A "no" changes nothing.
junk jk_build <<< $'3\n1\nn\n\n0\n' > /dev/null
check "no: nothing marked, nothing recorded" eval '! called "^tmutil addexclusion" && ! mark "$A" && [[ ! -e "$L" ]]'

# 4. Pick 1 and 2: both marked, recorded with their device:inode, read back.
out=$(junk jk_build <<< $'3\n1 2\ny\n\n0\n')
check "A and B marked, C not" eval 'mark "$A" && mark "$B" && ! mark "$C"'
check "only sticky exclusions (no -p, no -v)" eval '! called "^tmutil addexclusion -"'
check "record: A and B with their device:inode" eq "$(cat "$L")" "$(id "$A")"$'\t'"$A"$'\n'"$(id "$B")"$'\t'"$B"
check "record file mode 600" eq "$(stat -f %Lp "$L")" 600
check "History: Apply, rc 0" eq "$(last_act) $(last_rc K_jk_tx_ra)" "K_act_apply 0"
check "History names the Time Machine marks, not the Trash item" eval '! grep -q K_it_junk "$MACOPT_STATE_DIR/history.tsv"'
check "warning before the question" eval 'has "$out" "npm ci, rm -rf node_modules, cargo clean"'
out=$(app 'COLUMNS=50; theme_init > /dev/null; i18n_load vi; screen_history' <<< $'\n')
check "History at 50 columns (vi): the name gives way, the action stays whole" eval 'grep -qF "… · Áp dụng  ✓" <<< "$out"'
# The longest action with an exit code leaves the name no room: the whole
# label is cut instead, no shell error, no line over 50.
cp "$MACOPT_STATE_DIR/history.tsv" "$CASE_OUT/history.keep"
printf '%s\tK_it_spot\tK_act_vol\t127\n' "$(date +%s)" >> "$MACOPT_STATE_DIR/history.tsv"
out=$(app 'COLUMNS=50; theme_init > /dev/null; screen_history' <<< $'\n' 2>&1)
check "History: up to 15 rows, nothing about older ones" eval '! grep -q "These are the" <<< "$out"'
for (( i = 0; i < 15; i++ )); do printf '%s\tK_it_spot\tK_act_apply\t0\n' "$(date +%s)"; done >> "$MACOPT_STATE_DIR/history.tsv"
more=$(app 'COLUMNS=50; theme_init > /dev/null; screen_history' <<< $'\n' 2>&1)
check "History: more than 15 rows, says that older ones are in the file" eval \
    '[[ "$(grep -c "✓\|✗" <<< "$more")" == 15 ]] && grep -q "These are the 15 newest" <<< "$more"'
mv "$CASE_OUT/history.keep" "$MACOPT_STATE_DIR/history.tsv"
check "History at 50 columns: a failed long action is cut whole, no line over 50" eval \
    '! grep -q "substring expression" <<< "$out" && grep -qF "…  ✗ exit code 127" <<< "$out" &&
     app "while IFS= read -r l; do (( \$(vis_width \"\$l\") <= 50 )) || exit 1; done" <<< "$out"'
out=$(junk jk_build <<< $'3\n0\n0\n')
check "list again: A is macopt's, not numbered; C is 1" eval \
    'grep -qE "^ +-  ~/dev/app one$" <<< "$out" && has "$out" "$(txt K_jk_tx_st_ours)" && grep -qE "^ +1  ~/dev/swift$" <<< "$out"'

# 5. Put everything back plans it; uninstall.sh lists it.
check "Put everything back plans it" eq "$(app 'ra_plan; printf "%s|" "${RA_IT[@]}" "${RA_CMD[@]}"' < /dev/null)" "K_it_junk|jk_tx_undo|"
check "... named as the Time Machine marks" eq "$(app 'ra_plan; printf "%s|" "${RA_SUB[@]}"' < /dev/null)" ":K_jk_tx_ra|"
fake brew 'exit 1'
mkdir -p "$CASE_OUT/none"
out=$(bash uninstall.sh --yes --app-dir "$CASE_OUT/none" --bin-dir "$CASE_OUT/none" < /dev/null 2>&1)
check "uninstall.sh lists it" eval 'has "$out" "Build folders left out of Time Machine"'
# --purge deletes the list, not the marks: each folder is named with the
# command that backs it up again. Without a terminal the question after it
# fails, so nothing is deleted; with one it would wait for an answer.
if ! { : < /dev/tty; } 2>/dev/null; then
    q() { local s="'"; printf '%s' "$s${1//$s/$s\\$s$s}$s"; }
    # C was made again (another inode) and a link stands in for a fourth one:
    # a mark on those is not macopt's.
    cp "$L" "$CASE_OUT/list"; ln -s "$C" "$CASE_OUT/a link"
    printf '%s\t%s\n' 1:1 "$C" "$(id "$C")" "$CASE_OUT/a link" >> "$L"
    out=$(bash uninstall.sh --yes --purge --app-dir "$CASE_OUT/none" --bin-dir "$CASE_OUT/none" < /dev/null 2>&1)
    check "uninstall.sh --purge: each folder named, with tmutil removeexclusion" eval \
        'has "$out" "tmutil removeexclusion $(q "$A")" && has "$out" "tmutil removeexclusion $(q "$B")"'
    check "uninstall.sh --purge: only named when made again or a link now" eval \
        '[[ "$(grep -c "tmutil removeexclusion ./" <<< "$out")" == 2 ]] && has "$out" "• $C" && has "$out" "• $CASE_OUT/a link"'
    check "uninstall.sh --purge: stopped at the question, the list kept" eval '[[ -s "$L" ]]'
    mv "$CASE_OUT/list" "$L"
else
    printf 'skip uninstall.sh --purge: it would ask on this terminal\n'
fi

# 6. Undo: only macopt's marks go; the other tool's mark stays.
out=$(junk jk_build <<< $'5\n\n0\n')
check "Undo: A and B unmarked" eval '! mark "$A" && ! mark "$B"'
check "Undo: the other tool's mark kept, never touched" eval 'mark "$O" && ! called "removeexclusion .*/other/"'
check "Undo: record gone" eval '[[ ! -e "$L" ]]'
check "History: Undo, rc 0" eq "$(last_act) $(last_rc K_jk_tx_ra)" "K_act_undo 0"

# 7. A folder made again and marked by another tool is not macopt's: Undo
#    drops the line and leaves the new mark.
junk jk_build <<< $'3\n1\ny\n\n0\n' > /dev/null
check "A marked again" eval 'mark "$A" && grep -qF "$A" "$L"'
rm -rf "${CASE_OUT:?}/home/dev/app one/node_modules"; blob "$A/x.bin" 3; touch "$A/.fake-tm-excluded"
out=$(junk jk_build <<< $'3\n0\n0\n')
row=$(grep -A1 -E "^ +-  ~/dev/app one$" <<< "$out")
check "made again: listed as another tool's mark, not macopt's" eval \
    'has "$row" "$(txt K_jk_tx_st_other)" && ! has "$row" "$(txt K_jk_tx_st_ours)"'
: > "$CALLS"
out=$(junk jk_tx_undo <<< $'\n')
check "made again: its new mark kept, no removeexclusion" eval 'mark "$A" && ! called "^tmutil removeexclusion"'
check "made again: line dropped, said so" eval '[[ ! -e "$L" ]] && has "$out" "tmutil removeexclusion with its new path"'
check "made again: the dropped path is named" has "$out" "~/dev/app one/node_modules"
rm -f "${CASE_OUT:?}/home/dev/app one/node_modules/.fake-tm-excluded"

# 8. Lines macopt did not write are never acted on: outside the home folder,
#    not a build folder, garbage. They are dropped and named.
mkdir -p "$CASE_OUT/outside/node_modules" "$DEV/x/src"
touch "$CASE_OUT/outside/node_modules/.fake-tm-excluded" "$DEV/x/src/.fake-tm-excluded"
printf '%s\t%s\n' "$(id "$CASE_OUT/outside/node_modules")" "$CASE_OUT/outside/node_modules" \
    "$(id "$DEV/x/src")" "$DEV/x/src" "garbage" "" > "$L"
: > "$CALLS"
out=$(junk jk_tx_undo <<< $'\n')
check "unknown lines: no tmutil, marks kept" eval '! called "^tmutil" && mark "$CASE_OUT/outside/node_modules" && mark "$DEV/x/src"'
check "unknown lines: dropped and named" eval '[[ ! -e "$L" ]] && has "$out" "$(printf "$(txt K_jk_tx_bad)" 3)"'

# 9. The record cannot be saved: no mark is set.
chmod 500 "$MACOPT_STATE_DIR"
: > "$CALLS"
out=$(junk jk_build <<< $'3\n1\ny\n\n0\n')
chmod 700 "$MACOPT_STATE_DIR"
check "save failed: tmutil never asked, nothing marked" eval '! called "^tmutil addexclusion" && ! mark "$A"'
check "save failed: said so" eval 'has "$out" "$(txt K_jk_tx_e_save)" && has "$out" "$(txt K_failed)"'

# 9b. A folder where the record should be: the record would be moved into it,
#     where Undo never looks. Refused before the mark.
mkdir "$L"
: > "$CALLS"
out=$(junk "jk_tx_add_one '$A'; echo \"rc=\$?\"" < /dev/null)
check "the record is a folder: said so, nothing marked, nothing put in it" eval \
    '! called "^tmutil addexclusion" && ! mark "$A" && [[ "$out" == "$(txt K_jk_tx_e_save)"*"rc=1" && -z "$(ls -A "$L")" ]]'
rm -rf "${CASE_OUT:?}/state/tm-excluded.txt" "${CASE_OUT:?}/home/dev/app one/node_modules/.fake-tm-excluded"

# 10. tmutil fails, or says 0 and marks nothing: failure, no record left.
: > "$CASE_OUT/tmutil.addexclusion.lie"
out=$(junk jk_build <<< $'3\n1\ny\n\n0\n')
check "says 0, no mark: failed, read back" eval 'has "$out" "$(txt K_jk_tx_e_verify)" && [[ "$(last_rc K_jk_tx_ra)" != 0 ]]'
check "says 0, no mark: no record left" eval '[[ ! -e "$L" ]]'
rm -f "${CASE_OUT:?}/tmutil.addexclusion.lie"; echo 1 > "$CASE_OUT/tmutil.addexclusion.rc"
out=$(junk jk_build <<< $'3\n1\ny\n\n0\n')
check "tmutil fails: failed, no record" eval '[[ "$(last_rc K_jk_tx_ra)" == 1 && ! -e "$L" ]] && has "$out" "addexclusion failed"'
rm -f "${CASE_OUT:?}/tmutil.addexclusion.rc"

# 10b. One of two picks fails (tmutil refuses B only): A is marked and
#      recorded alone, and the card says how many of the picks were done.
mv "$FAKE/tmutil" "$CASE_OUT/tmutil.real"
printf '%s\n' '#!/bin/bash' \
    'if [[ "${1:-}" == addexclusion && "${2:-}" == "$(cat "$CASE_OUT/tmutil.failpath")" ]]; then' \
    '    printf "%s\n" "tmutil $*" >> "$CALLS"; echo "tmutil: addexclusion failed (error 1)"; exit 1' \
    'fi' 'exec "$CASE_OUT/tmutil.real" "$@"' > "$FAKE/tmutil"
chmod 755 "$FAKE/tmutil"
printf '%s\n' "$B" > "$CASE_OUT/tmutil.failpath"
out=$(junk jk_build <<< $'3\n1 2\ny\n\n0\n')
mv "$CASE_OUT/tmutil.real" "$FAKE/tmutil"; rm -f "${CASE_OUT:?}/tmutil.failpath"
check "one of two fails: rc 1, A marked and recorded alone, B untouched" eval \
    '[[ "$(last_rc K_jk_tx_ra)" == 1 ]] && mark "$A" && ! mark "$B" && [[ "$(cat "$L")" == "$(id "$A")"$'\''\t'\''"$A" ]]'
check "one of two fails: says 1 of 2 were left out" eval 'has "$out" "Left out 1 of 2 picked"'
junk jk_tx_undo <<< $'\n' > /dev/null
check "one of two fails: then Undo works" eval '! mark "$A" && [[ ! -e "$L" ]]'

# 11. Undo that tmutil refuses keeps the record, so R still lists it.
junk jk_build <<< $'3\n1\ny\n\n0\n' > /dev/null
echo 1 > "$CASE_OUT/tmutil.removeexclusion.rc"
out=$(junk jk_tx_undo <<< $'\n')
check "removal refused: failed, mark and record kept" eval \
    '[[ "$(last_rc K_jk_tx_ra)" == 1 ]] && mark "$A" && grep -qF "$A" "$L" && has "$out" "$(txt K_jk_tx_e_left)"'
# Its breadcrumb names the marks: whole, and within 50 columns in vi and zh.
for l in vi zh; do
    out=$(app "COLUMNS=50; theme_init > /dev/null; i18n_load $l; CUR_G=4; CUR_ITEM=K_it_junk; jk_tx_undo" <<< $'\n' 2>&1)
    check "removal refused ($l, 50 columns): breadcrumb whole, no line over 50" eval \
        'grep -qF "$(app "i18n_load $l; t K_jk_tx_ra" < /dev/null)" <<< "$out" &&
         app "while IFS= read -r l; do (( \$(vis_width \"\$l\") <= 50 )) || exit 1; done" <<< "$out"'
done
rm -f "${CASE_OUT:?}/tmutil.removeexclusion.rc"
: > "$CASE_OUT/tmutil.removeexclusion.lie"
out=$(junk jk_tx_undo <<< $'\n')
check "removal says 0, mark left: failed, record kept" eval \
    '[[ "$(last_rc K_jk_tx_ra)" == 1 ]] && mark "$A" && grep -qF "$A" "$L" && has "$out" "$(txt K_jk_tx_e_left)"'
rm -f "${CASE_OUT:?}/tmutil.removeexclusion.lie"
# A folder above it that cannot be entered (two up): its state is unknown,
# which is not "moved or deleted".
chmod 000 "$DEV"
out=$(junk jk_tx_undo <<< $'\n')
chmod 755 "$DEV"
check "folder that cannot be checked: failed and named, record kept" eval \
    '[[ "$(last_rc K_jk_tx_ra)" == 1 ]] && grep -qF "$A" "$L" && has "$out" "~/dev/app one/node_modules" && ! has "$out" "made again"'
# There, but its inode cannot be read: it may be another folder by now.
: > "$CALLS"
junk 'jk_tx_id() { return 1; }; jk_tx_undo' <<< $'\n' > /dev/null
check "folder that may be another one: its mark and the record stay" eval \
    'mark "$A" && grep -qF "$A" "$L" && ! called "^tmutil removeexclusion"'
junk jk_tx_undo <<< $'\n' > /dev/null
check "then Undo works" eval '! mark "$A" && [[ ! -e "$L" ]]'

# 12. Changed between the list and the run: nothing marked.
out=$(junk "jk_bd_roots; jk_bd_scan \"\${JK_ROOTS[@]}\"; CL_PICK=(0); touch \"$A/.fake-tm-excluded\"; jk_tx_apply" <<< $'\n')
check "marked since the scan: refused" eval 'has "$out" "changed since the scan" && ! grep -qF "$A" "$L" 2>/dev/null'
rm -f "${CASE_OUT:?}/home/dev/app one/node_modules/.fake-tm-excluded"
# 12b. Swapped for a link to a folder elsewhere after the scan: refused, and
#      neither the link nor the folder it points to is marked.
X="$CASE_OUT/elsewhere/node_modules"
: > "$CALLS"
out=$(junk "jk_bd_roots; jk_bd_scan \"\${JK_ROOTS[@]}\"; CL_PICK=(0); mkdir -p \"${X%/*}\"; mv \"$A\" \"$X\"; ln -s \"$X\" \"$A\"; jk_tx_apply" <<< $'\n')
check "a link since the scan: refused, no tmutil, nothing marked" eval \
    'has "$out" "changed since the scan" && ! called "^tmutil addexclusion" && ! mark "$X" && [[ ! -e "$L" ]]'
rm -f "${CASE_OUT:?}/home/dev/app one/node_modules"; mv "$X" "$A"

# 13. Attributes that cannot be read, or tmutil output macopt does not know:
#     state unknown, nothing numbered.
: > "$CASE_OUT/xattr.fail"
out=$(junk jk_build <<< $'3\n\n0\n')
check "attributes unreadable: unknown, none numbered" eval \
    'has "$out" "$(txt K_jk_tx_st_unk)" && has "$out" "$(txt K_jk_tx_none)" && ! grep -qE "^ +1  " <<< "$out"'
rm -f "${CASE_OUT:?}/xattr.fail"; : > "$CASE_OUT/tmutil.isexcluded.odd"
out=$(junk jk_build <<< $'3\n\n0\n')
check "odd tmutil output: unknown, none numbered" eval \
    'has "$out" "$(txt K_jk_tx_st_unk)" && ! grep -qE "^ +1  " <<< "$out"'
rm -f "${CASE_OUT:?}/tmutil.isexcluded.odd"

# 14. tmutil missing: greyed with the reason, 3 does nothing.
: > "$CALLS"
out=$(junk 'JK_TX_REQ="cmd:macopt-no-tmutil"; jk_build' <<< $'3\n0\n')
check "no tmutil: greyed with the reason" eval 'has "$out" "macopt-no-tmutil"'
check "no tmutil: 3 does nothing" eval '! called "^tmutil" && ! has "$out" "$(txt K_jk_tx_title | sed "s/:.*//")"'
check "the shipped gate names tmutil and xattr" eq "$(app 'printf %s "$JK_TX_REQ"' < /dev/null)" "cmd:tmutil cmd:xattr"
check "nothing marked at the end" eval '! mark "$A" && ! mark "$B" && ! mark "$C" && [[ ! -e "$L" ]]'

# 15. The device number changed (the disk's node number is given out when
#     disks attach): the same inode at the same path is still macopt's.
junk jk_build <<< $'3\n1\ny\n\n0\n' > /dev/null
check "A marked again for 15" eval 'mark "$A" && grep -qF "$A" "$L"'
printf '99999:%s\t%s\n' "$(stat -f %i "$A")" "$A" > "$L"
out=$(junk jk_build <<< $'3\n0\n0\n')
check "other device number: still listed as macopt's" eval \
    'grep -A1 -E "^ +-  ~/dev/app one$" <<< "$out" | grep -qF "$(txt K_jk_tx_st_ours)"'
junk jk_tx_undo <<< $'\n' > /dev/null
check "other device number: Undo unmarks it, record gone, rc 0" eval \
    '! mark "$A" && [[ ! -e "$L" ]] && [[ "$(last_rc K_jk_tx_ra)" == 0 ]]'

# 16. Two macopt windows recording at once keep each other's lines.
for i in 1 2 3 4 5 6 7 8 9 10; do
    app "jk_tx_rec '$DEV/c$i/node_modules' 1:$i" < /dev/null &
done
wait
check "10 records at once: all 10 kept" eq "$(grep -c . "$L" 2>/dev/null)" 10
rm -f "${CASE_OUT:?}/state/tm-excluded.txt"

# 17. A name with a control character is never numbered, marked or recorded.
T="$DEV/t"$'\t'"ab/node_modules"
mkdir -p "$T"; touch "${T%/*}/package.json"
: > "$CALLS"
junk jk_build <<< $'3\na\ny\n\n0\n' > /dev/null
check "tab in a name: not marked, not recorded, no tmutil" eval \
    '! mark "$T" && ! grep -q "/t.ab/" "$L" && ! called "addexclusion .*/t.ab/"'
check "tab in a name: the others were marked" eval 'mark "$A" && mark "$B" && mark "$C"'
junk jk_tx_undo <<< $'\n' > /dev/null
check "all put back at the end" eval '! mark "$A" && ! mark "$B" && ! mark "$C" && [[ ! -e "$L" ]]'

# 18. Another folder, typed the way it comes when dragged into a terminal
#     (backslashes, a space at the end) or in quotes. A name that really has
#     a backslash works as typed, and what is refused stays refused.
W1="$HOME/My Projects (1)/web"; W2="$HOME/back\\slash/web"
mkdir -p "$W1/node_modules" "$W2/node_modules"; touch "$W1/package.json" "$W2/package.json"
rows() { grep -cE "^ +1  ~/$1/web\$" <<< "$out"; }
out=$(printf '%s\n0\n' "$HOME/My\\ Projects\\ \\(1\\) " "'$HOME/My Projects (1)'" "$HOME/back\\slash" \
    "$HOME/My\\ Projects\\ \\(1\\)/\\.\\./back\\\\slash" | junk 'for i in 1 2 3 4; do jk_bd_other; done')
check "another folder: dragged (backslashes) and quoted, both searched" eq "$(rows 'My Projects \(1\)')" 2
check "another folder: a real backslash in the name works, .. behind backslashes is refused" \
    eval '[[ "$(rows "back.slash")" == 1 ]] && has "$out" "$(txt K_jk_bd_bad)"'
rm -rf "${CASE_OUT:?}/home/"{"My Projects (1)","back\\slash"}
