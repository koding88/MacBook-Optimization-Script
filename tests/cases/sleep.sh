# kind: write
# Power › Sleep mode: hibernate, then "sleep only, no image", each read back
# with pmset and undone through the TUI.

# "AC.hibernatemode=0 AC.standby=1 …" for every power source, from pmset
pm_snap() {
    pmset -g custom 2>/dev/null | awk '
        /Power:$/ { s = $1 }
        $1 == "hibernatemode" || $1 == "standby" || $1 == "autopoweroff" { printf "%s.%s=%s ", s, $1, $2 }'
}

# pm_vals <key> — its values over every power source, one per line, sorted
pm_vals() { pmset -g custom 2>/dev/null | awk -v k="$1" '$1 == k { print $2 }' | sort -u; }

# pm_live <key> — the value in force now (pmset -g)
pm_live() { pmset -g 2>/dev/null | awk -v k="$1" '$1 == k { print $2; exit }'; }

before=$(pm_snap)
printf '     start: %s\n' "$before"

# Apple silicon virtual Macs have no hibernatemode: the presets are greyed
# out and picking one changes nothing.
if [[ -z "$(pm_vals hibernatemode)" ]]; then
    check "presets greyed out" drive en 78 <<'EOF'
key 2
key 3
expect Apple default +this Mac has no sleep image setting
key 3
expect Sleep mode
home
key q
EOF
    check "unchanged" eq "$(pm_snap)" "$before"
    check "history: nothing ran" eq "$(last_rc K_it_sleep)" ""
    printf 'skip apply and undo: pmset has no hibernatemode on this Mac\n'
    return 0
fi
check "one hibernatemode" eq "$(pm_vals hibernatemode | grep -c .)" 1

# 1. Hibernate every time (hibernatemode 25), undone in Chinese at 50 columns.
check "apply hibernate" drive en 78 <<'EOF'
key 2
key 3
key 3
expect Type y then Enter
key y
expect Done
key
home
key q
EOF
check "hibernatemode 25 (custom)" eq "$(pm_vals hibernatemode)" 25
check "hibernatemode 25 (live)" eq "$(pm_live hibernatemode)" 25
check "history: apply rc 0" eq "$(last_rc K_it_sleep)" 0

check "undo hibernate" drive zh 50 <<'EOF'
key 2
key 3
key 4
expect 完成
key
home
key q
EOF
check "back as it was" eq "$(pm_snap)" "$before"
check "history: undo rc 0" eq "$(last_rc K_it_sleep)" 0

# 2. Sleep only, no image: hibernatemode 0, standby 0 and autopoweroff 0
# where the Mac has them.
want="hibernatemode 0"
[[ -n "$(pm_vals standby)" ]] && want+=" standby 0"
[[ -n "$(pm_vals autopoweroff)" ]] && want+=" autopoweroff 0"
# pm_all <key> <value> [<key> <value>…] — every power source holds every pair
pm_all() {
    while (( $# >= 2 )); do
        [[ "$(pm_vals "$1")" == "$2" ]] || return 1
        shift 2
    done
}

# shellcheck disable=SC2086
if pm_all $want; then
    check "no image: already set" drive vi 50 <<'EOF'
key 2
key 3
key 2
expect Đã cài sẵn rồi
key
home
key q
EOF
    check "unchanged" eq "$(pm_snap)" "$before"
else
    check "apply no image" drive vi 50 <<'EOF'
key 2
key 3
key 2
expect Gõ y rồi Enter
key y
expect Hoàn tất
key
home
key q
EOF
    printf '     now: %s\n' "$(pm_snap)"
    # shellcheck disable=SC2086
    check "pmset: $want" pm_all $want
    check "no sleep image" eq "$(ls /var/vm/sleepimage 2>/dev/null)" ""
    check "history: apply rc 0" eq "$(last_rc K_it_sleep)" 0

    check "undo no image" drive en 50 <<'EOF'
key 2
key 3
key 4
expect Done
key
home
key q
EOF
    check "back as it was" eq "$(pm_snap)" "$before"
    check "history: undo rc 0" eq "$(last_rc K_it_sleep)" 0
fi
