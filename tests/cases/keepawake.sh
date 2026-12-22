# kind: read
# Power › Keep awake and Why the Mac stays awake, on fake commands
# (tests/fake.sh): once "Allow sleep again" has repaired a stop that failed,
# a plain keep-awake ends without admin rights; one with an end stops at that
# time also when the Mac slept in between, shows no negative time, and says
# that the Mac can sleep only when it can. The screen that says why names
# sleep turned off for the whole system, takes no unread value for "Nothing"
# and prints no control character of an app's own text.

. tests/fake.sh
P="$CASE_OUT/pmset"
caff() { app "CUR_G=1; CUR_ITEM=K_it_caff; $1"; }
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

# 2. Why the Mac stays awake. No assertion shows the switch of the whole
# system. $sys is the section on the Mac, $disp what follows it.
fake top 'exit 1'
mv "$FAKE/pmset" "$FAKE/pmset-stock"
fake pmset '
[[ "$*" == "-g assertions" ]] || exec "$FAKE/pmset-stock" "$@"
cat "$CASE_OUT/assertions" 2>/dev/null'
why() {
    out=$(app 'CUR_G=1; CUR_ITEM=K_it_awake; screen_awake' <<< '')
    disp=${out#*Keeping the display on}; sys=${out%"$disp"}
}
none=$'Assertion status system-wide:\n   PreventUserIdleSystemSleep     0\nListed by owning process:'
echo "$none" > "$CASE_OUT/assertions"; sleep_off 1; why
check "sleep turned off: named, not Nothing" \
    eval 'has "$sys" "Sleep is turned off for the whole system" && ! has "$sys" Nothing && has "$disp" Nothing'
# A Mac whose sleep was never turned off has no SleepDisabled line.
printf 'Currently in use:\n sleep                1\n' > "$P.live"; why
check "sleep never turned off, no app: Nothing" has "$sys" Nothing
rm -f "${CASE_OUT:?}/pmset.live"; why
check "the switch unread: not Nothing" eval '! has "$sys" Nothing'
sleep_off 0; rm -f "${CASE_OUT:?}/assertions"; why
check "the apps unread: not Nothing" eval '! has "$out" Nothing'
# U+009B in a program's name; the name an app gives comes in MacRoman, where
# é is the byte \216.
printf '%s\n   pid 501(ex\302\233ample): [0x1] 00:10:20 PreventUserIdleSystemSleep named: "a\033[2Jb\216"\n   pid 502(coreaudiod): [0x2] 00:00:07 PreventUserIdleSystemSleep named: "x"\n\tCreated for PID: 77.\n' \
    "$none" > "$CASE_OUT/assertions"
fake ps 'printf "/Applications/Example.app/pl\007ay\n"'
why; rm -f "${CASE_OUT:?}/fake/ps"
check "an app's own text: listed without its control characters" \
    eval 'has "$sys" "a[2Jb" && has "$sys" "(for play)" && ! grep -q "[[:cntrl:]]" <<< "$sys"'

# 3. A keep-awake with an end. caffeinate -t does not count the time asleep;
# the clock (date) does: here it is $1 seconds later when the screen is drawn.
fake sleep 'exec /bin/sleep 0.01'
fake caffeinate 'echo $$ > "$CASE_OUT/caff.pid"; while kill -0 "$3" 2>/dev/null; do /bin/sleep 0.05; done'
fake date '
[[ "$*" == +%s ]] || exec /bin/date "$@"
for (( i = 0; i < 250; i++ )); do [[ -f "$CASE_OUT/caff.pid" ]] && break; /bin/sleep 0.02; done
n=$(cat "$CASE_OUT/now"); echo "$n"; echo $(( n + $(cat "$CASE_OUT/later") )) > "$CASE_OUT/now"'
# timed <seconds later> <caff_run arguments> — $out is what was drawn, whether
# caffeinate still ran when Enter was awaited, and sleep after it.
timed() {
    rm -f "${CASE_OUT:?}/caff.pid"; echo 1000000 > "$CASE_OUT/now"; echo "$1" > "$CASE_OUT/later"
    out=$(caff "ui_prompt() { REPLY=; kill -0 \$(cat \"\$CASE_OUT/caff.pid\") 2> /dev/null && echo '[runs]' || echo '[ended]'; }
        caff_run $2; echo \"[sleep off: \$(sleep_disabled)]\"" <<< $'\n\n')
}
sleep_off 0
timed 60 '1800 0'
check "30 minutes, after one: goes on" eval 'has "$out" "Time left 0:29:00" && has "$out" "[runs]"'
timed 3600 '1800 0'
check "30 minutes, the Mac slept an hour: ended" \
    eval 'has "$out" "[ended]" && has "$out" "The Mac can sleep normally again" && ! has "$out" "Time left"'
timed -60 '0 0'
check "the clock set back: no negative time" has "$out" "Running for 0:00:00"
sleep_off 1
timed 3600 '1800 0'
check "ended, sleep still off: says that instead" \
    eval 'has "$out" "Sleep is turned off for the whole system" && ! has "$out" "can sleep normally"'
rm -f "${CASE_OUT:?}/pmset.live"
timed 3600 '1800 0'
check "ended, the switch unread: not said to sleep" eval 'has "$out" "[ended]" && ! has "$out" "can sleep normally"'
sleep_off 0
timed 3600 '1800 1'
check "lid closed too: ended, sleep on again after Enter" \
    eval 'has "${out%%Turning sleep back on*}" "[ended]" && has "$out" "The Mac can sleep normally again" && has "$out" "[sleep off: 0]"'
