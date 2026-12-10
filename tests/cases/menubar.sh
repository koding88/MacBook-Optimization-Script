# kind: read
# Interface › Windows, Mission Control, part Menu bar, on fake commands
# (tests/fake.sh): the two spacing keys are written and deleted per host
# (defaults -currentHost, never the plain global domain), the original is
# kept and comes back, the card says to log out and nothing is restarted.
# The screen reads the per-host value, not a global one of the same name.
# The rows are usable on macOS 14 only (Intel or Apple silicon) and greyed
# with the reason on 13, 15, 26 and 27, where typing their number changes
# nothing; u and Put everything back still undo a change made on 14. A value
# outside 0 to 16, one macopt does not understand, a save that fails and a
# defaults that refuses change nothing and keep no record.

. tests/fake.sh
G="$CASE_OUT/defaults/NSGlobalDomain"
H="$CASE_OUT/defaults/host:NSGlobalDomain"
txt() { app "t $1" < /dev/null; }
wn() { app "CUR_G=5; CUR_ITEM=K_it_windows; $1"; }
kept() { awk -F '\t' -v k="$1" '$1 == k { print $2 }' "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null; }
writes() { called '^defaults (-currentHost )?(write|delete)'; }
row() { grep -F "$(txt "$1")" <<< "$2"; }   # the screen line of a label (78 columns: one line)

# The stock fake lists file names for a whole domain; this one prints it
# as defaults does (4 spaces in, "key = value;"), so the screen's one read
# per domain (tw_snap) is tested too. -currentHost uses host:<domain>; a
# host:<domain> named without -currentHost does not exist, as with the real one.
fake defaults '
h=""; [[ "${1:-}" == -currentHost ]] && { h="host:"; shift; }
[[ -z "$h" && "${2:-}" == host:* ]] && {
    if [[ -n "${3:-}" ]]; then echo "The domain/default pair of ($2, $3) does not exist"; else echo "Domain $2 does not exist"; fi >&2
    exit 1; }
d="$CASE_OUT/defaults/$h${2:-}"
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
mkdir -p "$G" "$H"

for k in K_tw_p_windows K_tw_p_menubar K_wn_mb_space K_wn_mb_pad K_wn_mb_note; do
    check "$k in en, vi, zh" eq "$(grep -l "^$k=" src/i18n/en.sh src/i18n/vi.sh src/i18n/zh.sh | wc -l | tr -d ' ')" 3
done
check "rows 7 and 8 of the Windows screen" \
    eq "$(app 'tw_ids windows menubar | tail -2 | tr "\n" " "' < /dev/null)" "host.NSStatusItemSpacing host.NSStatusItemSelectionPadding "
check "neither is recommended" eq "$(app 'printf "%s\n" "${TW_REC[@]}"' < /dev/null | grep -c '^host\.')" 0
check "neither is marked recommended or quick (rec -)" eq "$(app 'for i in host.NSStatusItemSpacing host.NSStatusItemSelectionPadding; do tw_row $i; printf "%s;" "$TW_RECF"; done' < /dev/null)" "-;-;"
check "per host, int 0 to 16, wanted 8, log out after" \
    eq "$(app 'for i in host.NSStatusItemSpacing host.NSStatusItemSelectionPadding; do tw_row $i; printf "%s|%s|%s|%s|%s|%s;" "$TW_DOM" "$TW_KEY" "$TW_TYPE" "$TW_WANT" "$TW_ALLOW" "$TW_AFTER"; done' < /dev/null)" \
    "host:NSGlobalDomain|NSStatusItemSpacing|int|8|0 16|logout;host:NSGlobalDomain|NSStatusItemSelectionPadding|int|8|0 16|logout;"

# A global key of the same name is not the per-host one.
printf 12 > "$G/NSStatusItemSpacing"; printf 6 > "$H/NSStatusItemSelectionPadding"; : > "$CALLS"
out=$(wn 'PLAT_OS=1400; screen_windows' <<< $'0\n')
check "14: the screen reads the per-host domain once" called '^defaults -currentHost read NSGlobalDomain$'
check "14: spacing not set per host: Default → 8" eval 'row K_wn_mb_space "$out" | grep -qF "$(txt K_tw_default) → 8"'
check "14: padding 6 per host: ✓ 6" eval 'row K_wn_mb_pad "$out" | grep -qF "✓ 6"'
check "14: tw_get agrees" eq "$(app 'tw_get host.NSStatusItemSpacing; printf " "; tw_get host.NSStatusItemSelectionPadding' < /dev/null)" "absent 6"
check "14: the note says log out and what a ✓ proves" eval 'tr -s "[:space:]" " " <<< "$out" | grep -qF "$(txt K_wn_mb_note)"'
check "14: opening the screen wrote nothing" eval '! writes && ! called "^killall"'

# Row 7 on 14: written per host, kept as absent, log out, nothing restarted.
: > "$CALLS"
out=$(wn 'PLAT_OS=1400; screen_windows' <<< $'7\n\n0\n')
check "spacing: defaults -currentHost write -int 8" called '^defaults -currentHost write NSGlobalDomain NSStatusItemSpacing -int 8$'
check "spacing: read back per host" called '^defaults -currentHost read NSGlobalDomain NSStatusItemSpacing$'
check "spacing: 8 per host" eq "$(cat "$H/NSStatusItemSpacing" 2>/dev/null)" 8
check "spacing: the global key untouched" eq "$(cat "$G/NSStatusItemSpacing")" 12
check "spacing: nothing written without -currentHost" eval '! called "^defaults (write|delete) "'
check "spacing: kept as absent" eq "$(kept tw.host.NSStatusItemSpacing)" absent
check "spacing: card says log out" eval 'grep -qF "$(txt K_tw_n_logout)" <<< "$out"'
check "spacing: nothing restarted" eval '! called "^killall"'
check "spacing: history rc 0" eq "$(last_rc K_it_windows)" 0
out=$(wn 'PLAT_OS=1400; screen_windows' <<< $'0\n')
check "spacing: the row now says ✓ 8" eval 'row K_wn_mb_space "$out" | grep -qF "✓ 8"'

# Typing it again puts the original back: deleted per host, record gone.
: > "$CALLS"
wn 'PLAT_OS=1400; screen_windows' <<< $'7\n\n0\n' > /dev/null
check "undo: defaults -currentHost delete" called '^defaults -currentHost delete NSGlobalDomain NSStatusItemSpacing$'
check "undo: per-host key gone, global kept" eval '[[ ! -e "$H/NSStatusItemSpacing" ]] && [[ "$(cat "$G/NSStatusItemSpacing")" == 12 ]]'
check "undo: no record left" eq "$(kept tw.host.NSStatusItemSpacing)" ""

# An original of 12 per host: 8 written, 12 kept and put back by u.
printf 12 > "$H/NSStatusItemSpacing"
wn 'PLAT_OS=1400; screen_windows' <<< $'7\n\n0\n' > /dev/null
check "12: now 8, 12 kept" eq "$(cat "$H/NSStatusItemSpacing") $(kept tw.host.NSStatusItemSpacing)" "8 12"

# Gating: Intel on 14 usable; 13.2, 15, 26 and 27 greyed with the reason.
check "14 Intel: usable" eq "$(app 'PLAT_ARCH=intel; PLAT_OS=1400; tw_ok host.NSStatusItemSpacing; echo $?' < /dev/null)" 0
for v in "1302|macOS 14 only" "1015|macOS 14 only" "1500|macOS 14 only" \
    "2600|macOS 14 only" "2700|macOS 14 only"; do
    os="${v%%|*}"
    check "$os: greyed, $(cut -d'|' -f2 <<< "$v")" \
        eq "$(app "PLAT_OS=$os; tw_ok host.NSStatusItemSelectionPadding; printf '%s %s' \$? \"\$REQ_WHY\"" < /dev/null)" "1 ${v#*|}"
done
: > "$CALLS"
out=$(wn 'PLAT_OS=2700; screen_windows' <<< $'7\n8\n0\n')
check "27: both rows say why" eval 'row K_wn_mb_space "$out" | head -1 | grep -qF "macOS 14 only" &&
    row K_wn_mb_pad "$out" | head -1 | grep -qF "macOS 14 only"'
check "27: typing 7 and 8 wrote nothing" eval '! writes'
check "27: a greyed row is not read" eval '! called "^defaults -currentHost"'

# A change made on 14 is still undone after an upgrade: u on 27, and Put
# everything back finds it under Windows, Mission Control.
check "27: Put everything back plans it" \
    eq "$(app 'ra_plan; printf "%s\n" "${RA_IT[@]}" | grep -c K_it_windows' < /dev/null)" 1
out=$(wn 'PLAT_OS=2700; screen_windows' <<< $'u\n\n0\n')
check "27: u put 12 back" eq "$(cat "$H/NSStatusItemSpacing") $(kept tw.host.NSStatusItemSpacing)" "12 "
check "27: history rc 0" eq "$(last_rc K_it_windows)" 0

# Outside 0 to 16 (20) or not understood (-4, abc): left alone, nothing kept.
for v in 20 -4 abc; do
    printf %s "$v" > "$H/NSStatusItemSpacing"; rm -f "$MACOPT_STATE_DIR/saved.tsv"; : > "$CALLS"
    out=$(wn 'PLAT_OS=1400; tw_run set host.NSStatusItemSpacing' <<< $'\n')
    check "$v: left alone, said so" eval 'grep -qF "$(txt K_tw_e_unknown)" <<< "$out" && [[ "$(cat "$H/NSStatusItemSpacing")" == "$v" ]]'
    check "$v: nothing written or kept" eval '! writes && [[ -z "$(kept tw.host.NSStatusItemSpacing)" ]]'
    check "$v: history rc 1" eq "$(last_rc K_it_windows)" 1
done
check "-4 and abc read as Unknown" eq "$(app 'tw_get host.NSStatusItemSpacing' < /dev/null)" "?"

# The save for undo fails (saved.tsv unreadable): nothing is written.
rm -f "$H/NSStatusItemSpacing"
printf 'x\ty\n' > "$MACOPT_STATE_DIR/saved.tsv"; chmod 000 "$MACOPT_STATE_DIR/saved.tsv"; : > "$CALLS"
out=$(wn 'PLAT_OS=1400; tw_run set host.NSStatusItemSpacing' <<< $'\n')
chmod 600 "$MACOPT_STATE_DIR/saved.tsv"
check "failed save: said so, nothing written" eval 'grep -qF "$(txt K_tw_e_save)" <<< "$out" && ! writes && [[ ! -e "$H/NSStatusItemSpacing" ]]'
check "failed save: history rc 1" eq "$(last_rc K_it_windows)" 1

# defaults refuses or is missing: Unknown, and typing the row changes nothing.
rm -f "$MACOPT_STATE_DIR/saved.tsv"
fake defaults 'echo "defaults: permission denied" >&2; exit 1'
: > "$CALLS"
out=$(wn 'PLAT_OS=1400; screen_windows' <<< $'7\n\n0\n')
check "refused: the row reads as unknown" eval 'row K_wn_mb_space "$out" | grep -qF "$(txt K_st_unknown)"'
check "refused: typing it says it is left alone" eval 'grep -qF "$(txt K_tw_e_unknown)" <<< "$out"'
check "refused: nothing written or kept" eval '! writes && [[ -z "$(kept tw.host.NSStatusItemSpacing)" ]]'
