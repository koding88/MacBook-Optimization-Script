# kind: read
# Before the menu: a HOME that is missing, ends in a slash or is reached
# through a link. bin/macopt itself only runs with options that end it at once.

. tests/fake.sh

start() { /bin/bash bin/macopt "$@" 2>&1 < /dev/null; printf 'rc=%s\n' "$?"; }
# The lines of bin/macopt that set HOME.
home_lines() { sed -n "/^set -u/,/^MACOPT_ROOT=/{ /HOME/p; }" bin/macopt; }

for how in "unset HOME" "HOME="; do
    check "no HOME ($how): the account's own" eq "$(eval "$how; $(home_lines)"; echo "$HOME")" "$(unset HOME; cd -P ~ && pwd -P)"
done
check "no HOME: --version" eval '[[ "$(unset HOME; start --version)" == "macopt "*$'"'\n'"'"rc=0" ]]'
check "no HOME: --help" eval '(unset HOME; start --help) | grep -qx "usage:"'
check "no HOME: uninstall.sh --help" eval '(unset HOME; /bin/bash uninstall.sh --help) | grep -q "^usage:"'
# --restore-all stops here in any case: there is no terminal.
check "HOME is no folder: said, exit status 1" \
    eq "$(HOME="$CASE_OUT/none"; start --restore-all)" "macopt: HOME is not a folder: $CASE_OUT/none. Set it to your home folder and start again."$'\nrc=1'

# HOME as those lines set it, then a delete as Cleanup does it: it takes only
# real paths below HOME.
R="${CASE_OUT:?}/home/real"
export -f home_lines
out=$(app 'H="${CASE_OUT:?}/home"; mkdir -p "$H/real/Library/Caches/com.example.app"; ln -s real "$H/link"
    HOME="$H/link/"
    eval "$(home_lines)"; echo "$HOME"
    cl_rm "${CASE_OUT:?}/home/real/Library/Caches/com.example.app"; echo "rc=$?"' < /dev/null)
check "HOME through a link, with a slash: a cache can be deleted" eq "$out" "$R"$'\nrc=0'
check "... and is gone" eval '[[ -d "$R/Library/Caches" && ! -e "$R/Library/Caches/com.example.app" ]]'
