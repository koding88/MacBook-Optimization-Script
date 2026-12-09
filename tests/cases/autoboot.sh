# kind: read
# Power › Start on lid open, on a fake nvram (tests/fake.sh): the variable
# per chip, how a value reads, each choice written, read back and recorded
# on Apple silicon and Intel, Apple's default by deleting the variable, and
# which Macs get the item at all.

. tests/fake.sh
NV="$CASE_OUT/nvram"
nv() { if [[ -f "$NV/$1" ]]; then cat "$NV/$1"; else printf absent; fi; }
ab() { app "CUR_G=1; CUR_ITEM=K_it_autoboot; PLAT_ARCH=$1; $2"; }

check "Apple silicon: BootPreference" eq "$(ab as ab_var < /dev/null)" BootPreference
check "Intel: AutoBoot" eq "$(ab intel ab_var < /dev/null)" AutoBoot
check "not set reads as absent" eq "$(ab as 'ab_read; echo $AB_VAL' < /dev/null)" absent
mkdir -p "$NV"; printf '%%01' > "$NV/BootPreference"
check "%01 reads as %01" eq "$(ab as 'ab_read; echo $AB_VAL' < /dev/null)" %01
printf '%%0x' > "$NV/BootPreference"
check "anything else reads as ?" eq "$(ab as 'ab_read; echo $AB_VAL' < /dev/null)" '?'
rm -f "$NV/BootPreference"

# Apple silicon: each choice, read back.
for c in "1 %00" "2 %01" "3 %02" "4 absent"; do
    set -- $c
    ab as screen_autoboot <<< "$1"$'\n\n0\n' > /dev/null
    check "Apple silicon, choice $1: BootPreference $2" eq "$(nv BootPreference)" "$2"
    check "Apple silicon, choice $1: rc 0" eq "$(last_rc K_it_autoboot)" 0
done
check "Apple silicon: AutoBoot untouched" eq "$(nv AutoBoot)" absent
printf '%%01' > "$NV/BootPreference"; : > "$CALLS"
ab as screen_autoboot <<< $'2\n\n0\n' > /dev/null
check "Apple silicon, the value it has: nothing written" eval '! called "^sudo -n nvram"'
rm -f "$NV/BootPreference"

# Intel: off, then on again.
ab intel screen_autoboot <<< $'1\n\n0\n' > /dev/null
check "Intel, off: AutoBoot %00" eq "$(nv AutoBoot)" %00
check "Intel, off: rc 0" eq "$(last_rc K_it_autoboot)" 0
ab intel screen_autoboot <<< $'2\n\n0\n' > /dev/null
check "Intel, on: AutoBoot %03" eq "$(nv AutoBoot)" %03
check "Intel, on: rc 0" eq "$(last_rc K_it_autoboot)" 0
rm -f "$NV/AutoBoot"; : > "$CALLS"
out=$(ab intel screen_autoboot <<< $'2\n\n0\n')
check "Intel, not set is on already: nothing written" eval '! called "^sudo"'
check "Intel, not set is on already: says so" eval 'grep -qF "$(app "t K_ds_already" < /dev/null)" <<< "$out"'
check "never the auto-boot variable" eval '! grep -q "auto-boot" "$CALLS"'

# A failed write is reported, not taken for done.
fake nvram 'exit 1'
ab as screen_autoboot <<< $'1\n\n0\n' > /dev/null
check "a refused write: rc not 0" eval '[[ "$(last_rc K_it_autoboot)" != 0 ]]'
# A write that says it worked and changed nothing: the read-back catches it.
fake nvram '[[ "$1" == *=* || "$1" == -d ]] && exit 0; exit 1'
ab as screen_autoboot <<< $'1\n\n0\n' > /dev/null
check "a write that did nothing: rc not 0" eval '[[ "$(last_rc K_it_autoboot)" != 0 ]]'

# Which Macs get it.
req() { app "PLAT_BATT=$1; PLAT_ARCH=$2; PLAT_OS=$3; item_req autoboot; printf '%s %s' \$? \"\$REQ_WHY\"" < /dev/null; }
check "no battery: greyed" eq "$(req 0 as 1500)" "1 No battery"
check "Apple silicon 14: needs 15" eq "$(req 1 as 1400)" "1 Needs macOS 15+"
check "Apple silicon 15: offered" eq "$(req 1 as 1500)" "0 "
echo MacBookPro11,1 > "$CASE_OUT/hw.model"
check "Intel 2015 MacBook Pro: greyed" eval '[[ "$(req 1 intel 1015)" == "1 "?* ]]'
echo MacBookPro13,1 > "$CASE_OUT/hw.model"
check "Intel 2016 MacBook Pro: offered" eq "$(req 1 intel 1015)" "0 "
echo MacBook10,1 > "$CASE_OUT/hw.model"
check "Intel 2017 MacBook: offered" eq "$(req 1 intel 1300)" "0 "
