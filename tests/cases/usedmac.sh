# kind: read
# Overview › Used Mac check on fakes: every internal disk is asked for its
# SMART status (a Fusion Drive is an SSD and a hard disk, in either order).

. tests/fake.sh

has() { grep -qF -- "$2" <<< "$1"; }
# The start of each text looked for (a line wraps at 78 columns).
eval "$(app 'for k in K_adv_none K_um_f0 K_um_f7 K_um_f7_disk K_disk_ok K_disk_failing; do
    printf "%s=%q\n" "$k" "$(t "$k" | cut -c1-40)"; done' < /dev/null)"

# disk <set> <name> <model> <bytes> <SMART status> <solid state> [removable media]
# — what `diskutil info` prints for one disk of a set
disk() {
    mkdir -p "$CASE_OUT/$1" || exit 1
    printf '   %-26s %s\n' "Device / Media Name:" "$3" "SMART Status:" "$5" \
        "Disk Size:" "x ($4 Bytes) (exactly 1 512-Byte-Units)" \
        "Removable Media:" "${7:-Fixed}" "Solid State:" "$6" > "$CASE_OUT/$1/$2"
}
fake diskutil 'cd "$CASE_OUT/$SET" || exit 1
case "$*" in
    "list internal physical") [[ -e nolist ]] && exit 1
        for d in disk*; do printf "/dev/%s (internal, physical):\n   #:   TYPE NAME   SIZE   IDENTIFIER\n" "$d"; done ;;
    "info disk"*) [[ -s "$2" ]] || { echo "Could not find disk: $2"; exit 1; }; cat "$2" ;;
    *) exit 1 ;;
esac'
# The lifetime counters of a healthy SSD, for the disks a set has them for.
fake nvme '[[ -e "$CASE_OUT/$SET/nvme.$1" ]] || exit 4
printf "%s\n" critical_warning=0 spare=100 spare_threshold=99 percent_used=3 data_units_read=2000000 \
    data_units_written=1000000 power_cycles=900 power_on_hours=700 unsafe_shutdowns=9 media_errors=0'
fake ioreg ':'
printf 'iMac19,1\n' > "$CASE_OUT/hw.model"

# used <sets> [code] — the check, drawn for each set of disks
used() {
    app 'sec_read() { SEC_ALOCK=off; SEC_SIP=on; SEC_T2=0; }
        mdm_read() { MDM_ENROLLED=no; MDM_DEP=no; MDM_HOSTS=0; MDM_TRACE=(); }
        smart_helper() { SM_HELPER="$FAKE/nvme"; SM_VIA=built; }
        um_setup_date() { :; }
        PLAT_ARCH=intel; PLAT_BATT=0; '"${2:-}"'
        for SET in '"$1"'; do export SET; echo "== $SET"; um_collect; um_draw; done' < /dev/null
}
of() { awk -v s="== $1" '/^== / { on = ($0 == s); next } on' <<< "$out"; }   # of <set>

ssd=28000000000; hdd=1000204886016
disk one disk0 "APPLE SSD SM0032L" $ssd Verified Yes; : > "$CASE_OUT/one/nvme.disk0"
disk fusion disk0 "APPLE SSD SM0032L" $ssd Verified Yes; : > "$CASE_OUT/fusion/nvme.disk0"
disk fusion disk1 "APPLE HDD ST1000DM003" $hdd Failing No
disk fusion2 disk0 "APPLE HDD ST2000DM001" $hdd Verified No
disk fusion2 disk1 "APPLE SSD SM0128G" $ssd Failing Yes; : > "$CASE_OUT/fusion2/nvme.disk1"
disk hdd disk0 "APPLE HDD ST1000LM024" $hdd Failing No
disk card disk0 "APPLE SSD SM0032L" $ssd Verified Yes; : > "$CASE_OUT/card/nvme.disk0"
disk card disk4 "SD Card Reader" $ssd "Not Supported" Yes Removable
disk unread disk0 "APPLE SSD SM0032L" $ssd Verified Yes; : > "$CASE_OUT/unread/nvme.disk0"
: > "$CASE_OUT/unread/disk1"
disk nolist disk0 "APPLE SSD SM0032L" $ssd Verified Yes; : > "$CASE_OUT/nolist/nvme.disk0" > "$CASE_OUT/nolist/nolist"
out=$(used "one fusion fusion2 hdd card unread nolist" | tee "$CASE_OUT/disks.txt")

one=$(of one)
check "one healthy SSD: its counters, no other disk, all-clear" \
    eval 'has "$one" "SSD · APPLE SSD SM0032L · 28.0 GB" && has "$one" "3% worn" && ! has "$one" SMART \
        && ! has "$one" "Disk ·" && has "$one" "$K_adv_none"'
s=$(of fusion)
check "Fusion, the hard disk failing: named as a disk, said, no all-clear" \
    eval 'has "$s" "3% worn" && has "$s" "Disk · APPLE HDD ST1000DM003 · 1.0 TB" && has "$s" "$K_disk_failing" \
        && has "$s" "$K_um_f7_disk" && ! has "$s" "$K_um_f7" && ! has "$s" "$K_adv_none"'
s=$(of fusion2)
check "Fusion, the hard disk first, the SSD failing though its counters look fine: each under its name" \
    eval '[[ "$(grep -A3 -F "SSD · APPLE SSD SM0128G" <<< "$s")" == *"$K_disk_failing"*"3% worn"* ]] \
        && [[ "$(grep -A2 -F "Disk · APPLE HDD ST2000DM001" <<< "$s")" == *"$K_disk_ok"* ]] && has "$s" "$K_um_f7"'
s=$(of hdd)
check "only a hard disk: called a disk, not an SSD that is soldered" \
    eval 'has "$s" "Disk · APPLE HDD ST1000LM024" && ! has "$s" "SSD ·" && has "$s" "$K_um_f7_disk" && ! has "$s" soldered'
check "a card in the reader changes nothing" eq "$(of card)" "$one"
for s in unread nolist; do
    check "$s: an internal disk that could not be asked is no all-clear" \
        eval 'has "$(of $s)" "$K_um_f0" && ! has "$(of $s)" "$K_adv_none"'
done
