# shellcheck shell=bash
# about.sh — read-only info screen.

screen_about() {
    screen_clear
    ui_header
    printf '\n  %s%s%s\n' "$C_MUTED" "$(t K_tagline)" "$C_RESET"
    section "$(t K_about_title)"
    printf '\n'

    kv "$(t K_about_ver_label)"    "${MACOPT_VERSION} — $(t K_about_ver_tag)"
    kv "$(t K_about_author_label)" "$(t K_about_author_value)"
    kv "$(t K_about_lic_label)"    "$(t K_about_lic_value)"
    kv "$(t K_about_state_label)" "$(t K_about_state_value)"
    kv "$(t K_about_repo_label)"  "$(t K_about_repo_value)"

    printf '\n'
    note "$(t K_about_note)"
    pause "$(t K_press_enter)"
}
