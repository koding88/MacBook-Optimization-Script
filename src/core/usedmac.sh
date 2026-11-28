# shellcheck shell=bash
# usedmac.sh — read-only facts for "Used Mac check". No sudo.
# research_notes/Xác minh trực tuyến/used_mac_inspection.md; the author's order
# for SMART (reports/…, 28/11): build the C helper from source when the
# Command Line Tools are there, else a prebuilt helper, else JXA, else diskutil.

HELPER_SRC="$MACOPT_ROOT/helpers/nvme_smart.c"
HELPER_PREBUILT="$MACOPT_ROOT/helpers/bin/nvme_smart"

# ---------------------------------------------------------------- model
# UM_NAME "MacBook Pro (16-inch, 2023)", UM_YEAR 2023, UM_MONTH (3/6/10 from
# Early/Mid/Late, else 6). Apple silicon has the name in the device tree;
# Intel names come from ServerInformation's table. Empty when unknown.
um_model_read() {
    local name="" f id
    name=$(ioreg -p IODeviceTree -rd1 -n product 2>/dev/null \
        | sed -n 's/.*"product-name" = <"\(.*\)">.*/\1/p' | head -1)
    if [[ -z "$name" ]]; then
        id=$(sysctl -n hw.model 2>/dev/null)
        for f in /System/Library/PrivateFrameworks/ServerInformation.framework/Versions/A/Resources/{en,English}.lproj/SIMachineAttributes.plist; do
            [[ -r "$f" && -n "$id" ]] || continue
            name=$(plutil -extract "$id._LOCALIZABLE_.marketingModel" xml1 -o - "$f" 2>/dev/null \
                | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p' | head -1)
            [[ -n "$name" ]] && break
        done
    fi
    UM_NAME="$name"; UM_YEAR=""; UM_MONTH=6
    [[ "$name" =~ (19|20)([0-9]{2}) ]] && UM_YEAR="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
    case "$name" in
        *Early*) UM_MONTH=3 ;;
        *Mid*)   UM_MONTH=6 ;;
        *Late*)  UM_MONTH=10 ;;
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
# prebuilt); 1 when there is none. Call it directly, not in $( ). A built helper is kept per source hash in
# macopt's own folder; a prebuilt one must match its .sha256 and must not be
# quarantined (Gatekeeper would refuse an unnotarised download).
smart_helper() {
    local sum bin dir="$STATE_DIR/helpers" tmp want
    SM_HELPER=""
    if [[ -r "$HELPER_SRC" ]]; then
        sum=$(shasum -a 256 "$HELPER_SRC" 2>/dev/null | cut -c1-12)
        bin="$dir/nvme_smart-$sum"
        if [[ -n "$sum" && -x "$bin" && -O "$bin" ]]; then
            SM_VIA=built; SM_HELPER="$bin"; return 0
        fi
        if [[ -n "$sum" ]] && clt_ok; then
            mkdir -p -m 700 "$dir" 2>/dev/null
            if [[ -d "$dir" && -O "$dir" ]] && tmp=$(mktemp "$dir/.build.XXXXXX") \
                && clang -arch "$(uname -m)" -mmacosx-version-min=10.15 -O2 \
                    -framework IOKit -framework CoreFoundation "$HELPER_SRC" -o "$tmp" >/dev/null 2>&1 \
                && chmod 700 "$tmp" && mv -f "$tmp" "$bin"; then
                SM_VIA=built; SM_HELPER="$bin"; return 0
            fi
            rm -f "${tmp:-}" 2>/dev/null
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

# smart_read — SM_VIA built | prebuilt | jxa | diskutil | ""; SM_<key> from
# the helper's "key=value" lines (digits only, anything else is dropped);
# SM_OK 1 when lifetime counters were read. SSD_MODEL, SSD_BYTES, SSD_STATUS.
smart_read() {
    local out="" k v info
    SM_VIA=""; SM_OK=0
    for k in critical_warning temperature_k spare spare_threshold percent_used \
             data_units_read data_units_written power_cycles power_on_hours \
             unsafe_shutdowns media_errors error_log_entries; do
        printf -v "SM_$k" '%s' ""
    done

    if smart_helper; then
        out=$("$SM_HELPER" disk0 2>/dev/null) || out=""
    fi
    if [[ -z "$out" ]]; then
        out=$(osascript -l JavaScript "$MACOPT_ROOT/src/jxa/nvme_smart.js" disk0 2>/dev/null)
        [[ "$out" == ERR* ]] && out=""
        [[ -n "$out" ]] && SM_VIA=jxa
    fi
    while IFS='=' read -r k v; do
        case "$k" in
            critical_warning|temperature_k|spare|spare_threshold|percent_used|data_units_read|\
            data_units_written|power_cycles|power_on_hours|unsafe_shutdowns|media_errors|error_log_entries)
                [[ "$v" =~ ^[0-9]+$ ]] && printf -v "SM_$k" '%s' "$v" ;;
        esac
    done <<< "$out"
    [[ -n "$SM_data_units_written" ]] && SM_OK=1

    info=$(diskutil info disk0 2>/dev/null)
    SSD_MODEL=$(awk -F': *' '/Device \/ Media Name:/ { print $2; exit }' <<< "$info")
    SSD_BYTES=$(sed -n 's/.*Disk Size:.*(\([0-9]*\) Bytes).*/\1/p' <<< "$info" | head -1)
    SSD_STATUS=$(awk -F': *' '/SMART Status:/ { print $2; exit }' <<< "$info")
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
    io=$(ioreg -rn AppleSmartBattery -w0 2>/dev/null | sed 's/^[ |+-]*//')
    [[ -n "$io" ]] || return 0
    BA_CYC=$(io_top "$io" CycleCount)
    BA_DES=$(io_top "$io" DesignCapacity)
    BA_NOM=$(io_top "$io" NominalChargeCapacity)
    [[ "$PLAT_ARCH" == intel && -z "$BA_NOM" ]] && BA_NOM=$(io_top "$io" MaxCapacity)
    BA_PF=$(io_top "$io" PermanentFailureStatus)

    bd=$(awk '$1 == "\"BatteryData\"" && $2 == "=" { print; exit }' <<< "$io")
    top=$(grep -o '"TotalOperatingTime"=[0-9]*' <<< "$bd" | head -1); top="${top##*=}"
    upd=$(grep -o '"UpdateTime"=[0-9]*' <<< "$bd" | head -1); upd="${upd##*=}"
    [[ "$top" =~ ^[0-9]+$ && "$upd" =~ ^[0-9]+$ ]] && (( top > 0 && upd > top * 3600 )) \
        && BA_START=$(( upd - top * 3600 ))
    BA_QMAX_CYC=$(grep -o '"CycleCountLastQmax"=[0-9]*' <<< "$bd" | head -1); BA_QMAX_CYC="${BA_QMAX_CYC##*=}"

    ser=$(io_top "$io" Serial); ser="${ser//\"/}"
    [[ -z "$ser" ]] && { ser=$(grep -o '"Serial"="[^"]*"' <<< "$bd" | head -1); ser="${ser#*=\"}"; ser="${ser%\"}"; }
    if [[ "${ser:3:4}" =~ ^([0-9])([0-9]{2})[0-9]$ ]]; then
        y="${BASH_REMATCH[1]}"; BA_SER_W=$(( 10#${BASH_REMATCH[2]} ))
        # One digit of year: the latest decade that is not in the future.
        BA_SER_Y=$(( $(date +%Y) / 10 * 10 + y ))
        (( BA_SER_Y > $(date +%Y) )) && BA_SER_Y=$(( BA_SER_Y - 10 ))
        (( BA_SER_W >= 1 && BA_SER_W <= 53 )) || { BA_SER_Y=""; BA_SER_W=""; }
    fi
    return 0
}

# um_setup_date — epoch when Setup Assistant last finished (erasing resets it)
um_setup_date() { stat -f %B /var/db/.AppleSetupDone 2>/dev/null; }
