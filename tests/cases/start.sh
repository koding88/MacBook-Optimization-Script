# kind: read
# Start-up and the menu: a HOME that is missing, ends in a slash or is reached
# through a link; a language that cannot be saved; the height of a long group
# with a message in it. bin/macopt itself only runs with options that end it at
# once.

. tests/fake.sh

start() { /bin/bash bin/macopt "$@" 2>&1 < /dev/null; printf 'rc=%s\n' "$?"; }
# The lines of bin/macopt that set HOME.
home_lines() { sed -n "/^set -u/,/^MACOPT_ROOT=/{ /HOME/p; }" bin/macopt; }

for how in "unset HOME" "HOME="; do
    check "no HOME ($how): the account's own" eq "$(eval "$how; $(home_lines)"; echo "$HOME")" "$(unset HOME; cd -P ~ && pwd -P)"
done
check "no HOME: --version" eval '[[ "$(unset HOME; start --version)" == "macopt "*$'"'\n'"'"rc=0" ]]'
check "no HOME: --help" eval '(unset HOME; start --help) | grep -qx "usage:"'
check "no HOME: uninstall.sh --help" eval '(unset HOME; /bin/bash uninstall.sh --help) | grep -q "^usage:"'
# --restore-all stops here in any case: there is no terminal.
check "HOME is no folder: said, exit status 1" \
    eq "$(HOME="$CASE_OUT/none"; start --restore-all)" "macopt: HOME is not a folder: $CASE_OUT/none. Set it to your home folder and start again."$'\nrc=1'

# HOME as those lines set it, then a delete as Cleanup does it: it takes only
# real paths below HOME.
R="${CASE_OUT:?}/home/real"
export -f home_lines
out=$(app 'H="${CASE_OUT:?}/home"; mkdir -p "$H/real/Library/Caches/com.example.app"; ln -s real "$H/link"
    HOME="$H/link/"
    eval "$(home_lines)"; echo "$HOME"
    cl_rm "${CASE_OUT:?}/home/real/Library/Caches/com.example.app"; echo "rc=$?"' < /dev/null)
check "HOME through a link, with a slash: a cache can be deleted" eq "$out" "$R"$'\nrc=0'
check "... and is gone" eval '[[ -d "$R/Library/Caches" && ! -e "$R/Library/Caches/com.example.app" ]]'

# ---------------------------------------------------------------- language
# ~/.config cannot be written. First start: the lines of bin/macopt that pick
# the language, with 3 typed; then key L with 2.
out=$(app 'C="${CASE_OUT:?}/home/.config"; mkdir -p "$C"; chmod 555 "$C"; sleep() { :; }
    first() { CLI_LANG=""; MENU_MSG=""; eval "$(sed -n "/^CODE=/,/^# At most once a day/p" bin/macopt)"; printf "\nFIRST %s: %s\n" "$MACOPT_LANG" "$MENU_MSG"; }
    CLI_RESTORE=0; first <<< 3
    MENU_MSG=""; i18n_change <<< 2; printf "\nL %s: %s\n" "$MACOPT_LANG" "$MENU_MSG"
    chmod 755 "$C"; first <<< 3
    chmod 000 "$C/macopt/config"; config_read_lang 2>&1; rm -f "${CASE_OUT:?}/home/.config/macopt/config"
    i18n_save() { return 1; }; sleep_disabled() { echo 1; }; first <<< 3' < /dev/null)
said=$(grep -E '^(FIRST|L) ' <<< "$out")
check "language not saved: said in the menu, in the language chosen" \
    eq "$(sed -n 1p <<< "$said")" "FIRST zh: 语言未能保存（~/.config/macopt/config）：仅在退出前有效。"
check "key L: the same" eq "$(sed -n 2p <<< "$said")" "L vi: Chưa lưu được ngôn ngữ (~/.config/macopt/config): chỉ dùng đến khi thoát."
check "language saved: nothing to say" eq "$(sed -n 3p <<< "$said")" "FIRST zh: "
check "not saved, and sleep left off: both are said" eq "$(sed -n 4p <<< "$said")" \
    "$(sed -n 1p <<< "$said") $(sed -n 's/^K_caff_left_on="\(.*\)"$/\1/p' src/i18n/zh.sh)"
check "a language file that cannot be read: no shell error" eval '! grep -q "Permission denied" <<< "$out"'

# A LANG or LC_ALL that macOS has no data for (vi_VN on macOS 13; here a name
# that none has) puts every program macopt runs in the C locale, whatever
# LC_CTYPE says: ps then gives "M-C" for letters with accents. The first guess
# of the language still reads the original.
locale_lines() { sed -n '/^MACOPT_SYS_LOCALE=/,/^esac$/p' bin/macopt; }
loc() { env -u LC_ALL -u LC_CTYPE -u LANG "$@" /bin/bash -c "$(locale_lines)"'
    echo "$(/usr/bin/locale charmap) $(printf %s Trình | /usr/bin/cut -c1-4) ${LANG:-} from $MACOPT_SYS_LOCALE"'; }
check "a LANG macOS lacks: programs read UTF-8" eq "$(loc LANG=xx_XX.UTF-8)" "UTF-8 Trìn  from xx_XX.UTF-8"
check "an LC_ALL macOS lacks: the same" eq "$(loc LANG=en_US.UTF-8 LC_ALL=xx_XX.UTF-8)" "UTF-8 Trìn  from xx_XX.UTF-8"
check "one it has is left alone" eq "$(loc LANG=fr_FR.UTF-8)" "UTF-8 Trìn fr_FR.UTF-8 from fr_FR.UTF-8"

# ---------------------------------------------------------------- the menu
# Rows of a group with 11 items (2) and one with 10 (8) when a one-line message
# is shown, at 50 columns, where the keys have the least room. Only these two
# groups are built: the whole menu takes a second.
out=$(app '. src/core/ui.sh; screen_clear() { :; }; i18n_load vi; COLUMNS=50; theme_width
    ui_header > "$CASE_OUT/header"; ui_header() { cat "$CASE_OUT/header"; }
    for i in "${!ITEMS[@]}"; do [[ "${ITEMS[i]}" == [28]"|"* ]] || unset "ITEMS[i]"; done
    for MENU_AT in 2 8; do
        MENU_MSG="x: y"; ui_main_menu <<< "" > "$CASE_OUT/menu"
        echo "$(grep -c "" "$CASE_OUT/menu") rows, $(sed "s/$(printf "\033")\[[0-9;]*m//g" "$CASE_OUT/menu" | grep -cE "^ +[0-9]+  [^ ]") items"
    done' < /dev/null)
check "10 or 11 items and a message fit 24 lines" eq "$out" $'24 rows, 11 items\n23 rows, 10 items'
