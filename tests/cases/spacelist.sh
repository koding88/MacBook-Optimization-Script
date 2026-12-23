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
IFS='|' read -r T_FDA T_DENIED T_EMPTY T_ODD T_GONE <<< "$(app '
    printf "%s|%s|" "$(t K_spa_fda | cut -c6-40)" "$(t K_spa_denied | cut -c1-50)"
    for k in empty odd gone; do printf "%s|" "$(t "K_spa_$k")"; done' < /dev/null)"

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
# for 3: names that cannot be a row
mkdir -p "$S/none" "$S/odd" "$S/mix"
echo x > "$S/odd/Long title"$'\n'"second line.mov"
echo x > "$S/mix/a"$'\n'"b"; mkdir "$S/mix/c"$'\t'"d"; echo x > "$S/mix/ok.txt"
out=$(list links gone locked none odd mix | tee "$CASE_OUT/lists.txt")
chmod 700 "$S/locked/closed" "$S/locked/part/closed"
rows() { part "$1" "$out" | sed -n 's/^  \[[ 1-9][0-9]\] *//p' | LC_ALL=C sort | tr '\n' '|'; }
check "second names: 0 B, no permission asked for" eval '
    eq "$(rows links)" "0 B  b.bin|0 B  zlink|102.4 KB  a.bin|49.2 KB  sub/|" && ! grep -q "$T_FDA" <<< "$(part links "$out")"'
check "deleted meanwhile: not listed, no permission asked for" eval '
    eq "$(rows gone)" "4.1 KB  stays.txt|8.2 KB  busy/|" && ! grep -q "$T_FDA" <<< "$(part gone "$out")"'
check "unreadable: ? and ≥, with the permission it needs" eval '
    eq "$(rows locked)" "?  closed/|≥ 8.2 KB  part/|" && grep -q "$T_FDA" <<< "$(part locked "$out")"'

# 3. A name with a tab or line break cannot be a row: it is counted, and its
# folder is not called empty.
odd() { printf "$T_ODD" "$1"; }
check "a line break in the only name: counted, not empty" eval '
    grep -qF "$(odd 1)" <<< "$(part odd "$out")" && ! grep -qF "$T_EMPTY" <<< "$(part odd "$out")"'
check "two such names beside another one" eval '
    eq "$(rows mix)" "4.1 KB  ok.txt|" && grep -qF "$(odd 2)" <<< "$(part mix "$out")"'
check "an empty folder: still said so" eval '
    grep -qF "$T_EMPTY" <<< "$(part none "$out")" && ! grep -qF "$(odd 0)" <<< "$(part none "$out")"'

# 4. One visit: control characters in a name are not printed, and the folder
# opens all the same. A folder deleted since it was listed (gone, after the
# first measuring) or while it is open (a/b with a, after the fifth) says so,
# in the nearest folder still there, measured again.
W="$S/walk"; mk $'walk/dir\rX/inside.txt' 40; mk walk/gone/x 30; mk walk/a/b/x 20; mk $'walk/e\e[2J\ax.txt' 4
# stat — the folder vol… is another volume
mkdir "$W/vol"$'\e[2Jx'
fake stat '
if [[ "$1 $2 $3" == "-f %d --" ]]; then
    shift 3; for d in "$@"; do if [[ "$d" == vol* ]]; then echo 1; else /usr/bin/stat -f %d -- "$d"; fi; done
else exec /usr/bin/stat "$@"; fi'
fake date '
case $(grep -c "^date" "$CALLS") in 1) rm -rf "${CASE_OUT:?}/home/top/walk/gone" ;; 5) rm -rf "${CASE_OUT:?}/home/top/walk/a" ;; esac
exec /bin/date "$@"'
: > "$CALLS"
out=$(app 'CUR_G=4; CUR_ITEM=K_it_space; spa_browse "$HOME/top/walk"' <<< $'1\n0\n2\n2\n1\nr\n0\n' | tee "$CASE_OUT/walk.txt")
fake date 'exec /bin/date "$@"'
check "no control characters on the screen" eval '
    ! LC_ALL=C grep -q "[$(printf "\001-\010\013-\037\177")]" <<< "$out" && grep -qF "e[2Jx.txt" <<< "$out" && grep -qF "vol[2Jx/ " <<< "$out"'
check "opened by its real name; gone: back where there is something" eq \
    "$(grep -o '^  ~/top/.*' <<< "$out" | tr -d ' ' | tr '\n' ' ')" \
    "~/top/walk ~/top/walk/dirX ~/top/walk ~/top/walk ~/top/walk/a ~/top/walk/a/b ~/top/walk "
check "gone: said so twice, no permission asked for" eval '
    eq "$(grep -cF "$T_GONE" <<< "$out")" 2 && ! grep -qE "$T_FDA|$T_DENIED" <<< "$out"'

# 5. A new visit measures again; inside one visit nothing is measured twice.
S="$CASE_OUT/home"; mk Library/Caches/x 100; mk Library/Keep/x 20
: > "$CALLS"
out=$(app 'CUR_G=4; CUR_ITEM=K_it_space; spa_disk_rows() { :; }
    screen_space; : > "$CASE_OUT/home/Library/Caches/x"; printf "\n== later\n"; screen_space' \
    <<< $'3\n1\n0\n0\n0\n3\n0\n0\n' | tee "$CASE_OUT/visits.txt")
check "after a cleanup: the new sizes" eq \
    "$(sed '1,/^== later/d' <<< "$out" | grep -oE '^  \[ [0-9]\] .*' | tr -s ' ' | tr '\n' '|')" " [ 1] 20.5 KB Keep/| [ 2] 0 B Caches/|"
check "each folder measured once a visit" eq "$(grep -c '^du ' "$CALLS")" 3

# 6. Ctrl-C while diskutil runs, on the two screens that keep its output in a
# file, with bin/macopt's own traps: it quits and leaves no file behind.
fake diskutil 'echo "files: $(ls "$TMPDIR" | grep -c "^macopt\.")" >> "$CALLS"; kill -INT "$(cat "$CASE_OUT/pid")"'
for f in sd_vols snp_purg; do
    : > "$CALLS"
    python3 -c 'import signal, os, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' \
        /bin/bash -c '. tests/fake.sh && app_load && echo $$ > "$CASE_OUT/pid" && eval "$(grep "^trap " bin/macopt)" \
            && SNP_TM=(com.apple.TimeMachine.2026-11-01-091500.local) && $1' app "$f" < /dev/null
    check "Ctrl-C in $f: quits, its file is gone" eq "$? $(grep '^files' "$CALLS") $(ls "$TMPDIR" | grep -c '^macopt\.')" "130 files: 1 0"
done
