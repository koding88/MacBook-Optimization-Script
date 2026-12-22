# kind: read
# Interface › Finder, screenshots, keys (part Typing) and Interface ›
# Windows, Mission Control, on fake commands (tests/fake.sh): a typing switch
# is set and put back with nothing restarted; a Mission Control switch
# restarts the Dock; a tiling switch says to log out when nothing shows; the
# rows are greyed below macOS 15 (15.1 for the top edge, 11 for grouping) and
# typing their number changes nothing; a value macopt does not understand, a
# save that fails and a write that fails change nothing and keep no record;
# Put everything back finds both screens; no row is recommended. A switch a
# configuration profile sets too says so on its card.

. tests/fake.sh
# The stock fake lists file names for a whole domain, which no macOS does;
# this one prints it as defaults does (4 spaces in, "key = value;"), so the
# screens' one read per domain (tw_snap) gives the state they show. Writes
# as the stock fake (a bool stored as 1 or 0).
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
    write)
        mkdir -p "$d"
        case "$4:${5:-}" in
            -bool:true|-bool:YES|-bool:1) v=1 ;;
            -bool:*) v=0 ;;
            *) v="${5:-$4}" ;;
        esac
        printf "%s" "$v" > "$d/$3" ;;
    delete) [[ -f "$d/${3:-}" ]] || exit 1; rm -f "$d/$3" ;;
    *) exit 1 ;;
esac'
G="$CASE_OUT/defaults/NSGlobalDomain"
D="$CASE_OUT/defaults/com.apple.dock"
WM="$CASE_OUT/defaults/com.apple.WindowManager"
txt() { app "t $1" < /dev/null; }
fd() { app "CUR_G=5; CUR_ITEM=K_it_finder; $1"; }
wn() { app "CUR_G=5; CUR_ITEM=K_it_windows; $1"; }
kept() { awk -F '\t' -v k="$1" '$1 == k { print $2 }' "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null; }
writes() { called '^defaults (write|delete)'; }

# Every label and section title the new rows show exists in all three languages.
for k in K_tx_quote K_tx_dash K_tx_spell K_tx_caps K_tx_period K_tx_note K_tw_p_text \
    K_wn_edge K_wn_top K_wn_alt K_wn_margins K_wn_group K_wn_mru K_wn_body K_wn_note \
    K_it_windows K_it_windows_d; do
    check "$k in en, vi, zh" eq "$(grep -l "^$k=" src/i18n/en.sh src/i18n/vi.sh src/i18n/zh.sh | wc -l | tr -d ' ')" 3
done
check "the typing rows are the Finder screen's last five" \
    eq "$(app 'tw_ids finder shot kb text | tail -5 | tr "\n" " "' < /dev/null)" \
    "g.NSAutomaticQuoteSubstitutionEnabled g.NSAutomaticDashSubstitutionEnabled g.NSAutomaticSpellingCorrectionEnabled g.NSAutomaticCapitalizationEnabled g.NSAutomaticPeriodSubstitutionEnabled "
check "no typing or window row is recommended" eq "$(app 'printf "%s\n" "${TW_REC[@]}"' < /dev/null | grep -cE '^(wm\.|dock\.(mru|expose-group)|g\.NSAutomatic[A-Z][a-z]+(Substitution|Correction|Capitalization))')" 0

# Opening the screens writes nothing; the Windows screen has no r line.
: > "$CALLS"
out=$(fd screen_finder <<< $'0\n')
check "Finder screen lists Typing" eval 'grep -qF "$(txt K_tw_p_text)" <<< "$out" && grep -qF "$(txt K_tx_quote)" <<< "$out"'
check "Finder screen keeps its r line" eval 'grep -qF "$(txt K_tw_o_rec)" <<< "$out"'
check "Finder screen: the typing note" eval 'tr -s "[:space:]" " " <<< "$out" | grep -qF "$(txt K_tx_note)"'   # wrapped
out=$(wn screen_windows <<< $'0\n')
check "Windows screen lists its rows" eval 'grep -qF "$(txt K_wn_margins)" <<< "$out" && grep -qF "$(txt K_wn_mru)" <<< "$out"'
check "Windows screen: no r line" eval '! grep -qF "$(txt K_tw_o_rec)" <<< "$out"'
check "Windows screen: the margins note" eval 'grep -qF "small gap" <<< "$out"'
check "opening the screens wrote nothing" eval '! writes && ! called "^killall"'

# Each switch writes the key macOS reads, under the name written here
# rather than the one in TW_ROWS, and undo deletes it again. Each typing row
# says to reopen the apps on its card.
KEYS=(
    "g.NSAutomaticQuoteSubstitutionEnabled|NSGlobalDomain|NSAutomaticQuoteSubstitutionEnabled|0"
    "g.NSAutomaticDashSubstitutionEnabled|NSGlobalDomain|NSAutomaticDashSubstitutionEnabled|0"
    "g.NSAutomaticSpellingCorrectionEnabled|NSGlobalDomain|NSAutomaticSpellingCorrectionEnabled|0"
    "g.NSAutomaticCapitalizationEnabled|NSGlobalDomain|NSAutomaticCapitalizationEnabled|0"
    "g.NSAutomaticPeriodSubstitutionEnabled|NSGlobalDomain|NSAutomaticPeriodSubstitutionEnabled|0"
    "wm.EnableTilingByEdgeDrag|com.apple.WindowManager|EnableTilingByEdgeDrag|0"
    "wm.EnableTopTilingByEdgeDrag|com.apple.WindowManager|EnableTopTilingByEdgeDrag|0"
    "wm.EnableTilingOptionAccelerator|com.apple.WindowManager|EnableTilingOptionAccelerator|0"
    "wm.EnableTiledWindowMargins|com.apple.WindowManager|EnableTiledWindowMargins|0"
    "dock.expose-group-apps|com.apple.dock|expose-group-apps|1"
    "dock.mru-spaces|com.apple.dock|mru-spaces|0"
)
for r in "${KEYS[@]}"; do
    IFS='|' read -r id dom key want <<< "$r"
    if [[ "$id" == g.* ]]; then
        out=$(fd "PLAT_OS=2700; tw_run set $id" <<< $'\n')
        check "$key: card says reopen the apps" eval 'grep -qF "$(txt K_tw_n_apps)" <<< "$out"'
    else
        app "PLAT_OS=2700; tw_set $id" < /dev/null > /dev/null
    fi
    check "$key: written as $want" eq "$(cat "$CASE_OUT/defaults/$dom/$key" 2>/dev/null)" "$want"
    app "PLAT_OS=2700; tw_restore $id" < /dev/null > /dev/null
    check "$key: undo deletes it" eval '[[ ! -e "$CASE_OUT/defaults/$dom/$key" ]] && [[ -z "$(kept tw.$id)" ]]'
done
check "the table covers every new row" eq "$(app 'tw_ids text windows | wc -l | tr -d " "' < /dev/null)" "${#KEYS[@]}"

# Smart quotes (row 14): never set, so the original is "absent".
row() { grep -F "$(txt "$1")" <<< "$2"; }   # the screen line of a label
out=$(fd screen_finder <<< $'0\n')
check "smart quotes not set: no ✓ yet" eval '! row K_tx_quote "$out" | grep -qF "✓"'
out=$(fd screen_finder <<< $'14\n\n0\n')
check "smart quotes written as false" eq "$(cat "$G/NSAutomaticQuoteSubstitutionEnabled")" 0
check "original kept for undo: absent" eq "$(kept tw.g.NSAutomaticQuoteSubstitutionEnabled)" absent
check "card: reopen the apps" eval 'grep -qF "$(txt K_tw_n_apps)" <<< "$out"'
out=$(fd screen_finder <<< $'0\n')
check "smart quotes: the row now says ✓ (read from the whole domain)" eval 'row K_tx_quote "$out" | grep -qF "✓"'
check "typing: nothing restarted" eval '! called "^killall"'
check "history: Finder item, rc 0" eq "$(last_rc K_it_finder)" 0
fd 'tw_run restore g.NSAutomaticQuoteSubstitutionEnabled' <<< $'\n' > /dev/null
check "undo: the key is deleted again" eval '[[ ! -e "$G/NSAutomaticQuoteSubstitutionEnabled" ]]'
check "undo: no record left" eq "$(kept tw.g.NSAutomaticQuoteSubstitutionEnabled)" ""

# Capitalization already on (a stored 1, as one Mac on 13.2 had it): kept as 1.
mkdir -p "$G"; printf 1 > "$G/NSAutomaticCapitalizationEnabled"
fd 'tw_run set g.NSAutomaticCapitalizationEnabled' <<< $'\n' > /dev/null
check "capitalization off" eq "$(cat "$G/NSAutomaticCapitalizationEnabled")" 0
check "capitalization: 1 kept" eq "$(kept tw.g.NSAutomaticCapitalizationEnabled)" 1
fd 'tw_run restore g.NSAutomaticCapitalizationEnabled' <<< $'\n' > /dev/null
check "capitalization: 1 back" eq "$(cat "$G/NSAutomaticCapitalizationEnabled")" 1

# A configuration profile also sets two of three switches, one in the file
# macOS keeps for every user, one in this user's: the card names those two,
# after the undo and when a switch failed as well, and so does the .DS_Store
# screen. A file that is no plist names nothing.
M="$CASE_OUT/managed"; mkdir -p "$M/$(id -un)"
managed() { printf '<plist version="1.0"><dict><key>%s</key><true/></dict></plist>\n' "$2" > "$M/$1.plist"; }
managed com.apple.dock mru-spaces
managed "$(id -un)/.GlobalPreferences" NSAutomaticQuoteSubstitutionEnabled
managed com.apple.desktopservices DSDontWriteNetworkStores
printf 'ShowPathbar\n' > "$M/com.apple.finder.plist"
three="g.NSAutomaticQuoteSubstitutionEnabled g.NSAutomaticDashSubstitutionEnabled dock.mru-spaces"
out=$(fd "TW_MANAGED_DIR='$M'
    tw_run set $three; tw_run restore $three; TW_LATER=''; tw_finish 1 K_act_undo
    CUR_G=4; CUR_ITEM=K_it_ds; ds_apply; ds_undo
    tw_managed com.apple.finder ShowPathbar; echo no-plist=\$?" <<< $'\n\n\n\n\n')
flat=$(sed 's/│/ /g' <<< "$out" | tr -s '[:space:]' ' ')   # wrapped in a card
check "profile: the cards name the two switches it sets" eq "$(grep -oF "also sets: Smart quotes, Rearrange Spaces by recent use. The change may have no effect." <<< "$flat" | wc -l | tr -d ' ')" 3
check "profile: both .DS_Store cards say so" eq "$(grep -oF "also sets: .DS_Store on network drives. The change may have no effect." <<< "$flat" | wc -l | tr -d ' ')" 2
check "profile: a file that is no plist sets nothing" eval '[[ "$out" == *no-plist=1 ]]'

# s on the Animations screen: Reduce Motion has a pane of its own since
# macOS 26 (open is a fake here).
fake open 'exit 0'
out=$(app 'CUR_G=5; CUR_ITEM=K_it_anim; for PLAT_OS in 1500 2600; do tw_open_ua; done' <<< $'\n\n')
check "s: under Display on 15, under Motion on 26" \
    eval 'tr -s "[:space:]" " " <<< "$out" | grep -q "Reduce Motion and Reduce Transparency are under Display.*Reduce Motion is under Motion, Reduce Transparency under Display"'

# Mission Control: rows 5 and 6 restart the Dock.
: > "$CALLS"
wn screen_windows <<< $'6\n\n5\n\n0\n' > /dev/null
check "Spaces order: mru-spaces false" eq "$(cat "$D/mru-spaces")" 0
check "grouping: expose-group-apps true" eq "$(cat "$D/expose-group-apps")" 1
check "both kept as absent" eq "$(kept tw.dock.mru-spaces) $(kept tw.dock.expose-group-apps)" "absent absent"
check "Dock restarted" called '^killall Dock'
check "history: Windows item, rc 0" eq "$(last_rc K_it_windows)" 0

# Tiling on macOS 15: written, nothing restarted, the card says log out if unseen.
: > "$CALLS"
out=$(wn 'PLAT_OS=1500; screen_windows' <<< $'1\n\n0\n')
check "15: edge tiling written as false" eq "$(cat "$WM/EnableTilingByEdgeDrag")" 0
check "15: kept as absent" eq "$(kept tw.wm.EnableTilingByEdgeDrag)" absent
check "15: card says log out if not seen" eval 'grep -qF "$(txt K_tw_n_ua)" <<< "$out"'
check "15: no process killed" eval '! called "^killall"'

# Gating. 14: tiling greyed with the reason, typing 1 to 4 writes nothing.
: > "$CALLS"
out=$(wn 'PLAT_OS=1400; screen_windows' <<< $'0\n')
check "14: tiling rows say macOS 15" eq "$(grep -cF 'Needs macOS 15+' <<< "$out")" 3
check "14: top edge says macOS 15.1" eq "$(grep -cF 'Needs macOS 15.1+' <<< "$out")" 1
wn 'PLAT_OS=1400; screen_windows' <<< $'1\n2\n3\n4\n0\n' > /dev/null
check "14: typing a greyed row wrote nothing" eval '! writes'
out=$(wn 'PLAT_OS=1500; screen_windows' <<< $'2\n0\n')
check "15.0: top edge greyed" eval 'grep -qF "Needs macOS 15.1+" <<< "$out"'
check "15.0: typing it wrote nothing" eval '[[ ! -e "$WM/EnableTopTilingByEdgeDrag" ]]'
check "15.1 Apple silicon: top edge usable" eq "$(app 'PLAT_OS=1501; tw_ok wm.EnableTopTilingByEdgeDrag; echo $?' < /dev/null)" 0
check "15 Intel: tiling usable" eq "$(app 'PLAT_ARCH=intel; PLAT_OS=1500; tw_ok wm.EnableTilingByEdgeDrag; echo $?' < /dev/null)" 0
check "27 Apple silicon: tiling usable" eq "$(app 'PLAT_OS=2700; tw_ok wm.EnableTiledWindowMargins; echo $?' < /dev/null)" 0
check "10.15 Intel: grouping greyed, macOS 11" \
    eq "$(app 'PLAT_ARCH=intel; PLAT_OS=1015; tw_ok dock.expose-group-apps; printf "%s %s" $? "$REQ_WHY"' < /dev/null)" "1 Needs macOS 11+"
check "10.15 Intel: Spaces order and typing usable" \
    eq "$(app 'PLAT_ARCH=intel; PLAT_OS=1015; tw_ok dock.mru-spaces; printf %s $?; tw_ok g.NSAutomaticDashSubstitutionEnabled; printf %s $?' < /dev/null)" 00

# A value macopt does not understand: left alone, nothing kept.
printf maybe > "$D/mru-spaces"; rm -f "${CASE_OUT:?}/state/saved.tsv"; : > "$CALLS"
out=$(wn 'tw_run set dock.mru-spaces' <<< $'\n')
check "unknown value: shown as such" eval 'grep -qF "$(txt K_tw_e_unknown)" <<< "$out"'
check "unknown value: left alone" eq "$(cat "$D/mru-spaces")" maybe
check "unknown value: nothing written or kept" eval '! writes && [[ -z "$(kept tw.dock.mru-spaces)" ]]'
check "unknown value: history rc 1" eq "$(last_rc K_it_windows)" 1

# The save for undo fails (saved.tsv unreadable): nothing is written.
printf 'x\ty\n' > "$MACOPT_STATE_DIR/saved.tsv"; chmod 000 "$MACOPT_STATE_DIR/saved.tsv"; : > "$CALLS"
out=$(fd 'tw_run set g.NSAutomaticDashSubstitutionEnabled' <<< $'\n')
chmod 600 "$MACOPT_STATE_DIR/saved.tsv"
check "failed save: said so" eval 'grep -qF "$(txt K_tw_e_save)" <<< "$out"'
check "failed save: nothing written" eval '! writes && [[ ! -e "$G/NSAutomaticDashSubstitutionEnabled" ]]'
check "failed save: history rc 1" eq "$(last_rc K_it_finder)" 1

# The write fails (the key's file cannot be written): rc 1, no record left.
rm -f "${CASE_OUT:?}/state/saved.tsv"; mkdir -p "$G/NSAutomaticSpellingCorrectionEnabled"
fd 'tw_run set g.NSAutomaticSpellingCorrectionEnabled' <<< $'\n' > /dev/null
check "failed write: history rc 1" eq "$(last_rc K_it_finder)" 1
check "failed write: the record this run made is gone" eq "$(kept tw.g.NSAutomaticSpellingCorrectionEnabled)" ""
rmdir "${CASE_OUT:?}/defaults/NSGlobalDomain/NSAutomaticSpellingCorrectionEnabled"

# Put everything back plans both screens from their records.
printf 'tw.g.NSAutomaticPeriodSubstitutionEnabled\t1\ntw.wm.EnableTiledWindowMargins\tabsent\n' > "$MACOPT_STATE_DIR/saved.tsv"
chmod 600 "$MACOPT_STATE_DIR/saved.tsv"
check "Put everything back: Finder and Windows" \
    eq "$(app 'ra_plan; printf "%s\n" "${RA_IT[@]}" | grep -E "K_it_(finder|windows)" | tr "\n" " "' < /dev/null)" "K_it_finder K_it_windows "

# defaults refused or missing (exit 1 or 127 on every call): the rows read
# as not understood, and typing one changes nothing. Last: it replaces the
# stock fake.
fake defaults 'echo "defaults: permission denied" >&2; exit 1'
: > "$CALLS"
out=$(wn 'PLAT_OS=1501; screen_windows' <<< $'0\n')
check "refused: rows read as unknown" eq "$(grep -cF "$(txt K_st_unknown)" <<< "$out")" 6
out=$(wn 'PLAT_OS=1500; screen_windows' <<< $'6\n0\n')
check "refused: typing a row says it is left alone" eval 'grep -qF "$(txt K_tw_e_unknown)" <<< "$out"'
fake defaults 'echo "defaults: command not found" >&2; exit 127'
out=$(fd screen_finder <<< $'14\n0\n')
check "missing: typing a typing row says it is left alone" eval 'grep -qF "$(txt K_tw_e_unknown)" <<< "$out"'
check "refused or missing: nothing written" eval '! writes'
