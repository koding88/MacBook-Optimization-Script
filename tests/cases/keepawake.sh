# kind: read
# Power › Keep awake, on fake commands (tests/fake.sh): once "Allow sleep
# again" has repaired a stop that failed, a plain keep-awake ends without
# admin rights.

. tests/fake.sh
P="$CASE_OUT/pmset"
caff() { app "CUR_G=1; CUR_ITEM=K_it_caff; $1"; }
txt() { app "t $1" < /dev/null; }
has() { tr -s ' \n' ' ' <<< "$1" | grep -qF -- "$2"; }
sleep_off() { printf 'System-wide power settings:\n SleepDisabled\t\t%s\n' "$1" > "$P.live"; }
rcs() { cut -f4 "$MACOPT_STATE_DIR/history.tsv" | tr '\n' ' '; }

# As the real one: ends with the process it is told to wait for.
fake caffeinate 'while kill -0 "$3" 2>/dev/null; do /bin/sleep 0.2; done'
# sudo without a password works until nosudo exists (its ticket ran out).
mv "$FAKE/sudo" "$FAKE/sudo-stock"
fake sudo '
[[ -f "$CASE_OUT/nosudo" ]] && { echo "sudo: a password is required" >&2; exit 1; }
exec "$FAKE/sudo-stock" "$@"'

# 1. A stop that failed left macopt holding sleep (CAFF_LID).
sleep_off 1
caff 'CAFF_LID=1; caff_allow; touch "$CASE_OUT/nosudo"; caff_run 1800 0' <<< $'\n\n\n' > "$CASE_OUT/allow.out"
rm -f "${CASE_OUT:?}/nosudo"
check "Allow sleep again, then 30 minutes: both done" eq "$(rcs)" "0 0 "
