# kind: read
# Interface › Settings profile, on fake commands (tests/fake.sh). Export
# writes this Mac's switches (never the per-host menu bar rows, never a
# value macopt cannot read) to the Desktop, or to macopt's folder when the
# Desktop is refused, and changes nothing; a file that reads back wrong is
# not reported as done. Import, on a second fake Mac, finds the file (a
# name with spaces, an apostrophe, Vietnamese and Chinese; an escape in a
# name never reaches the screen), shows only the rows that differ, changes
# nothing until the user types numbers, then sets exactly those through
# tw_set: original kept, read back, Dock restarted once, History line; u on
# each switch's own screen and Put everything back undo it (the profile
# screen has no u). A file from elsewhere is untrusted: a line it does not
# understand, an unknown or repeated id, a value outside the row's
# allow-list or the narrower range a profile may carry (an original outside
# it still goes back on undo), or not written as macopt writes it (0005), a
# ² for a digit, shell code, a per-host row, a row this macOS cannot use
# and a current value macopt does not understand are each left out; a file
# that is not a profile, too big or unreadable changes nothing. Liquid
# Glass asks the same question as on its own screen. A failed save writes
# nothing.

. tests/fake.sh
D="$CASE_OUT/defaults"
txt() { app "t $1" < /dev/null; }
pf() { app "CUR_G=5; CUR_ITEM=K_it_profile; $1"; }
kept() { awk -F '\t' -v k="$1" '$1 == k { print $2 }' "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null; }
writes() { called '^defaults (-currentHost )?(write|delete)'; }
val() { cat "$D/$1/$2" 2>/dev/null; }
flat() { sed "s/│/ /g" <<< "$1" | tr -s "[:space:]" " "; }   # card borders out
has() { grep -qF -- "$1" <<< "$(flat "$2")"; }
# A Mac's switches: <domain> <key> <value> per line.
mac() {
    rm -rf "${CASE_OUT:?}/defaults"; mkdir -p "$D"
    while read -r d k v; do
        [[ -n "$d" ]] || continue
        mkdir -p "$D/$d"; printf '%s' "$v" > "$D/$d/$k"
    done
}

# As in menubar.sh: a whole domain is printed as defaults does, so the
# screen's one read per domain (tw_snap) is tested too; -currentHost uses
# host:<domain>.
fake defaults '
h=""; [[ "${1:-}" == -currentHost ]] && { h="host:"; shift; }
[[ -z "$h" && "${2:-}" == host:* ]] && {
    if [[ -n "${3:-}" ]]; then echo "The domain/default pair of ($2, $3) does not exist"; else echo "Domain $2 does not exist"; fi >&2
    exit 1; }
d="${CASE_OUT:?}/defaults/$h${2:-}"
case "${1:-}" in
    read)
        if [[ -z "${3:-}" ]]; then
            [[ -d "$d" ]] || exit 1
            echo "{"
            for f in "$d"/*; do [[ -f "$f" ]] && printf "    %s = %s;\n" "${f##*/}" "$(cat "$f")"; done
            echo "}"; exit 0
        fi
        [[ -f "$d/$3" ]] || { echo "The domain/default pair of ($2, $3) does not exist" >&2; exit 1; }
        cat "$d/$3"; echo ;;
    write) mkdir -p "$d"; printf "%s" "${5:-$4}" > "$d/$3" ;;
    delete) [[ -f "$d/${3:-}" ]] || exit 1; rm -f "$d/$3" ;;
    *) exit 1 ;;
esac'

for k in K_it_profile K_it_profile_d K_pf_body K_pf_pick K_pf_im_note K_pf_gl_warn K_pf_w_host; do
    check "$k in en, vi, zh" eq "$(grep -l "^$k=" src/i18n/en.sh src/i18n/vi.sh src/i18n/zh.sh | wc -l | tr -d ' ')" 3
done
check "menu: last row of Interface, no tokens" \
    eq "$(grep '^    "6|' src/menu.sh | tail -1)" '    "6|K_it_profile||K_it_profile_d|screen_profile"'
check "the profile carries every row but the per-host ones" \
    eq "$(app 'pf_ids | wc -l | tr -d " "; printf " "; pf_ids | grep -c "^host\."' < /dev/null)" \
       "$(app 'printf "%s\n" "${TW_ROWS[@]}" | grep -vc "|host:"; printf " 0"' < /dev/null)"

# ---------------------------------------------------------------- Mac A
mac <<'EOF'
com.apple.dock autohide 1
com.apple.dock mineffect genie
com.apple.dock autohide-delay 0.5
com.apple.finder FXDefaultSearchScope SCsp
com.apple.finder ShowPathbar true
com.apple.universalaccess reduceMotion maybe
NSGlobalDomain KeyRepeat 2
host:NSGlobalDomain NSStatusItemSpacing 6
EOF
mkdir -p "$HOME/Desktop"; : > "$CALLS"
out=$(pf 'PLAT_OS=1400; screen_profile' <<< $'0\n')
check "opening the screen wrote and read nothing" eval '! writes && ! called "^defaults"'
check "the screen says what it copies, with the count" \
    eval 'has "$(app "printf \"\$(t K_pf_body)\" \"\$(pf_ids | grep -c .)\"" < /dev/null)" "$out"'
check "no u here: undo is on each switch's screen and R" eval '! grep -qF "$(txt K_tw_o_undo)" <<< "$out"'

: > "$CALLS"
out=$(pf 'PLAT_OS=1400; screen_profile' <<< $'1\n\n0\n')
f=$(ls "$HOME/Desktop"/macopt-profile-*.txt 2>/dev/null | head -1)
check "export: a file on the Desktop" eval '[[ -f "$f" ]]'
check "export: mode 600" eq "$(stat -f %Lp "$f" 2>/dev/null)" 600
check "export: header and the macOS it was made on" eq "$(head -2 "$f" | tr '\n' '|')" "macopt-profile 1|meta os 1400|"
check "export: values as read" eq "$(grep -E '^tw (dock\.(autohide|mineffect|autohide-delay)|finder\.(FXDefaultSearchScope|ShowPathbar)|g\.KeyRepeat|dock\.launchanim) ' "$f" | tr '\n' '|')" \
    "tw dock.autohide 1|tw dock.autohide-delay 0.5|tw dock.mineffect genie|tw dock.launchanim absent|tw finder.ShowPathbar 1|tw finder.FXDefaultSearchScope SCsp|tw g.KeyRepeat 2|"
check "export: no per-host row" eval '! grep -q host "$f"'
check "export: a value not understood is left out" eval '! grep -q "ua.reduceMotion" "$f"'
check "export: only header, meta and tw lines" eq "$(grep -vcE '^(macopt-profile 1|meta os [0-9]+|tw [A-Za-z0-9_.-]+ [A-Za-z0-9_.-]+)$' "$f")" 0
n=$(grep -c '^tw ' "$f")
# Left out on 14: the rows gated off there, and reduceMotion (not understood).
left=$(app 'PLAT_OS=1400; k=1; while read -r i; do tw_ok "$i" || k=$(( k + 1 )); done < <(pf_ids); echo $k' < /dev/null)
check "export: card gives the count and the left-out count" \
    eval 'has "$(printf "$(txt K_pf_ex_ok)" "$n")" "$out" && has "~/Desktop/${f##*/}" "$out" && has "$(printf "$(txt K_pf_ex_left)" "$left")" "$out"'
check "export: changed nothing" eval '! writes && ! called "^killall"'
check "export: history rc 0" eq "$(last_rc K_it_profile)" 0
cp "$f" "$CASE_OUT/a.txt"; rm -f "${CASE_OUT:?}/home/Desktop"/macopt-profile-*.txt

# The Desktop refused: macopt's own folder.
chmod 500 "$HOME/Desktop"
pf 'PLAT_OS=1400; pf_export' <<< $'\n' > /dev/null
chmod 700 "$HOME/Desktop"
check "Desktop refused: saved in macopt's folder" eval 'ls "$MACOPT_STATE_DIR"/macopt-profile-*.txt > /dev/null 2>&1'
out=$(pf 'PLAT_OS=1400; pf_import' <<< $'0\n')
g=$(ls "$MACOPT_STATE_DIR"/macopt-profile-*.txt 2>/dev/null | head -1)
check "Desktop refused: Import lists the file in macopt's folder" eval '[[ -n "$g" ]] && has "${g##*/}" "$out"'
rm -f "${CASE_OUT:?}/state"/macopt-profile-*.txt

# The file read back is not what was meant (its last line lost): not done.
# (file_write is the fake here, so History, written with it too, is not read.)
out=$(pf 'PLAT_OS=1400; file_write() { sed "\$d" > "$1"; }; pf_export' <<< $'\n')
check "read-back differs: not reported as done" \
    eval 'has "$(txt K_failed)" "$out" && ! has "$(txt K_done)" "$out"'
rm -f "${CASE_OUT:?}/home/Desktop"/macopt-profile-*.txt "${CASE_OUT:?}/state"/macopt-profile-*.txt

# A second export in the same minute is a file of its own; so is a second
# diagnostic report. Also in macopt's folder, when the Desktop is refused.
pf 'PLAT_OS=1400
    date() { if [[ "$1" == +%Y%m%d-%H%M ]]; then echo 20260101-1200; else command date "$@"; fi; }
    report_body() { echo report; }
    pf_export; defaults write com.apple.dock autohide -bool 0; pf_export
    screen_report; screen_report
    for f in profile report; do : > "$STATE_DIR/macopt-$f-20260101-1200.txt"; done
    chmod 500 "$HOME/Desktop"; pf_export; screen_report; chmod 700 "$HOME/Desktop"' <<< $'\n\n\n\n\n\n' > /dev/null
four="macopt-profile-20260101-1200-2.txt macopt-profile-20260101-1200.txt macopt-report-20260101-1200-2.txt macopt-report-20260101-1200.txt "
check "twice in a minute: two files each" eq "$(cd "$HOME/Desktop" && LC_ALL=C ls | tr '\n' ' ')" "$four"
check "... and in macopt's folder" eq "$(cd "$MACOPT_STATE_DIR" && LC_ALL=C ls macopt-*.txt | tr '\n' ' ')" "$four"
check "twice in a minute: the first export as it was" eq "$(cd "$HOME/Desktop" && grep -h '^tw dock.autohide ' macopt-profile-20260101-1200{,-2}.txt | tr '\n' ' ')" \
    "tw dock.autohide 1 tw dock.autohide 0 "
rm -f "${CASE_OUT:?}/home/Desktop"/macopt-*.txt "${CASE_OUT:?}/state"/macopt-*.txt

# Nothing readable (defaults refuses everything): no file, said so.
mv "$FAKE/defaults" "$CASE_OUT/defaults.fake"
fake defaults 'echo "defaults: permission denied" >&2; exit 1'
out=$(pf 'pf_export' <<< $'\n')
check "unreadable: no file, said so" eval '! ls "$HOME/Desktop"/macopt-profile-* > /dev/null 2>&1 && has "$(txt K_pf_ex_none)" "$out"'
mv "$CASE_OUT/defaults.fake" "$FAKE/defaults"

# ---------------------------------------------------------------- Mac B
# Another Mac, another home: spaces, an apostrophe, Vietnamese and Chinese.
H2="${CASE_OUT:?}/Người dùng's 设置"
mkdir -p "$H2/Downloads" "$H2/Desktop"
P="$H2/Downloads/macopt-profile Tiến's 配置.txt"
cp "$CASE_OUT/a.txt" "$P"
on2() { pf "HOME=\"$H2\"; PLAT_OS=1400; $1"; }
mac <<'EOF'
com.apple.dock autohide 0
com.apple.dock mineffect scale
com.apple.dock autohide-delay 0.5
com.apple.finder FXDefaultSearchScope SCcf
NSGlobalDomain KeyRepeat 2
EOF
: > "$CALLS"
out=$(on2 'screen_profile' <<< $'2\n0\n0\n')
check "import: the file is listed" eval 'has "Tiến'"'"'s 配置.txt" "$out"'
check "import: listing wrote nothing" eval '! writes'

hn=$(grep -c K_it_profile "$MACOPT_STATE_DIR/history.tsv")
out=$(on2 'screen_profile' <<< $'2\n1\n\n0\n')
check "preview: from the file, made on macOS 14" eval 'has "Tiến'"'"'s 配置.txt" "$out" && has "macOS 14" "$out"'
check "preview: autohide Off → On" eval 'grep -A1 -F "$(txt K_dk_autohide)" <<< "$out" | grep -qF "Off → On"'
check "preview: four rows differ, numbered 1 to 4" eq "$(grep -cE '^  \[[1-9][0-9]*\]  ' <<< "$(sed -n "/From/,/\[0\]/p" <<< "$out")" | tr -d ' ')" 4
check "preview: the same value is not listed" eval '! grep -qF "$(txt K_dk_delay)" <<< "$out"'
check "preview: says how many already match" eval 'grep -qE "^  i Switches already as in the file: [0-9]+\." <<< "$out"'
check "preview: nothing chosen, nothing written (Enter)" eval '! writes && ! called "^killall"'
check "preview: no history line" eq "$(grep -c K_it_profile "$MACOPT_STATE_DIR/history.tsv")" "$hn"

# Only row 1: autohide set, original kept, read back, Dock once.
: > "$CALLS"
out=$(on2 'screen_profile' <<< $'2\n1\n1\n\n0\n')
check "row 1: autohide written true" eq "$(val com.apple.dock autohide)" true
check "row 1: only that row" eq "$(val com.apple.dock mineffect) $(val com.apple.finder FXDefaultSearchScope)" "scale SCcf"
check "row 1: original kept as 0" eq "$(kept tw.dock.autohide)" 0
check "row 1: read back" called '^defaults read com.apple.dock autohide$'
check "row 1: Dock restarted once" eq "$(grep -c '^killall Dock' "$CALLS")" 1
check "row 1: history Apply rc 0" eq "$(awk -F '\t' '$2 == "K_it_profile" { a = $3 "/" $4 } END { print a }' "$MACOPT_STATE_DIR/history.tsv")" "K_act_apply/0"

# a: the rest, each kept for undo.
: > "$CALLS"
pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$P\"" <<< $'a\n\n' > /dev/null
check "a: mineffect, search scope, path bar" \
    eq "$(val com.apple.dock mineffect) $(val com.apple.finder FXDefaultSearchScope) $(val com.apple.finder ShowPathbar)" "genie SCsp true"
check "a: launchanim absent in the file and here: untouched" eval '[[ ! -e "$D/com.apple.dock/launchanim" ]]'
check "a: originals kept" eq "$(kept tw.dock.mineffect) $(kept tw.finder.FXDefaultSearchScope) $(kept tw.finder.ShowPathbar)" "scale SCcf absent"
check "a: Dock and Finder restarted once each" eq "$(grep -c '^killall [^-]' "$CALLS")" 2
out=$(pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$P\"" <<< $'\n')
check "again: nothing left to change" eval 'has "$(txt K_pf_none)" "$out"'

# Put everything back finds them under their own screens, and so does u
# there. u on this screen puts back nothing it has not listed, and never the
# per-host spacing, which no profile touches.
check "Put back plans Dock and Finder" \
    eq "$(app 'ra_plan; printf "%s\n" "${RA_IT[@]}" | grep -cE "^K_it_(dock|finder)$"' < /dev/null)" 2
pf "PLAT_OS=1400; tw_set host.NSStatusItemSpacing 6 > /dev/null" < /dev/null
: > "$CALLS"
pf "PLAT_OS=1400; screen_profile" <<< $'u\n\n0\n' > /dev/null
check "u here: nothing written, every original still kept" \
    eval '! writes && [[ "$(kept tw.dock.mineffect) $(kept tw.host.NSStatusItemSpacing)" == "scale absent" ]]'
pf "CUR_G=5; CUR_ITEM=K_it_dock; PLAT_OS=1400; screen_dock" <<< $'u\n\n0\n' > /dev/null
pf "CUR_G=5; CUR_ITEM=K_it_finder; PLAT_OS=1400; screen_finder" <<< $'u\n\n0\n' > /dev/null
check "u on Dock and Finder: Mac B as it was" \
    eq "$(val com.apple.dock autohide) $(val com.apple.dock mineffect) $(val com.apple.finder FXDefaultSearchScope)" "false scale SCcf"
check "u on Finder: path bar absent again" eval '[[ ! -e "$D/com.apple.finder/ShowPathbar" ]]'
check "u: only the per-host record left" eq "$(cut -f1 "$MACOPT_STATE_DIR/saved.tsv" | tr '\n' ' ')" "tw.host.NSStatusItemSpacing "
check "u: history Undo rc 0 on both screens" eq "$(last_rc K_it_dock) $(last_rc K_it_finder)" "0 0"
pf "PLAT_OS=1400; tw_restore host.NSStatusItemSpacing > /dev/null" < /dev/null

# ---------------------------------------------------------------- untrusted file
B="$H2/Desktop/macopt-profile-bad.txt"
{
    printf 'macopt-profile 1\r\n'
    printf 'meta os 1500\r\n'
    printf '# a comment\n\n'
    printf 'tw dock.autohide 1\r\n'
    printf 'tw dock.autohide 0\n'                          # repeated
    printf 'tw g.KeyRepeat ²\n'                            # not ASCII digits
    printf 'tw g.KeyRepeat 0005\n'                         # -int stores 5
    printf 'tw g.InitialKeyRepeat 99999\n'                 # outside 0 300
    printf 'tw dock.autohide-delay $(touch %s)\n' "$CASE_OUT/pwned"
    printf 'tw dock.show-recents `touch %s`\n' "$CASE_OUT/pwned"
    printf 'tw dock.mineffect evil\n'                      # not allowed
    printf 'tw nosuch.switch 1\n'                          # unknown
    printf 'tw host.NSStatusItemSpacing 8\n'               # per host
    printf 'tw wm.EnableTilingByEdgeDrag 0\n'              # needs 15
    printf 'tw finder.ShowStatusBar 1\n'                   # current not understood
    printf 'tw dock.launchanim\n'                          # no value
    printf '\033[2Jtw dock.launchanim 0\n'                 # escape
    printf 'tw dock.show-recents 0'                        # no newline at the end
} > "$B"
printf 'maybe' > "$D/com.apple.finder/ShowStatusBar" 2>/dev/null || { mkdir -p "$D/com.apple.finder"; printf 'maybe' > "$D/com.apple.finder/ShowStatusBar"; }
rm -f "${CASE_OUT:?}/state/saved.tsv"; : > "$CALLS"
out=$(pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$B\"" <<< $'\n')
check "bad: made on macOS 15 (CRLF read)" eval 'has "macOS 15" "$out"'
check "bad: two rows to change (autohide, show-recents)" eq "$(grep -cE '^  \[[1-9][0-9]*\]  ' <<< "$out" | tr -d ' ')" 2
check "bad: the last line without a newline is read" eval 'has "$(txt K_dk_recents)" "$out"'
check "bad: per host left out, said why" eval 'grep -A1 -F "$(txt K_wn_mb_space)" <<< "$out" | grep -qF "$(txt K_pf_w_host)"'
check "bad: value not allowed, said why" eval 'grep -A1 -F "$(txt K_dk_min)" <<< "$out" | grep -qF "$(txt K_pf_w_value)"'
check "bad: 99999 key delay not allowed" eval 'grep -A1 -F "$(txt K_fd_delay)" <<< "$out" | grep -qF "$(txt K_pf_w_value)"'
check "bad: 0005 key repeat not allowed" eval 'grep -A1 -F "$(txt K_fd_repeat)" <<< "$out" | grep -qF "$(txt K_pf_w_value)"'
check "bad: tiling on 14, Needs macOS 15+" eval 'grep -A1 -F "$(txt K_wn_edge)" <<< "$out" | grep -qF "Needs macOS 15+"'
check "bad: current value not understood" eval 'grep -A1 -F "$(txt K_fd_status)" <<< "$out" | grep -qF "$(txt K_pf_w_cur)"'
check "bad: 7 lines not understood, counted" eval 'has "$(printf "$(txt K_pf_bad)" 7)" "$out"'
check "bad: no escape from the file on screen" eval '! grep -q $'"'"'\033\\[2J'"'"' <<< "$out"'
check "bad: shell code never ran" eval '[[ ! -e "$CASE_OUT/pwned" ]]'
check "bad: nothing written" eval '! writes'
: > "$CALLS"
pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$B\"" <<< $'a\n\n' > /dev/null
check "bad, a: autohide and show-recents only" eq "$(val com.apple.dock autohide) $(val com.apple.dock show-recents)" "true false"
check "bad, a: no per-host write" eval '! called "^defaults -currentHost (write|delete)"'
check "bad, a: key repeat, effect and tiling untouched" \
    eval '[[ "$(val NSGlobalDomain KeyRepeat)" == 2 && "$(val com.apple.dock mineffect)" == scale && ! -e "$D/com.apple.WindowManager/EnableTilingByEdgeDrag" ]]'
check "bad, a: written rows kept for undo" eq "$(kept tw.dock.autohide) $(kept tw.dock.show-recents)" "0 absent"
check "bad, a: shell code never ran" eval '[[ ! -e "$CASE_OUT/pwned" ]]'

# ---------------------------------------------------------------- range
# A value tw_valid takes for an original but a profile may not carry (a
# file from anywhere): a Dock that waits 300,000 years, an hour-long show
# time, no delay before a key repeats, a repeat faster than System Settings
# offers. A value inside the range still imports; an original outside it
# still goes back on undo, and Export leaves it out.
mac <<'EOF'
com.apple.dock autohide-delay 0.5
NSGlobalDomain KeyRepeat 6
EOF
X="$CASE_OUT/range.txt"
printf 'macopt-profile 1\ntw dock.autohide-delay 9999999999999.9\ntw dock.autohide-time-modifier 86400\ntw g.InitialKeyRepeat 0\ntw g.KeyRepeat 1\ntw dock.expose-animation-duration 0.5\n' > "$X"
rm -f "${CASE_OUT:?}/state/saved.tsv"; : > "$CALLS"
out=$(pf "PLAT_OS=1400; pf_apply \"$X\"" <<< $'\n')
for k in K_dk_delay K_dk_speed K_fd_delay K_fd_repeat; do
    check "range: $k from the file not allowed" eval 'grep -A1 -F "$(txt $k)" <<< "$out" | grep -qF "$(txt K_pf_w_value)"'
done
check "range: one row to change (Mission Control 0.5)" eq "$(grep -cE '^  \[[1-9][0-9]*\]  ' <<< "$out" | tr -d ' ')" 1
pf "PLAT_OS=1400; pf_apply \"$X\"" <<< $'a\n\n' > /dev/null
check "range, a: only the duration in range written" \
    eq "$(val com.apple.dock expose-animation-duration) $(val com.apple.dock autohide-delay) $(val NSGlobalDomain KeyRepeat)" "0.5 0.5 6"
check "range, a: no value outside the range written" eval '! called "^defaults write .*(autohide|KeyRepeat)"'
# The write path checks too, not only the preview.
: > "$CALLS"
pf "PLAT_OS=1400; tw_run to dock.autohide-delay=9999999999999.9 g.InitialKeyRepeat=0" <<< $'\n' > /dev/null
check "range: tw_steps to refuses them as well" eval '! writes && [[ "$(last_rc K_it_profile)" != 0 ]]'
# An original outside the range (a Dock hidden behind a long delay, a
# repeat set faster by hand) is still kept and put back.
mac <<'EOF'
com.apple.dock autohide-delay 1000
NSGlobalDomain KeyRepeat 1
EOF
rm -f "${CASE_OUT:?}/state/saved.tsv"
pf "PLAT_OS=1400; tw_run set dock.autohide-delay g.KeyRepeat" <<< $'\n' > /dev/null
check "range: originals 1000 and 1 kept" eq "$(kept tw.dock.autohide-delay) $(kept tw.g.KeyRepeat)" "1000 1"
check "range: macopt's values written" eq "$(val com.apple.dock autohide-delay) $(val NSGlobalDomain KeyRepeat)" "0 2"
pf "PLAT_OS=1400; tw_run restore dock.autohide-delay g.KeyRepeat" <<< $'\n' > /dev/null
check "range: undo puts 1000 and 1 back" eq "$(val com.apple.dock autohide-delay) $(val NSGlobalDomain KeyRepeat)" "1000 1"
pf 'PLAT_OS=1400; pf_export' <<< $'\n' > /dev/null
g=$(ls "$HOME/Desktop"/macopt-profile-*.txt 2>/dev/null | head -1)
check "range: Export leaves 1000 and 1 out" eval '[[ -f "$g" ]] && ! grep -qE "^tw (dock\.autohide-delay|g\.KeyRepeat) " "$g"'
rm -f "${CASE_OUT:?}/home/Desktop"/macopt-profile-*.txt "${CASE_OUT:?}/state/saved.tsv"

# Not a profile, too big, unreadable: nothing changes.
rm -f "${CASE_OUT:?}/state/saved.tsv"
printf 'tw dock.autohide 0\n' > "$CASE_OUT/nohead.txt"
{ printf 'macopt-profile 2\n'; printf 'tw dock.autohide 0\n'; } > "$CASE_OUT/v2.txt"
{ printf 'macopt-profile 1\n'; head -c 70000 /dev/zero | tr '\0' '#'; } > "$CASE_OUT/big.txt"
cp "$CASE_OUT/a.txt" "$CASE_OUT/locked.txt"; chmod 000 "$CASE_OUT/locked.txt"
: > "$CALLS"
for x in nohead v2 big; do
    out=$(pf "pf_apply \"$CASE_OUT/$x.txt\"" <<< $'\n')
    check "$x: not a profile, said so" eval 'has "$(txt K_pf_e_fmt)" "$out"'
done
out=$(pf "pf_apply \"$CASE_OUT/locked.txt\"" <<< $'\n')
chmod 600 "$CASE_OUT/locked.txt"
check "unreadable: said so" eval 'has "$(txt K_pf_e_read)" "$out"'
check "none of them wrote anything" eval '! writes'

# No profile anywhere.
out=$(pf "HOME=\"$CASE_OUT/empty\"; STATE_DIR=\"$CASE_OUT/empty\"; pf_import" <<< $'\n')
check "no file: said where to put one" eval 'has "$(txt K_pf_im_nofile)" "$out"'

# Nothing to change: the closing line follows the real counts.
mac <<'EOF'
com.apple.dock autohide 1
com.apple.screencapture type JPG
EOF
printf 'macopt-profile 1\n' > "$CASE_OUT/hdr.txt"
printf 'macopt-profile 1\ntw dock.autohide 1\ntw shot.type jpg\nbad line\n' > "$CASE_OUT/one.txt"
out=$(pf "PLAT_OS=1400; pf_apply \"$CASE_OUT/hdr.txt\"" <<< $'\n')
check "header only: no switch in it, nothing said to be listed" \
    eval 'has "$(txt K_pf_empty)" "$out" && ! has "$(txt K_pf_none_left)" "$out"'
out=$(pf "PLAT_OS=1400; pf_apply \"$CASE_OUT/one.txt\"" <<< $'\n')
check "two rows as here (JPG is jpg), one bad line: matches" \
    eval 'has "$(txt K_pf_none)" "$out" && ! has "$(txt K_pf_none_left)" "$out"'

# The save for undo fails: nothing is written, rc 1.
mac <<'EOF'
com.apple.dock autohide 0
EOF
printf 'x\ty\n' > "$MACOPT_STATE_DIR/saved.tsv"; chmod 000 "$MACOPT_STATE_DIR/saved.tsv"; : > "$CALLS"
out=$(pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$P\"" <<< $'a\n\n')
chmod 600 "$MACOPT_STATE_DIR/saved.tsv"
check "failed save: said so, nothing written" eval 'has "$(txt K_tw_e_save)" "$out" && ! writes'
check "failed save: history rc 1" eq "$(last_rc K_it_profile)" 1
rm -f "${CASE_OUT:?}/state/saved.tsv"

# Liquid Glass: on 26 the same warning and question as its own screen.
printf 'macopt-profile 1\ntw g.com.apple.SwiftUI.DisableSolarium 1\n' > "$CASE_OUT/glass.txt"
: > "$CALLS"
out=$(pf "PLAT_OS=1302; pf_apply \"$CASE_OUT/glass.txt\"" <<< $'\n')
check "glass on 13.2: left out, Needs macOS 26+" eval 'grep -A1 -F "$(txt K_gl_flag)" <<< "$out" | grep -qF "Needs macOS 26+"'
out=$(pf "PLAT_OS=2600; pf_apply \"$CASE_OUT/glass.txt\"" <<< $'1\nn\n\n')
check "glass on 26: warned before the question" eval 'has "$(txt K_pf_gl_warn)" "$out" && has "$(txt K_confirm)" "$out"'
check "glass on 26: n writes nothing" eval '! writes && [[ ! -e "$D/NSGlobalDomain/com.apple.SwiftUI.DisableSolarium" ]]'
pf "PLAT_OS=2600; pf_apply \"$CASE_OUT/glass.txt\"" <<< $'1\ny\n\n' > /dev/null
check "glass on 26: y sets it, kept for undo" \
    eq "$(val NSGlobalDomain com.apple.SwiftUI.DisableSolarium) $(kept tw.g.com.apple.SwiftUI.DisableSolarium)" "true absent"

# A pick outside the list changes nothing and asks again.
mac <<'EOF'
com.apple.dock autohide 0
EOF
rm -f "${CASE_OUT:?}/state/saved.tsv"; : > "$CALLS"
out=$(pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$P\"" <<< $'9\n*\n0\n')
check "bad pick: asked again, nothing written" eval 'has "$(txt K_jk_bad)" "$out" && ! writes'

# defaults refuses every read: nothing is said to match, nothing written.
mv "$FAKE/defaults" "$CASE_OUT/defaults.fake"
fake defaults 'echo "defaults: permission denied" >&2; exit 1'
: > "$CALLS"
out=$(pf "HOME=\"$H2\"; PLAT_OS=1400; pf_apply \"$P\"" <<< $'\n')
check "unreadable here: rows left out, never \"matches\"" \
    eval 'has "$(txt K_pf_none_left)" "$out" && ! has "$(txt K_pf_none)" "$out" && grep -qF "$(txt K_pf_w_cur)" <<< "$out"'
check "unreadable here: nothing written" eval '! writes'
mv "$CASE_OUT/defaults.fake" "$FAKE/defaults"

# macOS refuses one write in the batch (Reduce motion without Full Disk
# Access): that row fails and keeps no record, the Dock row is done and kept.
cp "$FAKE/defaults" "$CASE_OUT/defaults.real"
fake defaults '[[ "${1:-}" == write && "${2:-}" == com.apple.universalaccess ]] && { echo "Could not write domain com.apple.universalaccess" >&2; exit 1; }
exec "$CASE_OUT/defaults.real" "$@"'
mac <<'EOF2'
com.apple.dock autohide 0
EOF2
printf 'macopt-profile 1\ntw ua.reduceMotion 1\ntw dock.autohide 1\n' > "$CASE_OUT/ua.txt"
rm -f "${CASE_OUT:?}/state/saved.tsv"; : > "$CALLS"
out=$(pf "PLAT_OS=1400; pf_apply \"$CASE_OUT/ua.txt\"" <<< $'a\n\n')
check "refused write: said what to do" eval 'has "$(txt K_an_ua_fail)" "$out"'
check "refused write: history rc 1" eq "$(last_rc K_it_profile)" 1
check "refused write: reduceMotion unchanged, no record" \
    eval '[[ ! -e "$D/com.apple.universalaccess/reduceMotion" && -z "$(kept tw.ua.reduceMotion)" ]]'
check "refused write: the Dock row done and kept" eq "$(val com.apple.dock autohide) $(kept tw.dock.autohide)" "true 0"
mv "$CASE_OUT/defaults.real" "$FAKE/defaults"

# A folder the terminal may not list is named; the others are still read.
# A file name with an escape is listed without it.
E="$H2/Desktop/macopt-profile-"$'\033[2J'"x.txt"
cp "$CASE_OUT/a.txt" "$E"
chmod 000 "$H2/Downloads"
out=$(pf "HOME=\"$H2\"; pf_import" <<< $'0\n')
chmod 755 "$H2/Downloads"
rm -f "$E"
check "denied Downloads: named" eval 'has "$(printf "$(txt K_pf_denied)" "~/Downloads")" "$out"'
check "denied Downloads: the Desktop file still listed" eval 'has "macopt-profile-bad.txt" "$out"'
check "escape in a file name: listed without it" \
    eval 'has "macopt-profile-[2Jx.txt" "$out" && ! grep -q $'"'"'\033\\[2J'"'"' <<< "$out"'

# Intel: the same import works (the switches do not depend on the chip).
mac <<'EOF2'
com.apple.dock autohide 0
EOF2
rm -f "${CASE_OUT:?}/state/saved.tsv"; : > "$CALLS"
pf "HOME=\"$H2\"; PLAT_ARCH=intel; PLAT_OS=1500; pf_apply \"$P\"" <<< $'1\n\n' > /dev/null
check "Intel on 15: row 1 set and kept" eq "$(val com.apple.dock autohide) $(kept tw.dock.autohide)" "true 0"
