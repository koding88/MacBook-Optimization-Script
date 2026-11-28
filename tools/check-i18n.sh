#!/bin/bash
# check-i18n.sh — fail if any language is missing a key, or code asks for one
# that does not exist. Run before touching UI strings.

set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1

fail=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

keys() { grep -oE '^K_[A-Za-z0-9_]+=' "$1" | tr -d '=' | sort -u; }

keys src/i18n/en.sh > "$tmp/base"

for f in src/i18n/*.sh; do
    keys "$f" > "$tmp/cur"
    if ! diff -q "$tmp/base" "$tmp/cur" >/dev/null; then
        printf 'key mismatch: %s\n' "$(basename "$f")"
        diff "$tmp/base" "$tmp/cur" | sed 's/^/   /'
        fail=1
    fi
done

# every key referenced as $(t K_...) or t K_... must exist
grep -rhoE 't K_[A-Za-z0-9_]+' bin src --include='*.sh' --include='macopt' \
    | sed 's/^t //' | sort -u > "$tmp/used"

# keys stored as data in the menu table are invisible to the grep above
grep -oE 'K_[A-Za-z0-9_]+' src/menu.sh 2>/dev/null | sort -u >> "$tmp/used"
sort -u -o "$tmp/used" "$tmp/used"

while read -r k; do
    if ! grep -qx "$k" "$tmp/base"; then
        printf 'missing key: %s\n' "$k"
        fail=1
    fi
done < "$tmp/used"

if (( fail == 0 )); then
    printf 'i18n OK — %s keys x %s languages\n' \
        "$(wc -l < "$tmp/base" | tr -d ' ')" \
        "$(ls src/i18n/*.sh | wc -l | tr -d ' ')"
fi

exit "$fail"
