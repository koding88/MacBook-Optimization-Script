# kind: read
# alone: once, beside other cases, a 4.2 MB folder measured 4.5 MB (not explained)
# Cleanup › Disk usage › Outside your folders, on a fake diskutil and a
# made-up system tree under CASE_OUT (SD_ROOT): the volumes of the container
# that holds / (Data only as context, no total), each folder measured as
# the user ("≥" when part is unreadable, "?" when none is, never 0), the
# rows that exist only when their folder does, the macOS 27 sentence, a
# diskutil that is missing or prints nonsense, and the rows at 50 and 78
# columns in three languages. Nothing asks for sudo or writes anything.

. tests/fake.sh
(( EUID != 0 )) || skip "as root every folder reads: the unreadable ones cannot be made"
R="$CASE_OUT/root"
H="$HOME"
sd() { app "CUR_G=4; CUR_ITEM=K_it_space; SD_ROOT='$R'; $1"; }
txt() { app "t $1" < /dev/null; }
# row <label> <output> — the line of that row, spaces squeezed
row() { grep -F "$1" <<< "$2" | head -1 | tr -s ' '; }
# flat <output> — one line, spaces squeezed, to find wrapped sentences
flat() { tr '\n' ' ' <<< "$1" | tr -s ' '; }

plist() { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n%s\n</plist>\n' "$1"; }
vol() { # vol <role or ""> <bytes>
    local r=""
    [[ -n "$1" ]] && r="<string>$1</string>"
    printf '<dict><key>CapacityInUse</key><integer>%s</integer><key>Roles</key><array>%s</array></dict>' "$2" "$r"
}
dvol() { vol "$1" "$2" | sed "s|<key>Roles</key>|<key>DeviceIdentifier</key><string>$3</string>&|"; } # dvol <role> <bytes> <device>
DU="$CASE_OUT/diskutil"; mkdir -p "$DU/ok"
# Every volume and / have a device, as on a real Mac (/ is a snapshot of
# the System volume from macOS 11). The container of / lists the Data volume
# first and holds a volume with no role and one with a role macopt does not
# count.
plist '<dict><key>APFSContainerReference</key><string>disk7</string><key>DeviceIdentifier</key><string>disk7s1s1</string></dict>' > "$DU/info"
plist "<dict><key>Containers</key><array><dict><key>ContainerReference</key><string>disk7</string><key>Volumes</key><array>
$(dvol Data 250000000000 disk7s5)$(dvol System 11000000000 disk7s1)$(dvol Preboot 6000000000 disk7s2)$(dvol Recovery 1100000000 disk7s3)$(dvol "" 77000000000 disk7s7)$(dvol Backup 66000000000 disk7s8)$(dvol VM 3300000000 disk7s6)$(dvol Update 2200000 disk7s4)
</array></dict></array></dict>" > "$DU/list"
cp "$DU/info" "$DU/list" "$DU/ok/"
disk_ok() { # the read forms macopt uses answer from the files above
    cp "$DU/ok/info" "$DU/ok/list" "$DU/"
    fake diskutil '
case "$*" in
    "info -plist /") cat "$CASE_OUT/diskutil/info" ;;
    "apfs list -plist disk7") cat "$CASE_OUT/diskutil/list" ;;
    *) exit 1 ;;
esac'
}
disk_ok
fake du 'exec /usr/bin/du "$@"'

# The tree: a sleep image, the unified log (uuidtext unreadable, as for a
# user who is not an admin), system downloads with an Apple Intelligence
# folder, temporary files with an unreadable part, a Spotlight index that
# cannot be read at all, and the user's device files in names with spaces,
# an apostrophe, Vietnamese and Chinese.
mkdir -p "$R/private/var/vm" "$R/private/var/db/diagnostics" "$R/private/var/db/uuidtext" \
    "$R/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_Font7" \
    "$R/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_GenerativeModels" \
    "$R/private/var/folders/ab/own" "$R/private/var/folders/cd" \
    "$R/System/Volumes/Data/.Spotlight-V100" \
    "$H/Library/iTunes/iPhone Software Updates" "$H/Library/Developer/Xcode/iOS DeviceSupport/Phở l'app 测试 (17.0)"
mk() { dd if=/dev/zero of="$1" bs=1024 count="$2" 2> /dev/null; }
mk "$R/private/var/vm/sleepimage" 2048
mk "$R/private/var/db/diagnostics/a.tracev3" 512
mk "$R/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_Font7/f" 300
mk "$R/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_GenerativeModels/m" 4096
mk "$R/private/var/folders/ab/own/t" 256
mk "$H/Library/iTunes/iPhone Software Updates/iPhone Phở l'app 测试.ipsw" 1024
mk "$H/Library/Developer/Xcode/iOS DeviceSupport/Phở l'app 测试 (17.0)/s" 700
# A linked DeviceSupport folder (1 MB elsewhere) is not followed.
mkdir -p "$CASE_OUT/elsewhere"
mk "$CASE_OUT/elsewhere/s" 1024
ln -s "$CASE_OUT/elsewhere" "$H/Library/Developer/Xcode/Linked DeviceSupport"
chmod 000 "$R/private/var/db/uuidtext" "$R/private/var/folders/cd" "$R/System/Volumes/Data/.Spotlight-V100"
trap 'chmod 755 "$R/private/var/db/uuidtext" "$R/private/var/folders/cd" "$R/System/Volumes/Data/.Spotlight-V100" "$CASE_OUT/zero/System/Volumes/Data/.Spotlight-V100/inner" 2> /dev/null' EXIT

out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
printf '%s\n' "$out" > "$CASE_OUT/en78.txt"

# Volumes: macOS's own in a fixed order, Data last, nothing else, no total.
check "volumes: System, Preboot, Recovery, VM, Update, then Data" \
    eq "$(grep -oE '^  (System|Preboot|Recovery|VM|Update|Data|Backup)  ' <<< "$out" | tr -d ' ' | tr '\n' ' ')" \
    "System Preboot Recovery VM Update Data "
check "System 11.0 GB, macOS itself" eq "$(row '  System  ' "$out")" " System 11.0 GB · $(txt K_sd_v_sys)"
check "Update from the plist (the text form leaves it out)" eq "$(row '  Update  ' "$out")" " Update 2.2 MB · $(txt K_sd_v_upd)"
check "Data is context: your files too" eq "$(row '  Data  ' "$out")" " Data 250.0 GB · $(txt K_sd_v_data)"
check "a volume with no role or another role is not shown" eval '! grep -qE "77\.0 GB|66\.0 GB" <<< "$out"'
check "no total anywhere" eval '! grep -qF "$(txt K_spa_total)" <<< "$out"'

# Folders.
check "sleep image measured" eq "$(row "$(txt K_sd_f_sleep)" "$out")" " $(txt K_sd_f_sleep) 2.1 MB"
check "log: uuidtext unreadable, so at least" eq "$(row "$(txt K_sd_f_log)" "$out")" " $(txt K_sd_f_log) ≥ 524.3 KB"
check "system downloads, the models included" eq "$(row "$(txt K_sd_f_assets)" "$out")" " $(txt K_sd_f_assets) 4.5 MB"
check "Apple Intelligence row, measured on its own" eq "$(row "$(txt K_sd_f_ai)" "$out")" " $(txt K_sd_f_ai) 4.2 MB"
check "temporary files: part unreadable, at least" eq "$(row "$(txt K_sd_f_tmp)" "$out")" " $(txt K_sd_f_tmp) ≥ 262.1 KB"
check "Spotlight index unreadable: ?, never 0" eq "$(row "$(txt K_sd_f_spot)" "$out")" " $(txt K_sd_f_spot) ?"
check "iOS updates in a folder with spaces, apostrophe, Vietnamese, Chinese" \
    eq "$(row "$(txt K_sd_f_ipsw)" "$out")" " $(txt K_sd_f_ipsw) 1.0 MB"
check "device support, the linked folder not counted" eq "$(row "$(txt K_sd_f_dev)" "$out")" " $(txt K_sd_f_dev) 716.8 KB"
# du -P counts a link as 0 anyway: only the list itself shows it is skipped.
check "a linked folder is not among those measured" eq \
    "$(app "sd_dirs '$H/Library/Developer/Xcode/' ' DeviceSupport'; printf '%s|' \"\${SD_DIRS[@]##*/}\"" < /dev/null)" "iOS DeviceSupport|"
check "the ≥ and ? note" eval 'grep -qF "$(txt K_sd_part)" <<< "$(flat "$out")"'
check "VM explained, Spotlight and Snapshots named" eval 'grep -qF "VM: swap" <<< "$out" && grep -qF "$(txt K_it_spot) in this group" <<< "$(flat "$out")" && grep -qF "$(txt K_it_snap) in this group" <<< "$(flat "$out")"'
check "device support points to Developer caches › Xcode extras, which can trash it" \
    eval 'd=$(printf "$(txt K_sd_a_dev)" "$(txt K_it_devcache)" "$(txt K_dc_xe)"); grep -qF "$d" <<< "$(flat "$out")" && grep -qF "$(txt K_it_devcache) › $(txt K_dc_xe) in this group" <<< "$d" && ! grep -qiF "not delete" <<< "$d"'
check "Apple Intelligence: not named like Cleanup › AI models, which it says does not handle them" \
    eval '[[ "$(txt K_sd_f_ai)" != "$(txt K_it_ai)" ]] && grep -qF "$(printf "$(txt K_sd_a_ai)" "$(txt K_it_ai)")" <<< "$(flat "$out")" && grep -qF "The $(txt K_it_ai) item in this group does not handle them" <<< "$(flat "$out")"'
check "sleep image points to Power › Sleep mode" eval 'grep -qF "$(txt K_g_power) › $(txt K_it_sleep)" <<< "$(flat "$out")"'
check "macOS 26: no sentence about 27" eval '! grep -qF "$(txt K_sd_a_ai27)" <<< "$(flat "$out")"'
check "du stays on each volume (-x)" called '^du -skPx -- '
check "only read forms of diskutil" eq "$(grep '^diskutil' "$CALLS" | sort -u | tr '\n' '|')" "diskutil apfs list -plist disk7|diskutil info -plist /|"
check "no sudo" eval '! called "^sudo"'

out=$(sd 'PLAT_OS=2700; view_static sd_collect sd_draw' <<< $'\n')
check "macOS 27: says no switch removes the models" eval 'grep -qF "$(txt K_sd_a_ai27)" <<< "$(flat "$out")"'

# Opening Disk usage and going back measures nothing.
: > "$CALLS"
sd 'screen_space' <<< $'0\n' > /dev/null
check "Disk usage alone: no diskutil apfs, no du" eval '! called "^(diskutil apfs|du )"'
out=$(sd 'screen_space' <<< $'4\n\n0\n')
check "Disk usage, option 4 opens this screen" eval 'grep -qF "$(txt K_sd_vols)" <<< "$out"'

# Without the model folders: no row, no text about them.
mv "$R/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_GenerativeModels" "$R/uaf"
out=$(sd 'PLAT_OS=2700; view_static sd_collect sd_draw' <<< $'\n')
check "no model folder: no AI row or text" eval '! grep -qF "$(txt K_sd_f_ai)" <<< "$out"'
mv "$R/uaf" "$R/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_GenerativeModels"

# A sleep image on the VM volume (a mount point) is counted there.
fake stat '
case "$*" in
    *"/private/var/vm/..") echo 1 ;;
    *"/private/var/vm") echo 2 ;;
    *) exec /usr/bin/stat "$@" ;;
esac'
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "sleep image on the VM volume: said so" eval 'grep -qF "$(txt K_sd_in_vm)" <<< "$(row "$(txt K_sd_f_sleep)" "$out")"'
rm -f "$FAKE/stat"

# A volume size that is not a number shows ?, never 0.
sed 's|<integer>11000000000</integer>|<string>lots</string>|' "$DU/list" > "$DU/list2" && mv "$DU/list2" "$DU/list"
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "System size not a number: ?" eq "$(row '  System  ' "$out")" " System ? · $(txt K_sd_v_sys)"

# diskutil names another container, prints nonsense, or is missing.
sed 's/disk7</disk9</' "$DU/list" > "$DU/list2" && mv "$DU/list2" "$DU/list"
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "another container: volumes unknown" eval 'grep -qF "$(txt K_st_unknown)" <<< "$out" && ! grep -q "^  System  " <<< "$out"'
printf 'not a plist\n' > "$DU/info"
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "nonsense: volumes unknown, folders still shown" \
    eval 'grep -qF "$(txt K_st_unknown)" <<< "$out" && grep -qF "$(txt K_sd_f_log)" <<< "$out"'
fake diskutil 'exit 127'
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "diskutil fails: volumes unknown" eval 'grep -qF "$(txt K_st_unknown)" <<< "$out"'

# A folder read whole and empty: no row.
mkdir -p "$CASE_OUT/empty/Library/Developer/Xcode/watchOS DeviceSupport"
out=$(app "HOME='$CASE_OUT/empty'; SD_ROOT='$CASE_OUT/none'; sd_collect; echo \${#SD_ROWS[@]}; du -skPx '$CASE_OUT/empty/Library/Developer/Xcode/watchOS DeviceSupport'" < /dev/null)
check "an empty folder: no row (du says 0)" eq "$(head -1 <<< "$out") $(tail -1 <<< "$out" | cut -f1)" "0 0"

# No such folders at all (another layout): no rows.
out=$(app "SD_ROOT='$CASE_OUT/none'; HOME='$CASE_OUT/none'; sd_collect; echo \${#SD_ROWS[@]}" < /dev/null)
check "no folder exists: no rows" eq "$out" 0

# No row, no explanation: only the snapshots pointer stays, with no folder
# at all and with only an empty one.
nopoint() { # nopoint <output> — 0 when no pointer of a missing row shows
    local k x f
    f=$(flat "$1")
    for k in K_sd_a_sleep K_sd_a_log K_sd_a_assets K_sd_a_ai K_sd_a_tmp K_sd_a_spot K_sd_a_ipsw K_sd_a_dev; do
        x=$(txt "$k")
        grep -qF "${x%%:*}:" <<< "$f" && return 1
    done
    grep -qF "$(printf "$(txt K_sd_a_snap)" "$(txt K_it_snap)" | cut -c1-30)" <<< "$f"
}
out=$(app "SD_ROOT='$CASE_OUT/none'; HOME='$CASE_OUT/none'; view_static sd_collect sd_draw" <<< $'\n')
check "no folder exists: no pointer but snapshots" nopoint "$out"
out=$(app "SD_ROOT='$CASE_OUT/none'; HOME='$CASE_OUT/empty'; view_static sd_collect sd_draw" <<< $'\n')
check "an empty folder: no pointer but snapshots" nopoint "$out"

# Only /System/Library/AssetsV2 (no Data firmlink path): still measured.
mkdir -p "$CASE_OUT/old/System/Library/AssetsV2/com_apple_MobileAsset_Font7"
mk "$CASE_OUT/old/System/Library/AssetsV2/com_apple_MobileAsset_Font7/f" 100
out=$(app "SD_ROOT='$CASE_OUT/old'; HOME='$CASE_OUT/none'; sd_collect; printf '%s\n' \"\${SD_ROWS[@]}\"" < /dev/null)
check "only /System/Library/AssetsV2: system downloads measured" eval 'grep -qE "^K_sd_f_assets[|][0123456789]+[|]0$" <<< "$out"'

# A folder name with a newline in it: its second line is not a size.
mkdir -p "$CASE_OUT/nl/Library/Developer/Xcode/a"$'\n'"999999 DeviceSupport"
mk "$CASE_OUT/nl/Library/Developer/Xcode/a"$'\n'"999999 DeviceSupport/f" 8
out=$(app "SD_ROOT='$CASE_OUT/none'; HOME='$CASE_OUT/nl'; sd_collect; printf '%s\n' \"\${SD_ROWS[@]}\"" < /dev/null)
check "a newline in a folder name: measured as it is" eval '[[ "$out" =~ ^K_sd_f_dev[|]([0123456789]+)[|]0$ ]] && (( BASH_REMATCH[1] < 100 ))'

# A folder that can be listed but nothing in it read: "?", never "≥ 0 B".
mkdir -p "$CASE_OUT/zero/System/Volumes/Data/.Spotlight-V100/inner"
chmod 000 "$CASE_OUT/zero/System/Volumes/Data/.Spotlight-V100/inner"
out=$(app "SD_ROOT='$CASE_OUT/zero'; HOME='$CASE_OUT/none'; view_static sd_collect sd_draw" <<< $'\n')
check "partly read and 0: ?, never ≥ 0" eq "$(row "$(txt K_sd_f_spot)" "$out")" " $(txt K_sd_f_spot) ?"

# Every row whole in three languages at 50 and 78 columns, no raw key.
disk_ok
for c in 50 78; do
    for l in en vi zh; do
        f="$CASE_OUT/$l$c.log"
        sd "COLUMNS=$c; theme_init > /dev/null; i18n_load $l; PLAT_OS=2700; view_static sd_collect sd_draw; screen_space" <<< $'\n0\n' > "$f"
        check "$l at $c columns: every line fits" eval "python3 tools/width.py $c '$f' > /dev/null"
        check "$l at $c columns: no raw key" eval "! grep -qE 'K_[a-z]+_[A-Za-z0-9_]+' '$f'"
        check "$l at $c columns: no line starts with a closing mark" eval "! grep -qE '^ +[。，、：；）”]' '$f'"
    done
done

# An Intel Mac on macOS 10.15 (made-up layout: no Update volume): the rows
# that exist, in the same order.
plist "<dict><key>Containers</key><array><dict><key>ContainerReference</key><string>disk7</string><key>Volumes</key><array>
$(vol System 11000000000)$(vol Data 90000000000)$(vol Preboot 80000000)$(vol Recovery 520000000)$(vol VM 1100000000)
</array></dict></array></dict>" > "$DU/list"
out=$(sd 'PLAT_ARCH=intel; PLAT_OS=1015; view_static sd_collect sd_draw' <<< $'\n')
check "10.15 Intel: System, Preboot, Recovery, VM, Data" \
    eq "$(grep -oE '^  (System|Preboot|Recovery|VM|Update|Data)  ' <<< "$out" | tr -d ' ' | tr '\n' ' ')" \
    "System Preboot Recovery VM Data "

# Two macOS installs in one container (a beta beside it): the running one's
# System and Data only. / is a snapshot of disk7s3; Data is disk7s4.
plist "<dict><key>APFSContainerReference</key><string>disk7</string><key>DeviceIdentifier</key><string>disk7s3s1</string></dict>" > "$DU/info"
plist "<dict><key>DeviceIdentifier</key><string>disk7s4</string></dict>" > "$DU/data"
plist "<dict><key>Containers</key><array><dict><key>ContainerReference</key><string>disk7</string><key>Volumes</key><array>
$(dvol System 11000000000 disk7s1)$(dvol Data 250000000000 disk7s2)$(dvol System 12000000000 disk7s3)$(dvol Data 40000000000 disk7s4)$(dvol Preboot 6000000000 disk7s5)$(dvol Recovery 1100000000 disk7s6)$(dvol VM 3300000000 disk7s7)
</array></dict></array></dict>" > "$DU/list"
fake diskutil '
case "$*" in
    "info -plist /") cat "$CASE_OUT/diskutil/info" ;;
    "info -plist /System/Volumes/Data") cat "$CASE_OUT/diskutil/data" ;;
    "apfs list -plist disk7") cat "$CASE_OUT/diskutil/list" ;;
    *) exit 1 ;;
esac'
: > "$CALLS"
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "two installs: the running System and Data only" \
    eq "$(grep -oE '^  (System|Preboot|Recovery|VM|Update|Data) +[^ ]+ [A-Z]+' <<< "$out" | tr -s ' ' | tr '\n' '|')" \
    " System 12.0 GB| Preboot 6.0 GB| Recovery 1.1 GB| VM 3.3 GB| Data 40.0 GB|"
check "two installs: only read forms of diskutil" eq "$(grep '^diskutil' "$CALLS" | sort -u | tr '\n' '|')" \
    "diskutil apfs list -plist disk7|diskutil info -plist /|diskutil info -plist /System/Volumes/Data|"
# When / matches no System volume, nothing is guessed: both stay.
sed 's/disk7s3s1/disk7s9s1/' "$DU/info" > "$DU/info2" && mv "$DU/info2" "$DU/info"
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "two installs, / not found: both System volumes stay" eq "$(grep -cE '^  System  ' <<< "$out")" 2
# The same for Data: when its volume cannot be named, both stay.
sed 's/disk7s9s1/disk7s3s1/' "$DU/info" > "$DU/info2" && mv "$DU/info2" "$DU/info"
rm -f "$DU/data"
out=$(sd 'view_static sd_collect sd_draw' <<< $'\n')
check "two installs, Data not found: both Data volumes stay, one System" \
    eq "$(grep -cE '^  Data  ' <<< "$out") $(grep -cE '^  System  ' <<< "$out")" "2 1"
