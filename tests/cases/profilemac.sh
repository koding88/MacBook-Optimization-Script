# kind: write
# Interface › Settings profile on a real Mac: export, change "Recent apps
# in the Dock" by hand, import the file (every differing row, a), read the
# key back, then Put everything back returns the hand-made value, and the
# case restores the value it found. The file goes on the Desktop, or into
# macopt's folder when the Desktop is refused; Import picks it by its
# number on the screen, as other profiles may sit there too. Put everything
# back runs only when its list holds this case's change alone (it acts on
# whatever the runner has left from earlier cases).

scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }

rd() { defaults read com.apple.dock show-recents 2>/dev/null || printf absent; }
put() { # put <0|1|absent>
    case "$1" in
        absent) defaults delete com.apple.dock show-recents 2>/dev/null ;;
        1) defaults write com.apple.dock show-recents -bool true ;;
        *) defaults write com.apple.dock show-recents -bool false ;;
    esac
}
S=$(rd)
printf '     start show-recents = %s\n' "$S"
case "$S" in 0|absent) F=1 ;; *) F=0 ;; esac

check "export" drive en 78 <<'EOF'
timeout 60
key 6
key 6
key 1
expect Done
key
home
key q
EOF
f=$(ls -t "$HOME/Desktop"/macopt-profile-*.txt "$MACOPT_STATE_DIR"/macopt-profile-*.txt 2>/dev/null | head -1)
check "export: a file" test -f "$f"
check "export: show-recents as it was" grep -qx "tw dock.show-recents $S" "$f"
check "export: no per-host row" eval '! grep -q "host" "$f"'
check "export: history rc 0" eq "$(last_rc K_it_profile)" 0

put "$F"
check "import: the list of files" drive en 78 <<EOF
timeout 60
key 6
key 6
key 2
expect ${f##*/}
key 0
home
key q
EOF
# A keycap in colour (TERM=xterm-256color) is " 1 " with no brackets.
n=$(scr en 78 | grep -F "${f##*/}" | sed -nE 's#^ +([0-9]+) +.*#\1#p' | head -n 1)
printf '     profile number: %s\n' "${n:-none}"
check "import: the file is numbered" test -n "$n"
check "import: every differing row" drive en 78 <<EOF
timeout 60
key 6
key 6
key 2
key ${n:-0}
expect Recent apps in the Dock
key a
expect Done
key
home
key q
EOF
check "import: read back as in the file" eq "$(rd)" "$S"
check "import: the hand-made value kept for undo" \
    eq "$(awk -F '\t' '$1 == "tw.dock.show-recents" { print $2 }' "$MACOPT_STATE_DIR/saved.tsv")" "$F"
check "import: history rc 0" eq "$(last_rc K_it_profile)" 0
check "import: saved.tsv holds only this case's record" \
    eq "$(cut -f1 "$MACOPT_STATE_DIR/saved.tsv" | tr '\n' ' ')" "tw.dock.show-recents "

# The list first, answered n: one line, Interface › Dock, or no R at all.
check "Put everything back: the list" drive en 78 <<'EOF'
timeout 60
key r
expect Put everything back
key n
key q
EOF
plan=$(scr en 78 | grep -cE '^  ● .+ › ')
if [[ "$plan" == 1 ]] && scr en 78 | grep -qE '^  ● Interface › Dock$'; then
    check "Put everything back" drive en 50 <<'EOF'
timeout 60
key r
expect Put everything back
key y
expect Everything listed is back
key
key q
EOF
    check "put back: the hand-made value again" eq "$(rd)" "$F"
    check "put back: nothing kept" eval '! grep -q "^tw\." "$MACOPT_STATE_DIR/saved.tsv" 2>/dev/null'
else
    # Said as a skipped part, so run.sh and CI show it was not covered.
    printf '::warning::%s: Put everything back skipped, its list holds %s lines, not only Interface › Dock\n' "$CASE" "$plan" >> "$CASE_OUT/warnings"
    printf 'skip Put everything back: %s lines in its list, not only Interface › Dock\n' "$plan"
fi

put "$S"
killall Dock 2>/dev/null
rm -f "$f"
check "the value found at the start" eq "$(rd)" "$S"
