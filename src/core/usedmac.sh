# shellcheck shell=bash
# usedmac.sh — read-only facts for "Used Mac check". No sudo.
# docs/research/verification/used_mac_inspection.md; the author's order
# for SMART (docs/research/feature-review.md, 28/11): build the C helper from source when the
# Command Line Tools are there, else a prebuilt helper, else JXA, else diskutil.

HELPER_SRC="$MACOPT_ROOT/helpers/nvme_smart.c"
HELPER_PREBUILT="$MACOPT_ROOT/helpers/bin/nvme_smart"

# ---------------------------------------------------------------- model
# UM_NAME "MacBook Pro (16-inch, 2023)", UM_YEAR 2023, UM_MONTH from a month
# name or Early/Mid/Late (3/6/10), empty when the name has only the year.
# Apple silicon has the name in the device tree; Intel names come from
# ServerInformation's table. Empty when unknown. UM_ID the identifier.
um_model_read() {
    local name="" f
    UM_ID=$(sysctl -n hw.model 2>/dev/null)
    name=$(ioreg -p IODeviceTree -rd1 -n product 2>/dev/null \
        | sed -n 's/.*"product-name" = <"\(.*\)">.*/\1/p' | head -1)
    if [[ -z "$name" ]]; then
        for f in /System/Library/PrivateFrameworks/ServerInformation.framework/Versions/A/Resources/{en,English}.lproj/SIMachineAttributes.plist; do
            [[ -r "$f" && -n "$UM_ID" ]] || continue
            name=$(plutil -extract "$UM_ID._LOCALIZABLE_.marketingModel" xml1 -o - "$f" 2>/dev/null \
                | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p' | head -1)
            [[ -n "$name" ]] && break
        done
    fi
    UM_NAME="$name"; UM_YEAR=""; UM_MONTH=""
    [[ "$name" =~ (19|20)([0-9]{2}) ]] && UM_YEAR="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
    # The last Intel models, which that table leaves out (macOS 13.2); the
    # years are Apple's (108052, 102869, 108054).
    if [[ -z "$UM_YEAR" ]]; then
        case "$UM_ID" in
            MacBookPro15,3|MacBookPro16,1|MacBookPro16,4)                  UM_YEAR=2019 ;;
            MacBookPro16,2|MacBookPro16,3|MacBookAir9,1|iMac20,1|iMac20,2) UM_YEAR=2020 ;;
        esac
    fi
    case "$name" in
        *Early*) UM_MONTH=3 ;;   *Mid*) UM_MONTH=6 ;;   *Late*) UM_MONTH=10 ;;
        *Jan*) UM_MONTH=1 ;;  *Feb*) UM_MONTH=2 ;;  *Mar*) UM_MONTH=3 ;;  *Apr*) UM_MONTH=4 ;;
        *May*) UM_MONTH=5 ;;  *Jun*) UM_MONTH=6 ;;  *Jul*) UM_MONTH=7 ;;  *Aug*) UM_MONTH=8 ;;
        *Sep*) UM_MONTH=9 ;;  *Oct*) UM_MONTH=10 ;; *Nov*) UM_MONTH=11 ;; *Dec*) UM_MONTH=12 ;;
    esac
    return 0
}

# ---------------------------------------------------------------- SSD SMART
# clt_ok — 0 when a compiler is really installed. /usr/bin/clang alone is an
# xcrun shim that pops up the "install Command Line Tools" dialog.
clt_ok() {
    local d
    d=$(xcode-select -p 2>/dev/null) || return 1
    [[ -x "$d/usr/bin/clang" || -x "$d/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang" ]]
}

# smart_helper — sets SM_HELPER to a usable helper and SM_VIA (built |
# prebuilt); 1 when there is none. Call it directly, not in $( ). A built
# helper is kept per source hash in macopt's own folder (a failed build is
# remembered, not retried every time). A prebuilt one must match its .sha256,
# which only catches a damaged copy (its origin is checked with the
# attestation, see README), and must not be quarantined: Gatekeeper refuses
# an unnotarised download.
smart_helper() {
    local sum bin dir="$STATE_DIR/helpers" tmp want
    SM_HELPER=""
    if [[ -r "$HELPER_SRC" ]]; then
        sum=$(shasum -a 256 "$HELPER_SRC" 2>/dev/null | cut -c1-12)
        bin="$dir/nvme_smart-$sum"
        if [[ -n "$sum" && -x "$bin" && -O "$bin" ]]; then
            SM_VIA=built; SM_HELPER="$bin"; return 0
        fi
        # A failed build is retried after a day (a licence prompt, a full disk…).
        if [[ -n "$sum" && -z "$(find "$dir" -maxdepth 1 -name ".failed-$sum" -mtime -1 2>/dev/null)" ]] && clt_ok; then
            # Each level on its own: mkdir -p -m applies the mode to the last one only.
            mkdir -p "${STATE_DIR%/*}" 2>/dev/null
            mkdir -m 700 "$STATE_DIR" 2>/dev/null
            mkdir -m 700 "$dir" 2>/dev/null
            # /usr/bin/clang is the system's own entry point, now that clt_ok
            # has seen a real toolchain; not whatever clang comes first in PATH.
            if [[ -d "$dir" && -O "$dir" ]] && tmp=$(mktemp "$dir/.build.XXXXXX") \
                && /usr/bin/clang -arch "$(uname -m)" -mmacosx-version-min=10.15 -O2 \
                    -framework IOKit -framework CoreFoundation "$HELPER_SRC" -o "$tmp" >/dev/null 2>&1 \
                && chmod 700 "$tmp" && mv -f "$tmp" "$bin"; then
                # Builds of older sources are no longer used. (Two checkouts with
                # different sources sharing one state dir would rebuild in turn.)
                find "$dir" -maxdepth 1 \( -name 'nvme_smart-*' -o -name '.failed-*' \) \
                    ! -name "nvme_smart-$sum" -delete 2>/dev/null
                SM_VIA=built; SM_HELPER="$bin"; return 0
            fi
            rm -f "${tmp:-}" 2>/dev/null
            [[ -d "$dir" && -O "$dir" ]] && ( umask 077; : > "$dir/.failed-$sum" )
        fi
    fi
    if [[ -x "$HELPER_PREBUILT" && -r "$HELPER_PREBUILT.sha256" ]]; then
        want=$(awk '{ print $1; exit }' "$HELPER_PREBUILT.sha256")
        if [[ -n "$want" && "$(shasum -a 256 "$HELPER_PREBUILT" | awk '{ print $1 }')" == "$want" ]] \
            && ! xattr -p com.apple.quarantine "$HELPER_PREBUILT" >/dev/null 2>&1; then
            SM_VIA=prebuilt; SM_HELPER="$HELPER_PREBUILT"; return 0
        fi
    fi
    return 1
}

# disks_read — UM_DISKS[] "<name>|<solid state>|<SMART status>|<bytes>|<model>"
# per internal disk, the first SSD in front: a Fusion Drive is an SSD and a
# hard disk, in either order. Fields diskutil did not give are empty. A card
# in a built-in reader is left out. UM_DISK_GAP 1 when there was no list, so
# only disk0 was asked.
disks_read() {
    local d row ssd=0 list
    UM_DISKS=(); UM_DISK_GAP=0
    list=$(diskutil list internal physical 2>/dev/null | sed -n 's/^\/dev\/\(disk[0-9]*\) .*/\1/p')
    [[ -n "$list" ]] || { list=disk0; UM_DISK_GAP=1; }
    for d in $list; do
        row=$(diskutil info "$d" 2>/dev/null | awk -F': *' '
            /Device \/ Media Name:/ { model = $2 }
            /SMART Status:/         { smart = $2 }
            /Solid State:/          { solid = $2 }
            /Removable Media:/      { media = $2 }
            /Disk Size:.*\([0-9]+ Bytes\)/ { bytes = $0; sub(/ Bytes\).*/, "", bytes); sub(/.*\(/, "", bytes) }
            END { if (media != "Removable") print solid "|" smart "|" bytes "|" model }')
        [[ -n "$row" ]] || continue
        if (( ssd == 0 )) && [[ "$row" != "No|"* ]]; then
            ssd=1; UM_DISKS=("$d|$row" ${UM_DISKS[@]+"${UM_DISKS[@]}"})
        else
            UM_DISKS[${#UM_DISKS[@]}]="$d|$row"
        fi
    done
    return 0
}

# smart_read — SM_VIA built | prebuilt | jxa | diskutil | ""; SM_<key> from
# the helper's "key=value" lines (digits only, anything else is dropped);
# SM_OK 1 when lifetime counters were read. They and SSD_MODEL, SSD_BYTES,
# SSD_STATUS and SSD_SOLID ("No": a hard disk, which has no such counters)
# are those of the first disk in UM_DISKS.
smart_read() {
    local out="" k v disk
    SM_VIA=""; SM_OK=0
    for k in critical_warning temperature_k spare spare_threshold percent_used \
             data_units_read data_units_written power_cycles power_on_hours \
             unsafe_shutdowns media_errors error_log_entries; do
        printf -v "SM_$k" '%s' ""
    done

    disks_read
    IFS='|' read -r disk SSD_SOLID SSD_STATUS SSD_BYTES SSD_MODEL <<< "${UM_DISKS[0]:-|No|||}"
    if [[ "$SSD_SOLID" != No ]]; then
        if smart_helper; then
            out=$("$SM_HELPER" "$disk" 2>/dev/null) || out=""
        fi
        if [[ -z "$out" ]]; then
            out=$(osascript -l JavaScript "$MACOPT_ROOT/src/jxa/nvme_smart.js" "$disk" 2>/dev/null)
            [[ "$out" == ERR* ]] && out=""
            [[ -n "$out" ]] && SM_VIA=jxa
        fi
    fi
    while IFS='=' read -r k v; do
        case "$k" in
            critical_warning|temperature_k|spare|spare_threshold|percent_used|data_units_read|\
            data_units_written|power_cycles|power_on_hours|unsafe_shutdowns|media_errors|error_log_entries)
                [[ "$v" =~ ^[0-9]+$ ]] && printf -v "SM_$k" '%s' "$v" ;;
        esac
    done <<< "$out"
    [[ -n "$SM_data_units_written" ]] && SM_OK=1
    (( SM_OK == 1 )) || SM_VIA=diskutil
    return 0
}

# ---------------------------------------------------------------- battery age
# BA_START epoch when the battery's gauge started counting (UpdateTime −
# TotalOperatingTime hours), BA_SER_Y/BA_SER_W year and week from the battery
# serial (characters 4–7 = Y WW D; an unofficial rule), BA_QMAX_CYC the cycle
# count at the last Qmax update, BA_PF PermanentFailureStatus, BA_NOM/BA_DES
# mAh, BA_CYC. The serial itself is never kept or shown.
batt_age_read() {
    local io bd ser y top upd
    BA_START=""; BA_SER_Y=""; BA_SER_W=""; BA_QMAX_CYC=""; BA_PF=""
    BA_NOM=""; BA_DES=""; BA_CYC=""
    io=$(batt_io -w0 | sed 's/^[ |+-]*//')
    [[ -n "$io" ]] || return 0
    BA_CYC=$(io_top "$io" CycleCount)
    BA_DES=$(io_top "$io" DesignCapacity)
    BA_NOM=$(io_top "$io" NominalChargeCapacity)
    [[ "$PLAT_ARCH" == intel && -z "$BA_NOM" ]] && BA_NOM=$(io_top "$io" MaxCapacity)
    BA_PF=$(io_top "$io" PermanentFailureStatus)

    # printf |, not <<<: bash 3.2 writes here-strings to a temp file, and this
    # text holds the battery serial.
    bd=$(printf '%s\n' "$io" | awk '$1 == "\"BatteryData\"" && $2 == "=" { print; exit }')
    top=$(printf '%s' "$bd" | grep -o '"TotalOperatingTime"=[0-9]*' | head -1); top="${top##*=}"
    upd=$(printf '%s' "$bd" | grep -o '"UpdateTime"=[0-9]*' | head -1); upd="${upd##*=}"
    [[ "$top" =~ ^[0-9]+$ && "$upd" =~ ^[0-9]+$ ]] && (( top > 0 && upd > top * 3600 )) \
        && BA_START=$(( upd - top * 3600 ))
    BA_QMAX_CYC=$(printf '%s' "$bd" | grep -o '"CycleCountLastQmax"=[0-9]*' | head -1); BA_QMAX_CYC="${BA_QMAX_CYC##*=}"

    ser=$(io_top "$io" Serial); ser="${ser//\"/}"
    [[ -z "$ser" ]] && { ser=$(printf '%s' "$bd" | grep -o '"Serial"="[^"]*"' | head -1); ser="${ser#*=\"}"; ser="${ser%\"}"; }
    if [[ "${ser:3:4}" =~ ^([0-9])([0-9]{2})[0-9]$ ]]; then
        y="${BASH_REMATCH[1]}"; BA_SER_W=$(( 10#${BASH_REMATCH[2]} ))
        BA_SER_Y=$(ser_year "$y")
        (( BA_SER_W >= 1 && BA_SER_W <= 53 )) || { BA_SER_Y=""; BA_SER_W=""; }
    fi
    return 0
}

# ser_year <digit> — the serial has one digit of year: pick the year with that
# last digit closest to when the battery started counting (else the model
# year, else now), never in the future.
ser_year() {
    local d="$1" now anchor c best="" bd=999 diff
    now=$(date +%Y)
    anchor="$now"
    [[ -n "$UM_YEAR" ]] && anchor="$UM_YEAR"
    [[ -n "$BA_START" ]] && anchor=$(date -r "$BA_START" +%Y)
    for c in $(( anchor / 10 * 10 - 10 + d )) $(( anchor / 10 * 10 + d )) $(( anchor / 10 * 10 + 10 + d )); do
        (( c <= now )) || continue
        diff=$(( c - anchor )); (( diff < 0 )) && diff=$(( -diff ))
        (( diff < bd )) && { bd=$diff; best=$c; }
    done
    printf '%s' "$best"
}

# um_setup_date — epoch when Setup Assistant last finished (erasing resets it)
um_setup_date() { stat -f %B /var/db/.AppleSetupDone 2>/dev/null; }
