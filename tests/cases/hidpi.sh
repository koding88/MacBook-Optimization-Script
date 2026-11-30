# kind: write
# Displays › HiDPI on external displays (experimental): write the override
# file for the first external display, check it (path, owner, plutil -lint,
# contents), remove it, check it is gone.

list=$(osascript -l JavaScript src/jxa/setmode.js list 2>/dev/null)
printf '%s\n' "$list" | sed 's/^/     /'
# The first external display, and its row number: hd_collect keeps one row
# per vendor/product/built-in triple, in this order.
read -r num v p nw nh <<< "$(awk -F'|' '$1 == "X" {
    k = $4 ":" $5 ":" $3
    if (!(k in seen)) { seen[k] = ++n; if ($3 == 0 && !f) { f = n; print n, $4, $5, $6, $7 } }
}' <<< "$list")"

if [[ -z "$num" ]]; then
    check "no external display: the screen says so" drive en 78 <<'EOF'
timeout 45
key 9
key 3
expect No external display is connected
key
home
key q
EOF
    printf 'skip no external display (setmode.js list: built-in only)\n'
    exit $(( FAILS > 0 ))
fi

vdir="/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-$(printf %x "$v")"
f="$vdir/DisplayProductID-$(printf %x "$p")"
sysf="/System/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-$(printf %x "$v")/DisplayProductID-$(printf %x "$p")"
printf '     display row %s: vendor %s product %s, %s×%s px; file %s\n' "$num" "$v" "$p" "$nw" "$nh" "$f"
check "no file before" eq "$([[ -e "$f" || -L "$f" ]] && printf exists)" ""
if [[ -e "$sysf" ]]; then
    check "macOS's own file: the screen says so" drive en 78 <<'EOF'
timeout 45
key 9
key 3
expect macOS has its own file
home
key q
EOF
    printf 'skip macOS has its own override for this display: %s\n' "$sysf"
    exit $(( FAILS > 0 ))
fi
vdir_before=no
[[ -e "$vdir" ]] && vdir_before=yes

# entries_ok — every size is a pair (w×h, then 2w×2h), flags 1 and 0x200000,
# smaller than the panel, more than half of it, and the panel's shape
entries_ok() {
    python3 - "$f" "$nw" "$nh" <<'PY'
import plistlib, struct, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
nw, nh = int(sys.argv[2]), int(sys.argv[3])
e = [struct.unpack('>4I', x) for x in d['scale-resolutions']]
ok = len(e) >= 2 and len(e) % 2 == 0
for a, b in zip(e[0::2], e[1::2]):
    print('     %d×%d, %d×%d, flags %#x %#x' % (a[0], a[1], b[0], b[1], a[3], b[3]))
    ok = ok and a[2:] == (1, 0x200000) and b[2:] == (1, 0x200000) \
        and b[0] == 2 * a[0] and b[1] == 2 * a[1] \
        and a[0] < nw and 2 * a[0] > nw and a[0] * nh == a[1] * nw
sys.exit(0 if ok else 1)
PY
}
pb() { /usr/libexec/PlistBuddy -c "Print :$1" "$f" 2>/dev/null; }

# A display without IDs (0:0, the runners' virtual one) gets an extra warning
# before the confirmation; one with real IDs does not.
noid="reports no maker or model ID"
noid_step="expect Experimental: on some Macs"
(( v == 0 && p == 0 )) && noid_step="expect $noid"
check "write" drive en 78 <<EOF
timeout 45
key 9
key 3
key $num
expect Type the numbers of the sizes
key a
$noid_step
key y
expect Last check
key y
expect Done
key
expect file made by macopt
home
key q
EOF
if (( v != 0 || p != 0 )); then
    check "no ID warning for a display with IDs" eq \
        "$(sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$CASE_OUT/drive$DRIVE_N.en.78.log" | grep -ac "$noid")" 0
fi
check "file written" test -f "$f"
check "plutil -lint" plutil -lint -s "$f"
check "root:wheel 644" eq "$(stat -f '%Su:%Sg %Lp' "$f" 2>/dev/null)" "root:wheel 644"
check "DisplayVendorID" eq "$(pb DisplayVendorID)" "$v"
check "DisplayProductID" eq "$(pb DisplayProductID)" "$p"
check "DisplayProductName" eq "$(pb DisplayProductName)" "macopt HiDPI"
check "scale-resolutions" entries_ok
check "history: write rc 0" eq "$(last_rc K_it_hidpi)" 0

check "remove" drive zh 50 <<EOF
timeout 45
key 9
key 3
key $num
key y
expect 完成
key
home
key q
EOF
check "file gone" eq "$([[ -e "$f" || -L "$f" ]] && printf exists)" ""
if [[ "$vdir_before" == no ]]; then
    check "vendor folder macopt made is gone" eq "$([[ -e "$vdir" ]] && printf exists)" ""
fi
check "history: remove rc 0" eq "$(last_rc K_it_hidpi)" 0
