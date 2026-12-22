# kind: read
# Monitoring, on fake commands: the name of each GPU. Apple silicon has it in
# the accelerator. On an Intel Mac it is that of the PCI device whose ID the
# driver lists, or else the maker of the driver; text cut from public ioreg
# dumps of Intel Macs.

. tests/fake.sh

has() { grep -qF -- "$2" <<< "$1"; }

# ---- GPU: accel.<Mac> and pci.<Mac>, as ioreg prints them
fake ioreg '
case "$*" in
    "-rc IOAccelerator -d1") cat "$CASE_OUT/accel.$MAC" ;;
    "-rc IOPCIDevice -d1") cat "$CASE_OUT/pci.$MAC" ;;
    *) exit 1 ;;
esac'
# accel <class> <busy %> [<key> <IDs the driver is for>] — one accelerator
accel() {
    printf '+-o %s  <class %s, id 0x100000611, registered, matched, active, busy 0 (25 ms), retain 88>\n    {\n' "$1" "$1"
    printf '      "IOClass" = "%s"\n' "$1"
    [[ -n "${3:-}" ]] && printf '      "%s" = "%s"\n' "$3" "$4"
    printf '      "PerformanceStatistics" = {"surfaceCount"=6,"Device Utilization %%"=%s,"textureCount"=5}\n    }\n\n' "$2"
}
# pci <name> <vendor ID> <device ID> [<model>] — one PCI device
pci() {
    printf '+-o %s  <class IOPCIDevice, id 0x100000281, registered, matched, active, busy 0 (0 ms), retain 8>\n    {\n' "$1"
    printf '      "device-id" = <%s>\n      "vendor-id" = <%s>\n' "$3" "$2"
    [[ -n "${4:-}" ]] && printf '      "model" = <"%s">\n' "$4"
    printf '    }\n\n'
}

{ accel AMDRadeonX4000_AMDBaffinGraphicsAccelerator 3 IOPCIMatch "0x67E01002 0x67EF1002 0x67FF1002"
  accel IntelAccelerator 12 IOPCIPrimaryMatch "0x59128086 0x3E9B8086 0x3EA58086"; } > "$CASE_OUT/accel.two"
{ pci MCHC@0 86800000 c43e0000
  pci IGPU@2 86800000 9b3e0000 "Intel UHD Graphics 630"
  pci GFX0@0 02100000 ef670000 "Radeon Pro 560X"
  pci HDAU@0,1 02100000 e0aa0000; } > "$CASE_OUT/pci.two"

{ accel AMDTahitiGraphicsAccelerator 0 IOPCIMatch "0x67901002 0x67981002"
  accel AMDTahitiGraphicsAccelerator 86 IOPCIMatch "0x67901002 0x67981002"; } > "$CASE_OUT/accel.twins"
{ pci GFX1@0 02100000 98670000 "Card One"; pci GFX2@0 02100000 98670000 "Card Two"; } > "$CASE_OUT/pci.twins"

{ accel nvAccelerator 1; accel IntelAccelerator 2 IOPCIPrimaryMatch "0x0d268086"
  accel AMDRadeonX6000_AMDNavi10GraphicsAccelerator 3 IOPCIMatch "0x00001002&0x0000ffff"
  accel com_example_driver_DisplayAccelerator 4; } > "$CASE_OUT/accel.unlisted"
pci GFX0@0 de100000 e90f0000 "NVIDIA GeForce GT 750M" > "$CASE_OUT/pci.unlisted"

printf '+-o AGXAcceleratorG99X  <class AGXAcceleratorG99X, id 0x100000611, registered>\n    {\n      "model" = "Apple M9"\n      "gpu-core-count" = 12\n      "PerformanceStatistics" = {"In use system memory"=1048576,"Device Utilization %%"=7}\n    }\n' > "$CASE_OUT/accel.apple"

out=$(app 'CUR_G=6; for MAC in two twins unlisted apple; do export MAC; echo "== $MAC"; gpu_read; mon_gpu_draw; done' < /dev/null)
# gpus <Mac> — "<name>|<busy %>|" of each GPU
gpus() { sed -n "/^== $1\$/,/^== /p" <<< "$out" | sed -n 's/^  GPU   *//p; s/^  In use .*  *\([0-9]*%\)$/\1/p' | tr '\n' '|'; }
check "Intel Mac, two GPUs: each its own name beside its own load" \
    eq "$(gpus two)" "Radeon Pro 560X|3%|Intel UHD Graphics 630|12%|"
check "two cards with the same ID: a device names one GPU only" \
    eq "$(gpus twins)" "Card One|0%|Card Two|86%|"
check "no ID fits: the maker, and ? for a driver of nobody known" \
    eq "$(gpus unlisted)" "NVIDIA|1%|Intel|2%|AMD|3%|?|4%|"
check "Apple silicon: the accelerator's own name" \
    eq "$(gpus apple)" "Apple M9|7%|"
check "Apple silicon: no second search" eq "$(grep -c IOPCIDevice "$CALLS")" 3
