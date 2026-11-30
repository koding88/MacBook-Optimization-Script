# kind: write
# Troubleshooting › Home folder permissions: the reset, through both
# confirmations. It has no undo, so the check is that it worked and that the
# home folder and the files in it still belong to this user and can be read.

me=$(id -un)
probe="$HOME/macopt-homeperm-probe.txt"
printf 'macopt %s\n' "$$" > "$probe"
dirs=("$HOME" "$HOME/Library" "$HOME/Desktop" "$HOME/Documents" "$PWD")

sigs() { local d; for d in "${dirs[@]}" "$probe"; do stat -f '%N %Su:%Sg %Sp' "$d" 2>&1; done; }
owners() { local d; for d in "${dirs[@]}" "$probe"; do stat -f '%Su' "$d" 2>&1; done | sort -u | tr '\n' ' '; }
readable() { ls "$HOME" > /dev/null && [[ "$(cat "$probe")" == "macopt $$" ]] && [[ -r tests/lib.sh ]]; }

printf '     before:\n%s\n' "$(sigs | sed 's/^/     /')"
check "owned by $me before" eq "$(owners)" "$me "

# Without admin rights it may fail first; macopt then offers to try again
# with them ("y"). When it worked at once, that "y" only leaves the result.
check "reset" drive vi 50 <<'EOF'
timeout 1800
key 8
key 5
key 1
key y
key RESET
expect Hoàn tất|Thử lại với quyền quản trị
key y
home
key q
EOF
log="$CASE_OUT/drive1.vi.50.log"
if sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$log" | tr -s '\r\n ' '   ' | grep -aq 'Thử lại với'; then
    printf '     first try without sudo failed; ran again with sudo\n'
fi
printf '     after:\n%s\n' "$(sigs | sed 's/^/     /')"
check "history: reset rc 0" eq "$(last_rc K_it_homeperm)" 0
check "still owned by $me" eq "$(owners)" "$me "
check "home and files still readable" readable
check "snapshot saved before the reset" test -s "$(ls "$MACOPT_STATE_DIR"/home-permissions-*.txt 2>/dev/null | head -1)"
rm -f "$probe"
