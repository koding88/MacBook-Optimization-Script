# kind: read
# Cleanup › Trash, large and old files › Large files and Old downloads, on a
# fake home folder and fake Finder, lsof and hdiutil (tests/fake.sh): what
# is listed and what is never entered, the size is the space on disk (a
# sparse file sorts last and is marked), ages are creation dates (a file
# that came to Downloads this week is no old download), nothing
# is picked until typed, the warnings come before the question, and only
# the picked file goes to the (fake) Trash. Refused: a file opened or
# changed since the scan, an attached image, lsof missing or failing, a
# "no", Finder refused. Folders macopt cannot read or that are a link are
# named, never "none". A hard link is marked; a home path with glob
# characters still skips ~/Library. The 90 days and the default 500 MB are
# checked at their edges. Quick optimize takes only downloaded installers.
# The Trash counts what iCloud Drive's own Trash holds.

. tests/fake.sh
TR="$HOME/.Trash"
blob() { mkdir -p "${1%/*}" && dd if=/dev/urandom of="$1" bs=1048576 count="$2" 2>/dev/null; }
old() { touch -t 202301011200 "$@"; }   # an earlier time also moves the creation date back
# created long ago, modified now: only the creation date says it is old
oldbirth() { old "$@" && touch -m "$@"; }
junk() { app "CUR_G=4; CUR_ITEM=K_it_junk; $1"; }
txt() { app "t $1" < /dev/null; }
# has <output> <text> — the text is there, lines of a wrapped note joined
has() { [[ "$(printf '%s' "$1" | tr '\n' ' ' | tr -s ' ')" == *"$(printf '%s' "$2" | tr -s ' ')"* ]]; }

# Finder: moves the absolute paths it is given into ~/.Trash, empties it and
# iCloud Drive's, or refuses like macOS does without Automation access when
# finder.rc exists.
fake osascript '
[[ -f "$CASE_OUT/finder.rc" ]] && { echo "execution error: Not authorized to send Apple events to Finder. (-1743)"; exit 1; }
mkdir -p "$HOME/.Trash"
[[ "$*" == *"empty trash"* ]] && rm -rf "${CASE_OUT:?}/home/.Trash"/* "${CASE_OUT:?}/home/Library/Mobile Documents"/{,*/}.Trash/*
for a in "$@"; do
    [[ "$a" == "$CASE_OUT"/* ]] && mv "$a" "$HOME/.Trash/"
done
exit 0'
# lsof -t: a PID for a path listed in lsof.open, an error when lsof.err
# exists, and with lsof.warn a warning about another file system unless -w
fake lsof '
p="${*: -1}"
[[ -f "$CASE_OUT/lsof.err" ]] && { echo "lsof: status error on $p: Resource temporarily unavailable"; exit 1; }
[[ -f "$CASE_OUT/lsof.warn" && " $* " != *" -w "* ]] && echo "lsof: WARNING: can'"'"'t stat() smbfs file system /Volumes/share" >&2
grep -Fxq -- "$p" "$CASE_OUT/lsof.open" 2>/dev/null && { echo 4242; exit 0; }
exit 1'
# hdiutil info: the images listed in hdiutil.att; fails when hdiutil.fail exists
fake hdiutil '
[[ -f "$CASE_OUT/hdiutil.fail" ]] && exit 1
[[ "${1:-}" == info ]] || exit 1
echo "framework       : 671"
while IFS= read -r p; do printf "image-path      : %s\n" "$p"; done < "$CASE_OUT/hdiutil.att" 2>/dev/null
exit 0'
# stat: a file only in iCloud (SF_DATALESS), one stat cannot read, and an app that came here in 2020; the rest real
fake stat '
p="${*: -1}"
case "$p" in
    *cloudonly*) case "$2" in "%z %m") echo "900000000 1600000000" ;; *) echo "900000000 0 1600000000 1600000000 40000000 1" ;; esac ;;
    *unreadable*) echo "stat: ${p}: Permission denied" >&2; exit 1 ;;
    *"macOS Example.app") if [[ "$*" == "-f %c "* ]]; then echo 1600000000; else exec /usr/bin/stat "$@"; fi ;;
    *) exec /usr/bin/stat "$@" ;;
esac'
: > "$CASE_OUT/hdiutil.att"

# The home folder. Listed at 1 MB, biggest first: A B K D2 F D3 L I Q. Never: Library,
# hidden folders and files, node_modules, app bundles, Photos libraries,
# virtual machines, documents saved as packages, small files.
A="$HOME/Movies/clip one.mov"
B="$HOME/Documents/Tài liệu 文件/it's big.bin"
I="$HOME/vm/disk image.img"
K="$HOME/Downloads/old report.pdf"
L="$HOME/Downloads/new.zip"
Q="$HOME/Documents/cloudonly.mov"
blob "$A" 6
blob "$B" 5
mkdir -p "${I%/*}" && dd if=/dev/zero of="$I" bs=1 count=1 seek=209715199 2>/dev/null   # 200 MiB long, a few KB on disk
blob "$K" 4; oldbirth "$K"
blob "$L" 1
blob "$Q" 2
blob "$HOME/Library/huge.bin" 5
blob "$HOME/.ollama/models/blob" 5
blob "$HOME/.hidden.bin" 5
blob "$HOME/proj/node_modules/x.bin" 5
blob "$HOME/Apps/Some.app/Contents/big.bin" 5
blob "$HOME/Pictures/Photos Library.photoslibrary/originals/x.heic" 5
blob "$HOME/VMs/Win.utm/Data/disk.qcow2" 5
for s in photolibrary musiclibrary tvlibrary imovielibrary FCPBundle logicx band sparsebundle vmwarevm pvm pkg mpkg \
    key Pages numbers rtfd lrlibrary cocatalog aplibrary dtBase2 xcarchive bundle framework plugin kext; do
    blob "$HOME/Bundles/One item.$s/Contents/data.bin" 2
done
# Documents saved as a folder (package): never entered. The same kinds saved
# as one plain file are ordinary files: listed (F, 2.5 MiB).
blob "$HOME/Documents/Deck.key/Data/movie.mov" 2
blob "$HOME/Documents/Photos CC.lrlibrary/originals/a.dng" 2
F="$HOME/Documents/Flat.key"
dd if=/dev/urandom of="$F" bs=1024 count=2560 2>/dev/null
dd if=/dev/urandom of="$HOME/small.bin" bs=1000 count=900 2>/dev/null
# Downloads: K (old) and O (old, two deep) are old downloads; L is new; the
# installer, the file three deep and .DS_Store are not.
O="$HOME/Downloads/sub/older notes.txt"
mkdir -p "${O%/*}" && printf 'x\n' > "$O" && oldbirth "$O"
D2="$HOME/Downloads/old.dmg"; blob "$D2" 3; old "$D2"
D3="$HOME/Downloads/a/b/deep.bin"; blob "$D3" 2; old "$D3"
: > "$HOME/Downloads/.DS_Store"; old "$HOME/Downloads/.DS_Store"

# 1. What the large-file search lists, in which order, with which sizes.
list=$(app 'jk_lg_scan 1; for i in "${!CF_P[@]}"; do printf "%s\t%s\t%s\t%s\n" "${CF_P[i]}" "${CF_KB[i]}" "${CF_D[i]}" "${CF_M[i]}"; done' < /dev/null)
check "large: exactly these files, biggest on disk first, sparse and iCloud last" \
    eq "$(cut -f1 <<< "$list")" "$(printf '%s\n' "$A" "$B" "$K" "$D2" "$F" "$D3" "$L" "$I" "$Q")"
check "large: the size is the space on disk (sparse file: under 1 MB)" \
    eval '(( $(awk -F "\t" -v p="$I" "\$1 == p { print \$2 }" <<< "$list") < 1024 ))'
check "large: a 6 MiB file shows 6.3 MB (Finder units)" eval 'awk -F "\t" -v p="$A" "\$1 == p" <<< "$list" | grep -qF "6.3 MB"'
check "large: the sparse file is marked with its length" \
    eq "$(awk -F '\t' -v p="$I" '$1 == p { print $4 }' <<< "$list")" "full size 209.7 MB"
check "large: the iCloud-only file is marked, 0 B on disk" \
    eq "$(awk -F '\t' -v p="$Q" '$1 == p { print $2 "|" $4 }' <<< "$list")" "0|iCloud only"
check "large: age from the creation date (old report, modified today: over 600 days)" \
    eval 'awk -F "\t" -v p="$K" "\$1 == p { print \$3 }" <<< "$list" | grep -Eq "[0-9]{3,} days old"'
out=$(app 'JK_MAX=2; jk_lg_scan 1; echo "rows ${#CF_P[@]} more $JK_MORE"; jk_f_tail' < /dev/null)
check "large: at most JK_MAX rows, the rest counted and said" eval 'has "$out" "rows 2 more 7" && has "$out" "7 more not listed"'
touch "$HOME/Movies/unreadable.mov" && blob "$HOME/Movies/unreadable.mov" 2
out=$(app 'jk_lg_scan 1; echo "rows ${#CF_P[@]} skip $JK_SKIP"; jk_f_tail' < /dev/null)
check "large: a file stat cannot read is left out and counted" eval 'has "$out" "rows 9 skip 1" && has "$out" "Not listed, could not be read: 1"'
rm -f "${CASE_OUT:?}/home/Movies/unreadable.mov"
# A second name for L's data (hard link): both rows marked, moving one frees nothing.
ln "$L" "$HOME/Movies/same data.zip"
out=$(app 'jk_lg_scan 1; for i in "${!CF_P[@]}"; do [[ "${CF_P[i]}" == *.zip ]] && echo "${CF_M[i]}"; done' < /dev/null)
check "large: a hard link is marked on both names" eq "$out" "$(printf 'hard link\nhard link')"
rm -f "${CASE_OUT:?}/home/Movies/same data.zip"
# Glob characters in the home path: ~/Library is still not entered.
GH="$CASE_OUT/ho[m]e*"
blob "$GH/Library/lib.bin" 2; blob "$GH/Movies/mov.bin" 2
check "large: home path with glob characters, ~/Library still skipped" \
    eq "$(app 'HOME="$CASE_OUT/ho[m]e*"; jk_lg_scan 1; printf "%s\n" "${CF_P[@]}"' < /dev/null)" "$GH/Movies/mov.bin"
# Documents unreadable: named over a list, and an empty list is not "none".
chmod 000 "$HOME/Documents"
out=$(junk screen_junk <<< $'4\n2\n100\n0\n0\n0\n')
out2=$(junk screen_junk <<< $'4\n2\n10000\n\n0\n0\n')
chmod 755 "$HOME/Documents"
check "large, Documents unreadable: named above the list" \
    eval 'has "$out" "Could not read ~/Documents" && has "$out" "${I##*/}" && ! has "$out" "folder(s)"'
check "large, Documents unreadable, nothing found: not called none" \
    eval 'has "$out2" "Could not read ~/Documents" && has "$out2" "$(txt K_jk_f_none_part)" && ! has "$out2" "No files over 10000 MB"'

# 2. Old downloads: created over 90 days ago, two deep, no installers.
#    A file unpacked or copied here keeps an old creation date, and only its
#    status change says it came today: left out. These files are such ones,
#    and no tool sets that date back, so from here on find does as a week
#    later: it runs without the test for it. It also meets a file deleted
#    while it searches, which is not a folder it could not read.
check "old downloads: files that came here today are left out, however old" \
    eq "$(app 'jk_od_scan; echo "rows ${#CF_P[@]}"' < /dev/null)" "rows 0"
fake find '
a=()
while (( $# > 0 )); do
    if [[ "$1 ${2:-}" == "-ctime +7d" ]]; then shift 2; else a[${#a[@]}]="$1"; shift; fi
done
echo "find: $HOME/gone.txt: No such file or directory" >&2
exec /usr/bin/find "${a[@]}"'
#    Born 100 days ago: listed; born 80 days ago: not (both modified now).
born() { touch -t "$(date -v-"$1"d +%Y%m%d%H%M)" "$2" && touch -m "$2"; }
D100="$HOME/Downloads/born 100.txt"; dd if=/dev/urandom of="$D100" bs=1024 count=100 2>/dev/null; born 100 "$D100"
D80="$HOME/Downloads/born 80.txt"; dd if=/dev/urandom of="$D80" bs=1024 count=100 2>/dev/null; born 80 "$D80"
check "old downloads: the old report, the one born 100 days ago and the old note (by creation date)" \
    eq "$(app 'jk_od_scan; printf "%s\n" "${CF_P[@]}"' < /dev/null)" "$(printf '%s\n' "$K" "$D100" "$O")"
rm -f "${CASE_OUT:?}/home/Downloads/born "{100,80}.txt

# 3. Through the screen: size 50 refused, 100 finds the sparse file only;
#    the warnings come before y; only it moves; History rc 0.
: > "$CALLS"
out=$(junk screen_junk <<< $'4\n2\n50\n100\n1\ny\n\n0\n0\n')
check "screen: 50 MB is not a valid size" eval 'has "$out" "$(txt K_jk_bad)"'
check "screen: the list asks for numbers, nothing picked by default" eval 'has "$out" "$(txt K_jk_pick | cut -c1-30)"'
check "screen: sync warning shown before the question" \
    eval 'w=$(txt K_jk_f_sync); a=${out%%"${w:0:40}"*}; b=${out%%"$(txt K_confirm)"*}; (( ${#a} < ${#b} ))'
check "screen: the marked pick is warned about" eval 'has "$out" "$(txt K_jk_f_marked | cut -c1-40)"'
check "screen: the space comes back only when the Trash is emptied, said before the question" \
    eval 'o=$(tr "\n" " " <<< "$out" | tr -s " "); a=${o%%"emptied, and emptying it cannot be undone"*}; b=${o%%"$(txt K_confirm)"*}; (( ${#a} < ${#b} ))'
check "screen: the sparse file is in the Trash" eval '[[ -e "$TR/${I##*/}" && ! -e "$I" ]]'
check "screen: everything else stays" eval '[[ -e "$A" && -e "$B" && -e "$K" && -e "$L" ]]'
check "screen: Finder asked once" eq "$(grep -c '^osascript' "$CALLS")" 1
check "screen: History has the run, rc 0" eq "$(last_rc K_it_junk)" 0
check "screen: nothing saved (Put Back is the undo)" eval '[[ ! -s "$MACOPT_STATE_DIR/saved.tsv" ]]'

# 4. Old downloads through the screen: "n" moves nothing; then pick 1.
: > "$CALLS"
out=$(junk screen_junk <<< $'5\n1\nn\n\n0\n')
check "no: nothing moved, Finder not asked" eval '[[ -e "$K" ]] && ! called "^osascript"'
out=$(junk screen_junk <<< $'5\n1\ny\n\n0\n')
check "old downloads: the picked one is in the Trash, the other stays" eval '[[ -e "$TR/${K##*/}" && ! -e "$K" && -e "$O" ]]'
check "old downloads: History rc 0" eq "$(last_rc K_it_junk)" 0

# 5. Refusals right before the Trash: nothing moves and Finder is not asked.
refused() { # refused <what> <answers> — O must stay, Finder not asked
    : > "$CALLS"
    out=$(junk screen_junk <<< "$2")
    check "$1: nothing moved, Finder not asked" eval '[[ -e "$O" ]] && ! called "^osascript"'
}
printf '%s\n' "$O" > "$CASE_OUT/lsof.open"
refused "open in an app" $'5\n1\ny\n\n0\n'
check "open in an app: said so" eval 'has "$out" "is open in an app"'
rm -f "${CASE_OUT:?}/lsof.open"; : > "$CASE_OUT/lsof.err"
refused "lsof fails" $'5\n1\ny\n\n0\n'
rm -f "${CASE_OUT:?}/lsof.err"
# A warning about another file system (a stale network mount) is not "open".
: > "$CASE_OUT/lsof.warn"; : > "$CALLS"
out=$(app 'jk_f_closed "'"$O"'"; echo "rc=$?"' < /dev/null)
rm -f "${CASE_OUT:?}/lsof.warn"
check "lsof warning about another disk: not counted as open (-w)" eval 'has "$out" "rc=0" && called "^lsof -w -t -- "'
: > "$CALLS"
mv "$FAKE/lsof" "$CASE_OUT/lsof.fake"
out=$(junk 'PATH="$FAKE:/usr/bin:/bin"; screen_junk' <<< $'5\n1\ny\n\n0\n')
mv "$CASE_OUT/lsof.fake" "$FAKE/lsof"
check "lsof missing: nothing moved, Finder not asked" eval '[[ -e "$O" ]] && ! called "^osascript"'
# Changed between the scan and the Trash (same name, new content).
out=$(app 'jk_od_scan; CL_PICK=(0); printf "y\n" >> "'"$O"'"; jk_f_recheck; echo "rc=$?"' <<< $'\n')
check "changed since the scan: refused" eval 'has "$out" "rc=1" && has "$out" "changed since the scan"'
# An attached disk image (large list at 1 MB), and an image when hdiutil fails.
G="$HOME/Movies/backup.dmg"; blob "$G" 3
printf '%s\n' "$G" > "$CASE_OUT/hdiutil.att"
out=$(app 'jk_lg_scan 1; for i in "${!CF_P[@]}"; do [[ "${CF_P[i]}" == *backup.dmg ]] && CL_PICK=($i); done; jk_f_recheck; echo "rc=$?"' <<< $'\n')
check "attached image: refused" eval 'has "$out" "rc=1" && has "$out" "attached as a disk image"'
: > "$CASE_OUT/hdiutil.att"; : > "$CASE_OUT/hdiutil.fail"
out=$(app 'jk_lg_scan 1; for i in "${!CF_P[@]}"; do [[ "${CF_P[i]}" == *backup.dmg ]] && CL_PICK=($i); done; jk_f_recheck; echo "rc=$?"' <<< $'\n')
check "image, hdiutil unreadable: refused" eval 'has "$out" "rc=1"'
rm -f "${CASE_OUT:?}/hdiutil.fail"
out=$(app 'jk_lg_scan 1; for i in "${!CF_P[@]}"; do [[ "${CF_P[i]}" == *backup.dmg ]] && CL_PICK=($i); done; jk_f_recheck; echo "rc=$?"' <<< $'\n')
check "image not attached, closed, unchanged: allowed" eval 'has "$out" "rc=0"'

# 6. Finder refused (Automation): the card fails, the file stays, History rc 1.
: > "$CASE_OUT/finder.rc"
out=$(junk screen_junk <<< $'5\n1\ny\n\n0\n')
check "Finder refused: file stays, rc 1, the reason shown" \
    eval '[[ -e "$O" ]] && [[ "$(last_rc K_it_junk)" == 1 ]] && has "$out" "Automation"'
rm -f "${CASE_OUT:?}/finder.rc"

# 7. Downloads unreadable: named, and never "no old downloads".
chmod 000 "$HOME/Downloads"
out=$(junk screen_junk <<< $'5\n\n0\n')
chmod 755 "$HOME/Downloads"
check "Downloads unreadable: named, not called empty" \
    eval 'has "$out" "Could not read ~/Downloads" && has "$out" "$(txt K_jk_f_none_part)" && ! has "$out" "$(txt K_jk_od_none)"'
# 7b. A folder inside that cannot be read, with the only match in it: named
#     instead of "none", on every list here, and above a list that has rows.
mkdir -p "$HOME/dev/locked/app/node_modules" "$HOME/Movies/locked" && touch "$HOME/dev/locked/app/package.json"
LK=("$HOME/Downloads/sub" "$HOME/Movies/locked" "$HOME/dev/locked")
: > "$HOME/Downloads/sub/tool.dmg"
unread() { # unread <code> — its screens with the three folders locked, Enter for each
    chmod 000 "${LK[@]}"
    junk "$1" <<< $'\n\n'
    chmod 755 "${LK[@]}"
}
NP=$(txt K_jk_f_none_part)
named() { # named <screen> <folder>... — just these, and "none" only for the folders searched
    local o="$1" f
    shift
    has "$o" "$NP" && has "$o" "Could not read $# folder(s)" || return 1
    for f in "$@"; do has "$o" "$f" || return 1; done
}
out=$(unread jk_old)
check "old downloads, a subfolder unreadable: named, not called none" \
    eval 'named "$out" "~/Downloads/sub" && ! has "$out" "$(txt K_jk_od_none)"'
out=$(unread 'jk_lg_run 10000')
check "large files, folders unreadable: named, not called none" \
    eval 'named "$out" "~/Movies/locked" "~/Downloads/sub" "~/dev/locked" && ! has "$out" "No files over 10000 MB"'
out=$(unread jk_inst)
check "old installers, a subfolder unreadable: named above the list" eval \
    'a=${out%%"Could not read 1 folder(s)"*}; b=${out%%"Installers: 1 "*}; has "$out" "not listed: ~/Downloads/sub " && (( ${#a} < ${#b} && ${#b} < ${#out} ))'
out=$(unread 'jk_bd_run "$HOME/dev"; jk_tx_run "$HOME/dev"')
check "build folders, a project unreadable: named, not called none, also for Time Machine" \
    eval 'named "$out" "~/dev/locked" && ! has "$out" "$(txt K_jk_bd_none)" && [[ "$(grep -c "Could not read 1 folder(s)" <<< "$out")" == 2 ]]'
#     The same with a project that can be read, before and after it is out of
#     Time Machine.
mkdir -p "$HOME/dev/open/node_modules" && touch "$HOME/dev/open/package.json"
out=$(unread 'jk_bd_run "$HOME/dev"; jk_tx_run "$HOME/dev"; touch "$HOME/dev/open/node_modules/.fake-tm-excluded"; jk_tx_run "$HOME/dev"')
check "build folders, one listed and a project unreadable: named above each list" eq \
    "$(grep -oE "Could not read 1 folder\(s\)|[1-]  ~/dev/open$" <<< "$out" | tr '\n' '|')" \
    "Could not read 1 folder(s)|1  ~/dev/open|Could not read 1 folder(s)|1  ~/dev/open|Could not read 1 folder(s)|-  ~/dev/open|"
rm -rf "${CASE_OUT:?}/home/"{dev,Movies/locked,Downloads/sub/tool.dmg}
# 8. Nothing old: said so.
rm -f "${CASE_OUT:?}/home/Downloads/sub/older notes.txt"
out=$(junk screen_junk <<< $'5\n\n0\n')
check "no old downloads: said so" eval 'has "$out" "$(txt K_jk_od_none)"'
# 9. Downloads is a link to another folder that holds an old file: named, not "none".
mv "$HOME/Downloads" "$HOME/dl-real" && ln -s "$HOME/dl-real" "$HOME/Downloads"
blob "$HOME/dl-real/old link.bin" 1; old "$HOME/dl-real/old link.bin"
out=$(junk screen_junk <<< $'5\n\n0\n')
out2=$(junk jk_inst <<< $'\n')
rm -f "${CASE_OUT:?}/home/Downloads"; mv "$HOME/dl-real" "$HOME/Downloads"
check "Downloads a link: named, not called empty" \
    eval 'has "$out" "~/Downloads is a link" && has "$out" "$(txt K_jk_f_none_part)" && ! has "$out" "$(txt K_jk_od_none)"'
check "Downloads a link, old installers: named, not called empty" \
    eval 'has "$out2" "~/Downloads is a link" && has "$out2" "$NP" && ! has "$out2" "$(txt K_jk_in_none)"'
# 10. The default size, 500 MB (row 1): a file of 500000001 bytes is listed,
#     one of exactly 500000000 is not (both sparse: nothing on disk).
S1="$HOME/Movies/over 500.img"; dd if=/dev/zero of="$S1" bs=1 count=1 seek=500000000 2>/dev/null
S2="$HOME/Movies/just 500.img"; dd if=/dev/zero of="$S2" bs=1 count=1 seek=499999999 2>/dev/null
out=$(junk screen_junk <<< $'4\n1\n\n0\n0\n')
rm -f "${CASE_OUT:?}/home/Movies/"{over,just}" 500.img"
check "default 500 MB: over it listed, exactly it not" \
    eval 'has "$out" "Files over 500 MB: 1 " && has "$out" "over 500.img" && ! has "$out" "just 500.img"'

# 11. Quick optimize picks installers over 30 days old by itself, so only
#     what was downloaded (the real com.apple.quarantine mark) and macOS
#     installer apps, each one named. An image made on this Mac (old.dmg, and
#     own 82 and 86.dmg: macOS marks what a sandboxed app makes too) and one
#     whose marks cannot be read are only on Old installers. So is what came
#     lately with an old date: a download by its mark, an installer app by the
#     day its folder last changed here.
fake lsappinfo 'echo "    bundleID=\"com.apple.finder\""'
fake xattr '
[[ "${*: -1}" == *locked.iso ]] && { echo "xattr: [Errno 13] Permission denied: ${*: -1}" >&2; exit 1; }
exec /usr/bin/xattr "$@"'
for a in Example New; do
    mkdir -p "$CASE_OUT/Apps/Install macOS $a.app/Contents"
    printf '%s\n' '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.installer</string></dict></plist>' \
        > "$CASE_OUT/Apps/Install macOS $a.app/Contents/Info.plist"
    old "$CASE_OUT/Apps/Install macOS $a.app"
done
IN=("$HOME/Downloads/app "{1..5}.dmg "$HOME/Downloads/locked.iso")
printf 'x\n' | tee "${IN[@]}" > /dev/null
/usr/bin/xattr -w com.apple.quarantine '0081;00000000;Browser;' "${IN[@]}"
check "the mark of a download reads back as it was written" \
    eq "$(/usr/bin/xattr -p com.apple.quarantine "${IN[0]}")" '0081;00000000;Browser;'
echo x > "$HOME/Downloads/app new.dmg"; IN[${#IN[@]}]="$HOME/Downloads/app new.dmg"
/usr/bin/xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Browser;" "$HOME/Downloads/app new.dmg"
for a in 82 86; do
    echo x > "$HOME/Downloads/own $a.dmg"; IN[${#IN[@]}]="$HOME/Downloads/own $a.dmg"
    /usr/bin/xattr -w com.apple.quarantine "00$a;00000000;Archiver;" "$HOME/Downloads/own $a.dmg"
done
old "${IN[@]}"
out=$(app 'CF_APPS_DIR="$CASE_OUT/Apps"; QO_ID=(); qo_scan_inst
    echo "screen ${#CF_P[@]}"; for k in "${QO_IN[@]}"; do echo "plan ${CF_P[k]##*/}"; done; echo "${QO_SUB[0]}"
    CL_PICK=("${QO_IN[@]}"); /usr/bin/xattr -d com.apple.quarantine "$HOME/Downloads/app 3.dmg"
    qo_inst_recheck; echo "rc=$?"' <<< $'\n')
check "quick optimize: only what was downloaded, or a macOS installer, more than 30 days ago" \
    eq "$(grep '^plan ' <<< "$out" | LC_ALL=C sort)" "$(printf 'plan %s\n' "Install macOS Example.app" "app "{1..5}.dmg)"
check "quick optimize: each of them is named" \
    eq "$(grep -c -e '~/Downloads/app [1-5]\.dmg · ' -e 'Install macOS Example\.app · ' <<< "$out")" 6
check "old installers: still lists all of them" has "$out" "screen 12"
check "quick optimize: not marked as downloaded any more, refused" eval 'has "$out" "rc=1" && has "$out" "app 3.dmg is no longer"'

# 12. The Trash: Finder shows iCloud Drive's own Trash as part of it, so what
#     is there counts, also when ~/.Trash is not there yet. A file only in
#     iCloud takes no space here (an empty file stands for it).
IC="$HOME/Library/Mobile Documents"
rm -rf "${CASE_OUT:?}/home/.Trash"
blob "$IC/.Trash/film.mov" 2; blob "$IC/com~apple~CloudDocs/.Trash/notes.key" 1
out=$(junk '
    IC="$HOME/Library/Mobile Documents"
    row() { echo "$1: $(jk_trash_row | sed -n "s/^ *In the Trash *//p")"; }
    row icloud
    chmod 000 "$IC/.Trash"; row unreadable; chmod 755 "$IC/.Trash"
    mv "$IC/.Trash/film.mov" "$IC/com~apple~CloudDocs/.Trash/notes.key" "$HOME/"
    : > "$IC/.Trash/.DS_Store"; row none
    : > "$IC/.Trash/cloud only.mov"; row "no space"
    mv "$HOME/film.mov" "$HOME/notes.key" "$IC/.Trash/"
    jk_trash_empty' <<< $'y\n\n')
check "the Trash: files trashed from iCloud Drive count" has "$out" "icloud: 3.1 MB"
check "the Trash: iCloud Drive's cannot be read, so unknown" grep -q 'unreadable: .*unknown' <<< "$out"
check "the Trash: only a .DS_Store in them, empty" has "$out" "none: empty"
check "the Trash: a file that takes no space is not called empty" has "$out" "no space: 0 B"
check "the Trash: iCloud Drive's part counts as freed" has "$out" "About 3.1 MB freed"
