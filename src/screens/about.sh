# shellcheck shell=bash
# about.sh — read-only info screen.

# The wordmark, from `python3 tools/logo.py grid`: m "mac", g "opt",
# i the dark inset of a counter.
ABOUT_LOGO=(
    "                           g  "
    "mmmm  mmmm mmmm gggg gggg gggg"
    "m m m    m m    g  g g  g  g  "
    "mimim mmmm miii giig giig  gii"
    "mimim miim miii giig giig  gii"
    "mimim mmmm mmmm gggg gggg  ggg"
    "                     g        "
)

# logo_sgr <cell> <38|48> — the colour of a grid cell as fore- or background
logo_sgr() {
    local n
    if (( ${#C_RESET} == 0 )); then LOGO_SGR=""; return 0; fi
    if [[ "$C_GREEN" == *38\;5* ]]; then
        case "$1" in m) n=249 ;; g) n=78 ;; *) n=238 ;; esac
        LOGO_SGR=$'\033['"$2;5;${n}m"
    else
        case "$1" in m) n=7 ;; g) n=2 ;; *) n=0 ;; esac
        LOGO_SGR=$'\033['"$(( $2 - 8 + n ))m"
    fi
}

# about_logo — two grid rows per terminal line, with half blocks
about_logo() {
    local r c t b line w="${#ABOUT_LOGO[0]}"
    # Half blocks are Ambiguous too: no wordmark in ASCII mode.
    (( UI_ASCII == 0 && W >= w + 4 )) || return 0
    printf '\n'
    for (( r = 0; r < 7; r += 2 )); do
        line=""
        for (( c = 0; c < w; c++ )); do
            t="${ABOUT_LOGO[r]:c:1}"
            b=" "
            (( r + 1 < 7 )) && b="${ABOUT_LOGO[r+1]:c:1}"
            if (( ${#C_RESET} == 0 )); then
                # No colour: the inset is left empty.
                [[ "$t" == i ]] && t=" "
                [[ "$b" == i ]] && b=" "
                [[ "$t" != " " ]] && t=m
                [[ "$b" != " " ]] && b=m
            fi
            if [[ "$t" == " " && "$b" == " " ]]; then
                line+=" "
            elif [[ "$t" == "$b" ]]; then
                logo_sgr "$t" 38; line+="${LOGO_SGR}█"
            elif [[ "$b" == " " ]]; then
                logo_sgr "$t" 38; line+="${LOGO_SGR}▀"
            elif [[ "$t" == " " ]]; then
                logo_sgr "$b" 38; line+="${LOGO_SGR}▄"
            else
                logo_sgr "$t" 38; line+="$LOGO_SGR"
                logo_sgr "$b" 48; line+="${LOGO_SGR}▀${C_RESET}"
            fi
        done
        printf '  %s%s\n' "$line" "$C_RESET"
    done
}

screen_about() {
    local ver="$MACOPT_VERSION"
    # A release is X.Y.Z or X.Y.Z-beta.N; anything else runs from a checkout.
    if [[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+$ ]]; then
        ver+=" — $(t K_about_ver_beta)"
    elif [[ ! "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        ver+=" — $(t K_about_ver_tag)"
    fi
    screen_clear
    ui_header
    about_logo
    printf '\n  %s%s%s\n' "$C_MUTED" "$(t K_tagline)" "$C_RESET"
    section "$(t K_about_title)"
    printf '\n'

    kv "$(t K_about_ver_label)"    "$ver"
    kv "$(t K_about_author_label)" "$(t K_about_author_value)"
    kv "$(t K_about_lic_label)"    "$(t K_about_lic_value)"
    kv "$(t K_about_repo_label)"  "$(t K_about_repo_value)"

    printf '\n'
    note "$(t K_about_note)"
    pause "$(t K_press_enter)"
}
