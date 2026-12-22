# kind: read
# Power › Why the Mac stays awake, Monitoring › Memory and Network: the apps
# and processes behind the totals, on fake top, ps and nettop. Energy and
# memory are added up per app (the first "<name>.app" in a process's path);
# energy and wakeups come from top's second sample in delta mode, wakeups per
# second; the network list is nettop's second block (the first holds totals
# since each process started), the pid split at the last dot. A value macopt
# does not understand is left out; no sample, no list; a sample with no row
# macopt can read says so. Five rows at most, long names cut to the width,
# control characters shown as "?". A name that top or nettop cut inside a
# letter hides neither its process nor the list.
# Research: docs/research/verification/top_processes.md.

. tests/fake.sh

# ps -axo pid=,comm= from $CASE_OUT/ps; top's output by its -o column from
# $CASE_OUT/top.<column> (absent: exit 1); nettop from $CASE_OUT/nettop.
fake ps 'cat "$CASE_OUT/ps" 2>/dev/null'
fake top '
o=""
while (( $# )); do [[ "$1" == -o ]] && o="$2"; shift; done
cat "$CASE_OUT/top.$o" 2>/dev/null || exit 1'
fake nettop 'cat "$CASE_OUT/nettop" 2>/dev/null || { echo "nettop: refused" >&2; exit 1; }'

ODD="Trình duyệt 中文 l'ami"
# A name holding an escape sequence, a tab and U+009B, a control character of
# two bytes: shown as "c?[31mx??y".
CTL=$'c\033[31mx\t\302\233y'
# top keeps 16 bytes of a name and nettop 15: this one ends inside its "ắ".
CUT=$'Ứng dụng nh\xe1'
cat > "$CASE_OUT/ps" <<PS
  101 /Applications/Chat Box.app/Contents/MacOS/Chat Box
  102 /Applications/Chat Box.app/Contents/Frameworks/Chat Box Helper (Renderer).app/Contents/MacOS/Chat Box Helper (Renderer)
  103 /Applications/Chat Box.app/Contents/Frameworks/Chat Box Helper.app/Contents/MacOS/Chat Box Helper
  201 /Applications/Web Tools/$ODD.app/Contents/MacOS/browser
  301 /usr/libexec/sampled
  401 /System/Library/CoreServices/Finder.app/Contents/MacOS/Finder
  501 /usr/bin/top
  1001 /usr/sbin/lowa
  1002 /usr/sbin/lowb
  1101 /usr/libexec/konly
  1201 /usr/local/bin/node
  1202 /opt/other/node
  1301 /usr/sbin/m5
  1302 /usr/sbin/m6
  1401 /usr/sbin/$CTL
PS
HEAD='Processes: 9 total, 1 running, 8 sleeping, 90 threads 
2026/01/01 10:00:00
Load Avg: 1.00, 1.00, 1.00 
CPU usage: 5.0% user, 5.0% sys, 90.0% idle 
PhysMem: 8G used (1G wired, 1G compressor), 8G unused.
'
# Two samples: the first is zeros in delta mode, the second the 2 seconds.
power_out() {
    printf '%s\nPID    POWER IDLEW COMMAND         \n' "$HEAD"
    printf '%-6s %-5s %-5s %-16s\n' 101 0.0 0 "Chat Box" 102 0.0 0 "Chat Box Helper"
    [[ "${1:-2}" == 1 ]] && return 0
    printf '%s\nPID    POWER IDLEW COMMAND         \n' "$HEAD"
    printf '%-6s %-5s %-5s %-16s\n' \
        501 50.0 0 top \
        201 30.0 6 "$CUT" \
        102 20.5 10+ "Chat Box Helper" \
        301 12.0 2 sampled \
        101 10.0 4 "Chat Box" \
        601 9.0 20 gone \
        103 5.0 0 "Chat Box Helper" \
        701 abc 1 weird \
        401 1.0 0 Finder \
        1401 2.0 0 cx \
        1001 0.5 0 lowa \
        1002 0.2 0 lowb \
        801 0.0 0 idle
}
power_out > "$CASE_OUT/top.power"
{
    printf '%s\nPID    MEM    COMMAND         \n' "$HEAD"
    printf '%-6s %-6s %-16s\n' \
        101 1251M "Chat Box" \
        201 1G "$CUT" \
        102 512M+ "Chat Box Helper" \
        301 300M- sampled \
        103 2048K "Chat Box Helper" \
        1101 409600K konly \
        1201 150M node \
        1202 50M node \
        1301 20M m5 \
        1302 10M m6 \
        1401 5M cx \
        901 12Q odd \
        902 77 nounit
} > "$CASE_OUT/top.mem"
cat > "$CASE_OUT/nettop" <<NT
,bytes_in,bytes_out,
Chat Box H.102,5000000,300000,
kernel_task.0,57000000,1000,
,bytes_in,bytes_out,
Chat Box H.102,7443,976,
com.apple.Web.Kit.10531,2479,149720,
a,b,c.77,100,200,
p5.11,50,0,
$CTL.14,40000,0,
idle.5,0,0,
p6.12,20,0,
$CUT.15,30,0,
bad.6,x,1,
$ODD.88,1000,0,
p7.13,10,0,
NT

AWK0='AW_PROC=(); AW_KIND=(); SLEEP_AT=""; WAKE_AT=""; WAKE_REASON=""; CUR_G=1; CUR_ITEM=K_it_awake'
NET0='NET_IF=en0; NET_PORT=Wi-Fi; NET_IP=""; NET_GW=""; NET_SSID=""; NET_RATE_RX=1000; NET_RATE_TX=1000; CUR_G=6; CUR_ITEM=K_it_net'
awake() { app "$AWK0; top_read power; ${1:-:}; aw_draw" < /dev/null; }
mem() { app "CUR_G=6; CUR_ITEM=K_it_mem; top_read mem; mon_mem_top_draw" < /dev/null; }
net() { app "$NET0; net_top_read; mon_net_top_draw" < /dev/null; }

# ---- energy per app
out=$(awake)
printf '%s\n' "$out" > "$CASE_OUT/awake.out"
check "energy: top asked for one 2 s delta sample with IDLEW" \
    called '^top -l 2 -s 2 -c d -o power -stats pid,power,idlew,command$'
check "energy: the helpers add up with their app, wakeups per second" \
    eval 'grep -qE "^ +35\.5 +7\.0/s  Chat Box \(3\)$" <<< "$out"'
check "energy: path with spaces, apostrophe, Vietnamese and Chinese" \
    eval 'grep -qE "^ +30\.0 +3\.0/s  $ODD$" <<< "$out"'
check "energy: a process outside a bundle keeps its own name" eval 'grep -qE "^ +12\.0 +1\.0/s  sampled$" <<< "$out"'
check "energy: a process ps no longer knows keeps top's name" eval 'grep -qE "^ +9\.0 +10\.0/s  gone$" <<< "$out"'
check "energy: the five highest of eight apps, in order" eval '[[ "$(grep -E "/s  " <<< "$out" | sed -E "s/^ +([0-9.]+) .*/\1/" | tr "\n" " ")" == "35.5 30.0 12.0 9.0 2.0 " ]]'
check "energy: control characters in a path shown as ?, no escape byte" \
    eval 'grep -qE "^ +2\.0 +0\.0/s  c\?\[31mx\?\?y$" <<< "$out" && ! grep -q $'"'"'\033'"'"' <<< "$out"'
check "energy: top itself and a value macopt does not know left out" \
    eval '! grep -qE "  (top|weird)$|50\.0" <<< "$out"'
check "energy: the note says per app, CPU only, per second" eval 'tr "\n" " " <<< "$out" | grep -qE "not the GPU\. .*woke the CPU +from idle"'
check "energy: the reworded power note stays" eval 'grep -qF "a score, not watts" <<< "$out"'
power_out 1 > "$CASE_OUT/top.power"
out=$(awake)
check "energy: one sample only (no delta): no list, no zeros" \
    eval '! grep -qF "Using the most energy" <<< "$out" && ! grep -qF "/s  " <<< "$out" && ! grep -qF "woke the CPU" <<< "$out"'
rm -f "${CASE_OUT:?}/top.power"
out=$(awake)
check "energy: top fails: no list" eval '! grep -qF "Using the most energy" <<< "$out"'
# Both samples, but no row macopt can read: said so, not "Nothing".
printf '%s\nPID    POWER IDLEW COMMAND\n%s\nPID    POWER IDLEW COMMAND\n101 1,5 2 x\n102 3.0 n/a y\n' "$HEAD" "$HEAD" > "$CASE_OUT/top.power"
out=$(awake)
check "energy: no row readable: said so, no list" \
    eval 'grep -qF "Using the most energy" <<< "$out" && grep -qF "could not read" <<< "$out" && ! sed -n "/Using the most energy/,\$p" <<< "$out" | grep -qE "/s  |Nothing$"'
# Rows read, every score 0.0: nothing is using energy.
printf '%s\nPID    POWER IDLEW COMMAND\n%s\nPID    POWER IDLEW COMMAND\n101 0.0 0 x\n' "$HEAD" "$HEAD" > "$CASE_OUT/top.power"
out=$(awake)
check "energy: every score 0: Nothing" eval 'sed -n "/Using the most energy/,\$p" <<< "$out" | grep -qE "Nothing$" && ! grep -qF "could not read" <<< "$out"'
# A top that does not know a column prints this and no sample (as on 13.2 for "foo").
printf 'invalid stat: idlew\ninvalid argument for -stats: pid,power,idlew,command\ntop usage: top\n' > "$CASE_OUT/top.power"
out=$(awake)
check "energy: a top without IDLEW: no list, no zeros" eval '! grep -qF "Using the most energy" <<< "$out" && ! grep -qF "/s  " <<< "$out"'
power_out > "$CASE_OUT/top.power"
printf 'PID    %%CPU COMMAND\n201    97.0 %s   \n1201   60.0 node\n' "$CUT" > "$CASE_OUT/top.cpu"
out=$(app 'cpu_read; printf "%s|" "${TOP_CMD[@]}"' < /dev/null)
check "CPU: the same top call as before" called '^top -l 2 -n 6 -s 1 -o cpu -stats pid,cpu,command$'
check "CPU: a process whose name top cut inside a letter is listed" eq "$out" "browser|node|"

# ---- memory per app
: > "$CALLS"
out=$(mem)
printf '%s\n' "$out" > "$CASE_OUT/mem.out"
check "memory: top asked for one sample of every process" called '^top -l 1 -o mem -stats pid,mem,command$'
check "memory: K, M, G and +/- read, helpers added up" eval 'grep -qE "^ +1\.7 GB  Chat Box \(3\)$" <<< "$out"'
check "memory: odd path" eval 'grep -qE "^ +1\.0 GB  $ODD$" <<< "$out"'
check "memory: a process outside a bundle keeps its own name" eval 'grep -qE "^ +300\.0 MB  sampled$" <<< "$out"'
check "memory: K alone read as 1024 bytes" eval 'grep -qE "^ +400\.0 MB  konly$" <<< "$out"'
check "memory: two programs of the same name outside a bundle add up by name" \
    eval 'grep -qE "^ +200\.0 MB  node \(2\)$" <<< "$out"'
check "memory: the five highest of eight, in order" \
    eval '[[ "$(grep -E "B  " <<< "$out" | sed -E "s/^ +[0-9.]+ [KMG]?B  //" | tr "\n" "|")" == "Chat Box (3)|$ODD|konly|sampled|node (2)|" ]]'
check "memory: unknown unit or none left out" eval '! grep -qE "odd|nounit" <<< "$out"'
check "memory: the note says footprint per app" eval 'grep -qF "memory footprint" <<< "$out"'
rm -f "${CASE_OUT:?}/top.mem.bak"; mv "$CASE_OUT/top.mem" "$CASE_OUT/top.mem.bak"
check "memory: top fails: said so, no list" eval 'mem | grep -qF "gave no reading"'
printf '%s\nPID    MEM    COMMAND\n101 12Q odd\n102 77 nounit\n' "$HEAD" > "$CASE_OUT/top.mem"
check "memory: no row readable: said so, no list" \
    eval '[[ "$(mem)" == *"could not read"* && "$(mem)" != *"gave no reading"* ]]'
mv "$CASE_OUT/top.mem.bak" "$CASE_OUT/top.mem"
# The screen: the totals refresh without top; 1 opens the apps; Enter goes back.
: > "$CALLS"
out=$(app 'CUR_G=6; CUR_ITEM=K_it_mem; screen_mon_mem; echo "AFTER"' <<< $'\n')
check "memory screen: offers the apps, runs no top until asked" \
    eval 'grep -qE "\\[1\\] +Apps using the most memory" <<< "$out" && ! called "^top " && grep -q "AFTER$" <<< "$out"'
out=$(app 'CUR_G=6; CUR_ITEM=K_it_mem; screen_mon_mem; echo "AFTER"' <<< $'1\n\n\n')
check "memory screen: 1 shows the apps, Enter twice returns" \
    eval 'grep -qE "Chat Box \(3\)$" <<< "$out" && [[ $(grep -c "^  Memory pressure " <<< "$out") == 2 ]] && grep -q "AFTER$" <<< "$out"'
check "memory screen: the list titled in the breadcrumb, Memory's own back after" \
    eval '[[ "$(grep -E "^  Monitoring . " <<< "$out" | tr "\n" "|")" == "  Monitoring › Memory|  Monitoring › Apps using the most memory|  Monitoring › Memory|" ]]'
out=$(app 'REPORT=1; top_read mem; mem_read; mon_mem_draw' < /dev/null)
check "the report's memory part: no app names" eval '! grep -qE "Chat Box|Apps using" <<< "$out"'

# ---- network per process
out=$(net)
printf '%s\n' "$out" > "$CASE_OUT/net.out"
check "network: nettop asked for two delta samples, numbers only" \
    called '^nettop -P -L 2 -d -s 1 -n -x -J bytes_in,bytes_out$'
check "network: the second block, pid cut at the last dot" \
    eval 'grep -qE "^ +2\.5 KB/s +149\.7 KB/s  com\.apple\.Web\.Kit$" <<< "$out"'
check "network: order by bytes moved" \
    eval '[[ "$(grep -E "B/s  " <<< "$out" | sed -E "s/.*B\/s  //" | tr "\n" "|")" == "com.apple.Web.Kit|c?[31mx??y|Chat Box H|$ODD|a,b,c|" ]]'
check "network: control characters shown as ?, no escape byte" \
    eval 'grep -qE "^ +40\.0 KB/s +0 B/s  c\?\[31mx\?\?y$" <<< "$out" && ! grep -q $'"'"'\033'"'"' <<< "$out"'
check "network: the first block (totals since start) never shown" eval '! grep -qE "kernel_task|5\.0 MB" <<< "$out"'
check "network: idle and unreadable rows left out" eval '! grep -qE "idle|bad" <<< "$out"'
check "network: column heads" eval 'grep -qE "^ +Download +Upload$" <<< "$out"'
: > "$CALLS"
out=$(app "$NET0; mon_net_collect() { :; }; screen_mon_net; echo AFTER" <<< $'\n')
check "network screen: offers the processes, runs no nettop until asked" \
    eval 'grep -qE "\\[1\\] +Processes using the network" <<< "$out" && ! called "^nettop" && grep -q "AFTER$" <<< "$out"'
out=$(app "$NET0; mon_net_collect() { :; }; screen_mon_net; echo AFTER" <<< $'1\n\n\n')
check "network screen: 1 shows the processes, Enter twice returns" \
    eval 'grep -qE "KB/s  com\.apple\.Web\.Kit$" <<< "$out" && grep -q "AFTER$" <<< "$out"'
printf ',bytes_in,bytes_out,\nx.1,5,5,\n,bytes_in,bytes_out,\nx.1,0,0,\n' > "$CASE_OUT/nettop"
check "network: nothing moved: said so" eval 'net | grep -qF "No process sent or received"'
printf ',bytes_in,bytes_out,\nx.1,5,5,\n,bytes_in,bytes_out,\nbad.6,x,1,\nnone\n' > "$CASE_OUT/nettop"
check "network: no row readable: said so, no list" \
    eval '[[ "$(net)" == *"could not read"* && "$(net)" != *"No process sent"* ]]'
printf ',bytes_in,bytes_out,\nx.1,5,5,\n' > "$CASE_OUT/nettop"
check "network: one block only: no list" eval 'net | grep -qF "gave no reading"'
rm -f "${CASE_OUT:?}/nettop"
check "network: nettop refused: no list" eval 'net | grep -qF "gave no reading"'
check "network: no nettop: no list, not run" eval '[[ "$(app "$NET0; command() { [[ \"\${2:-}\" == nettop ]] && return 1; builtin command \"\$@\"; }; : > \"\$CALLS\"; net_top_read; mon_net_top_draw; grep -q ^nettop \"\$CALLS\" && echo RAN" < /dev/null)" == *"gave no reading"* ]] && ! called "^nettop"'

# ---- the three languages at 50 columns, uncut
cat > "$CASE_OUT/nettop" <<NT
,bytes_in,bytes_out,
,bytes_in,bytes_out,
Chat Box H.102,7443,976,
$ODD.88,1000,0,
NT
for lang in en vi zh; do
    out=$(app "COLUMNS=50; theme_width; i18n_load $lang; $AWK0; top_read power; aw_draw; CUR_G=6; top_read mem; mon_mem_top_draw; mem_read; mon_mem_draw_opt; $NET0; net_top_read; mon_net_top_draw; mon_net_draw_opt; TOP_OK=0; mon_mem_top_draw; TOP_OK=2; mon_mem_top_draw; NTOP_OK=1; NTOP_CMD=(); mon_net_top_draw" < /dev/null)
    printf '%s\n' "$out" > "$CASE_OUT/w.$lang"
    check "$lang: fits 50 columns" eval 'python3 tools/width.py 50 "$CASE_OUT/w.$lang" > /dev/null'
    check "$lang: no row cut" eval '! grep -qF "…" "$CASE_OUT/w.$lang"'
    check "$lang: the three lists drawn" eval '[[ $(grep -cF "Chat Box" "$CASE_OUT/w.$lang") == 3 ]]'
done

# The screens themselves, list opened, at 50 columns.
for lang in vi zh; do
    out=$(app "COLUMNS=50; theme_width; i18n_load $lang; CUR_G=6; CUR_ITEM=K_it_mem; screen_mon_mem; $NET0; mon_net_collect() { :; }; screen_mon_net" <<< $'1\n\n\n1\n\n\n')
    printf '%s\n' "$out" > "$CASE_OUT/s.$lang"
    check "$lang screens: fit 50 columns, nothing cut" \
        eval 'python3 tools/width.py 50 "$CASE_OUT/s.$lang" > /dev/null && ! grep -qF "…" "$CASE_OUT/s.$lang" && [[ $(grep -cF "Chat Box" "$CASE_OUT/s.$lang") == 2 ]]'
done

# Names longer than the row, Latin and Chinese: cut with "…" to the width,
# the count of processes kept after it.
export LONG="A very long application name that goes on and on, well past the right edge of any window"
export LONGZH="一个非常非常长的应用程序名称用来测试截断是否正确一个非常非常长的应用程序名称用来测试截断是否正确"
for w in 50 78; do
    out=$(app "COLUMNS=$w; theme_width; i18n_load en; $AWK0; TOP_OK=1; TOP_PCT=(9.5 8.0); TOP_WAKE=(1.0 0.5); TOP_N=(3 1); TOP_CMD=(\"\$LONG\" \"\$LONGZH\"); aw_draw; TOP_PCT=(2000000000 1000000); mon_mem_top_draw; NTOP_OK=1; NTOP_IN=(5000 100); NTOP_OUT=(0 9); NTOP_CMD=(\"\$LONGZH\" \"\$LONG\"); mon_net_top_draw" < /dev/null)
    printf '%s\n' "$out" > "$CASE_OUT/long.$w"
    check "long names at $w columns: cut to fit, count kept" \
        eval 'python3 tools/width.py $w "$CASE_OUT/long.$w" > /dev/null && [[ $(grep -cE "… \(3\)$" "$CASE_OUT/long.$w") == 2 && $(grep -cE "(A very|一个非常).*…$" "$CASE_OUT/long.$w") == 4 ]]'
done

check "nothing but reads" eval '! grep -vE "^(top -l|ps -axo pid=,comm=$|nettop -P |sysctl -n )" "$CALLS"'
