# shellcheck shell=bash
# smc.sh — read-only SMC values through src/jxa/smc.js (no root, no writes).
# Research and the local test: research_notes/Xác minh trực tuyến/aldente_tgpro.md §1.

SMC_JS="$MACOPT_ROOT/src/jxa/smc.js"

# smc_read KEY... — fills SMC_OUT with "KEY TYPE VALUE" lines; keys that do not
# exist on this Mac are simply missing.
smc_read() {
    SMC_OUT=$(osascript -l JavaScript "$SMC_JS" read "$@" 2>/dev/null)
    return 0
}

# smc_get KEY — the value from the last smc_read, or nothing
smc_get() {
    awk -v k="$1" '$1 == k { print $3; exit }' <<< "$SMC_OUT"
}

# smc_temps — "KEY VALUE" for every temperature key with a plausible value
smc_temps() {
    osascript -l JavaScript "$SMC_JS" temps 2>/dev/null
}
