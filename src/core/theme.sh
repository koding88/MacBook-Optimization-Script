# shellcheck shell=bash
# theme.sh — palette, glyphs, terminal width.
# Sourced by bin/macopt. Do not execute directly.

theme_init() {
    local colors=0
    UI_COLOR=0

    if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
        UI_COLOR=1
        colors=$(tput colors 2>/dev/null || echo 8)
        [[ "$colors" =~ ^[0-9]+$ ]] || colors=0
        (( colors < 8 )) && UI_COLOR=0
    fi

    C_RESET=""; C_BOLD=""
    C_RED=""; C_GREEN=""; C_YELLOW=""
    C_BLUE=""; C_MAGENTA=""; C_CYAN=""
    C_ACCENT=""; C_MUTED=""; C_BORDER=""; C_KBD=""; C_DIM=""
    C_HUE=("" "" "" "" "" "" "" "" "")

    if (( UI_COLOR == 1 && colors >= 256 )); then
        C_RESET=$'\033[0m'
        C_BOLD=$'\033[1m'
        C_RED=$'\033[38;5;203m'
        C_GREEN=$'\033[38;5;114m'
        C_YELLOW=$'\033[38;5;221m'
        C_BLUE=$'\033[38;5;75m'
        C_MAGENTA=$'\033[38;5;176m'
        C_CYAN=$'\033[38;5;80m'
        C_ACCENT=$'\033[38;5;141m'
        C_MUTED=$'\033[38;5;244m'
        C_BORDER=$'\033[38;5;239m'
        C_KBD=$'\033[48;5;237m\033[38;5;255m'
        C_DIM=$'\033[38;5;240m'
        # One hue per menu group, in MENU_GROUPS order.
        C_HUE=(
            $'\033[38;5;75m'
            $'\033[38;5;114m'
            $'\033[38;5;80m'
            $'\033[38;5;203m'
            $'\033[38;5;221m'
            $'\033[38;5;176m'
            $'\033[38;5;110m'
            $'\033[38;5;209m'
            $'\033[38;5;147m'
        )
    elif (( UI_COLOR == 1 )); then
        C_RESET=$'\033[0m'
        C_BOLD=$'\033[1m'
        C_RED=$'\033[31m'
        C_GREEN=$'\033[32m'
        C_YELLOW=$'\033[33m'
        C_BLUE=$'\033[34m'
        C_MAGENTA=$'\033[35m'
        C_CYAN=$'\033[36m'
        C_ACCENT=$'\033[35m'
        C_MUTED=$'\033[90m'
        C_BORDER=$'\033[90m'
        C_KBD=$'\033[7m'
        C_DIM=$'\033[2m'
        C_HUE=("$C_BLUE" "$C_GREEN" "$C_CYAN" "$C_RED" "$C_YELLOW" "$C_MAGENTA"
               "$C_BLUE" "$C_RED" "$C_MAGENTA")
    fi

    # glyphs
    G_OK="✓"
    G_FAIL="✗"
    G_INFO="i"
    G_PROMPT="❯"
    G_SEP="·"
    G_ELL="…"
    G_CHEV="›"
    G_BRAND="◆"
    G_DOT="●"
    G_BAR_ON="█"
    G_BAR_OFF="░"
    G_SPIN=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
    # box lines: rule, section and box_*
    G_H="─"; G_V="│"; G_TL="╭"; G_TR="╮"; G_BL="╰"; G_BR="╯"

    # MACOPT_ASCII=1 (or TERM=dumb): one ASCII cell each, for a terminal that
    # draws East Asian Ambiguous characters (─ ● █ ·) two cells wide.
    UI_ASCII=0
    if [[ ( -n "${MACOPT_ASCII:-}" && "${MACOPT_ASCII:-}" != 0 ) || "${TERM:-}" == dumb ]]; then
        UI_ASCII=1
        G_OK="+"; G_FAIL="x"; G_PROMPT=">"; G_SEP="|"; G_ELL="~"; G_CHEV=">"
        G_BRAND="*"; G_DOT="*"; G_BAR_ON="#"; G_BAR_OFF="."
        G_SPIN=("|" "/" "-" "\\")
        G_H="-"; G_V="|"; G_TL="+"; G_TR="+"; G_BL="+"; G_BR="+"
    fi

    theme_width
}

theme_width() {
    local w="" rows
    # tput reads the size through stdout, which is a pipe inside $(...), and
    # then guesses 80. Ask the terminal itself; COLUMNS still overrides.
    if [[ "${COLUMNS:-}" =~ ^[0-9]+$ ]]; then
        w="$COLUMNS"
    else
        read -r rows w < <(stty size 2>/dev/null < /dev/tty)
    fi
    [[ "$w" =~ ^[0-9]+$ ]] || w=72
    (( w < 50 )) && w=50
    (( w > 78 )) && w=78
    W="$w"
    export W
}

# repeat_utf <count> <string> — bash 3.2 friendly
repeat_utf() {
    local n="$1" ch="$2" out=""
    while (( n-- > 0 )); do
        out+="$ch"
    done
    printf '%s' "$out"
}

# disp_width <string> — terminal cells used.
# 3- and 4-byte UTF-8 sequences are counted as 2 (CJK, emoji), 2-byte as 1.
# Runs under LC_ALL=C so slicing is byte-based.
disp_width() {
    local s="$1"
    local LC_ALL=C
    local i=0 n=${#s} w=0 v

    while (( i < n )); do
        printf -v v '%d' "'${s:i:1}" 2>/dev/null || v=63
        (( v < 0 )) && v=$(( v + 256 ))

        if (( v >= 240 )); then
            w=$(( w + 2 )); i=$(( i + 4 ))
        elif (( v >= 224 )); then
            # 3-byte sequence: wide only for CJK-ish code points.
            local b2 b3 cp
            printf -v b2 '%d' "'${s:i+1:1}" 2>/dev/null || b2=128
            printf -v b3 '%d' "'${s:i+2:1}" 2>/dev/null || b3=128
            (( b2 < 0 )) && b2=$(( b2 + 256 ))
            (( b3 < 0 )) && b3=$(( b3 + 256 ))
            cp=$(( ((v & 15) << 12) | ((b2 & 63) << 6) | (b3 & 63) ))
            if (( cp >= 0x2E80 )); then
                w=$(( w + 2 ))
            else
                w=$(( w + 1 ))
            fi
            i=$(( i + 3 ))
        elif (( v >= 192 )); then
            w=$(( w + 1 )); i=$(( i + 2 ))
        else
            w=$(( w + 1 )); i=$(( i + 1 ))
        fi
    done

    printf '%s' "$w"
}

# trunc_text <width> <text> — fit plain text into <width> cells, ending in "…"
# ($G_ELL).
trunc_text() {
    local width="$1" s="$2"
    if (( $(disp_width "$s") <= width )); then
        printf '%s' "$s"
        return 0
    fi
    # Every character takes at least one cell, so this cut loses nothing.
    s="${s:0:width}"
    while [[ -n "$s" ]] && (( $(disp_width "$s") > width - 1 )); do
        s="${s%?}"
    done
    printf '%s%s' "$s" "$G_ELL"
}

# strip_sgr <string> — the text without SGR color codes
strip_sgr() {
    local s="$1" out=""
    while [[ "$s" == *$'\033['* ]]; do
        out+="${s%%$'\033['*}"
        s="${s#*$'\033['}"
        s="${s#*m}"
    done
    printf '%s' "$out$s"
}

# vis_width <string> — like disp_width, but ignores SGR color codes.
vis_width() {
    disp_width "$(strip_sgr "$1")"
}
