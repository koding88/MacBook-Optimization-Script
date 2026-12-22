# kind: read
# Displays, without changing one (res and hidpi do that, on CI). The real
# src/jxa/displays.js on a stub of macOS's display calls: for each size it
# lists the rate in use when the size has it, else the highest; setmode.js
# takes 59.94 for a listed 60 when that is the rate in use. Then Change
# resolution on a fake osascript: the size 2.0.0 kept under a display's id is
# offered, and stays when a display with a UUID of its own has that id now.

. tests/fake.sh

# ---------------------------------------------------------------- the list
# One screen at 60 Hz: the first size also has 120 and 59.94, the second has
# no 60. Then the mode setmode.js finds for 1728×1117 at 60 when the screen is
# at 59.94. osascript is the real one, and only the stub answers.
list=$(/usr/bin/osascript -l JavaScript -e '
    function jxa(file, call) {
        var src = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError("src/jxa/" + file, 4, $()));
        return new Function("$", "ObjC", src + "\nreturn " + call)(mac,
            { "import": function () {}, bindFunction: function () {}, unwrap: function (x) { return x; } });
    }
    function arr(a) { return { count: a.length, isNil: function () { return false; }, objectAtIndex: function (i) { return a[i]; } }; }
    function get(i) { return function (m) { return m[i]; }; }
    var modes = [[1728, 1117, 3456, 2234, 120], [1728, 1117, 3456, 2234, 60], [1728, 1117, 3456, 2234, 59.94],
                 [1512, 982, 3024, 1964, 48], [1512, 982, 3024, 1964, 120], [1512, 982, 3024, 1964, 50]];
    var mac = function (x) { return x; };
    mac.NSDictionary = { dictionaryWithObjectForKey: function () {} };
    mac.NSNumber = { numberWithBool: function () {} };
    mac.NSScreen = { screens: arr([{ localizedName: "Panel", deviceDescription: { objectForKey: function () { return 1; } } }]) };
    mac.dlopen = mac.dlsym = function () { return 0; };
    var now = 1;
    mac.CGDisplayCopyDisplayMode = function () { return modes[now]; };
    mac.CGDisplayCopyAllDisplayModes = function () { return arr(modes); };
    mac.CGDisplayModeIsUsableForDesktopGUI = mac.CGDisplayIsBuiltin = function () { return true; };
    mac.CGDisplayCreateUUIDFromDisplayID = function () { return null; };
    ["Width", "Height", "PixelWidth", "PixelHeight", "RefreshRate"].forEach(function (n, i) { mac["CGDisplayModeGet" + n] = get(i); });
    var out = jxa("displays.js", "run();");
    now = 2;
    out + "\n" + jxa("setmode.js", "findMode(1, [1728, 1117, 3456, 2234, 60]);")[4];' 2>&1)
check "at 59.94 Hz a size listed at 60 keeps 59.94" eq "${list##*$'\n'}" 59.94
check "list: the rate in use where a size has it, else its highest" eq "${list%$'\n'*}" "D|1|Panel|1|1728|1117|3456|2234|60|
M|1|1728|1117|3456|2234|60
M|1|1512|982|3024|1964|120"

# ---------------------------------------------------------------- change resolution
# One external display, id 2. $S/cur: its mode; $S/modes: its list; $S/uuid.
export S="$CASE_OUT/disp"; mkdir -p "$S"
fake osascript '
f="$3"; shift 3
cur=$(cat "$S/cur")
case "$f ${1:-}" in
    *"displays.js "*) printf "D|2|OFFICE|0|%s|%s\n" "$cur" "$(cat "$S/uuid")"; sed "s/^/M|2|/" "$S/modes" ;;
    *"setmode.js check") shift 2; m="$*"; if grep -qx "${m// /|}" "$S/modes"; then echo found; else echo missing; fi ;;
    *"setmode.js set")
        echo "$3|$4|$5|$6|$7" > "$S/cur"; echo applied > "$8"
        for (( i = 0; i < 200; i++ )); do [[ -s "$9" ]] && break; sleep 0.02; done
        if [[ "$(cat "$9")" == keep ]]; then echo kept > "$8"; else echo "$cur" > "$S/cur"; echo reverted > "$8"; fi ;;
esac'
OWN=0B0B0B0B-1111-2222-3333-0C0C0C0C0C0C
# HOME, another display, had id 2 when 2.0.0 kept its size from before.
HOME_REC="res.2	1920x1080x3840x2160x60"
# at <cur> <list...>, open <answers>, kept <name>: a display at <cur>, its
# screen, and the records after it. No real waits, and the answers are not
# taken for lines typed too early (rz_run drains those with read -t 1).
out=$(app 'sleep() { command sleep 0.02; }
    read() { [[ "$*" == "-r -t 1 _" ]] && return 1; builtin read "$@"; }
    at() { echo "$1" > "$S/cur"; shift; printf "%s\n" "$@" > "$S/modes"; }
    open() { rz_display 2 <<< "$1"; }
    kept() { sort "$STATE_SAVED" > "$S/$1"; }
    CUR_G=8; CUR_ITEM=K_it_res
    echo '"$OWN"' > "$S/uuid"
    all="3840|2160|3840|2160|60 2560|1440|5120|2880|60 1920|1080|3840|2160|60"

    printf "%s\n" "'"$HOME_REC"'" > "$STATE_SAVED"
    at "1920|1080|3840|2160|60" $all; open 0; kept same
    printf "%s\n" "'"$HOME_REC"'" > "$STATE_SAVED"
    at "3840|2160|3840|2160|60" $all; echo OFFERED; open $'"'2\ny\ny\n\n0'"'; kept keep
    open $'"'r\ny\ny\n\n0'"'; kept undo; cp "$S/cur" "$S/cur.undo"

    printf "%s\n" "'"$HOME_REC"'" > "$STATE_SAVED"
    at "3840|2160|3840|2160|100" "3840|2160|3840|2160|100" "1920|1080|1920|1080|100"
    open $'"'2\ny\ny\n\n0'"'; kept other; open $'"'r\ny\ny\n\n0'"'; kept other.undo

    # No UUID: the id is the only name it has.
    : > "$S/uuid"; at "1920|1080|3840|2160|60" $all
    printf "%s\n" "'"$HOME_REC"'" > "$STATE_SAVED"; open 0; kept noid' < /dev/null)
K="res.${OWN//-/}"
check "id record: kept when the display is at that size" eq "$(cat "$S/same")" "$HOME_REC"
check "id record: offered" eval 'sed -n "/OFFERED/,\$p" <<< "$out" | grep -m 1 "\[r\]" | grep -q "1920×1080 · HiDPI"'
check "id record: a kept size leaves it, and undo goes back to the size offered" \
    eq "$(cat "$S/keep")" "$K	1920x1080x3840x2160x60"$'\n'"$HOME_REC"
check "id record: put back, it is forgotten too, so nothing goes on asking for it" eq "$(cat "$S/undo")@$(cat "$S/cur.undo")" "@1920|1080|3840|2160|60"
check "id record of a size it does not have: its own size is kept" \
    eq "$(cat "$S/other")" "$K	3840x2160x3840x2160x100"$'\n'"$HOME_REC"
check "id record of a size it does not have: its own put back, that record stays" eq "$(cat "$S/other.undo")" "$HOME_REC"
check "no UUID: a record of the size in use is forgotten" eq "$(cat "$S/noid")" ""
