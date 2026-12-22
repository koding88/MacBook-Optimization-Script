# kind: read
# Cleanup › Disk usage, the list of one folder, with the real du and stat on
# made-up folders: more names than one command can take, a second name of a
# file (hard link), what cannot be read, and what goes away meanwhile.
# Nothing asks for sudo or writes anything.

. tests/fake.sh
(( EUID != 0 )) || skip "as root every folder reads: the unreadable ones cannot be made"
S="${CASE_OUT:?}/home/top"; mkdir -p "$S"
fake du 'exec /usr/bin/du "$@"'
fake stat 'exec /usr/bin/stat "$@"'
# list <folder>... — each one measured and drawn, as Disk usage shows it
list() { app 'CUR_G=4; CUR_ITEM=K_it_space; for d in '"$*"'; do echo "== $d"; spa_measure "$HOME/top/$d"; spa_draw "$HOME/top/$d"; done' < /dev/null; }
# part <folder> <output of list> — the part of that folder
part() { awk -v d="== $1" '/^== /{ on = ($0 == d) } on' <<< "$2"; }
T_FDA=$(app 't K_spa_fda | cut -c6-40' < /dev/null)

# 1. More names than one command can take: 1 MB on macOS, the environment
# included, so a big variable makes 260 folders and 20 files enough.
mkdir "$S/many"
( cd "$S/many" && n=$(printf '%0230d' 0) && mkdir "$n"{100..359} && for i in {360..379}; do echo x > "$n$i"; done )
: > "$CALLS"
out=$(app 'FILL=$(printf "%990000s" "") spa_measure "$HOME/top/many" > /dev/null; printf "%s\n" "$SPA_ROWS"' < /dev/null)
check "280 long names: every size" eq "$(cut -f 1 <<< "$out" | sort | uniq -c | tr -s ' \n' ' ')" " 260 0 20 4 "
check "280 long names: folders not asked one by one" eval '(( $(grep -c "^stat " "$CALLS") < 10 ))'

# 2. "?" and "≥" are for what cannot be read. du prints no line for the second
# name of a file it already counted, here or in a folder above it: 0 B. A file
# deleted between the listing and du, here or deeper, is not a missing
# permission either.
mk() { mkdir -p "$S/${1%/*}" && dd if=/dev/zero of="$S/$1" bs=1024 count="$2" 2> /dev/null; }
mk links/a.bin 100; mk links/sub/x 48; ln "$S/links/a.bin" "$S/links/b.bin"; ln "$S/links/sub/x" "$S/links/zlink"
mk gone/gone.txt 4; mk gone/stays.txt 4; mk gone/busy/y 8
mk locked/part/y 8; mkdir "$S/locked/closed" "$S/locked/part/closed"; chmod 000 "$S/locked/closed" "$S/locked/part/closed"
fake du '
if [[ -f gone.txt ]]; then rm -f "${CASE_OUT:?}/home/top/gone/gone.txt"; echo "du: busy/x: No such file or directory" >&2; fi
exec /usr/bin/du "$@"'
out=$(list links gone locked | tee "$CASE_OUT/lists.txt")
chmod 700 "$S/locked/closed" "$S/locked/part/closed"
rows() { part "$1" "$out" | sed -n 's/^  \[[ 1-9][0-9]\] *//p' | sort | tr '\n' '|'; }
check "second names: 0 B, no permission asked for" eval '
    eq "$(rows links)" "0 B  b.bin|0 B  zlink|102.4 KB  a.bin|49.2 KB  sub/|" && ! grep -q "$T_FDA" <<< "$(part links "$out")"'
check "deleted meanwhile: not listed, no permission asked for" eval '
    eq "$(rows gone)" "4.1 KB  stays.txt|8.2 KB  busy/|" && ! grep -q "$T_FDA" <<< "$(part gone "$out")"'
check "unreadable: ? and ≥, with the permission it needs" eval '
    eq "$(rows locked)" "?  closed/|≥ 8.2 KB  part/|" && grep -q "$T_FDA" <<< "$(part locked "$out")"'
