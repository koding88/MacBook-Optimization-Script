# kind: read
# Open every item of every group and go back, in each language at 50 and 78
# columns. Nothing is confirmed, so nothing changes.

walk_steps() {
    local g n i
    printf 'timeout 180\n'
    while read -r g n; do
        for (( i = 1; i <= n; i++ )); do
            printf 'key %s\nkey %s\nhome\n' "$g" "$i"
        done
    done < <(menu_counts)
    printf 'key q\n'
}

for lang in en vi zh; do
    for cols in 78 50; do
        check "walk $lang $cols" drive "$lang" "$cols" < <(walk_steps)
    done
done
