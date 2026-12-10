# kind: read
# Which menu items a Mac gets (item_req, src/core/platform.sh), for the
# macOS versions and chips CI has no runner for: 10.15, 12, 14, 26.4, 27,
# Intel and Apple silicon, with and without a battery. The tokens are read
# from the menu's own rows, so a row that changes is tested as it is; upto:15
# is checked on its own, as no row uses it today.

. tests/fake.sh

# tok <label key> — the requirement tokens of that menu row
tok() { sed -n "s/^ *\"[1-9]|$1|\\([^|]*\\)|.*/\\1/p" src/menu.sh; }
# req <tokens> <arch> <os> [battery] — "<rc> <reason>"
req() {
    app "PLAT_ARCH=$2; PLAT_OS=$3; PLAT_BATT=${4:-1}; item_req '$1'; printf '%s %s' \$? \"\$REQ_WHY\"" < /dev/null
}
# each <tokens> <arch> <os>... — the rc for each macOS, in one line
each() {
    local t="$1" a="$2" o out=""
    shift 2
    for o in "$@"; do out+="$(req "$t" "$a" "$o" | cut -c1)"; done
    printf '%s' "$out"
}

el=$(tok K_it_electron)
check "Electron row: min:2600 upto:26" eq "$el" "min:2600 upto:26"
check "Electron: 15.7 26 26.4 27 → off on on off" eq "$(each "$el" as 1507 2600 2604 2700)" 1001
check "Electron on 27 says why" eq "$(req "$el" as 2700)" "1 macOS 26 only"
check "Electron on 15 says why" eq "$(req "$el" as 1500)" "1 macOS 26 only"

pd=$(tok K_it_periodic)
check "Periodic row: upto:14 cmd:periodic" eq "$pd" "upto:14 cmd:periodic"
fake periodic 'exit 0'
check "Periodic: 10.15 14 14.7 15 → on on on off" eq "$(each "$pd" intel 1015 1400 1407 1500)" 0001
check "Periodic on 15 says why" eq "$(req "$pd" as 1500)" "1 macOS 14 and earlier only"
rm -f "$FAKE/periodic"
check "a missing command says which" eq "$(req 'cmd:macopt-no-such-tool' as 1400)" "1 Missing command: macopt-no-such-tool"

check "upto:15 (no row): 15.7 on, 26 off" eq "$(each upto:15 as 1507 2600)" 01
check "Windows row: no token (its tiling rows are gated one by one)" eq "$(tok K_it_windows)" ""
check "Windows: 10.15 Intel, 13 Apple silicon → on" eq "$(each "$(tok K_it_windows)" intel 1015)$(each "$(tok K_it_windows)" as 1300)" 00
# Interface rows are gated one by one (core/tweak.sh, column requires).
mb=$(app 'tw_row host.NSStatusItemSpacing && printf %s "$TW_REQ"' < /dev/null)
check "Menu bar spacing rows: min:1400 upto:14" eq "$mb" "min:1400 upto:14"
check "Menu bar spacing: 13.7 14 14.7 15 26 27 → off on on off off off" eq "$(each "$mb" as 1307 1400 1407 1500 2600 2700)" 100111
check "Menu bar spacing: Intel 14 on, 10.15 off" eq "$(each "$mb" intel 1400 1015)" 01
check "Menu bar spacing on 26 says why" eq "$(req "$mb" as 2600)" "1 macOS 14 only"
check "Menu bar spacing on 13 says why" eq "$(req "$mb" intel 1302)" "1 macOS 14 only"
check "Menu bar spacing on 13.2 Apple silicon says why" eq "$(req "$mb" as 1302)" "1 macOS 14 only"
check "Menu bar spacing on 15 says why" eq "$(req "$mb" as 1500)" "1 macOS 14 only"
# Not one version: each bound keeps its own reason.
check "min:1400 upto:15 on 13: Needs macOS 14+" eq "$(req 'min:1400 upto:15' as 1302)" "1 Needs macOS 14+"
check "min:1400 upto:15 on 26: 15 and earlier" eq "$(req 'min:1400 upto:15' as 2600)" "1 macOS 15 and earlier only"
check "Liquid Glass row: min:2600" eq "$(tok K_it_glass)" "min:2600"
check "Liquid Glass: 15.7 26 27 → off on on" eq "$(each "$(tok K_it_glass)" as 1507 2600 2700)" 100
nq=$(tok K_it_netq)
check "Network quality row: min:1200 cmd:networkQuality" eq "$nq" "min:1200 cmd:networkQuality"
fake networkQuality 'exit 0'
check "Network quality: 11.7 12 → off on" eq "$(each "$nq" intel 1107 1200)" 10
check "Network quality on 10.15 says 12" eq "$(req "$nq" intel 1015)" "1 Needs macOS 12+"
rm -f "$FAKE/networkQuality"

check "TRIM row: intel" eq "$(tok K_it_trim)" intel
check "TRIM on Apple silicon: off" eq "$(req intel as 1500)" "1 Intel Macs only"
check "TRIM on Intel 10.15: on" eq "$(req intel intel 1015)" "0 "
check "Intel apps on Intel: off" eq "$(req "$(tok K_it_intelapps)" intel 1500)" "1 Apple silicon only"
check "Intel apps row: as" eq "$(tok K_it_intelapps)" as
check "Intel apps on Apple silicon 11 and 28: on" eq "$(each "$(tok K_it_intelapps)" as 1100 2800)" 00
# Install Rosetta, under the list (ia_offer): its tokens as the screen has them
ro=$(sed -n 's/.*item_req "\(as upto:27[^"]*\)".*/\1/p' src/screens/overview.sh)
check "Install Rosetta: as upto:27 cmd:softwareupdate" eq "$ro" "as upto:27 cmd:softwareupdate"
check "Install Rosetta: 11 27 on, 28 off" eq "$(each "$ro" as 1100 2700 2800)" 001
check "Install Rosetta on 28 says why" eq "$(req "$ro" as 2800)" "1 macOS 27 and earlier only"
check "Battery screen without a battery: off" eq "$(req "$(tok K_it_batt)" as 2700 0)" "1 No battery"
check "Battery screen with a battery: on" eq "$(req "$(tok K_it_batt)" as 2700 1)" "0 "
# Sleep history has no token: its screen says when no log holds a line it
# understands, and leaves the charge out without a battery.
check "Sleep history row: after Hard drive protection, no tokens" eval \
    'grep -A1 -F "\"2|K_it_sms|" src/menu.sh | grep -qF "\"2|K_it_sleeplog||K_it_sleeplog_d|screen_sleeplog\""'
check "Sleep history: Intel 10.15, Apple silicon 27 without a battery: on" \
    eq "$(req "$(tok K_it_sleeplog)" intel 1015 0 | cut -c1)$(req "$(tok K_it_sleeplog)" as 2700 0 | cut -c1)" 00
# Wake settings has no token: each setting and power source is greyed on its
# screen when pmset -g custom does not list it (tests/cases/wakeset.sh).
check "Wake settings row: last in Power, no tokens" eval \
    'grep -A1 -F "\"2|K_it_sleeplog|" src/menu.sh | grep -qF "\"2|K_it_wakeset||K_it_wakeset_d|screen_wakeset\"" \
        && grep "^ *\"2|" src/menu.sh | tail -1 | grep -qF K_it_wakeset'
check "Wake settings: Intel 10.15, Apple silicon 27 without a battery: on" \
    eq "$(req "$(tok K_it_wakeset)" intel 1015 0 | cut -c1)$(req "$(tok K_it_wakeset)" as 2700 0 | cut -c1)" 00

# sms and lpm ask pmset once (PLAT_SMS, PLAT_LPM): a fake one answers.
check "Hard drive protection row: sms" eq "$(tok K_it_sms)" sms
printf ' sms\n' > "$CASE_OUT/pmset.cap"
check "sms in pmset's list: on" eq "$(app 'unset PLAT_SMS; item_req sms; echo $?' < /dev/null)" 0
: > "$CASE_OUT/pmset.cap"
check "no sms: off, says why" \
    eq "$(app 'unset PLAT_SMS; item_req sms; printf "%s %s" $? "$REQ_WHY"' < /dev/null)" "1 Only laptops with a hard drive"
printf 'AC Power:\n powermode            0\n' > "$CASE_OUT/pmset.custom"
check "powermode: Energy mode on" eq "$(app 'unset PLAT_LPM; item_req lpm; echo $?' < /dev/null)" 0
printf 'Battery Power:\n lowpowermode         0\n' > "$CASE_OUT/pmset.custom"
check "lowpowermode: Energy mode on" eq "$(app 'unset PLAT_LPM; item_req lpm; echo $?' < /dev/null)" 0
check "every Interface switch's tokens are known" eval \
    '! app '"'"'for r in "${TW_ROWS[@]}"; do IFS="|" read -r _ _ _ _ _ _ _ q _ <<< "$r"; printf "%s\n" $q; done'"'"' < /dev/null \
        | grep -vE "^(as|intel|batt|min:[0-9]{4}|upto:[0-9]+|cmd:[A-Za-z0-9_-]+|autoboot|lpm|sms|todo)?$"'
check "every row's tokens are known" eval \
    '! sed -n "s/^ *\"[1-9]|K_[a-z_]*|\\([^|]*\\)|.*/\\1/p" src/menu.sh | tr " " "\n" \
        | grep -vE "^(as|intel|batt|min:[0-9]{4}|upto:[0-9]+|cmd:[A-Za-z0-9_-]+|autoboot|lpm|sms|todo)?$"'
