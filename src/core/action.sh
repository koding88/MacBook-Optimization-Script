# shellcheck shell=bash
# action.sh — running real commands: one admin prompt per session, tasks that
# report their true exit status, a result card, and a line in the history.

SUDO_KEEPALIVE=""
SUDO_ASKED=0
TASK_PID=""
# Ctrl-C during a step (see task_run): quit once the step has ended.
TASK_INT=0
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

# auth_sudo — ask for the admin password once (Touch ID if sudo is set up for
# it), then keep the sudo timestamp fresh while macopt runs. Nothing is stored.
auth_sudo() {
    if ! sudo -n true 2>/dev/null; then
        note "$(t K_auth_why)"
        printf '\n'
        sudo -v -p "  $(t K_auth_prompt) " || return 1
        SUDO_ASKED=1
    fi
    if [[ -z "$SUDO_KEEPALIVE" ]]; then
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
# and forget the admin rights macopt asked for, so they do not outlive it.
auth_end() {
    local kids
    if [[ -n "$TASK_PID" ]]; then
        # A step that is a shell function runs in a subshell: stop what it
        # started too. Listed first, stopped after it, so it starts no more.
        kids=$(pgrep -P "$TASK_PID" 2>/dev/null)
        # Out of the job table, so stopping it prints no notice.
        disown "$TASK_PID" 2>/dev/null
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
}

# task_run <text> <command...> — run it, spin while it works, print the real
# result. The output of the first step that fails is kept in TASK_ERR for the
# result card.
task_run() {
    local text rc i=0 old_int stop=""
    # The status line holds a spinner and maybe an exit code: keep it one row.
    text=$(trunc_text "$(( W - 6 ))" "$1")
    shift
    : > "$TASK_LOG"

    if (( UI_COLOR == 1 )); then
        # Ctrl-C does not reach a step run in the background (bash ignores
        # it there), and stopping a delete or an install halfway is worse
        # than finishing it: the step ends and shows its result, then
        # macopt quits.
        TASK_INT=0
        old_int=$(trap -p INT)
        trap 'TASK_INT=1' INT
        "$@" >> "$TASK_LOG" 2>&1 < /dev/null &
        TASK_PID=$!
        printf '\033[?25l'
        while kill -0 "$TASK_PID" 2>/dev/null; do
            # Ctrl-C was heard: say so on the status line while the step ends.
            if (( TASK_INT == 1 )) && [[ -z "$stop" ]]; then
                stop=$(trunc_text "$(( W - 6 ))" "$(t K_task_int)")
                printf '\r\033[K'
            fi
            printf '\r  %s%s%s %s%s%s' \
                "$C_ACCENT" "${G_SPIN[i % ${#G_SPIN[@]}]}" "$C_RESET" \
                "$C_MUTED" "${stop:-$text}" "$C_RESET"
            sleep 0.08
            i=$(( i + 1 ))
        done
        wait "$TASK_PID"
        rc=$?
        TASK_PID=""
        printf '\r\033[K\033[?25h'
        if [[ -n "$old_int" ]]; then eval "$old_int"; else trap - INT; fi
    else
        "$@" >> "$TASK_LOG" 2>&1 < /dev/null
        rc=$?
    fi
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
    (( TASK_INT == 1 )) && { TASK_INT=0; kill -INT $$; }
    return "$rc"
}

# act_result <exit code> <action key> <text when it worked> [pause text]
# Prints the result card, records the run, waits for Enter. In the history,
# a run made by Quick optimize or Put everything back is marked as theirs,
# not as the screen's own Apply or Undo: it tells where a change came from,
# and Quick optimize reads the user's own choices from Apply and Undo.
act_result() {
    local rc="$1" action="$2" ok_text="$3" line n=0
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
        # The last lines the failing command printed, made safe to display.
        while IFS= read -r line; do
            [[ -n "$line" ]] || continue
            box_row "${C_MUTED}$(trunc_text "$(( W - 8 ))" "$line")${C_RESET}"
            n=$(( n + 1 ))
        done < <(LC_ALL=C tr -d '\000-\010\013-\037\177' < "$TASK_ERR" | LC_ALL=C tr '\t' ' ' | tail -n 3)
        (( n == 0 )) && box_row "$(printf "$(t K_exit_code)" "$rc")"
    fi
    box_bottom

    history_add "$CUR_ITEM" "$action" "$rc" || note "$(printf "$(t K_state_warn)" "$(tilde "$STATE_DIR")")"
    ACT_RC="$rc"
    (( ACT_BATCH == 1 )) || pause "${4:-$(t K_press_enter)}"
}

# act_cancel <text> — stop before anything ran (e.g. no admin rights).
act_cancel() {
    printf '\n'
    note "$1"
    ACT_RC=cancel
    (( ACT_BATCH == 1 )) || pause "$(t K_press_enter)"
}
