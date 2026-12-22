# kind: read
# Overview › Used Mac check on fakes: every internal disk is asked for its
# SMART status (a Fusion Drive is an SSD and a hard disk, in either order), SIP
# that is partly off.

. tests/fake.sh

has() { grep -qF -- "$2" <<< "$1"; }
# The start of each text looked for (a line wraps at 78 columns).
eval "$(app 'for k in K_adv_none K_um_f0 K_um_f7 K_um_f7_disk K_um_f9_sip K_um_f9_sip_part \
    K_disk_ok K_disk_failing K_qc_batt K_sec_sip_custom; do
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
# The device tree's product name (Apple silicon only); no battery.
fake ioreg '[[ "$*" == *"-n product"* ]] && cat "$CASE_OUT/$SET/product" 2>/dev/null; exit 0'

# used <set...> — the check, drawn for each set: its disks, the identifier in
# "model" (kept until the next set that has one), and "env", values to put in
# place of what was read
used() {
    app 'sec_read() { SEC_ALOCK=off; SEC_SIP=on; SEC_T2=0; }
        mdm_read() { MDM_ENROLLED=no; MDM_DEP=no; MDM_HOSTS=0; MDM_TRACE=(); }
        smart_helper() { SM_HELPER="$FAKE/nvme"; SM_VIA=built; }
        um_setup_date() { :; }
        note() { :; }      # no check reads the notes, and wrapping them is slow
        for SET in '"$*"'; do
            export SET; PLAT_ARCH=intel; PLAT_BATT=0
            [[ -f "$CASE_OUT/$SET/model" ]] && cp "$CASE_OUT/$SET/model" "$CASE_OUT/hw.model"
            um_collect
            [[ -f "$CASE_OUT/$SET/env" ]] && . "$CASE_OUT/$SET/env"
            echo "== $SET"; um_draw
        done' < /dev/null
}
of() { awk -v s="== $1" '/^== / { on = ($0 == s); next } on' <<< "$out"; }   # of <set>

ssd=28000000000; hdd=1000204886016
healthy() { disk "$1" disk0 "APPLE SSD SM0032L" $ssd Verified Yes; : > "$CASE_OUT/$1/nvme.disk0"; }
healthy one; echo iMac19,1 > "$CASE_OUT/one/model"
disk one disk4 "SD Card Reader" $ssd "Not Supported" Yes Removable   # a card is no part of the Mac
healthy fusion
disk fusion disk1 "APPLE HDD ST1000DM003" $hdd Failing No
disk fusion2 disk0 "APPLE HDD ST2000DM001" $hdd Verified No
disk fusion2 disk1 "APPLE SSD SM0128G" $ssd Failing Yes; : > "$CASE_OUT/fusion2/nvme.disk1"
disk hdd disk0 "APPLE HDD ST1000LM024" $hdd Failing No
healthy unread; : > "$CASE_OUT/unread/disk1"
healthy nolist; : > "$CASE_OUT/nolist/nolist"; echo 'SEC_SIP=custom' > "$CASE_OUT/nolist/env"
out=$(used one fusion fusion2 hdd unread nolist | tee "$CASE_OUT/screens.txt")

s=$(of one)
check "iMac with one healthy SSD and a card: its counters, nothing else, all-clear" \
    eval 'has "$s" "SSD · APPLE SSD SM0032L · 28.0 GB" && has "$s" "3% worn" && ! has "$s" SMART && ! has "$s" "Disk ·" \
        && ! has "$s" "$K_qc_batt" && has "$s" "$K_adv_none"'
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
for s in unread nolist; do
    check "$s: an internal disk that could not be asked is no all-clear" \
        eval 'has "$(of $s)" "$K_um_f0" && ! has "$(of $s)" "$K_adv_none"'
done

# ---- System Integrity Protection partly off: called that, in words for a buyer
s=$(of nolist)
check "SIP partly off: not \"off\", ask the seller" \
    eval 'has "$s" "SIP               ● $K_sec_sip_custom" && has "$s" "$K_um_f9_sip_part" && ! has "$s" "$K_um_f9_sip"'
