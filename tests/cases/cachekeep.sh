# kind: read
# Cleanup › App caches, on a fake home folder: what does not come back stays.
# An IDE's folder is left alone as a whole (JetBrains, one of another maker,
# Android Studio beside Chrome's cache in Google's). Emptying deno, go-build
# and ms-playwright keeps their data (Deno's databases, what Go's fuzzing
# found, Playwright's profiles) and deletes all around it. A folder that may
# hold work not saved or not uploaded has no number, and is looked at again
# after y.

. tests/fake.sh
# From CASE_OUT, not HOME: this case empties the folder, and must never do that
# to a real one.
C="${CASE_OUT:?}/home/Library/Caches"
export S="$CASE_OUT/states"
mkdir -p "$C" "$S"
trap 'chmod -R u+rwx "$C" "$S" 2>/dev/null' EXIT

# lsappinfo — only Finder runs; the second call first runs
# $CASE_OUT/meanwhile: what happens between the list and y.
fake lsappinfo '
[[ -f "$CASE_OUT/meanwhile" && "$(grep -c "^lsappinfo" "$CALLS")" == 2 ]] && . "$CASE_OUT/meanwhile"
echo "    bundleID=\"com.apple.finder\""'
# pgrep — only rclone runs, when $CASE_OUT/rclone.runs exists
fake pgrep '[[ "$*" == "-x rclone" && -f "$CASE_OUT/rclone.runs" ]]'

cc() { app "CUR_G=4; CUR_ITEM=K_it_cache; $1"; }
empty() { rm -rf "${CASE_OUT:?}/home/Library/Caches"; mkdir "$C"; }
blob() { mkdir -p "$C/${1%/*}" && dd if=/dev/zero of="$C/$1" bs=1024 count="${2:-1100}" 2>/dev/null; }
left() { (cd "$C" && find . -mindepth 1 | sed 's/^..//' | LC_ALL=C sort); }
IFS='|' read -r T_LEFT T_WORK T_IDE T_NONE T_UNCHECKED <<< "$(app '
    for k in now_left r_work r_ide none_left unchecked; do printf "%s|" "$(t "K_cc_$k")"; done' < /dev/null)"

# 1. Everything picked: only the data and the folders that hold it stay.
# FreeCAD opens a document between the list and y; the IDEs and InDesign had
# no number.
blob JetBrains/Idea2026.3/index/x
blob JetBrains/Air/agents/air/task-1/repo/new.txt 4
blob "Invented Inc/Studio2026.1/index/x"   # the same platform, another maker
blob "Invented Inc/Studio2026.1/LocalHistory/changes" 4
blob IntelliJIdea2019.3/LocalHistory/changes
blob Google/Chrome/Default/Cache/data_1
blob Google/AndroidStudio2026.1/index/x 2200
blob Google/AndroidStudio2026.1/LocalHistory/changes 4
blob deno/deps/https/mod
blob deno/location_data/8246/kv.sqlite3 4
blob deno/deno_history.txt 4
blob go-build/00/aa-d
blob go-build/fuzz/m/FuzzX/0a 4
blob ms-playwright/chromium-1/chrome
blob ms-playwright/daemon/1f/ud-default-chrome/Cookies 4
blob ms-playwright/mcp-chrome-1a2b3c4/Cookies 4
blob ms-playwright/mcp-chrome-profile/Cookies 4
blob rclone/vfs/r/a
mkdir -p "$C/rclone/vfsMeta/r"; printf '{\n\t"Dirty": false\n}\n' > "$C/rclone/vfsMeta/r/a"
blob FreeCAD/v1-1/Cache/thumbs
blob "Adobe InDesign/dbt1"
echo 'mkdir "$CASE_OUT/home/Library/Caches/FreeCAD/v1-1/Cache/FreeCAD_Doc_1a"' > "$CASE_OUT/meanwhile"
out=$(cc 'cc_scan; cc_draw; cl_pick "${#CC_SEL[@]}" a; cc_delete' <<< $'y\n\n' | tee "$CASE_OUT/all.txt")
check "all picked: only what does not come back stays" eq "$(left)" "Adobe InDesign
Adobe InDesign/dbt1
FreeCAD
FreeCAD/v1-1
FreeCAD/v1-1/Cache
FreeCAD/v1-1/Cache/FreeCAD_Doc_1a
FreeCAD/v1-1/Cache/thumbs
Google
Google/AndroidStudio2026.1
Google/AndroidStudio2026.1/LocalHistory
Google/AndroidStudio2026.1/LocalHistory/changes
Google/AndroidStudio2026.1/index
Google/AndroidStudio2026.1/index/x
IntelliJIdea2019.3
IntelliJIdea2019.3/LocalHistory
IntelliJIdea2019.3/LocalHistory/changes
Invented Inc
Invented Inc/Studio2026.1
Invented Inc/Studio2026.1/LocalHistory
Invented Inc/Studio2026.1/LocalHistory/changes
Invented Inc/Studio2026.1/index
Invented Inc/Studio2026.1/index/x
JetBrains
JetBrains/Air
JetBrains/Air/agents
JetBrains/Air/agents/air
JetBrains/Air/agents/air/task-1
JetBrains/Air/agents/air/task-1/repo
JetBrains/Air/agents/air/task-1/repo/new.txt
JetBrains/Idea2026.3
JetBrains/Idea2026.3/index
JetBrains/Idea2026.3/index/x
deno
deno/deno_history.txt
deno/location_data
deno/location_data/8246
deno/location_data/8246/kv.sqlite3
go-build
go-build/fuzz
go-build/fuzz/m
go-build/fuzz/m/FuzzX
go-build/fuzz/m/FuzzX/0a
ms-playwright
ms-playwright/daemon
ms-playwright/daemon/1f
ms-playwright/daemon/1f/ud-default-chrome
ms-playwright/daemon/1f/ud-default-chrome/Cookies
ms-playwright/mcp-chrome-1a2b3c4
ms-playwright/mcp-chrome-1a2b3c4/Cookies
ms-playwright/mcp-chrome-profile
ms-playwright/mcp-chrome-profile/Cookies
rclone"
check "the size leaves out what stays" eval 'grep -qE "Google · 1\.1 MB$" <<< "$out"'
flat=$(tr -s " \n" " " <<< "$out")
check "says what stays" eval 'grep -qF "Google/AndroidStudio*" <<< "$flat" && grep -qF "deno/location_data, deno/deno_history.txt" <<< "$flat"'
check "looked at again after y: says what it left, and why" eval 'grep -qF "$(printf "$T_LEFT" "$T_WORK" FreeCAD)" <<< "$out"'
check "no number, with the reason" eval 'grep -qE "^ +· +Adobe InDesign .* $T_WORK$" <<< "$out" &&
    (( $(grep -cE "^ +· +(JetBrains|Invented Inc|IntelliJIdea2019\.3) .* $T_IDE$" <<< "$out") == 3 ))'
check "an IDE: says where its caches are cleared" eval 'grep -qF "File › Invalidate Caches" <<< "$flat"'

# 2. Folders left alone as a whole, and why; what cannot be read counts as
# "may hold work". Beside each, one that may go.
mkdir -p "$S"/{plain,ide/LocalHistory,maker/Studio2026.1/LocalHistory,dirty/vfsMeta/r,clean/vfsMeta/r,clean/bisync,bisync/bisync,shut/bisync} \
    "$S"/{doc/v1-1/Cache/FreeCAD_Doc_1a,nodoc/v1-1/Cache,auto/AutoSave,noauto/AutoSave,closed/v1-1,closed/AutoSave,closed/vfsMeta}
printf '{\n\t"Size": 5,\n\t"Dirty": true\n}\n' > "$S/dirty/vfsMeta/r/a"
printf '{\n\t"Size": 5,\n\t"Dirty": false\n}\n' > "$S/clean/vfsMeta/r/a"
touch "$S/bisync/bisync/a.path1.lst" "$S/auto/AutoSave/#!notes#"
chmod 000 "$S"/closed/* "$S/shut/bisync"
want="Adobe InDesign, plain: work
adobe indesign 2026, plain: work
Adobe InCopy, plain: work
Adobe Illustrator 30, plain: -
ms-playwright-mcp, plain: login
FreeCAD, doc: work
FreeCAD, closed: work
FreeCAD, nodoc: -
Aquamacs Emacs, auto: work
Aquamacs Emacs, closed: work
Aquamacs Emacs, noauto: -
rclone, dirty: upload
rclone, closed: work
rclone, bisync: sync
rclone, shut: sync
rclone, clean: -
JetBrains, plain: ide
Invented Inc, maker: ide
IntelliJIdea2019.3, ide: ide
Google, maker: -, keeps AndroidStudio*"
out=$(app 'while IFS=, read -r n d; do
        x=$(cc_state "$n" "$S/${d# }"); [[ -z "$x" || -n "$(cc_why "$x")" ]] || x+=" without a text"
        k=$(cc_keep "$n" "$S/${d# }"); printf "%s, %s: %s\n" "$n" "${d# }" "${x:--}${k:+, keeps $k}"
    done' <<< "$(sed 's/: .*//' <<< "$want")")
chmod 700 "$S"/closed/* "$S/shut/bisync"
check "left alone, and why" eq "$out" "$want"

# 3. Quick optimize: Google and JetBrains are not in its plan, and what
# changed since the plan was made stays (R packages of renv).
empty
blob Google/Chrome/x; blob JetBrains/Idea2026.3/index/x; blob org.R-project.R/R/x
printf '%s\n' com.google.Chrome com.google.android.studio com.jetbrains.intellij org.R-project.R > "$CASE_OUT/installed"
# osascript — LaunchServices knows the apps in $CASE_OUT/installed
fake osascript 'shift 3; for id in "$@"; do grep -Fx -- "$id" "$CASE_OUT/installed"; done; exit 0'
echo 'mkdir "$CASE_OUT/home/Library/Caches/org.R-project.R/R/renv"' > "$CASE_OUT/meanwhile"
: > "$CALLS"
out=$(app 'QO_ID=(); QO_LEFT=(); QO_PART=(); QO_FAIL=(); QO_DID=0; ACT_BATCH=1; ACT_AUTO=1
    qo_scan_cache; for i in "${CC_SEL[@]}"; do echo "plan: ${CC_N[i]}"; done
    qo_run cache; echo "left alone: ${#QO_LEFT[@]} $ACT_LEFT"' < /dev/null | tee "$CASE_OUT/quick.txt")
check "Quick optimize: not Google, not JetBrains" eq "$(grep '^plan' <<< "$out")" "plan: org.R-project.R"
check "Quick optimize: looks again, nothing deleted" eq "$(find "$C" -type f | wc -l | tr -d ' ') $(tail -n 1 <<< "$out")" "3 left alone: 1 1"
check "Quick optimize: does not blame a running app" eval 'grep -qF "$T_NONE" <<< "$out" && ! grep -q "is running" <<< "$out"'

# 4. Which running apps hold a shared folder: only those that keep something
# in it, not every app of the same maker.
want="com.google.drivefs com.google.googleupdater com.google.chromeremotedesktop.me2me-host org.mozilla.thunderbird:
com.google.chrome org.mozilla.firefox: Google Firefox
com.google.android.studio org.mozilla.firefoxdeveloperedition: Google Firefox
com.google.android.studio-eap org.mozilla.nightly: Google Firefox
com.google.android.performance.analyzer: Google"
cat > "$CASE_OUT/rows" <<'EOF2'
CC_P=(); CC_ID=(); CC_PR=(); CC_KP=(); CC_K=(); CC_PT=(); CC_SEL=()
for i in "${!CC_N[@]}"; do
    CC_P[i]="$HOME/Library/Caches/${CC_N[i]}"; CC_K[i]=1100; CC_PT[i]=0; CC_KP[i]=""; CC_SEL[i]=$i
    CC_ID[i]=$(cc_owner "${CC_N[i]}"); CC_PR[i]=$(cc_procs "${CC_N[i]}")
done
EOF2
out=$(app 'CC_N=(Google Firefox rclone); . "$CASE_OUT/rows"
    while read -r ids; do
        CL_RUN=$(tr " " "\n" <<< "$ids"); printf "%s:" "$ids"
        for i in 0 1; do cc_row_busy "$i" && printf " %s" "${CC_N[i]}"; done
        echo
    done
    cc_row_busy 2 || echo "rclone: free"; touch "$CASE_OUT/rclone.runs"; cc_row_busy 2 && echo "rclone: runs"' <<< "$(sed 's/:.*//' <<< "$want")")
check "held only by an app that uses it" eq "$out" "$want
rclone: free
rclone: runs"

# 5. The confirmation counts what could not be checked: a plain name macopt
# does not know, and a dotted one that no installed app has; not a helper
# of an installed app, nor a shared folder.
echo com.example.app > "$CASE_OUT/installed"
out=$(app 'CC_N=(some-tool org.swift.swiftpm dev.example.tool com.example.app.ShipIt com.example.app Google)
    . "$CASE_OUT/rows"; CL_PICK=("${CC_SEL[@]}"); cc_delete' <<< $'n\n' | tee "$CASE_OUT/confirm.txt")
check "3 of 6 not checked, and said" eval 'grep -qF "$(printf "$T_UNCHECKED" 3 | cut -c1-60)" <<< "$out"'

# 6. What cannot be read is counted once, and the total says "at least".
empty
blob com.example.big/x; blob com.example.small/x 8; blob com.example.closed/x 8; chmod 000 "$C/com.example.closed"
out=$(cc 'cc_scan; cc_draw' < /dev/null | tee "$CASE_OUT/unread.txt")
chmod 700 "$C/com.example.closed"
check "unreadable: counted once, total at least" eval '
    grep -qE "Total +≥ 1\.1 MB$" <<< "$out" && grep -qF "1 smaller entries, 8.2 KB" <<< "$out" \
        && grep -qF "1 entries could not be read" <<< "$out"'

# 7. rm knows -x only since macOS 12.3 (Apple's file_cmds): on an older one
# the folder goes all the same, a link goes without its target, and what
# cannot be deleted fails. A newer one still gets rm -rfx.
empty
blob com.example.old/a/b/x 4; blob com.example.old/x 4; blob com.example.new/a/x 4
blob com.example.locked/a/x 4; chmod 500 "$C/com.example.locked/a"
mkdir -p "$CASE_OUT/elsewhere"; touch "$CASE_OUT/elsewhere/x"
ln -s "$CASE_OUT/elsewhere" "$C/com.example.old/a/link"; ln -s "$CASE_OUT/elsewhere" "$C/com.example.old/link"
out=$(app '
    /bin/rm() {
        echo "PLAT_OS=$PLAT_OS rm $*" >> "$CALLS"
        if (( PLAT_OS < 1203 )) && [[ "$1" == -*x* ]]; then echo "rm: illegal option -- x"; return 64; fi
        command /bin/rm "$@"
    }
    for v in 1202:old 1202:locked 1203:new; do
        PLAT_OS=${v%:*}; cl_rm_inside "${CASE_OUT:?}/home/Library/Caches/com.example.${v#*:}"; echo "$v $?"
    done' < /dev/null 2>&1)
chmod 700 "$C/com.example.locked/a"
check "macOS 12.2: emptied, what stays fails" eq "$(left | tr '\n' ' ') $(grep -E '^12' <<< "$out" | tr '\n' ' ')" \
    "com.example.locked com.example.locked/a com.example.locked/a/x com.example.new com.example.old  1202:old 0 1202:locked 1 1203:new 0 "
check "macOS 12.2: a link's target stays" test -f "$CASE_OUT/elsewhere/x"
check "macOS 12.3: rm -rfx" called "^PLAT_OS=1203 rm -rfx -- .*/com\.example\.new/a$"

# A volume mounted right in an app's folder (a disk image) is not its cache:
# it stays, on both, and is named. Here "disk" is on another device than the
# folder it is in. A stat that comes first in PATH (GNU's) is not asked.
empty
blob com.example.app/disk/Photos/x 4; blob com.example.app/a/x 4
fake stat 'echo "  File: x"; echo "    ID: 1"'
out=$(app '
    /usr/bin/stat() {
        local p
        for p in "${@:3}"; do if [[ "$p" == */disk ]]; then echo 1; else command /usr/bin/stat "$1" "$2" "$p"; fi; done
    }
    for PLAT_OS in 1202 1203; do
        cl_rm_inside "${CASE_OUT:?}/home/Library/Caches/com.example.app"; echo "$PLAT_OS $?"
    done' < /dev/null 2>&1)
/bin/rm -f "${CASE_OUT:?}/fake/stat"
check "a volume mounted in the folder: stays, and is named" \
    eq "$(left | tr '\n' ' ')$(sed 's/^.*: .*Caches/refused /' <<< "$out" | tr '\n' ' ')" \
    "com.example.app com.example.app/disk com.example.app/disk/Photos com.example.app/disk/Photos/x refused /com.example.app/disk 1202 1 refused /com.example.app/disk 1203 1 "

# 8. A folder that can no longer be read after y: the step fails, and its size
# is not called freed.
empty
blob com.example.shut/x; blob com.example.fine/x
echo 'chmod 000 "$CASE_OUT/home/Library/Caches/com.example.shut"' > "$CASE_OUT/meanwhile"
export MACOPT_TEST_ERRLOG="$CASE_OUT/shut.task"; : > "$MACOPT_TEST_ERRLOG"; : > "$CALLS"
out=$(cc 'cc_scan; cc_draw; cl_pick "${#CC_SEL[@]}" a; cc_delete' <<< $'y\n\n' | tee "$CASE_OUT/shut.txt")
chmod 700 "$C/com.example.shut"
check "not readable any more: failed, not freed" eval '
    [[ -f "$C/com.example.shut/x" && ! -e "$C/com.example.fine/x" ]] && grep -qF "com.example.shut (exit code 1)" <<< "$out" \
        && grep -qF "Permission denied" "$MACOPT_TEST_ERRLOG" && grep -qF "Freed 1.1 MB." <<< "$out"'
