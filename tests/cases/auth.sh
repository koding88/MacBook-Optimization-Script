# kind: read
# Admin rights (auth_sudo and auth_end in src/core/action.sh), on a fake sudo
# that remembers the password in a file ($S/ticket), as the real one does for
# some minutes: macopt keeps that ticket fresh while it runs and forgets it
# at the end, also one the user had before; when the refresh has ended (the
# Mac slept for longer than the ticket lasts) the next action starts it
# again; when the password is refused, no step runs.

. tests/fake.sh
S="$CASE_OUT/st"
mkdir -p "$S"
export S
# $S/refuse: a wrong password.
fake sudo '
case " $* " in
    *" -k "*) rm -f "$S/ticket"; exit 0 ;;
    *" -n "*)
        [[ -f "$S/ticket" ]] && exit 0
        echo "sudo: a password is required" >&2; exit 1 ;;
    *" -v "*)
        [[ -f "$S/refuse" ]] && { echo "sudo: 3 incorrect password attempts" >&2; exit 1; }
        : > "$S/ticket" ;;
esac
exit 0'
txt() { app "t $1" < /dev/null; }
clean() { rm -f "$S"/*; rm -rf "$MACOPT_STATE_DIR"; : > "$CALLS"; }
# Every run below ends with auth_end: a refresh left behind would keep the
# output open for its 50 s of sleep.

# 1. The password once, then a refresh that dies and is started again.
clean
out=$(app '
up() { local i; for (( i = 0; i < 40; i++ )); do pgrep -P "$SUDO_KEEPALIVE" > /dev/null && return 0; sleep 0.05; done; return 1; }
auth_sudo; echo "rc=$?"; up && echo "refresh: running"
a=$SUDO_KEEPALIVE; auth_sudo; [[ "$SUDO_KEEPALIVE" == "$a" ]] && echo "refresh: one is enough"
kill "$a"; for (( i = 0; i < 40; i++ )); do kill -0 "$a" 2>/dev/null || break; sleep 0.05; done
auth_sudo; echo "again rc=$?"; [[ "$SUDO_KEEPALIVE" != "$a" ]] && up && echo "refresh: running again"
b=$SUDO_KEEPALIVE; auth_end; for (( i = 0; i < 40; i++ )); do kill -0 "$b" 2>/dev/null || break; sleep 0.05; done
kill -0 "$b" 2>/dev/null || echo "refresh: ended with macopt"' < /dev/null 2>&1)
check "password accepted" grep -qx "rc=0" <<< "$out"
check "the ticket is kept fresh" grep -qx "refresh: running" <<< "$out"
check "by one refresh, not one per action" grep -qx "refresh: one is enough" <<< "$out"
check "a refresh that ended is started again" grep -qx "refresh: running again" <<< "$out"
check "it ends with macopt" grep -qx "refresh: ended with macopt" <<< "$out"
check "the password is asked for once" eq "$(grep -c -- '-v -p' "$CALLS")" 1
check "the ticket is forgotten at the end" eval '[[ ! -e "$S/ticket" ]]'

# 2. A ticket the user had before macopt: not asked, but forgotten too, since
# macopt has kept it alive.
clean; : > "$S/ticket"
app 'auth_sudo; auth_end' < /dev/null > /dev/null 2>&1
check "own ticket: no question" eval '! called "^sudo -v -p"'
check "own ticket: forgotten at the end" eval 'called "^sudo -k" && [[ ! -e "$S/ticket" ]]'

# 3. The password is refused: hard drive protection as the example.
clean; : > "$S/refuse"
out=$(app 'CUR_G=1; CUR_ITEM=K_it_sms; sms_on; printf "\nACT_RC=%s\n" "$ACT_RC"; auth_end' <<< $'\n' 2>&1)
check "password refused: nothing runs" eval '! called "^sudo -n pmset"'
check "password refused: cancelled, not failed" eval 'grep -qx "ACT_RC=cancel" <<< "$out" && [[ -z "$(last_rc K_it_sms)" ]]'
check "password refused: says that nothing was run" grep -qF "$(txt K_auth_fail)" <<< "$out"
