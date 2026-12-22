# shellcheck shell=bash
# i18n.sh — language detection, picker, persistence.

i18n_load() {
    local code="$1"
    local file

    case "$code" in
        en|vi|zh) ;;
        *) return 1 ;;
    esac

    file="$MACOPT_ROOT/src/i18n/${code}.sh"
    [[ -f "$file" ]] || return 1

    # shellcheck source=/dev/null
    . "$file"
    MACOPT_LANG="$code"
    export MACOPT_LANG
    return 0
}

i18n_detect() {
    local l="${MACOPT_SYS_LOCALE:-${LC_ALL:-${LANG:-}}}"
    case "$l" in
        vi*) printf 'vi' ;;
        zh*) printf 'zh' ;;
        *)   printf 'en' ;;
    esac
}

i18n_save() {
    config_write_lang "$1"
}

# Sets PICK_RESULT instead of printing, so the UI stays on the terminal.
# i18n_pick [cancel] — with "cancel", 0, Enter and the end of input leave
# PICK_RESULT empty (keep the language); without it they pick English.
i18n_pick() {
    local choice none=en
    [[ "${1:-}" == cancel ]] && none=""

    while :; do
        screen_clear
        ui_header
        section "Language ${G_SEP} Ngôn ngữ ${G_SEP} 语言"
        printf '\n'
        ui_item 1 "English"    "en"
        ui_item 2 "Tiếng Việt" "vi"
        ui_item 3 "中文"       "zh"
        [[ -z "$none" ]] && ui_item 0 "$(t K_menu_back)"
        printf '\n  %s%s%s ' "$C_ACCENT" "$G_PROMPT" "$C_RESET"

        read -r choice || { PICK_RESULT="$none"; return 0; }
        case "$choice" in
            ""|0) PICK_RESULT="$none"; return 0 ;;
            1)    PICK_RESULT="en"; return 0 ;;
            2)    PICK_RESULT="vi"; return 0 ;;
            3)    PICK_RESULT="zh"; return 0 ;;
        esac
    done
}

# i18n_unsaved — the next menu says, in the language in use, that it could not
# be saved
i18n_unsaved() {
    MENU_MSG="$(printf "$(t K_lang_unsaved)" "$(tilde "$MACOPT_CONFIG")")"
}

i18n_change() {
    local saved=1
    i18n_pick cancel
    [[ -n "$PICK_RESULT" ]] || return 0
    i18n_save "$PICK_RESULT" || saved=0
    i18n_load "$PICK_RESULT"
    (( saved == 1 )) || { i18n_unsaved; return 0; }

    screen_clear
    ui_header
    printf '\n'
    ok "$(t K_lang_saved)"
    note "$(t K_lang_hint)"
    sleep 1
}

# t <key> — falls back to the key itself when a translation is missing.
t() {
    local key="$1"
    local value="${!1:-}"
    printf '%s' "${value:-$key}"
}
