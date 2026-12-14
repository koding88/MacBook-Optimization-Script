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
        # Grey 243 is the one text grey with 4.5:1 on white and on black.
        C_MUTED=$'\033[38;5;243m'
        C_BORDER=$'\033[38;5;239m'
        C_KBD=$'\033[48;5;237m\033[38;5;255m'
        C_DIM=$'\033[38;5;243m'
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
# Combining marks (a decomposed "ệ"), joiners and variation selectors take
# none; half-width katakana and the emoji below U+2E80 are the exceptions.
# Runs under LC_ALL=C so slicing is byte-based.
disp_width() {
    local s="$1"
    local LC_ALL=C
    local i=0 n=${#s} w=0 v z=0 j p=-9 e=-9

    while (( i < n )); do
        printf -v v '%d' "'${s:i:1}" 2>/dev/null || v=63
        (( v < 0 )) && v=$(( v + 256 ))
        j=$z; z=0

        if (( v >= 240 )); then
            # After a zero-width joiner an emoji joins the one before it; a
            # flag is two regional indicators (F0 9F 87 A6-BF), one cell each.
            if (( j == 1 )); then
                :
            elif [[ "${s:i+1:2}" == $'\x9f\x87' ]]; then
                w=$(( w + 1 ))
            else
                w=$(( w + 2 ))
            fi
            i=$(( i + 4 )); e=$i
        elif (( v >= 224 )); then
            # 3-byte sequence: wide only for CJK-ish code points.
            local b2 b3 cp
            printf -v b2 '%d' "'${s:i+1:1}" 2>/dev/null || b2=128
            printf -v b3 '%d' "'${s:i+2:1}" 2>/dev/null || b3=128
            (( b2 < 0 )) && b2=$(( b2 + 256 ))
            (( b3 < 0 )) && b3=$(( b3 + 256 ))
            cp=$(( ((v & 15) << 12) | ((b2 & 63) << 6) | (b3 & 63) ))
            if (( j == 1 && cp >= 0x2000 && cp < 0x2E80 )); then
                :   # a symbol joined to the emoji before it
            elif (( cp < 0x1AB0 || (cp >= 0x1E00 && cp < 0x200B) )); then
                w=$(( w + 1 )); p=$i
            elif (( cp >= 0x2E80 )); then
                if (( (cp >= 0xFE00 && cp <= 0xFE0E) || (cp >= 0xFE20 && cp <= 0xFE2F) )); then
                    :   # variation selectors, combining half marks
                elif (( cp == 0xFE0F )); then
                    # Makes the narrow symbol just before it (❤) a 2-cell emoji.
                    (( p == i - 3 )) && w=$(( w + 1 ))
                elif (( (cp >= 0xFF61 && cp <= 0xFFDC) || (cp >= 0xFFE8 && cp <= 0xFFEE) )); then
                    w=$(( w + 1 ))   # half-width forms
                else
                    w=$(( w + 2 ))
                fi
            elif (( cp == 0x200D )); then
                (( e == i )) && z=1   # joins only after an emoji
            elif (( (cp >= 0x200B && cp <= 0x200F) || (cp >= 0x1AB0 && cp <= 0x1AFF) \
                    || (cp >= 0x1DC0 && cp <= 0x1DFF) || (cp >= 0x20D0 && cp <= 0x20FF) )); then
                :   # zero-width spaces and marks, combining marks
            elif (( cp >= 0x231A && cp <= 0x2B55 && ( cp <= 0x231B || cp == 0x2329 \
                    || cp == 0x232A || (cp >= 0x23E9 && cp <= 0x23EC) || cp == 0x23F0 \
                    || cp == 0x23F3 || cp == 0x25FD || cp == 0x25FE || cp == 0x2614 \
                    || cp == 0x2615 || (cp >= 0x2648 && cp <= 0x2653) || cp == 0x267F \
                    || cp == 0x2693 || cp == 0x26A1 || cp == 0x26AA || cp == 0x26AB \
                    || cp == 0x26BD || cp == 0x26BE || cp == 0x26C4 || cp == 0x26C5 \
                    || cp == 0x26CE || cp == 0x26D4 || cp == 0x26EA || cp == 0x26F2 \
                    || cp == 0x26F3 || cp == 0x26F5 || cp == 0x26FA || cp == 0x26FD \
                    || cp == 0x2705 || cp == 0x270A || cp == 0x270B || cp == 0x2728 \
                    || cp == 0x274C || cp == 0x274E || (cp >= 0x2753 && cp <= 0x2755) \
                    || cp == 0x2757 || (cp >= 0x2795 && cp <= 0x2797) || cp == 0x27B0 \
                    || cp == 0x27BF || cp == 0x2B1B || cp == 0x2B1C || cp == 0x2B50 \
                    || cp == 0x2B55 ) )); then
                w=$(( w + 2 ))   # emoji such as ✅ ⭐ ⌚
            else
                w=$(( w + 1 )); p=$i
            fi
            i=$(( i + 3 ))
            (( cp >= 0x2000 && cp < 0x2E80 || cp == 0xFE0F )) && e=$i
        elif (( v >= 192 )); then
            # U+0300-036F (CC xx, CD 80-AF): combining marks take no cell.
            if (( v < 204 || v > 205 )); then
                w=$(( w + 1 ))
            elif (( v == 205 )); then
                local c2
                printf -v c2 '%d' "'${s:i+1:1}" 2>/dev/null || c2=128
                (( c2 < 0 )) && c2=$(( c2 + 256 ))
                (( c2 < 176 )) || w=$(( w + 1 ))
            fi
            i=$(( i + 2 ))
        else
            w=$(( w + 1 )); i=$(( i + 1 ))
        fi
    done

    printf '%s' "$w"
}

# trunc_text <width> <text> — fit plain text into <width> cells, ending in "…"
# ($G_ELL).
trunc_text() {
    local width="$1" s="$2" n k
    if (( $(disp_width "$s") <= width )); then
        printf '%s' "$s"
        return 0
    fi
    # Most characters take at least one cell, so <width> of them is enough;
    # marks take none, so take more while there is room.
    n=$width
    s="${2:0:n}"
    while k=$(disp_width "$s"); (( k < width && n < ${#2} )); do
        n=$(( n + width - k ))
        s="${2:0:n}"
    done
    while [[ -n "$s" ]] && (( k > width - 1 )); do
        s="${s%?}"
        k=$(disp_width "$s")
    done
    # The marks after the last letter belong to it.
    while [[ "${2:${#s}:1}" == [![:ascii:]] ]] && (( $(disp_width "${2:${#s}:1}") == 0 )); do
        s="${2:0:${#s}+1}"
    done
    # A mark can widen its letter (U+FE0F after ❤): then both go.
    while [[ -n "$s" ]] && (( $(disp_width "$s") > width - 1 )); do
        s="${s%?}"
        while [[ -n "$s" && "${2:${#s}:1}" == [![:ascii:]] ]] && (( $(disp_width "${2:${#s}:1}") == 0 )); do
            s="${s%?}"
        done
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
