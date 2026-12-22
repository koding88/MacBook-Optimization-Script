# shellcheck shell=bash
# action.sh — running real commands: one admin prompt per session, tasks that
# report their true exit status, a result card, and a line in the history.

SUDO_KEEPALIVE=""
SUDO_ASKED=0
TASK_PID=""
# Ctrl-C once an action has started its steps (see task_run): the step ends,
# and so does the action (its other steps, its check, its result card and
# History line); then macopt quits (task_quit_if_stopped). TASK_STOP: heard.
# ACT_TRAP: 1 from the action's first step until it ends, with ACT_INT the
# INT trap from before it.
TASK_STOP=0
ACT_TRAP=0
ACT_INT=""
# Put everything back runs several actions in a row: they share one screen
# and do not wait for Enter. ACT_RC is the last one's result (cancel: stopped
# before anything ran).
ACT_BATCH=0
ACT_RC=""
# Quick optimize asks once for its whole plan: while it runs the plan, the
# confirmation each step would ask for is already answered (ui_confirm).
# Put everything back never sets it.
ACT_AUTO=0
# Items an action left alone when it ran although they were picked (an app
# opened since the list was made, Xcode running); the rest still counts.
ACT_LEFT=0
# 1 once the action has started a step. In a batch a Ctrl-C can be heard
# before that, while the action reads its values: then none of them starts.
ACT_RAN=0

# auth_sudo — ask for the admin password once (Touch ID if sudo is set up for
# it), then keep the sudo timestamp fresh while macopt runs. Nothing is stored.
# 1 when no step may run; the caller says that nothing was run.
auth_sudo() {
    if ! sudo -n true 2>/dev/null; then
        note "$(t K_auth_why)"
        printf '\n'
        sudo -v -p "  $(t K_auth_prompt) " || return 1
        # With timestamp_timeout=0 sudo keeps no timestamp: every step (sudo
        # -n) would fail after the right password. -v first: a rule for some
        # commands only refuses `true`; with verifypw=always it is -v that is
        # refused.
        if ! sudo -n -v 2>/dev/null && ! sudo -n true 2>/dev/null; then
            note "$(t K_auth_every)"
            return 1
        fi
    fi
    # Kept fresh by macopt from here on, so it is forgotten at exit
    # (auth_end), also one the user had before.
    SUDO_ASKED=1
    # The refresh ends when it comes too late (the Mac slept longer than the
    # timestamp lasts): start it again.
    if [[ -z "$SUDO_KEEPALIVE" ]] || ! kill -0 "$SUDO_KEEPALIVE" 2>/dev/null; then
        (
            # Stopping this subshell must also stop its sleep.
            nap=""
            trap 'kill "$nap" 2>/dev/null; exit 0' TERM
            while kill -0 "$MACOPT_PID" 2>/dev/null; do
                sudo -n -v 2>/dev/null || exit 0
                sleep 50 &
                nap=$!
                wait "$nap"
            done
        ) &
        SUDO_KEEPALIVE=$!
        # Out of the job table, so stopping it at exit prints nothing.
        disown "$SUDO_KEEPALIVE" 2>/dev/null
    fi
    return 0
}

# auth_end — on exit: stop a task still running (Ctrl-C), stop the keep-alive,
# and forget the admin rights macopt used, so they do not outlive it.
auth_end() {
    local kids
    if [[ -n "$TASK_PID" ]]; then
        # A step that is a shell function runs in a subshell: stop what it
        # started too. Listed first, stopped after it, so it starts no more.
        kids=$(pgrep -P "$TASK_PID" 2>/dev/null)
        # Out of the job table, so stopping it prints no notice. It leads
        # its own process group (task_run): the group goes with it.
        disown "$TASK_PID" 2>/dev/null
        kill -- "-$TASK_PID" 2>/dev/null
        kill "$TASK_PID" 2>/dev/null
        # shellcheck disable=SC2086
        [[ -z "$kids" ]] || kill $kids 2>/dev/null
    fi
    [[ -n "$SUDO_KEEPALIVE" ]] && kill "$SUDO_KEEPALIVE" 2>/dev/null
    (( SUDO_ASKED == 1 )) && sudo -k 2>/dev/null
    SUDO_KEEPALIVE=""
    return 0
}

# act_open <description> — the screen every action starts from. The caller's
# group and item come from menu_dispatch (CUR_G, CUR_ITEM).
act_open() {
    if (( ACT_BATCH == 0 )); then
        screen_clear
        ui_header
    fi
    printf '\n'
    breadcrumb "$(t "${MENU_GROUPS[CUR_G]}")" "$(t "$CUR_ITEM")" "${C_HUE[CUR_G]}"
    [[ -n "${1:-}" ]] && { printf '\n'; note "$1"; }
    printf '\n'
    : > "$TASK_ERR"
    ACT_RAN=0
}

# task_run <text> <command...> — run it, spin while it works, print the real
# result. The output of the first step that fails is kept in TASK_ERR for the
# result card.
task_run() {
    local text rc i=0 stop="" tty=0
    # The status line holds a spinner and maybe an exit code: keep it one row.
    text=$(trunc_text "$(( W - 6 ))" "$1")
    shift
    : > "$TASK_LOG"
    # Stopped before the action's first step (see ACT_RAN).
    (( ACT_BATCH == 1 && TASK_STOP == 1 && ACT_RAN == 0 )) && return 130
    ACT_RAN=1

    # Stopping a delete or an install halfway is worse than finishing it, so
    # Ctrl-C waits. The step runs in a process group of its own (set -m), so
    # the terminal's Ctrl-C does not reach it either, also when it would catch
    # it (node, docker). The same without colours.
    act_trap_start
    # Bash 3.2 can warn "child setpgid ... Operation not permitted" when the
    # step started first: not to the screen, where it cut into the status line.
    set -m
    { "$@" >> "$TASK_LOG" 2>&1 < /dev/null & } 2>/dev/null
    TASK_PID=$!
    set +m
    (( UI_COLOR == 1 )) && printf '\033[?25l'
    # Not bash's "Killed: 9" job line for a step ended below: the card says
    # why. Its stderr is off the screen until the step is reaped.
    exec 9>&2 2>/dev/null
    while kill -0 "$TASK_PID" 2>/dev/null; do
        # In its own process group a step that reads the terminal is stopped
        # (T) and would never end: about once a second, end it as failed;
        # KILL when it is still there a second later.
        if (( i % 12 == 11 )); then
            if (( tty == 1 )); then
                kill -KILL -- "-$TASK_PID" 2>/dev/null; kill -KILL "$TASK_PID" 2>/dev/null
            elif [[ "$(ps -o stat= -p "$TASK_PID" 2>/dev/null)" == T* ]]; then
                tty=1
                # The group, and the step itself should set -m not have made one.
                kill -CONT -- "-$TASK_PID" 2>/dev/null; kill -CONT "$TASK_PID" 2>/dev/null
                kill -- "-$TASK_PID" 2>/dev/null; kill "$TASK_PID" 2>/dev/null
                printf '%s\n' "$(t K_task_tty)" >> "$TASK_ERR"
            fi
        fi
        # Ctrl-C was heard: say so while the step ends.
        if (( TASK_STOP == 1 )) && [[ -z "$stop" ]]; then
            stop=$(trunc_text "$(( W - 6 ))" "$(t K_task_int)")
            if (( UI_COLOR == 1 )); then printf '\r\033[K'; else printf '  %s\n' "$stop"; fi
        fi
        if (( UI_COLOR == 1 )); then
            printf '\r  %s%s%s %s%s%s' \
                "$C_ACCENT" "${G_SPIN[i % ${#G_SPIN[@]}]}" "$C_RESET" \
                "$C_MUTED" "${stop:-$text}" "$C_RESET"
        fi
        i=$(( i + 1 ))
        # Not in the foreground: bash 3.2 drops a Ctrl-C that comes just as a
        # command it waits for ends, but never one that comes during `wait`.
        sleep 0.08 &
        wait "$!"
    done
    wait "$TASK_PID"
    rc=$?
    exec 2>&9 9>&-
    TASK_PID=""
    (( UI_COLOR == 1 )) && printf '\r\033[K\033[?25h'
    # The tests look for shell errors in what each step printed: only into
    # a .task log they made (a plain file, never through a link).
    [[ "${MACOPT_TEST_ERRLOG:-}" == *.task && -f "$MACOPT_TEST_ERRLOG" && ! -L "$MACOPT_TEST_ERRLOG" ]] \
        && cat "$TASK_LOG" 2>/dev/null >> "$MACOPT_TEST_ERRLOG"

    if (( rc == 0 )); then
        printf '  %s%s%s %s\n' "$C_GREEN" "$G_OK" "$C_RESET" "$text"
    else
        [[ -s "$TASK_ERR" ]] || cp "$TASK_LOG" "$TASK_ERR" 2>/dev/null
        printf '  %s%s%s %s %s(%s)%s\n' "$C_RED" "$G_FAIL" "$C_RESET" "$(trunc_text "$(( W - 22 ))" "$text")" \
            "$C_MUTED" "$(printf "$(t K_exit_code)" "$rc")" "$C_RESET"
    fi
    return "$rc"
}

# task_stopped — at the top of a loop over items that do not depend on each
# other (caches, logs, models): 0 after a Ctrl-C, so no new item starts. The
# result card says the rest was left as it was.
task_stopped() {
    (( TASK_STOP == 1 )) || return 1
    printf '%s\n' "$(t K_task_left)" >> "$TASK_ERR"
    return 0
}

# act_trap_start — from here until the action ends (act_trap_end), Ctrl-C only
# says to quit once it has.
act_trap_start() {
    (( ACT_TRAP == 0 )) || return 0
    ACT_INT=$(trap -p INT)
    ACT_TRAP=1
    trap 'TASK_STOP=1' INT
}

# act_trap_end — the action is over: Ctrl-C quits at once again.
act_trap_end() {
    (( ACT_TRAP == 1 )) || return 0
    if [[ -n "$ACT_INT" ]]; then eval "$ACT_INT"; else trap - INT; fi
    ACT_TRAP=0
}

# task_quit_if_stopped — the action is over (or it waits for the user, see
# pause and ui_prompt): Ctrl-C quits at once again, and after a Ctrl-C
# heard during it macopt quits now, as asked.
task_quit_if_stopped() {
    act_trap_end
    (( TASK_STOP == 1 )) || return 0
    printf '\n'
    exit 130
}

# act_error — for the card of a step that failed: the last three lines it
# printed, made safe to display and wrapped, in 6 rows at most. macopt's own
# reason is the last line, so that one gets its rows first; what does not fit
# ends in "…". 1 when nothing was printed.
act_error() {
    local lines=() line i k left=6 rows out=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == *[!\ ]* ]] && lines[${#lines[@]}]="$line"
    done < <(LC_ALL=C tr -d '\000-\010\013-\037\177' < "$TASK_ERR" | LC_ALL=C tr '\t' ' ' | tail -n 3)
    for (( i = ${#lines[@]} - 1; i >= 0 && left > 0; i-- )); do
        # A progress bar can be one line of 30 KB: no more than can show.
        wrap_text "$(( W - 8 ))" "${lines[i]:0:(W - 8) * (left + 1)}"
        rows=""
        for (( k = 0; k < ${#WRAPPED[@]} && k < left; k++ )); do
            line="${WRAPPED[k]}"
            (( k == left - 1 && ${#WRAPPED[@]} > left )) \
                && line=$(trunc_text "$(( W - 8 ))" "$line ${WRAPPED[k + 1]}")
            rows+="$(box_row "${C_MUTED}$line${C_RESET}")"$'\n'
        done
        left=$(( left - k ))
        out="$rows$out"
    done
    printf '%s' "$out"
    [[ -n "$out" ]]
}

# act_result <exit code> <action key> <text when it worked> [pause text]
# Prints the result card, records the run, waits for Enter. In the history,
# a run made by Quick optimize or Put everything back is marked as theirs,
# not as the screen's own Apply or Undo: it tells where a change came from,
# and Quick optimize reads the user's own choices from Apply and Undo.
act_result() {
    local rc="$1" action="$2" ok_text="$3" line
    # Never started (see ACT_RAN): the batch's summary says so.
    if (( rc != 0 && ACT_BATCH == 1 && TASK_STOP == 1 && ACT_RAN == 0 )); then
        ACT_RC=cancel
        return 0
    fi
    if (( ACT_AUTO == 1 )); then
        action=K_act_qo
    elif (( ACT_BATCH == 1 )); then
        action=K_act_ra
    fi

    printf '\n'
    if (( rc == 0 )); then
        box_top "${C_GREEN}${G_OK}${C_RESET} ${C_BOLD}$(t K_done)${C_RESET}"
        wrap_text "$(( W - 8 ))" "$ok_text"
        for line in "${WRAPPED[@]}"; do
            box_row "$line"
        done
    else
        box_top "${C_RED}${G_FAIL}${C_RESET} ${C_BOLD}$(t K_failed)${C_RESET}"
        act_error || box_row "$(printf "$(t K_exit_code)" "$rc")"
    fi
    box_bottom

    history_add "$CUR_ITEM" "$action" "$rc" || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
    ACT_RC="$rc"
    # A batch (Quick optimize, Put everything back) stops after this action
    # and quits after its summary.
    (( ACT_BATCH == 1 )) || task_quit_if_stopped
    (( ACT_BATCH == 1 )) || pause "${4:-$(t K_press_enter)}"
}

# act_cancel <text> — stop before anything ran (e.g. no admin rights).
act_cancel() {
    printf '\n'
    note "$1"
    ACT_RC=cancel
    (( ACT_BATCH == 1 )) || task_quit_if_stopped
    (( ACT_BATCH == 1 )) || pause "$(t K_press_enter)"
}
