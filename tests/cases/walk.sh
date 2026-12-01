# kind: read
# Open every item of every group and go back, then About, History, Put
# everything back and Quick optimize (their lists, not confirmed) and Update
# (a checkout: it only names the git command), in each language of
# $WALK_LANGS (default all three) at each width of $WALK_COLS (default 78
# and 50).
# Nothing is confirmed. Four items act as soon as they open (a report file on
# the Desktop, a speed test, sudo for DNS and Wi-Fi); they are opened on CI
# only.
WALK_CI_ONLY=" K_it_report K_it_netq K_it_dns K_it_wifi "

walk_steps() {
    local g k last="" i=0
    printf 'timeout 180\n'
    while IFS='|' read -r g k; do
        [[ "$g" == "$last" ]] || { last=$g; i=0; }
        i=$(( i + 1 ))
        if [[ "${GITHUB_ACTIONS:-}" != true && "$WALK_CI_ONLY" == *" $k "* ]]; then
            continue
        fi
        printf 'key %s\nkey %s\nhome\n' "$g" "$i"
    done < <(sed -n 's/^[[:space:]]*"\([1-9]\)|\([A-Za-z_]*\)|.*/\1|\2/p' src/menu.sh)
    printf 'key a\nhome\nkey h\nhome\nkey r\nhome\nkey o\nhome\nkey u\nhome\nkey q\n'
}

for lang in ${WALK_LANGS:-en vi zh}; do
    for cols in ${WALK_COLS:-78 50}; do
        check "walk $lang $cols" drive "$lang" "$cols" < <(walk_steps)
    done
done
