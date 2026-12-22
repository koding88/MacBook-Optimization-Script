# kind: read
# Cleanup › Snapshots, iPhone backups › Delete all local snapshots, on a fake
# tmutil and df: the one call is `tmutil deletelocalsnapshots /` (never a
# date, never thinlocalsnapshots), the dates and the free space come before a
# red warning and the question, no answers no, a running backup stops it, the
# read-back decides (sudo only when the snapshots are still there, and a new
# snapshot made meanwhile does not count), a refused password or a delete
# that does nothing fails with the real count, a Ctrl-C during the attempt as
# the user leaves out the one with sudo, an unreadable df shows ?, and
# the choice is greyed with its reason when there is nothing to delete, the
# list cannot be read or tmutil is missing. A date diskutil's plist marks
# Purgeable carries a label, and nothing else does. Opening the screen
# deletes nothing and asks for nothing.

. tests/fake.sh
T="$CASE_OUT/tm"; mkdir -p "$T"
snap() { app "CUR_G=4; CUR_ITEM=K_it_snap; $1"; }
txt() { app "t $1" < /dev/null; }
# flat <text> — one line, box sides dropped, spaces squeezed (wrapped text)
flat() { tr '\n' ' ' <<< "$1" | sed 's/│/ /g' | tr -s ' '; }
has() { grep -qF -- "$(flat "$1" | sed 's/ $//')" <<< "$(flat "$2")"; } # has <text> <output>

# tmutil — the list in $T/list; $T/running: a backup runs; $T/rootonly: the
# delete fails unless sudo ran it (the fake sudo runs this fake, logged just
# before it); $T/badform: it refuses the mount point form, as a tmutil that
# only takes dates might; $T/nodel: it exits 0 and deletes nothing;
# $T/listfail: no list; $T/partial: each call deletes only the oldest;
# $T/statusfail: `tmutil status` fails (it still prints Running = 0);
# $T/nostatus: it exits 0 with no Running line;
# $T/newone: Time Machine makes a new snapshot while the old ones go;
# $T/startbackup: a backup starts during the attempt as the user;
# $T/startasked: a backup starts right after the first status read;
# $T/intr: Ctrl-C, to macopt's process, comes during the delete.
fake tmutil '
T="$CASE_OUT/tm"
case "${1:-}" in
    listlocalsnapshots)
        [[ -f "$T/listfail" ]] && { echo "Unable to list snapshots" >&2; exit 1; }
        echo "Snapshots for disk ${2:-}:"; cat "$T/list" 2>/dev/null ;;
    status) [[ -f "$T/statusfail" ]] && { echo "Running = 0;"; exit 1; }
        [[ -f "$T/nostatus" ]] && { echo "Backup session status:"; exit 0; }
        printf "Backup session status:\n{\n    ClientID = \"com.apple.backupd\";\n    Running = %s;\n}\n" "$(cat "$T/running" 2>/dev/null || echo 0)"
        if [[ -f "$T/startasked" ]]; then rm -f "${CASE_OUT:?}/tm/startasked"; echo 1 > "$T/running"; fi ;;
    destinationinfo) echo "tmutil: No destinations configured."; exit 1 ;;
    deletelocalsnapshots)
        [[ $# -eq 2 && "$2" == / ]] || { echo "fake tmutil: not the mount point form"; exit 64; }
        [[ -f "$T/intr" ]] && kill -INT "$(cat "$T/intr")"
        r=0; [[ "$(grep -v "^sudo -n -v" "$CALLS" | tail -n 2 | head -n 1)" == "sudo "* ]] && r=1
        [[ -f "$T/startbackup" && $r == 0 ]] && echo 1 > "$T/running"
        [[ -f "$T/badform" ]] && { echo "Invalid date format (as root: $r)"; exit 1; }
        if [[ -f "$T/rootonly" && $r == 0 ]]; then
            echo "Failed to delete local snapshot: Operation not permitted"; exit 1
        fi
        [[ -f "$T/nodel" ]] && exit 0
        if [[ -f "$T/partial" ]]; then
            echo "Deleted local snapshot $(head -n 1 "$T/list")"; sed -i "" 1d "$T/list"; exit 0
        fi
        while IFS= read -r n; do echo "Deleted local snapshot ${n#com.apple.TimeMachine.}"; done < "$T/list"
        : > "$T/list"
        echo 5000000 > "$CASE_OUT/df.avail"
        [[ -f "$T/newone" ]] && echo com.apple.TimeMachine.2026-12-01-120000.local > "$T/list"
        exit 0 ;;
    *) echo "fake tmutil: unhandled $*"; exit 1 ;;
esac'
fake df '
[[ -f "$CASE_OUT/df.fail" ]] && exit 1
printf "Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/disk9s1 500000000 400000000 %s 20%% %s\n" "$(cat "$CASE_OUT/df.avail")" "${*: -1}"'
# diskutil — the plist form for the Data volume prints $T/apfs.plist (made
# up: no Time Machine snapshot was seen on a real Mac), fails without it;
# every other read prints no snapshot.
fake diskutil '
case "$*" in
    "apfs listSnapshots -plist /System/Volumes/Data") cat "$CASE_OUT/tm/apfs.plist" 2> /dev/null || exit 1 ;;
    *-plist*) printf "<plist version=\"1.0\"><dict><key>Snapshots</key><array/></dict></plist>\n" ;;
esac'
cp "$FAKE/sudo" "$CASE_OUT/sudo.stock"
[[ "$(command -v tmutil)" == "$FAKE/tmutil" && "$(command -v df)" == "$FAKE/df" ]] \
    || { echo "fake tmutil or df is not first on PATH"; exit 1; }

seed() { # seed <n> — n dated snapshots, as tmutil names them
    local i
    rm -f "${CASE_OUT:?}/tm"/* "${CASE_OUT:?}/df.fail" "${CASE_OUT:?}/state/history.tsv"
    : > "$T/list"; : > "$CALLS"
    for (( i = 1; i <= $1; i++ )); do
        printf 'com.apple.TimeMachine.2026-11-%02d-091500.local\n' "$i" >> "$T/list"
    done
    echo 1000000 > "$CASE_OUT/df.avail"
}
dels() { grep -c '^tmutil deletelocalsnapshots' "$CALLS"; }
apfs() { # apfs <name> <true|false>... — $T/apfs.plist, as diskutil's -plist form
    local x=""
    while (( $# > 1 )); do
        x+="<dict><key>LimitingContainerShrink</key><false/><key>Purgeable</key><$2/><key>SnapshotName</key><string>$1</string></dict>"
        shift 2
    done
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>Snapshots</key><array>%s</array></dict></plist>\n' "$x" > "$T/apfs.plist"
}

# Opening the screen and leaving it (Enter, then 0) acts on nothing.
seed 3
out=$(snap screen_snap <<< $'\n')
check "screen lists the dates" eval 'grep -qF "2026-11-02 09:15" <<< "$out"'
check "choice 1 offered" eval 'grep -qF "$(txt K_snp_o_del)" <<< "$out" && ! grep -qF "$(txt K_snp_o_none)" <<< "$out"'
out=$(snap screen_snap <<< $'0\n')
check "opening: no delete, no sudo, no History" \
    eval '! called "deletelocalsnapshots|thinlocalsnapshots|^sudo" && [[ ! -s "$MACOPT_STATE_DIR/history.tsv" ]]'

# No: nothing deleted, no History line; the warning came before the question.
seed 3
out=$(snap screen_snap <<< $'1\nn\n\n0\n')
check "no: nothing deleted" eq "$(dels) $(wc -l < "$T/list" | tr -d ' ')" "0 3"
check "no: no History line" eval '[[ ! -s "$MACOPT_STATE_DIR/history.tsv" ]]'
check "no: says cancelled" eval 'grep -qF "$(txt K_cancelled)" <<< "$out"'
w=$(txt K_snp_del_warn); w="${w%%:*}"
check "warning, dates and free space before the question" eval '
    o=$(flat "$out"); p=${o%%"$(txt K_confirm)"*}; b=${p##*"$(flat "$(txt K_snp_del_body)" | sed "s/ \$//")"}
    [[ "$p" != "$o" && "$b" != "$p" && "$b" == *"$w"* && "$b" == *"$(txt K_spa_free)"*"1.0 GB"* && "$b" == *"2026-11-03 09:15"* ]]'

# Purgeable, from diskutil's plist for the Data volume: a label on that
# date only, on the screen and before the question; another volume's or a
# name tmutil does not list changes nothing, and neither does a missing or
# nonsense plist.
seed 3
apfs com.apple.TimeMachine.2026-11-01-091500.local true com.apple.TimeMachine.2026-11-02-091500.local false \
    com.apple.os.update-AAAA true com.apple.TimeMachine.2026-10-01-091500.local true
out=$(snap screen_snap <<< $'1\nn\n\n0\n')
lbl="($(txt K_snp_purg))"
p=${out%%"$(txt K_confirm)"*}
check "purgeable: that date labelled on the screen and before the question" \
    eq "$(grep -cF "2026-11-01 09:15  $lbl" <<< "$p") $(grep -cF "$lbl" <<< "$p")" "2 2"
check "purgeable: read only, the plist form, no sudo" eval '
    called "^diskutil apfs listSnapshots -plist /System/Volumes/Data$" && ! called "^sudo" && [[ "$(dels)" == 0 ]]'
seed 3; touch "$T/apfs.plist"
out=$(snap screen_snap <<< $'0\n')
check "purgeable: empty plist, no label" eval '! grep -qF "$lbl" <<< "$out" && grep -qF "2026-11-03 09:15" <<< "$out"'
seed 3; echo "not a plist" > "$T/apfs.plist"
out=$(snap screen_snap <<< $'0\n')
check "purgeable: nonsense, no label" eval '! grep -qF "$lbl" <<< "$out" && grep -qF "2026-11-03 09:15" <<< "$out"'
seed 3
out=$(snap screen_snap <<< $'0\n')
check "purgeable: diskutil fails, no label" eval '! grep -qF "$lbl" <<< "$out" && grep -qF "2026-11-03 09:15" <<< "$out"'

# Yes, as the user: one call in the mount point form, no sudo, read back.
seed 3
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "yes: exactly tmutil deletelocalsnapshots /" eq "$(grep -E 'deletelocalsnapshots|thinlocalsnapshots' "$CALLS")" "tmutil deletelocalsnapshots /"
check "yes: no sudo when it worked as the user" eval '! called "^sudo"'
check "yes: History rc 0" eq "$(last_rc K_it_snap)" 0
check "yes: card has the count" has "$(app 'printf "$(t K_snp_ok)" 3' < /dev/null)" "$out"
check "yes: df before and after" eval '
    grep -qE "$(txt K_snp_free0) +1\.0 GB$" <<< "$out" && grep -qE "$(txt K_snp_free1) +5\.1 GB$" <<< "$out"'
check "yes: screen after it has none" eval 'grep -qF "$(txt K_snp_tm_none)" <<< "$out"'

# Needs root: tried as the user, then sudo -n, read back each time.
seed 2; touch "$T/rootonly"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "root: as the user, then sudo -n" eq "$(grep deletelocalsnapshots "$CALLS" | tr '\n' '|')" \
    "tmutil deletelocalsnapshots /|sudo -n tmutil deletelocalsnapshots /|tmutil deletelocalsnapshots /|"
check "root: History rc 0" eq "$(last_rc K_it_snap)" 0
# With colour each step runs in the background, as in the app: the read-back
# still decides through its exit code.
seed 2; touch "$T/rootonly"
out=$(snap 'UI_COLOR=1; screen_snap' <<< $'1\ny\n\n0\n')
check "root, steps in the background: sudo -n, rc 0" \
    eq "$(grep -c '^sudo -n tmutil deletelocalsnapshots /$' "$CALLS") $(last_rc K_it_snap)" "1 0"

# Needs root, and a backup starts during the attempt as the user: status
# is read before the question, after y and again before sudo, so no admin
# attempt; failed, and said so.
seed 2; touch "$T/rootonly" "$T/startbackup"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "backup started meanwhile: no sudo -n tmutil, rc 1, explained" eval '
    [[ "$(dels) $(grep -c "^sudo -n tmutil" "$CALLS") $(last_rc K_it_snap) $(grep -c "^tmutil status" "$CALLS")" == "1 0 1 3" ]] \
        && has "$(txt K_snp_e_busy)" "$out"'

# A new snapshot made meanwhile: the old ones are gone, that is success.
seed 2; touch "$T/newone"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "new one meanwhile: no sudo, rc 0" eq "$(last_rc K_it_snap) $(grep -c '^sudo' "$CALLS")" "0 0"

# tmutil exits 0 and deletes nothing, also with sudo: failed, real count.
seed 2; touch "$T/nodel"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "nothing deleted: History rc 1" eq "$(last_rc K_it_snap)" 1
check "nothing deleted: card says 2 still there" has "$(app 'printf "$(t K_snp_e_left)" 2' < /dev/null)" "$out"
check "nothing deleted: no Done" eval '! grep -qF "$(txt K_done)" <<< "$out"'

# Only part of them goes, as the user and with sudo: failed, the real count.
seed 3; touch "$T/partial"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "partial: sudo tried once, rc 1, one left" \
    eq "$(grep -c '^sudo -n tmutil' "$CALLS") $(last_rc K_it_snap) $(wc -l < "$T/list" | tr -d ' ')" "1 1 1"
check "partial: card says 1 still there, no Done" eval '
    has "$(app "printf \"\$(t K_snp_e_left)\" 1" < /dev/null)" "$(sed -n "/$(txt K_failed)/,\$p" <<< "$out")" \
        && ! grep -qF "$(txt K_done)" <<< "$out"'

# tmutil refuses the mount point form, as the user and with sudo: failed,
# nothing deleted, and the card shows the admin attempt's error.
seed 3; touch "$T/badform"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "form refused: sudo tried once, rc 1, list intact" \
    eq "$(grep -c '^sudo -n tmutil' "$CALLS") $(last_rc K_it_snap) $(wc -l < "$T/list" | tr -d ' ')" "1 1 3"
check "form refused: card shows the sudo attempt's error" eval '
    c=$(sed -n "/$(txt K_failed)/,\$p" <<< "$out"); grep -qF "as root: 1" <<< "$c" && ! grep -qF "as root: 0" <<< "$c"'

# The password is refused after the attempt as the user: failed, and said so.
seed 2; touch "$T/rootonly"
fake sudo '[[ "$*" == "-n true" ]] && exit 1; exit 1'
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
cp "$CASE_OUT/sudo.stock" "$FAKE/sudo"
check "refused: one try, rc 1, explained" eval '
    [[ "$(dels) $(last_rc K_it_snap)" == "1 1" ]] && has "$(txt K_snp_e_auth)" "$out"'
check "refused: card has tmutil's error and the count" eval '
    c=$(sed -n "/$(txt K_failed)/,\$p" <<< "$out")
    grep -qF "Operation not permitted" <<< "$c" && has "$(app "printf \"\$(t K_snp_e_left)\" 2" < /dev/null)" "$c"'

# Ctrl-C during the attempt as the user, which leaves the snapshot there: no
# question for the password, no second delete, and macopt quits. Run so that
# Ctrl-C is not ignored whoever started the tests.
interrupted() { # interrupted <file> — the screen, its process in $T/<file>
    python3 -c 'import signal, os, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' \
        /bin/bash -c '. tests/fake.sh && app_load && echo $$ > "$CASE_OUT/tm/$0" && CUR_G=4 && CUR_ITEM=K_it_snap && screen_snap' "$1" \
        <<< $'1\ny\n\n0\n' | tee "$CASE_OUT/$1.txt"
    echo "exit ${PIPESTATUS[0]}"
}
seed 1; touch "$T/rootonly"
out=$(interrupted intr)
check "Ctrl-C: one try, no sudo, History stopped, quits" \
    eq "$(dels) $(grep -c '^sudo' "$CALLS") $(last_rc K_it_snap) $(tail -n 1 <<< "$out")" "1 0 130 exit 130"
check "Ctrl-C: the card says stopped and what is left, not the rights" eval '
    c=$(sed -n "/$(txt K_failed)/,\$p" <<< "$out")
    grep -qF "$(txt K_snp_e_stop)" <<< "$c" && has "$(app "printf \"\$(t K_snp_e_left)\" 1" < /dev/null)" "$c" \
        && ! has "$(txt K_snp_e_auth)" "$out"'
# Ctrl-C at the question for the password: stopped as well, not refused.
seed 1; touch "$T/rootonly"
fake sudo '[[ "$1" == -v ]] && kill -INT "$(cat "$CASE_OUT/tm/asked")"; exit 1'
out=$(interrupted asked)
cp "$CASE_OUT/sudo.stock" "$FAKE/sudo"
check "Ctrl-C at the password: one try, History and card say stopped, quits" eval '
    eq "$(dels) $(grep -c "^sudo -n tmutil" "$CALLS") $(last_rc K_it_snap) $(tail -n 1 <<< "$out")" "1 0 130 exit 130" \
        && has "$(txt K_snp_e_stop)" "$out" && ! has "$(txt K_snp_e_auth)" "$out"'

# A backup is running: nothing deleted, no History line.
seed 2; echo 1 > "$T/running"
out=$(snap screen_snap <<< $'1\n\n0\n')
check "backup running: stopped first" eval '
    [[ "$(dels)" == 0 && ! -s "$MACOPT_STATE_DIR/history.tsv" ]] && has "$(txt K_snp_del_busy)" "$out"'

# A backup starts while the question is open: status is read again after y,
# so nothing is deleted and History has no line.
seed 2; touch "$T/startasked"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "backup started while asked: nothing deleted, no History, said" eval '
    [[ "$(dels) $(grep -c "^tmutil status" "$CALLS")" == "0 2" && ! -s "$MACOPT_STATE_DIR/history.tsv" ]] \
        && grep -qF "$(txt K_confirm)" <<< "$out" && has "$(txt K_snp_del_busy)" "$out"'

# The backup status cannot be read: not taken for "not running".
seed 2; touch "$T/statusfail"
out=$(snap screen_snap <<< $'1\n\n0\n')
check "status unreadable: stopped, nothing asked" eval '
    [[ "$(dels)" == 0 && ! -s "$MACOPT_STATE_DIR/history.tsv" ]] && has "$(txt K_snp_del_unk)" "$out" \
        && ! grep -qF "$(txt K_confirm)" <<< "$out"'
seed 2; touch "$T/nostatus"
out=$(snap screen_snap <<< $'1\n\n0\n')
check "status without Running: stopped, nothing asked" eval '
    [[ "$(dels)" == 0 ]] && has "$(txt K_snp_del_unk)" "$out" && ! grep -qF "$(txt K_confirm)" <<< "$out"'

# df unreadable: ?, never 0.
seed 1; touch "$CASE_OUT/df.fail"
out=$(snap screen_snap <<< $'1\ny\n\n0\n')
check "df unreadable: ? before the question, before and now" eval '
    grep -qE "$(txt K_spa_free) +\?$" <<< "$out" && grep -qE "$(txt K_snp_free0) +\?$" <<< "$out" \
        && grep -qE "$(txt K_snp_free1) +\?$" <<< "$out" && ! grep -qE " 0 B$" <<< "$out"'

# Greyed: none, unreadable list, no tmutil. Typing 1 then does nothing.
seed 0
out=$(snap screen_snap <<< $'1\n0\n')
check "none: greyed with its reason" has "$(txt K_snp_o_del)  $(txt K_snp_o_none)" "$out"
check "none: 1 does nothing" eval '! called deletelocalsnapshots && ! grep -qF "$(txt K_confirm)" <<< "$out"'
seed 2; touch "$T/listfail"
out=$(snap screen_snap <<< $'1\n0\n')
check "list unreadable: greyed, nothing deleted" eval '
    has "$(txt K_snp_o_del)  $(txt K_snp_o_unk)" "$out" && ! called deletelocalsnapshots'
seed 2
out=$(snap 'command() { [[ "$*" == "-v tmutil" ]] && return 1; builtin command "$@"; }; screen_snap' <<< $'1\n0\n')
check "no tmutil: greyed with its reason" eval '
    has "$(txt K_snp_o_del)  $(txt K_snp_o_cmd)" "$out" && ! called "^tmutil"'

# The screen and the delete in three languages at 50 and 78 columns; names
# with spaces, an apostrophe, Vietnamese and Chinese (a third-party
# snapshot) on the same screen.
fake diskutil 'case "$*" in *-plist*) cat "$CASE_OUT/tm/apfs.plist" ;; *) printf "| Name: Phở l'"'"'app 测试 snapshot\n" ;; esac'
for lang in vi zh en; do
    for cols in 50 78; do
        seed 14; apfs com.apple.TimeMachine.2026-11-01-091500.local true
        out=$(snap "COLUMNS=$cols; theme_init > /dev/null; i18n_load $lang; screen_snap" <<< $'1\ny\n\n0\n')
        printf '%s\n' "$out" > "$CASE_OUT/screen.$lang.$cols"
        check "$lang $cols: fits" eval "python3 tools/width.py $cols '$CASE_OUT/screen.$lang.$cols' > /dev/null"
        check "$lang $cols: no raw key" eval '! grep -qE "(^|[^A-Za-z0-9_])K_[a-z]+_" "$CASE_OUT/screen.$lang.$cols"'
        check "$lang $cols: deleted" eq "$(last_rc K_it_snap)" 0
        check "$lang $cols: Purgeable label whole" eval '
            grep -qF "2026-11-01 09:15  ($(app "i18n_load $lang; t K_snp_purg" < /dev/null))" "$CASE_OUT/screen.$lang.$cols"'
    done
done
# The cancel for an unreadable status, a failure card with the count and
# a backup that starts before sudo, in three languages at 50 columns.
for lang in vi zh en; do
    seed 2; touch "$T/statusfail"
    out=$(snap "COLUMNS=50; theme_init > /dev/null; i18n_load $lang; screen_snap" <<< $'1\n\n0\n')
    seed 3; touch "$T/partial"
    out+=$'\n'$(snap "COLUMNS=50; theme_init > /dev/null; i18n_load $lang; screen_snap" <<< $'1\ny\n\n0\n')
    seed 2; touch "$T/rootonly" "$T/startbackup"
    out+=$'\n'$(snap "COLUMNS=50; theme_init > /dev/null; i18n_load $lang; screen_snap" <<< $'1\ny\n\n0\n')
    printf '%s\n' "$out" > "$CASE_OUT/fail.$lang.50"
    check "$lang 50: cancel and failure card fit" eval "python3 tools/width.py 50 '$CASE_OUT/fail.$lang.50' > /dev/null"
    # Chinese wraps inside a run of characters: compare without spaces.
    check "$lang 50: cancel and count shown whole" eval '
        grep -qF -- "$(app "i18n_load $lang; t K_snp_del_unk" < /dev/null | tr -d " ")" <<< "$(flat "$out" | tr -d " ")" \
            && grep -qF "$(app "i18n_load $lang; printf \"\$(t K_snp_e_left)\" 1" < /dev/null)" <<< "$out"'
    check "$lang 50: backup started meanwhile, shown whole" eval '
        grep -qF -- "$(app "i18n_load $lang; t K_snp_e_busy" < /dev/null | tr -d " ")" <<< "$(flat "$out" | tr -d " ")"'
done
# Fourteen snapshots: the first 12 dates, then "… and 2 more", on the screen
# and before the question alike.
check "14: the 12th date shown, the 13th not, 2 more" eval '
    o="$CASE_OUT/screen.en.78"; [[ "$(grep -c "2026-11-12 09:15" "$o") $(grep -c "2026-11-1[34] " "$o")" == "2 0" ]] \
        && [[ "$(grep -cF "$(app "printf \"\$(t K_snp_more)\" 2" < /dev/null)" "$o")" == 2 ]]'
check "third-party name shown whole at 78" eval 'grep -qF "Phở l'"'"'app 测试 snapshot" "$CASE_OUT/screen.en.78"'
check "never thinlocalsnapshots, never a date" eval '! grep -E "thinlocalsnapshots|deletelocalsnapshots [0-9]" "$CALLS"'
