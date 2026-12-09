# kind: write
# Put everything back (key R, macopt --restore-all): change .DS_Store on
# network drives, the Dock (recommended set) and the firewall (Public Wi-Fi
# preset), and turn sleep off for the whole system as a cut-short Keep awake
# would leave it; put all four back in one go, and read each one back. Then
# nothing is left to put back; then the same through --restore-all.

FW=/usr/libexec/ApplicationFirewall/socketfilterfw
ds_val() { defaults read com.apple.desktopservices DSDontWriteNetworkStores 2>/dev/null || printf absent; }
dock_all() {
    local k
    for k in autohide-delay autohide-time-modifier mineffect launchanim; do
        printf '%s=%s\n' "$k" "$(defaults read com.apple.dock "$k" 2>/dev/null || printf absent)"
    done
}
fw_all() {
    local o
    for o in --getglobalstate --getstealthmode --getblockall --getallowsigned; do
        "$FW" "$o" 2>&1
    done
}
kept() { grep -E $'^(ds|tw|fw)\\.' "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null; }
differs() { [[ "$1" != "$2" ]]; }
# undo_rc <item key> — the result of its last run by Put everything back
undo_rc() {
    awk -F '\t' -v k="$1" '$2 == k && $3 == "K_act_ra" { rc = $4 } END { print rc }' \
        "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null
}
rc_of() { "$@" > /dev/null 2>&1; printf '%s' "$?"; }

sleep_off() { pmset -g 2>/dev/null | awk '$1 == "SleepDisabled" { print $2; exit }'; }

ds0=$(ds_val); dock0=$(dock_all); fw0=$(fw_all)
# On the runners pmset -g has no SleepDisabled line until sleep is turned off.
check "sleep allowed at start" eval '[[ "$(sleep_off)" != 1 ]]'
check "sleep turned off" sudo -n pmset -a disablesleep 1

check "change three things" drive en 78 <<'KEYS'
key 5
key 8
key 1
expect Done
key
home
key 6
key 2
key r
expect Done
key
home
key 4
key 2
key 2
expect Done
key
home
key q
KEYS
check ".DS_Store changed" eq "$(ds_val)" 1
check "Dock changed" differs "$(dock_all)" "$dock0"
check "firewall changed" differs "$(fw_all)" "$fw0"

check "put everything back" drive en 78 <<'KEYS'
key r
expect Put everything back
key y
expect Everything listed is back
key
key q
KEYS
check ".DS_Store back" eq "$(ds_val)" "$ds0"
check "Dock back" eq "$(dock_all)" "$dock0"
check "firewall back" eq "$(fw_all)" "$fw0"
check "sleep allowed again" eq "$(sleep_off)" 0
check "nothing kept" eq "$(kept)" ""
check "history: .DS_Store undo rc 0" eq "$(undo_rc K_it_ds)" 0
check "history: Dock undo rc 0" eq "$(undo_rc K_it_dock)" 0
check "history: firewall undo rc 0" eq "$(undo_rc K_it_fw)" 0
check "history: keep awake rc 0" eq "$(last_rc K_it_caff)" 0

check "nothing left" drive zh 50 <<'KEYS'
key r
expect 没有需要恢复的内容
key
key q
KEYS

check "--restore-all needs a terminal (exit 2)" eq "$(rc_of ./bin/macopt --restore-all < /dev/null)" 2

check "change again" drive vi 50 <<'KEYS'
key 5
key 8
key 1
expect Hoàn tất
key
home
key q
KEYS
check ".DS_Store changed again" eq "$(ds_val)" 1
export DRIVE_ARGS=--restore-all
check "--restore-all" drive vi 50 <<'KEYS'
key y
expect Mọi mục trong
key
KEYS
unset DRIVE_ARGS
check ".DS_Store back again" eq "$(ds_val)" "$ds0"

# Never leave the runner unable to sleep, whatever failed above.
sudo -n pmset -a disablesleep 0 > /dev/null 2>&1 || true
