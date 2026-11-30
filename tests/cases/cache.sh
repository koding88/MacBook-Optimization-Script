# kind: write
# Cleanup › App caches: seed fake caches in ~/Library/Caches, delete two of
# them through the TUI, then check that exactly those were emptied and that
# the others, macOS's and those of a running app, were left alone.

C="$HOME/Library/Caches"
A=com.example.macopttest.a          # 12 MB, picked
B=com.example.macopttest.b          # 6 MB, listed, not picked
P=macopttest-plain                  # 5 MB, plain name, no owner: picked
K=com.apple.macopttest              # 4 MB, macOS's: not numbered
R=com.example.macopttest.run        # 4 MB, its app runs: not numbered
H=com.example.macopttest.run.ShipIt # 4 MB, helper of the running app
BUILD="$HOME/macopttest-build"
APP="$BUILD/MacoptTestRun.app"

# scr <lang> <cols> — the last drive's screen, colours stripped
scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }

# row_no <lang> <cols> <regex> — the number shown before the first row that matches
row_no() { scr "$1" "$2" | sed -nE "s#^ +([0-9]+) +$3.*#\1#p" | head -n 1; }

# has <lang> <cols> <regex> — the last drive's screen has a line that matches
has() { scr "$1" "$2" | grep -Eq "$3"; }

blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }

files() { find "$1" -type f 2>/dev/null | sort | tr '\n' ' '; }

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

# app_listed <bundle id> <yes|no> — wait up to 20 s for lsappinfo to agree
app_listed() {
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

for d in "$A" "$B" "$P" "$K" "$R" "$H"; do
    if [[ -e "$C/$d" ]]; then
        printf 'skip %s already exists on this runner\n' "$C/$d"
        exit 0
    fi
done
blob "$C/$A/data.bin" 8
blob "$C/$A/sub/more.bin" 4
blob "$C/$B/data.bin" 6
blob "$C/$P/data.bin" 5
blob "$C/$K/data.bin" 4
blob "$C/$R/data.bin" 4
blob "$C/$H/data.bin" 4
b_files=$(files "$C/$B"); k_files=$(files "$C/$K")

check "build the fake app" mk_app "$APP" "$R"
open -g "$APP"
check "fake app runs (lsappinfo)" app_listed "$R" yes

# 1. The list: what is numbered and what is not; a wrong answer changes nothing.
check "list" drive en 78 <<'EOF'
key 5
key 2
expect Total
key x
expect Not a valid choice
key 0
home
key q
EOF
na=$(row_no en 78 'com\.example\.macopttest\.a ')
nb=$(row_no en 78 'com\.example\.macopttest\.b ')
np=$(row_no en 78 'macopttest-plain ')
printf '     numbers: a=%s b=%s plain=%s\n' "$na" "$nb" "$np"
check "A numbered" test -n "$na"
check "B numbered" test -n "$nb"
check "plain name numbered" test -n "$np"
check "com.apple.* not numbered" test -z "$(row_no en 78 'com\.apple\.macopttest ')"
check "com.apple.*: macOS manages it" has en 78 'com\.apple\.macopttest .*macOS manages it'
check "running app's cache not numbered" test -z "$(row_no en 78 'com\.example\.macopttest\.run ')"
check "running app's cache: in use" has en 78 'com\.example\.macopttest\.run .*in use, close it first'
check "helper of the running app: in use" has en 78 'com\.example\.macopttest\.run\.Shi.*in use, close it first'
check "nothing changed by the list" eq "$(files "$C/$A" | wc -w | tr -d ' ')" 2

# 2. Delete A and the plain-named one, in Vietnamese at 50 columns.
if [[ -n "$na" && -n "$np" ]]; then
    check "delete two" drive vi 50 <<EOF
key 5
key 2
key $na $np
expect Sẽ bị xóa hẳn
expect com\.example\.macopttest\.a ·
expect macopttest-plain ·
expect 2 mục, tổng
expect Có 1 mục không thuộc
key y
expect Hoàn tất
key
home
key q
EOF
fi
check "A: folder kept" test -d "$C/$A"
check "A: emptied" eq "$(find "$C/$A" -mindepth 1 | wc -l | tr -d ' ')" 0
check "plain: folder kept" test -d "$C/$P"
check "plain: emptied" eq "$(find "$C/$P" -mindepth 1 | wc -l | tr -d ' ')" 0
check "B untouched" eq "$(files "$C/$B")" "$b_files"
check "com.apple.* untouched" eq "$(files "$C/$K")" "$k_files"
check "running app's cache untouched" test -f "$C/$R/data.bin"
check "helper's cache untouched" test -f "$C/$H/data.bin"
check "history: delete rc 0" eq "$(last_rc K_it_cache)" 0

pkill -x MacoptTestRun 2>/dev/null
app_listed "$R" no || true
rm -rf "${C:?}/$A" "${C:?}/$B" "${C:?}/$P" "${C:?}/$K" "${C:?}/$R" "${C:?}/$H" "$BUILD"
