# kind: write
# Troubleshooting › Restart a service: each one that runs here is restarted
# through the menu and must come back under a new PID (pgrep). macopt offers
# nothing that logs out, restarts WindowServer/loginwindow or touches the
# network, so nothing is left out for that reason.

PROCS=(Dock Finder SystemUIServer ControlCenter NotificationCenter coreaudiod bluetoothd)

rs_pid() { # rs_pid <index> — as macopt looks for it: the user's own, or root's
    if (( $1 >= 5 )); then
        pgrep -x "${PROCS[$1]}" 2>/dev/null | head -n 1
    else
        pgrep -U "$(id -u)" -x "${PROCS[$1]}" 2>/dev/null | head -n 1
    fi
}

new_pid() { # new_pid <index> <old> — running again, under another PID
    local p
    p=$(rs_pid "$1")
    printf '     %s: %s → %s\n' "${PROCS[$1]}" "$2" "${p:-none}"
    [[ -n "$p" && "$p" != "$2" ]]
}

gone() { # gone <pid> — that process ended (coreaudiod comes back on demand)
    printf '     coreaudiod %s: ' "$1"
    if ps -p "$1" > /dev/null 2>&1; then printf 'still running\n'; return 1; fi
    printf 'ended, now %s\n' "$(rs_pid 5 || true)"
}

user_steps="" root_steps="" old=() ran=0
for (( i = 0; i < ${#PROCS[@]}; i++ )); do
    old[i]=$(rs_pid "$i")
    if [[ -z "${old[i]}" ]]; then
        printf '     skip %s: not running on this runner\n' "${PROCS[i]}"
        continue
    fi
    ran=$(( ran + 1 ))
    if (( i < 5 )); then
        user_steps+="key $(( i + 1 ))"$'\n'
        (( i == 1 )) && user_steps+="key y"$'\n'   # Finder asks first
        user_steps+="expect Done"$'\n'"key"$'\n'
    else
        # Sound and Bluetooth ask first, and need admin rights.
        root_steps+="key $(( i + 1 ))"$'\n'"key y"$'\n'"expect 完成"$'\n'"key"$'\n'
    fi
done

if [[ -n "$user_steps" ]]; then
    check "restart the user's services" drive en 78 <<EOF
key 8
key 2
${user_steps}home
key q
EOF
    for (( i = 0; i < 5; i++ )); do
        [[ -n "${old[i]}" ]] && check "${PROCS[i]} back with a new PID" new_pid "$i" "${old[i]}"
    done
fi

if [[ -n "$root_steps" ]]; then
    check "restart sound and Bluetooth" drive zh 50 <<EOF
key 8
key 2
${root_steps}home
key q
EOF
    [[ -n "${old[5]}" ]] && check "coreaudiod stopped" gone "${old[5]}"
    [[ -n "${old[6]}" ]] && check "bluetoothd back with a new PID" new_pid 6 "${old[6]}"
fi

check "history: $ran restarts, each rc 0" eq "$(awk -F '\t' '$2 == "K_it_restart" && $4 == 0' "$MACOPT_STATE_DIR/history.tsv" 2>/dev/null | wc -l | tr -d ' ')" "$ran"
