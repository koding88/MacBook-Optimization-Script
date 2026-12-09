# kind: write
# Cleanup › Uninstall an app fully: a fake app in ~/Applications with
# leftovers under its exact names in ~/Library, plus look-alikes that must
# stay. While it runs macopt refuses; once it quits, everything listed goes to
# the Trash through Finder, and nothing else is touched.

ID=com.example.macopttest
NAME=MacoptTest
APP="$HOME/Applications/$NAME.app"
L="$HOME/Library"
UUID=00000000-1111-2222-3333-444444444444
SYS="/Library/LaunchAgents/$ID.plist"
TR="$HOME/.Trash"

scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }
row_no() { scr "$1" "$2" | sed -nE "s#^ +([0-9]+) +$3.*#\1#p" | head -n 1; }
has() { scr "$1" "$2" | grep -Eq "$3"; }
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }

plist() { # plist <file> — a small valid plist
    mkdir -p "${1%/*}" && printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        '<plist version="1.0"><dict><key>macopttest</key><true/></dict></plist>' > "$1"
}

# mk_app <app> <bundle id> — a Cocoa app that stays open without a Dock icon
mk_app() {
    local name
    name=$(basename "$1" .app)
    mkdir -p "$1/Contents/MacOS"
    cat > "$1/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$2</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
EOF
    printf '#import <AppKit/AppKit.h>\nint main(void) { [NSApplication sharedApplication]; [NSApp run]; return 0; }\n' \
        > "$CASE_OUT/app.m"
    clang -fobjc-arc -framework AppKit -o "$1/Contents/MacOS/$name" "$CASE_OUT/app.m"
}

app_listed() { # app_listed <bundle id> <yes|no> — wait up to 20 s for lsappinfo to agree
    local i
    for (( i = 0; i < 20; i++ )); do
        if lsappinfo list 2>/dev/null | grep -q "bundleID=\"$1\""; then
            [[ "$2" == yes ]] && return 0
        else
            [[ "$2" == no ]] && return 0
        fi
        sleep 1
    done
    return 1
}

# Leftovers macopt looks for (Containers are left out: creating or moving
# another app's container can make macOS ask for permission).
LEFT=(
    "$L/Application Support/$ID/data.bin"
    "$L/Application Support/$NAME/data.bin"
    "$L/Caches/$ID/data.bin"
    "$L/Caches/$NAME/data.bin"
    "$L/Preferences/$ID.plist"
    "$L/Preferences/ByHost/$ID.$UUID.plist"
    "$L/Saved Application State/$ID.savedState/data.bin"
    "$L/HTTPStorages/$ID/data.bin"
    "$L/WebKit/$ID/data.bin"
    "$L/Cookies/$ID.binarycookies"
    "$L/Logs/$NAME/app.log"
    "$L/LaunchAgents/$ID.plist"
)
# Look-alikes that are not its files
KEEP=(
    "$L/Application Support/${ID}2/data.bin"
    "$L/Preferences/$ID.helper.plist"
    "$L/Preferences/ByHost/$ID.helper.$UUID.plist"
    "$L/Caches/${NAME}Helper/data.bin"
)

for f in "$APP" "${LEFT[@]}" "${KEEP[@]}" "$SYS"; do
    if [[ -e "$f" ]]; then
        skip "$f already exists on this runner"
    fi
done
# Whatever happens below, nothing seeded stays (Trash included).
uninstall_cleanup() {
    pkill -x "$NAME" 2>/dev/null
    sudo -n rm -f "$SYS"
    rm -rf "$APP"
    for f in "${LEFT[@]}" "${KEEP[@]}"; do rm -rf "$f"; done
    rm -rf "$L/Application Support/$ID" "$L/Application Support/$NAME" "$L/Caches/$ID" "$L/Caches/$NAME" \
        "$L/Saved Application State/$ID.savedState" "$L/HTTPStorages/$ID" "$L/WebKit/$ID" "$L/Logs/$NAME" \
        "$L/Application Support/${ID}2" "$L/Caches/${NAME}Helper"
    rm -rf "$TR/$NAME".app* "$TR/$ID"* "$TR/$NAME"* 2>/dev/null
}
trap uninstall_cleanup EXIT
check "build the fake app" mk_app "$APP" "$ID"
SEEDED=()
for f in "${LEFT[@]}" "${KEEP[@]}"; do
    case "$f" in
        *.plist) plist "$f" ;;
        *) blob "$f" 1 ;;
    esac
    if [[ -f "$f" ]]; then
        SEEDED[${#SEEDED[@]}]="$f"
    else
        printf '     skip %s: could not seed it\n' "$f"
    fi
done
seeded() { printf '%s\n' ${SEEDED[@]+"${SEEDED[@]}"} | grep -Fxq "$1"; }
sudo -n mkdir -p "${SYS%/*}" && sudo -n cp "$L/LaunchAgents/$ID.plist" "$SYS"

# 1. Its number in the app list.
check "app list" drive vi 50 <<'EOF'
key 5
key 6
expect App:
key 0
home
key q
EOF
n=$(row_no vi 50 "$NAME( |\$)")
printf '     number: %s\n' "$n"
check "listed" test -n "$n"

# 2. While it runs: refused, nothing collected, in Chinese.
open -g "$APP"
check "fake app runs (lsappinfo)" app_listed "$ID" yes
if [[ -n "$n" ]]; then
    check "refused while running" drive zh 50 <<EOF
key 5
key 6
key $n
expect $NAME 正在运行
key
home
key q
EOF
fi
check "app still there" test -d "$APP"
pkill -x "$NAME" 2>/dev/null
check "fake app quit" app_listed "$ID" no

# 3. Uninstall: everything listed goes to the Trash, in English, through
# Finder (see finder_trash_ok in tests/lib.sh).
need_finder_trash "uninstall"
if [[ -n "$n" ]]; then
    check "uninstall" drive en 78 <<EOF
timeout 150
key 5
key 6
key $n
expect $NAME ·
expect Remove by hand with admin rights
key a
expect To the Trash:
key y
expect Done
key
home
key q
EOF
fi
check "app gone" test ! -e "$APP"
check "app in the Trash" test -d "$TR/$NAME.app"
for f in "${LEFT[@]}"; do
    seeded "$f" || continue
    case "$f" in
        "$L/Preferences/"*|"$L/Cookies/"*|"$L/LaunchAgents/"*) p="$f" ;;
        *) p="${f%/*}" ;;
    esac
    check "gone: ${p#"$L"/}" test ! -e "$p"
done
for f in "${KEEP[@]}"; do
    seeded "$f" || continue
    check "kept: ${f#"$L"/}" test -f "$f"
done
check "kept: $SYS" test -f "$SYS"
check "look-alikes not listed" eval '! has en 78 "$ID\\.helper|${ID}2|${NAME}Helper"'
check "history: uninstall rc 0" eq "$(last_rc K_it_uninstall)" 0

