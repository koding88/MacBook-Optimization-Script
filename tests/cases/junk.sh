# kind: write
# Cleanup › Trash, large and old files: seed fake installers in Downloads and
# Desktop and fake build folders, and a large file in Movies, move the picked
# ones to the Trash through the TUI (Finder), check exactly those moved, then
# empty the Trash. One build folder is left out of Time Machine and back.

D="$HOME/Downloads"
DT="$HOME/Desktop"
BD="$HOME/macopttest-builds"
TXD="$HOME/macopttest-tmx"
MV="$HOME/Movies"
TR="$HOME/.Trash"

scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }
row_no() { scr "$1" "$2" | sed -nE "s#^ +([0-9]+) +$3.*#\1#p" | head -n 1; }
has() { scr "$1" "$2" | grep -Eq "$3"; }
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }

# in_trash <name> — 0 when ~/.Trash holds it; 2 when the Trash cannot be read
in_trash() {
    ls -A "$TR" > /dev/null 2>&1 || { printf '     ~/.Trash not readable\n'; return 2; }
    [[ -e "$TR/$1" ]]
}

trash_clean() { # ~/.Trash has nothing but .DS_Store
    ls -A "$TR" > /dev/null 2>&1 || { printf '     ~/.Trash not readable\n'; return 2; }
    [[ -z "$(find "$TR" -mindepth 1 -maxdepth 1 ! -name .DS_Store 2>/dev/null)" ]]
}

if ls "$D" "$DT" "$BD" "$MV" 2>/dev/null | grep -q macopttest || [[ -e "$BD" ]]; then
    skip "macopttest files already exist on this runner"
fi
mkdir -p "$D" "$DT"
if ! ls "$D" > /dev/null 2>&1 || ! ls "$DT" > /dev/null 2>&1; then
    skip "Downloads or Desktop cannot be read here: $(ls "$D" "$DT" 2>&1 | head -n 2)"
fi
# Step 3 empties the whole Trash: what it holds now is not this case's. No
# Trash folder yet is a clean Trash.
if [[ ! -e "$TR" && ! -L "$TR" ]]; then
    trash0=0
else
    trash_clean
    trash0=$?
    ls -A "$TR" > "$CASE_OUT/trash.before" 2>/dev/null
fi

# Whatever happens below, the seeds and the attached image go at the end.
dev=""
junk_cleanup() {
    [[ -n "$dev" ]] && hdiutil detach -quiet "$dev" 2>/dev/null
    rm -rf "$D"/macopttest-* "$DT"/macopttest-* "$MV"/macopttest-* "$BD" "$TXD"
    rm -f macopttest-ran "$HOME/macopttest-ran"
    # A Trash that was not empty is not emptied (step 3 skipped): the seeds
    # moved into it go by name, the two build folders by what is new there.
    (( ${trash0:-0} == 0 )) && return
    rm -rf "$TR"/macopttest-*
    (( trash0 == 1 )) || return
    local f
    for f in "$TR"/node_modules* "$TR"/target*; do
        [[ -e "$f" ]] && ! grep -qxF "${f##*/}" "$CASE_OUT/trash.before" && rm -rf "$f"
    done
}
trap junk_cleanup EXIT

# Installers: a and b go, keep stays; notes and deep are not installers here.
blob "$D/macopttest-a.dmg" 3
blob "$D/macopttest-sub/macopttest-b.pkg" 2
blob "$DT/macopttest-keep.iso" 1
blob "$D/macopttest-notes.txt" 1
blob "$D/macopttest-deep/x/y/macopttest-deep.dmg" 1
# c goes too: a space, a decomposed Vietnamese name and a command in its name.
ODD=$'macopttest-c ba\xcc\x89n ca\xcc\x80i $(touch macopttest-ran).dmg'
blob "$D/$ODD" 1
# An image that is attached: shown, not numbered.
if hdiutil create -quiet -size 2m -fs HFS+ -volname macopttest -layout NONE "$D/macopttest-attached.dmg"; then
    dev=$(hdiutil attach -nobrowse -noautoopen -noverify "$D/macopttest-attached.dmg" 2>/dev/null | awk 'NR == 1 { print $1 }')
fi
printf '     attached image: %s\n' "${dev:-none}"

# Build folders: proj1 (fresh, in use) and proj2 (old) go; proj4 stays; proj3
# has no package.json, so it is not a build folder.
blob "$BD/proj1/node_modules/a/data.bin" 4
touch "$BD/proj1/package.json"
blob "$BD/proj4/node_modules/x/node_modules/y/data.bin" 1
blob "$BD/proj4/node_modules/x/data.bin" 2
touch "$BD/proj4/package.json"
blob "$BD/proj2/target/debug/data.bin" 2
touch "$BD/proj2/Cargo.toml"
touch -t "$(date -v-30d +%Y%m%d%H%M)" "$BD/proj2/target" "$BD/proj2/Cargo.toml"
blob "$BD/proj3/node_modules/data.bin" 1

# 1. The installer list.
check "installer list" drive en 78 <<'EOF'
key 5
key 5
key 2
expect Installers:
key 0
home
key q
EOF
na=$(row_no en 78 '~/Downloads/macopttest-a\.dmg')
nb=$(row_no en 78 '~/Downloads/macopttest-sub/macopttest-b\.pkg')
nk=$(row_no en 78 '~/Desktop/macopttest-keep\.iso')
nc=$(row_no en 78 '~/Downloads/macopttest-c ')
printf '     numbers: a=%s b=%s keep=%s c=%s\n' "$na" "$nb" "$nk" "$nc"
check "dmg numbered" test -n "$na"
check "odd name numbered" test -n "$nc"
check "pkg two folders deep numbered" test -n "$nb"
check "iso on the Desktop numbered" test -n "$nk"
check "not an installer: not listed" eval '! has en 78 macopttest-notes'
check "three folders deep: not listed" eval '! has en 78 macopttest-deep'
if [[ -n "$dev" ]]; then
    check "attached image not numbered" test -z "$(row_no en 78 '~/Downloads/macopttest-attached')"
    check "attached image: in use" has en 78 'in use \(disk image attached\)'
fi

# 1b. A build folder left out of Time Machine (a sticky exclusion: an
# attribute on the folder, no admin rights), then Undo on the same screen.
# Its own folder, so step 2's numbers do not move.
TX="$TXD/proj5/node_modules"
blob "$TX/data.bin" 1
touch "$TXD/proj5/package.json"
TX=$(cd -P "$TX" && pwd -P)
tmx() { xattr "$TX" 2>/dev/null | grep -qx com.apple.metadata:com_apple_backup_excludeItem; }
if tmutil isexcluded "$TX" 2>/dev/null | grep -q '^\[Included\]'; then
    check "left out of Time Machine" drive en 78 <<'EOF'
key 5
key 5
key 3
key 4
key ~/macopttest-tmx
expect 1  ~/macopttest-tmx/proj5
key 1
expect Out of Time Machine: 1 picked
key y
expect Done
key
home
key q
EOF
    check "Time Machine's mark on the folder" tmx
    check "recorded for Undo" grep -qF "$TX" "$MACOPT_STATE_DIR/tm-excluded.txt"
    check "Undo" drive en 78 <<'EOF'
key 5
key 5
key 3
key 5
expect Done
key
home
key q
EOF
    check "mark gone after Undo" eval '! tmx'
    check "record gone after Undo" test ! -e "$MACOPT_STATE_DIR/tm-excluded.txt"
else
    # Said as a skipped part, so run.sh and CI show it was not covered.
    printf '::warning::%s: step 1b skipped, ~/macopttest-tmx is not backed up by Time Machine\n' "$CASE" >> "$CASE_OUT/warnings"
    printf 'skip step 1b: ~/macopttest-tmx is not backed up by Time Machine here\n'
fi
# Whatever happened, no mark is left behind.
tmx && tmutil removeexclusion "$TX"

# Steps 2 and 3 go through Finder (see finder_trash_ok in tests/lib.sh).
need_finder_trash "to the Trash and empty it"

# 2. Three installers, then two build folders, to the Trash, in Vietnamese.
if [[ -n "$na" && -n "$nb" && -n "$nc" ]]; then
    check "to the Trash" drive vi 50 <<EOF
timeout 150
key 5
key 5
key 2
key $na $nb $nc
expect Vào Thùng rác: 3 mục
key y
expect Hoàn tất
key
key 3
key 2
key ~/macopttest-builds
expect 1  ~/macopttest-builds/proj1
expect 2  ~/macopttest-builds/proj4
expect 3  ~/macopttest-builds/proj2
key 1 3
expect Vào Thùng rác: 2 mục
expect Một số thư mục
key y
expect Hoàn tất
key
home
key q
EOF
fi
check "dmg moved" test ! -e "$D/macopttest-a.dmg"
check "pkg moved" test ! -e "$D/macopttest-sub/macopttest-b.pkg"
check "dmg in the Trash" in_trash macopttest-a.dmg
check "pkg in the Trash" in_trash macopttest-b.pkg
check "odd name moved" test ! -e "$D/$ODD"
check "odd name in the Trash" in_trash "$ODD"
check "no command run from a name" test ! -e macopttest-ran -a ! -e "$HOME/macopttest-ran"
check "iso kept" test -f "$DT/macopttest-keep.iso"
check "notes kept" test -f "$D/macopttest-notes.txt"
check "deep dmg kept" test -f "$D/macopttest-deep/x/y/macopttest-deep.dmg"
check "proj1 node_modules moved" test ! -e "$BD/proj1/node_modules"
check "proj2 target moved" test ! -e "$BD/proj2/target"
check "proj4 node_modules kept" test -f "$BD/proj4/node_modules/x/data.bin"
check "proj3 node_modules kept" test -f "$BD/proj3/node_modules/data.bin"
check "manifests kept" test -f "$BD/proj1/package.json" -a -f "$BD/proj2/Cargo.toml"
check "history: to the Trash rc 0" eq "$(last_rc K_it_junk)" 0

# 2b. Large files: a file outside Downloads and Desktop, found by size
# anywhere in the home folder. Not sparse: a sparse file sorts last and can
# fall past the 30 rows. When the runner has 30 larger files it is not
# numbered, and the step says so.
blob "$MV/macopttest-big.bin" 120
t0=$(date +%s)
check "large files list" drive en 78 <<'EOF'
timeout 300
key 5
key 5
key 4
key 2
key 100
expect Files over 100 MB
key 0
home
key q
EOF
printf '     large file search: %s s\n' "$(( $(date +%s) - t0 ))"
nl=$(row_no en 78 '~/Movies/macopttest-big\.bin')
printf '     large file number: %s\n' "${nl:-none}"
if [[ -n "$nl" ]]; then
    check "large file to the Trash" drive en 78 <<EOF
timeout 300
key 5
key 5
key 4
key 2
key 100
expect Files over 100 MB
key $nl
expect To the Trash: 1 picked
key y
expect Done
key
home
key q
EOF
    check "large file moved" test ! -e "$MV/macopttest-big.bin"
    check "large file in the Trash" in_trash macopttest-big.bin
    check "history: large file rc 0" eq "$(last_rc K_it_junk)" 0
else
    printf '::warning::%s: step 2b skipped, ~/Movies/macopttest-big.bin not among the 30 largest\n' "$CASE" >> "$CASE_OUT/warnings"
    printf '     skip large file to the Trash: not among the 30 largest here\n'
fi

# 3. Empty the Trash, in Chinese at 50 columns: only when it held nothing
# before this case (Finder empties all of it).
if (( trash0 == 0 )); then
    check "empty the Trash" drive zh 50 <<'EOF'
timeout 150
key 5
key 5
key 1
key 1
key y
expect 完成
key
home
key q
EOF
    check "Trash empty" trash_clean
    check "history: empty rc 0" eq "$(last_rc K_it_junk)" 0
elif (( trash0 == 1 )); then
    printf '     skip empty the Trash: it held other files before this case\n'
else
    printf '     skip empty the Trash: it could not be read before this case\n'
fi

