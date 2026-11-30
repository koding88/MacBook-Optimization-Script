# kind: write
# Displays › Change resolution. A: try another size and do not answer; the
# old size comes back by itself after about 15 s. B: try it and keep it,
# then put back the size from before. The mode is read with the same query
# the screen uses (src/jxa/displays.js), from outside macopt.

disp() { osascript -l JavaScript src/jxa/displays.js 2>/dev/null; }
now_mode() { disp | awk -F'|' -v id="$id" '$1 == "D" && $2 == id { print $5, $6, $7, $8, $9 }'; }
# poll — "<epoch>|<mode>" twice a second, until killed
poll() { while :; do printf '%s|%s\n' "$(date +%s)" "$(now_mode)"; sleep 0.5; done; }

out=$(disp)
printf '%s\n' "$out" | sed 's/^/     /'
# The first display the screen lists (rz_displays), and its sizes in the
# screen's order (rz_modes).
read -r id start <<< "$(awk -F'|' '$1 == "D" && $2 ~ /^[0-9]+$/ && ($5 $6 $7 $8 $9) ~ /^[0-9]+$/ { print $2, $5, $6, $7, $8, $9; exit }' <<< "$out")"
modes=$(awk -F'|' -v id="$id" '$1 == "M" && $2 == id && ($3 $4 $5 $6 $7) ~ /^[0-9]+$/ { print $3, $4, $5, $6, $7 }' <<< "$out" \
    | sort -k1,1nr -k2,2nr -k3,3nr)
if [[ -z "$id" || -z "$start" ]]; then
    printf 'FAIL no display in displays.js output\n'
    exit 1
fi

# The size to try: a smaller 1x one, else any other.
n=0; pick=""; alt=""
while read -r w h pw ph hz; do
    [[ -n "$w" ]] || continue
    n=$(( n + 1 ))
    [[ "$w $h $pw $ph" == "${start% *}" ]] && continue
    [[ -z "$alt" ]] && alt="$n|$w $h $pw $ph $hz"
    [[ -z "$pick" ]] && (( pw == w && w < ${start%% *} )) && pick="$n|$w $h $pw $ph $hz"
done <<< "$modes"
pick="${pick:-$alt}"
if [[ -z "$pick" ]]; then
    printf 'skip display %s lists no size other than the one in use (%s)\n' "$id" "$start"
    exit $(( FAILS > 0 ))
fi
num="${pick%%|*}"
target="${pick#*|}"
printf '     display %s: %s, trying size %s: %s\n' "$id" "$start" "$num" "$target"

# A: not kept
poll > "$CASE_OUT/modes.a.txt" 2> /dev/null &
pp=$!
check "A: try and do not answer" drive en 78 <<EOF
timeout 45
key 9
key 2
key 1
key $num
key y
expect Keep this size
expect The old size is back
key
home
key q
EOF
kill "$pp" 2>/dev/null
wait "$pp" 2>/dev/null
t1=$(awk -F'|' -v m="$target" '$2 == m { print $1; exit }' "$CASE_OUT/modes.a.txt")
t2=$(awk -F'|' -v m="$target" -v s="$start" 'on && $2 == s { print $1; exit } $2 == m { on = 1 }' "$CASE_OUT/modes.a.txt")
printf '     trial size seen at %s, old size back at %s\n' "${t1:-never}" "${t2:-never}"
check "A: the trial size was in use" eq "$([[ -n "$t1" ]] && printf yes)" yes
check "A: back by itself after 10-30 s" eq "$([[ -n "$t1" && -n "$t2" ]] && (( t2 - t1 >= 10 && t2 - t1 <= 30 )) && printf yes)" yes
check "A: old size in use" eq "$(now_mode)" "$start"
check "A: history: nothing recorded" eq "$(last_rc K_it_res)" ""

# B: kept, then put back
check "B: try and keep" drive vi 50 <<EOF
timeout 45
key 9
key 2
key 1
key $num
key y
expect Giữ kích thước này
key y
expect Hoàn tất
key
home
key q
EOF
check "B: new size in use" eq "$(now_mode)" "$target"
check "B: history: apply rc 0" eq "$(last_rc K_it_res)" 0

check "B: put back the size from before" drive zh 50 <<'EOF'
timeout 45
key 9
key 2
key 1
key r
key y
expect 保留这个尺寸
key y
expect 完成
key
home
key q
EOF
check "B: old size in use" eq "$(now_mode)" "$start"
check "B: history: undo rc 0" eq "$(last_rc K_it_res)" 0
