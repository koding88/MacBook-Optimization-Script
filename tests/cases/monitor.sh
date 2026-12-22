# kind: read
# Monitoring, on fake commands: the name of each GPU. Apple silicon has it in
# the accelerator. On an Intel Mac it is that of the PCI device whose ID the
# driver lists, or else the maker of the driver; text cut from public ioreg
# dumps of Intel Macs. Mac slow or hot: "quit and open it again" is said of an
# app, not of a part of macOS or a background tool. CPU: the cores of an Intel
# Mac in the language chosen now. The names of a Wi-Fi network and of a process
# cannot write control characters to the terminal.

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

# ---- Mac slow or hot, from top's second sample and the paths ps gives
fake top 'cat "$CASE_OUT/${TOP:-top}"'
fake ps 'cat "$CASE_OUT/ps.$PS"'
{ printf 'Load Avg: 9.00, 8.00, 7.00 \nCPU usage: 80.0%% user, 10.0%% sys, 10.0%% idle \nPID    %%CPU COMMAND\n'
  printf '%-6s %-4s %-16s\n' 101 97.0 syspolicyd 102 90.0 loginwindow 103 80.0 node 104 70.0 "Chat Box Helper" 105 60.0 com.apple.WebKit; } > "$CASE_OUT/top"
cat > "$CASE_OUT/ps.known" <<'PS'
  101 /usr/libexec/syspolicyd
  102 /System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow
  103 /usr/local/bin/node
  104 /Applications/Chat Box.app/Contents/Frameworks/Chat Box Helper.app/Contents/MacOS/Chat Box Helper
  105 /System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent
PS
: > "$CASE_OUT/ps.gone"
out=$(app 'CUR_G=6; MEM_PRESSURE=1; DISK_FREE=""; DISK_TOTAL=0; THERM_OK=2; sys_uptime() { echo 0 0 0; }
    for PS in known gone; do export PS; echo "== $PS"; top_read cpu; mon_slow_draw; done
    slow_explain XProtect /Library/Apple/System/Library/CoreServices/XProtect.app/Contents/MacOS/XProtect' < /dev/null | tr '\n' ' ' | tr -s ' ')
known="${out%%== gone*}" gone="${out#*== gone}"
TOOL="i A part of macOS or a background tool." APP="i An app is using a lot of CPU."
check "busy daemon: a part of macOS or a background tool" has "$known" "syspolicyd 97.0% $TOOL"
check "busy part of macOS inside an app bundle: the same" has "$known" "loginwindow 90.0% $TOOL"
check "busy part of macOS that is updated on its own: the same" eq "${out##* }" K_slow_p_sys
check "busy program outside an app: the same" has "$known" "node 80.0% $TOOL"
check "busy app, or its helper: quit and open it again" has "$known" "Chat Box Helper 70.0% $APP"
check "busy web page: an app's, though its program is a part of macOS" has "$known" "com.apple.WebKit.WebContent 60.0% $APP"
check "a process ps no longer knows: no advice to quit it" has "$gone" "Chat Box Helper 70.0% $TOOL"

printf 'Load Avg: 9.00, 8.00, 7.00 \nPID    %%CPU COMMAND\n101    97.0 R               \n102    9.0  top             \n103    8.0  node            \n' > "$CASE_OUT/top.r"
out=$(PS=gone TOP=top.r app 'top_read cpu; echo "${TOP_CMD[*]}"' < /dev/null)
check "a program with a one-letter name is listed" eq "$out" "R node"

# ---- names from outside: control characters shown as "?", letters kept; the
# cores of an Intel Mac follow a change of language. The awk of macOS 10.15 and
# 11 tests single bytes: in a UTF-8 locale its [[:cntrl:]] is also true of the
# bytes 80-9F, which are parts of letters. This one does the same.
cat > "$FAKE/awk" <<'AWK'
#!/bin/bash
[[ "${LC_ALL:-}" == C ]] || { set -- "${@//\[\[:cntrl:\]\]/[[:cntrl:]\200-\237]}"; export LC_ALL=C; }
exec /usr/bin/awk "$@"
AWK
chmod 755 "$FAKE/awk"
export CTL=$'\033]0;x\007\302\2332J'   # the last one is U+009B, of two bytes
fake ps 'printf "  101 /usr/local/bin/Đường 中文%s\n" "$CTL"'
fake route 'printf "  gateway: 192.0.2.1\n  interface: en0\n"'
fake networksetup 'printf "Hardware Port: Wi-Fi\nDevice: en0\n"'
fake ipconfig '[[ "$1" == getsummary ]] && printf "  SSID : Café 中文%s\n" "$CTL"'
fake netstat 'exit 0'
fake sysctl '
case "$*" in
    "-n machdep.cpu.brand_string") echo "Intel(R) Core(TM) i7" ;;
    "-n hw.physicalcpu") echo 6 ;;
    "-n hw.logicalcpu") echo 12 ;;
    *) exit 1 ;;
esac'
printf 'WIFI\n    Power                : On [On]\n    SSID                 : Café 中文%s\n' "$CTL" > "$CASE_OUT/wdutil"
out=$(app 'CUR_G=6; PLAT_ARCH=intel; net_read; mon_net_draw_basic; wf_parse "$CASE_OUT/wdutil"; wf_draw
    for l in vi en; do i18n_load $l; cpu_read; mon_cpu_draw; done' < /dev/null)
check "Wi-Fi name in Network and Wi-Fi diagnostics: cleaned, accents and Chinese kept" \
    eval '[[ $(grep -cE "^  Wi-Fi +Café 中文\?]0;x\?\?2J$" <<< "$out") == 2 ]]'
check "CPU, process name: cleaned as well" eval 'grep -qE "%  Đường 中文\?]0;x\?\?2J$" <<< "$out"'
check "cores: in Vietnamese, then in English" eval '[[ $(grep -cE "^  (Nhân +6 nhân, 12 luồng|Cores +6 cores, 12 threads)$" <<< "$out") == 2 ]]'

check "nothing but reads" eval '! grep -vE "^(ioreg -rc |top -l 2 |ps -o pid=,comm= |route -n get |ipconfig get|networksetup -listallhardwareports$|netstat -ibn |sysctl -n )" "$CALLS"'
