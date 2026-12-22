# kind: read
# Cleanup › AI models on fake commands: opening the screen only measures and
# asks Ollama over HTTP (never the ollama command, which would open the
# app); models go only through ollama rm and hf cache rm, after a list where
# nothing is picked, the "cannot be undone" warning and y; each delete is
# read back; and the agents' data is only measured. The real ollama, hf,
# claude, curl and launchctl are never run: each has a fake first on PATH.
# What this shell inherits must not move a folder or a server, or take the
# colours from hf.
unset NO_COLOR \
    OLLAMA_MODELS OLLAMA_HOST HF_HOME HF_HUB_CACHE HUGGINGFACE_HUB_CACHE \
    HF_XET_CACHE XDG_CACHE_HOME TORCH_HOME CLAUDE_CONFIG_DIR CODEX_HOME \
    http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY no_proxy NO_PROXY
. tests/fake.sh

S="$CASE_OUT/st"
mkdir -p "$S"
OLD="$HOME/.ollama/models"
HFD="$HOME/.cache/huggingface/hub"
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1024 count="$2" 2>/dev/null; }

# curl answers as an Ollama server while $S/ol.up exists (only once when
# $S/curl.once exists: the server stops right after)
fake curl '[[ -f "$S/ol.up" ]] || exit 7; [[ -f "$S/curl.once" ]] && rm -f "${CASE_OUT:?}/st/ol.up"; printf "{\"version\":\"0.12.3\"}"'
# ollama: with no server it would open the app; "ls" prints $S/ol.ls (and
# stops the server when $S/ol.die exists); "rm" drops that line and the
# model's file, unless $S/ol.keep exists; exit code from $S/ol.rc. With
# $S/ol.rmdie the server stops right after an rm. The server it was given is
# logged too.
fake ollama '
printf "ollama-host %s\n" "${OLLAMA_HOST:-}" >> "$CALLS"
[[ -f "$S/ol.up" ]] || { echo "ollama-would-open-the-app" >> "$CALLS"; exit 1; }
case "$1" in
    ls) [[ -f "$S/ol.ls.rc" ]] && exit "$(cat "$S/ol.ls.rc")"
        cat "$S/ol.ls"; [[ -f "$S/ol.die" ]] && rm -f "${CASE_OUT:?}/st/ol.up"; exit 0 ;;
    rm) [[ -f "$S/ol.keep" ]] || {
            grep -v "^$2 " "$S/ol.ls" > "$S/ol.new"; mv "$S/ol.new" "$S/ol.ls"
            m="${OLLAMA_MODELS:-$OLD}"; rm -f "${CASE_OUT:?}/${m#"$CASE_OUT"/}/blobs/$2"; }
        [[ -f "$S/ol.rmdie" ]] && rm -f "${CASE_OUT:?}/st/ol.up"
        exit "$(cat "$S/ol.rc" 2>/dev/null || echo 0)" ;;
esac
exit 2'
# hf: --help from $S/hf.help; ls prints $S/hf.ls for the folder it is given;
# rm --dry-run prints a plan (exit from $S/hf.dry.rc); rm --yes drops those
# repositories' lines and folders and says what it freed, as hf does,
# unless $S/hf.keep exists; $S/hf.dry.long makes the plan 28 lines long.
# As the real one, it writes colours into a pipe too unless NO_COLOR is set.
# --format agent (hf 1.11 and newer): the list with tabs, no ID cut; with
# $S/hf.old it is an older one, which refuses that option.
fake hf '
printf "%s\n" "hf-env HF_HUB_DISABLE_UPDATE_CHECK=${HF_HUB_DISABLE_UPDATE_CHECK:-}" >> "$CALLS"
e=$(printf "\033"); b="$e[1m"; g="$e[32m"; z="$e[0m"
[[ -z "${NO_COLOR:-}" ]] || { b=""; g=""; z=""; }
a=("$@"); n=${#a[@]}
[[ "$1 $2" == "cache rm" && "$3" == --help ]] && { cat "$S/hf.help"; exit 0; }
# As hf 2.6 does: a long ID cut to fit COLUMNS (80 when not set); rm of the
# last repo leaves "No results found." alone.
if [[ "$1 $2" == "cache ls" ]]; then
    [[ "$3 $4" == "--cache-dir $(cat "$S/hf.dir")" ]] || exit 9
    if [[ "${5:-} ${6:-}" == "--format agent" ]]; then
        [[ -f "$S/hf.old" ]] && exit 2
        t=$(printf "\t")
        sed -E -e "/^-+ /d" -e "s/^ID .*/id${t}size${t}refs/" \
            -e "s/^([a-z][^ ]*) +([^ ]+) .*/\1${t}\2${t}main/" "$S/hf.ls"
        exit 0
    fi
    cut=""
    [[ -f "$S/hf.old" ]] || (( ${COLUMNS:-80} >= 200 )) || cut="s|^([a-z]+/[^ ]{30})[^ ]{4,}|\1...|"
    sed -E -e "$cut" -e "s/^\$/$b/" -e "s/^Found.*/&$z/" "$S/hf.ls"
    exit 0
fi
if [[ "$1 $2" == "cache rm" && "${a[n-2]}" == --cache-dir ]]; then
    [[ "${a[n-1]}" == "$(cat "$S/hf.dir")" ]] || exit 9
    ids=("${a[@]:2:n-5}")
    case "${a[n-3]}" in
        --dry-run) [[ -f "$S/hf.dry.rc" ]] && exit "$(cat "$S/hf.dry.rc")"
                   printf "About to delete %s repo(s).\n" "${#ids[@]}"
                   for i in "${ids[@]}"; do printf "  - %s (entire repo)\n" "$i"; done
                   [[ -f "$S/hf.dry.long" ]] && for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do printf "    blob %s\n" "$i"; done
                   printf "%s✓ Dry run: no files were deleted.%s\n" "$g" "$z"; exit 0 ;;
        --yes) [[ -f "$S/hf.keep" ]] && exit 0
               for i in "${ids[@]}"; do
                   grep -v "^$i " "$S/hf.ls" > "$S/hf.new"; mv "$S/hf.new" "$S/hf.ls"
                   grep -qE "^(model|dataset)/" "$S/hf.ls" || echo "No results found." > "$S/hf.ls"
                   d="${a[n-1]}"; t=${i%%/*}; r=${i#*/}; rm -rf "${CASE_OUT:?}/${d#"$CASE_OUT"/}/${t}s--${r//\//--}"
               done; printf "%s✓ Deleted %s repo(s) and %s revision(s); freed 400.0K.%s\n" "$g" "${#ids[@]}" "${#ids[@]}" "$z"; exit 0 ;;
    esac
fi
exit 2'
fake claude '[[ "$*" == "purge --help" ]] && { cat "$S/claude.help"; exit 0; }; exit 2'
fake launchctl '[[ "$1 $2" == "getenv OLLAMA_MODELS" ]] && cat "$S/lc.models" 2>/dev/null; exit 0'
export S OLD HFD

seed() {
    rm -rf "${CASE_OUT:?}/home/".{ollama,cache,claude,codex} "${CASE_OUT:?}/home/"{hf,m}*
    rm -f "${CASE_OUT:?}/st/"* "${CASE_OUT:?}/state/history.tsv"
    : > "$S/ol.up"
    printf 'NAME                ID              SIZE      MODIFIED\n' > "$S/ol.ls"
    printf 'tiny:latest         aaaaaaaaaaaa    300 KB    2 weeks ago\n' >> "$S/ol.ls"
    printf 'hf.co/org/m:Q4_K_M  bbbbbbbbbbbb    1.2 GB    3 days ago\n' >> "$S/ol.ls"
    printf 'big-cloud:latest    cccccccccccc    -         5 days ago\n' >> "$S/ol.ls"
    blob "$OLD/blobs/tiny:latest" 300; blob "$OLD/blobs/hf.co/org/m:Q4_K_M" 200
    printf 'Usage: hf cache rm [OPTIONS] TARGETS...\n  --dry-run\n  -y, --yes\n  --cache-dir TEXT\n' > "$S/hf.help"
    printf '%s' "$HFD" > "$S/hf.dir"
    printf 'ID                   SIZE   LAST_ACCESSED LAST_MODIFIED REFS\n' > "$S/hf.ls"
    printf -- '-------------------- ------ ------------- ------------- ----\n' >> "$S/hf.ls"
    printf 'model/org/small      400.0K 4 days ago    4 days ago    main\n' >> "$S/hf.ls"
    printf 'dataset/glue         100.0K 1 week ago    1 week ago    main\n' >> "$S/hf.ls"
    printf '\nFound 2 repo(s) for a total of 2 revision(s) and 500.0K on disk.\n' >> "$S/hf.ls"
    blob "$HFD/models--org--small/blobs/a" 400; blob "$HFD/datasets--glue/blobs/b" 100
    blob "$HOME/.claude/projects/-tmp-p/s.jsonl" 50; blob "$HOME/.claude/file-history/x/y" 10
    printf 'Usage: claude purge [options] [path]\n  --dry-run  List what would be deleted\n' > "$S/claude.help"
    : > "$CALLS"
}
ai() { app "CUR_G=4; CUR_ITEM=K_it_ai; $1"; }
txt() { app "t $1" < /dev/null; }
row() { grep -E "^ +[^ ]+ +$1  " <<< "$2" | head -n 1; }
GONE=$(txt K_ai_gone)
nfx() { grep -cF "${GONE:0:40}" <<< "$1"; }
# has <key> <screen> — the start of that text is on the screen (it may wrap)
has() { grep -qF "$(txt "$1" | cut -c1-30)" <<< "$2"; }
# warned_last <key> <screen> — after the last line with that text, the
# "cannot be undone" warning comes before the y/n question
warned_last() {
    awk -v a="$(txt "$1" | cut -c1-30)" -v g="${GONE:0:40}" -v c="$(txt K_confirm | cut -c1-30)" '
        index($0, a) { s = 1; f = 0 }
        s && index($0, g) { f = 1 }
        s && index($0, c) { ok = f; s = 0 }
        END { exit !ok }' <<< "$2"
}
# plain <screen> — without colours
plain() { sed $'s/\033\\[[0-9;]*[A-Za-z]//g' <<< "$1"; }

# 1. Opening: sizes and commands shown, Ollama asked over HTTP only, nothing
# deleted, hf and ollama not asked for their lists.
seed
out=$(ai screen_ai <<< $'0\n')
check "opening: Ollama and Hugging Face numbered 1 and 2" \
    eval 'row Ollama "$out" | grep -q "1" && grep -qE "^ +\[?2\]? +Hugging Face  " <<< "$out"'
check "opening: Ollama asked over HTTP, without a proxy" called '^curl --noproxy \* -s -m 2 http://127.0.0.1:11434/api/version$'
check "opening: ollama never run" eval '! called "^ollama"'
check "opening: hf only asked for rm --help" eval '! grep -E "^hf " "$CALLS" | grep -vqx "hf cache rm --help"'
check "opening: claude only asked for purge --help" eval '! grep -E "^claude " "$CALLS" | grep -vqx "claude purge --help"'
check "opening: models still there" eval '[[ -f "$OLD/blobs/tiny:latest" && -d "$HFD/models--org--small" ]]'
check "opening: the folders and their sizes" \
    eval 'grep -qF "~/.ollama/models" <<< "$out" && grep -qF "~/.cache/huggingface/hub" <<< "$out" && grep -qF "~/.claude/projects" <<< "$out"'
check "opening: says a deleted model cannot be undone" test "$(nfx "$out")" -ge 1
check "opening: claude purge named only with --dry-run" eval 'grep -qF "\$ claude purge <project folder> --dry-run" <<< "$out"'
check "opening: tools not installed said, not hidden" \
    eval 'grep -qF "PyTorch Hub" <<< "$out" && grep -qF "~/.cache/torch/hub: not found" <<< "$out" && grep -qF "~/.codex/sessions: not found" <<< "$out"'
check "opening: nothing saved, no History" eval '[[ ! -e "$MACOPT_STATE_DIR/saved.tsv" && "$(last_rc K_it_ai)" == "" ]]'

# 2. Ollama: pick 2 of 3, warned before the pick and before y, one rm each,
# read back, measured before and after. With OLLAMA_HOST=0.0.0.0, which a
# proxy variable would send elsewhere, the commands get the address that
# answered.
seed
out=$(ai 'export OLLAMA_HOST=0.0.0.0; screen_ai' <<< $'1\n1 2\ny\n\n0\n')
check "Ollama: the list shows Ollama's sizes and the cloud model" \
    eval 'grep -qF "1.2 GB" <<< "$out" && grep -qF "$(txt K_ai_cloud)" <<< "$out"'
check "Ollama: warned on the screen, the list and before y" test "$(nfx "$out")" -ge 3
check "Ollama: one ollama rm per picked model" \
    eval 'grep -qx "ollama rm tiny:latest" "$CALLS" && grep -qx "ollama rm hf.co/org/m:Q4_K_M" "$CALLS" && [[ $(grep -c "^ollama rm" "$CALLS") == 2 ]]'
check "Ollama: the unpicked model stays" eval '! called "^ollama rm big-cloud"'
check "Ollama: read back with ollama ls after each" eq "$(grep -c '^ollama ls' "$CALLS")" 3
check "Ollama: ls and rm given the address that answered" \
    eq "$(grep '^ollama-host' "$CALLS" | sort -u)" "ollama-host http://127.0.0.1:11434"
check "Ollama: never opened the app" eval '! called ollama-would-open-the-app'
check "Ollama: folder measured before and after" eval 'grep -qE "Freed [1-9]" <<< "$out"'
check "Ollama: History rc 0" eq "$(last_rc K_it_ai)" 0

# 3. "n", a bad answer, back: nothing deleted, no History line.
seed
out=$(ai screen_ai <<< $'1\n1\nn\n\n1\nx\n0\n0\n')
check "no: no rm" eval '! called "^ollama rm"'
check "no: no History line" eq "$(last_rc K_it_ai)" ""
check "bad answer: said" eval 'grep -qF "$(txt K_jk_bad)" <<< "$out"'

# 3b. Enter alone on the list picks nothing; a folder du can read only in
# part is shown as a minimum.
seed
out=$(ai screen_ai <<< $'1\n\ny\n\n0\n')
check "Enter on the list, then y: nothing picked, no rm, no History" \
    eval '! called "^ollama rm" && [[ "$(last_rc K_it_ai)" == "" ]]'
seed; mkdir -p "$OLD/locked"; chmod 000 "$OLD/locked"
out=$(ai screen_ai <<< $'0\n')
chmod 700 "$OLD/locked"
check "part of the folder unreadable: size shown as a minimum" eval 'grep -qF "≥ " <<< "$out"'
seed; mkdir -p "$OLD/locked"; chmod 000 "$OLD/locked"
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
chmod 700 "$OLD/locked"
check "part of the folder unreadable: before and after as minimums, the card says so" \
    eval 'grep -qE "≥ .* → ≥ " <<< "$out" && has K_ai_partial "$out"'

# 4. Read-back: rm says 0 but the model is still listed: failed.
seed; : > "$S/ol.keep"
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "kept model: History rc 1" eq "$(last_rc K_it_ai)" 1
check "kept model: the card says it is still listed" eval 'grep -qF "tiny:latest: still listed" <<< "$out"'

# 5. rm fails: its exit code, the other picks still tried.
seed; printf 3 > "$S/ol.rc"
out=$(ai screen_ai <<< $'1\n1 2\ny\n\n0\n')
check "rm fails: History rc 3" eq "$(last_rc K_it_ai)" 3
check "rm fails: the next pick is still tried" eq "$(grep -c '^ollama rm' "$CALLS")" 2

# 6. The server stops after the list: no ollama command may run again.
seed; : > "$S/ol.die"
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "server stopped: no rm, app not opened" eval '! called "^ollama rm" && ! called ollama-would-open-the-app'
check "server stopped: said, History rc 1" \
    eval 'has K_ai_ol_stopped "$out" && [[ "$(last_rc K_it_ai)" == 1 ]]'
# 6b. It stops between the screen and the pick: not even ollama ls.
seed; : > "$S/curl.once"
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "server stopped before the list: no ollama at all, said" \
    eval '! called "^ollama" && ! called ollama-would-open-the-app && has K_ai_ol_off "$out"'
# 6c. It stops right after an rm: the read-back does not run ollama ls.
seed; : > "$S/ol.rmdie"
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "server stopped after rm: no ollama ls after it, app not opened, rc 1" \
    eval '! awk "/^ollama rm/ { r = 1 } r && /^ollama ls/ { b = 1 } END { exit !b }" "$CALLS" && ! called ollama-would-open-the-app && [[ "$(last_rc K_it_ai)" == 1 ]]'
# 6d. The warning comes again right before y, after what will be deleted.
seed
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "Ollama: warned between the will-list and y" warned_last K_cc_will "$out"
# 6e. Ten models and more with long names: the list fits 50 columns.
seed; printf 'NAME  ID  SIZE  MODIFIED\n' > "$S/ol.ls"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    printf 'registry.example.org/some-very-long-namespace/model-%s-with-a-long-name:latest  aaaa  1 GB  now\n' "$i" >> "$S/ol.ls"
done
f="$CASE_OUT/pick.50"
ai 'COLUMNS=50; theme_width; screen_ai' <<< $'1\n\n0\n' > "$f"
check "Ollama list of 12 long names at 50 columns: no line too wide" \
    eval 'python3 tools/width.py 50 "$f" > "$f.width" || { grep OVER "$f.width" | head -3; false; }'
check "Ollama list of 12 long names: the 12th name whole" \
    eval 'plain "$(cat "$f")" | tr -d "\n " | grep -qF "registry.example.org/some-very-long-namespace/model-12-with-a-long-name:latest"'

# 7. Lists macopt does not understand, a failing list, an empty one.
for v in "NAME SIZE ID MODIFIED|K_ai_odd" "--all aaa 1 GB now|K_ai_odd" "@|K_ai_list_fail" "|K_ai_empty"; do
    seed; l=${v%%|*}
    case "$l" in
        @) printf 1 > "$S/ol.ls.rc" ;;
        "") printf 'NAME  ID  SIZE  MODIFIED\n' > "$S/ol.ls" ;;
        NAME*) printf '%s\n' "$l" > "$S/ol.ls" ;;
        *) printf 'NAME  ID  SIZE  MODIFIED\n%s\n' "$l" >> "$S/ol.ls.tmp"; mv "$S/ol.ls.tmp" "$S/ol.ls" ;;
    esac
    out=$(ai screen_ai <<< $'1\n\n0\n')
    check "ollama ls '${l:-empty}': ${v#*|}, nothing deleted" \
        eval 'grep -qF "$(printf "$(txt ${v#*|})" "ollama ls")" <<< "$out" && ! called "^ollama rm"'
done

# 8. Greyed out: not running (and ollama never asked), missing, OLLAMA_HOST
# on another computer (not even asked over HTTP).
seed; rm -f "${CASE_OUT:?}/st/ol.up"
out=$(ai screen_ai <<< $'1\n0\n')
check "not running: greyed, said, ollama never run" \
    eval 'row Ollama "$out" | grep -qF "$(txt K_ai_r_off)" && has K_ai_ol_open "$out" && ! called "^ollama"'
seed
out=$(ai 'export OLLAMA_HOST=192.0.2.7:11434; screen_ai' <<< $'1\n0\n')
check "OLLAMA_HOST elsewhere: greyed, not asked" \
    eval 'row Ollama "$out" | grep -qF "$(txt K_ai_r_remote)" && ! called "^curl" && ! called "^ollama"'
seed
mkdir -p "$CASE_OUT/f2"; cp "$FAKE/curl" "$FAKE/claude" "$FAKE/launchctl" "$CASE_OUT/f2/"
out=$(ai 'PATH="$CASE_OUT/f2:/usr/bin:/bin:/usr/sbin:/sbin"; screen_ai' <<< $'1\n2\n0\n')
check "ollama and hf missing: greyed, the command named" \
    eval 'row Ollama "$out" | grep -qF "Missing command: ollama" && row "Hugging Face" "$out" | grep -qF "Missing command: hf"'
check "OLLAMA_HOST read as Ollama reads it, this Mac only, no path" \
    eq "$(app 'for h in "" 0.0.0.0 localhost:9999 http://127.0.0.1 https://localhost/ https://localhost/x "[::1]:11434" ollama.com 192.0.2.7 ftp://x 127.0.0.1:99999 "127.0.0.1 x"; do OLLAMA_HOST=$h ai_ol_url || printf no; printf " "; done' < /dev/null)" \
    "http://127.0.0.1:11434 http://127.0.0.1:11434 http://localhost:9999 http://127.0.0.1:80 https://localhost:443 no http://[::1]:11434 no no no no no "

# 9. Ollama's folder: OLLAMA_MODELS with a space, an apostrophe, Vietnamese
# and Chinese; launchd's when the shell has none; a relative one; a link.
seed; M="$HOME/m d'ơn 模型"; blob "$M/blobs/tiny:latest" 300
out=$(export OLLAMA_MODELS="$M"; ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "OLLAMA_MODELS with odd characters: shown, measured, freed" \
    eval 'grep -qF "~/m d'"'"'ơn 模型" <<< "$out" && [[ ! -e "$M/blobs/tiny:latest" ]] && grep -qE "Freed [1-9]" <<< "$out"'
seed; printf '%s\n' "$HOME/m-launchd" > "$S/lc.models"; blob "$HOME/m-launchd/blobs/x" 10
out=$(ai screen_ai <<< $'0\n')
check "launchctl getenv OLLAMA_MODELS used when the shell has none" eval 'grep -qF "~/m-launchd" <<< "$out"'
seed
out=$(ai 'export OLLAMA_MODELS=rel/models; screen_ai' <<< $'0\n')
check "relative OLLAMA_MODELS: not guessed" eval 'grep -qF "$(txt K_ai_r_path)" <<< "$out" && ! grep -qF "rel/models" <<< "$out"'
seed; mkdir -p "$HOME/m-real"; mv "${CASE_OUT:?}/home/.ollama/models" "$HOME/m-real/models"; ln -s "$HOME/m-real/models" "$OLD"
out=$(ai screen_ai <<< $'1\n1\ny\n\n0\n')
check "linked folder: said, not measured, card says so" \
    eval 'grep -qF "~/.ollama/models: a link, not followed" <<< "$out" && has K_ai_unmeasured "$out" && [[ "$(last_rc K_it_ai)" == 0 ]]'

# 10. Hugging Face: in a folder with odd characters (HF_HOME), hf's own
# dry run shown before y, then rm --yes in that folder, read back.
seed; H="$HOME/hf d'ơn 模型"; mv "${CASE_OUT:?}/home/.cache/huggingface" "$H"; printf '%s' "$H/hub" > "$S/hf.dir"
out=$(export HF_HOME="$H"; ai screen_ai <<< $'2\n1\ny\n\n0\n')
check "hf: dry run in the folder shown, before y" \
    eval 'grep -qxF "hf cache rm model/org/small --dry-run --cache-dir $H/hub" "$CALLS" && grep -qF "Dry run: no files were deleted." <<< "$out"'
check "hf: rm --yes in that folder, only the pick" \
    eval 'grep -qxF "hf cache rm model/org/small --yes --cache-dir $H/hub" "$CALLS" && [[ ! -e "$H/hub/models--org--small" && -d "$H/hub/datasets--glue" ]]'
check "hf: never its update check" \
    eval 'grep -q "^hf-env" "$CALLS" && ! grep "^hf-env" "$CALLS" | grep -qvx "hf-env HF_HUB_DISABLE_UPDATE_CHECK=1"'
check "hf: warned on the list and before y" test "$(nfx "$out")" -ge 3
check "hf: read back, History rc 0, freed measured" \
    eval '[[ $(grep -c "^hf cache ls" "$CALLS") == 2 && "$(last_rc K_it_ai)" == 0 ]] && grep -qE "Freed [1-9]" <<< "$out"'
check "hf: its own freed figure shown beside du's" \
    eval 'grep -qF "hf says: Deleted 1 repo(s) and 1 revision(s); freed 400.0K." <<< "$out"'
check "hf: no remains of its colour codes on the screen" eval '! plain "$out" | grep -E "\[[0-9]+m"'
check "hf: warned between its dry run and y" warned_last K_ai_hf_prev "$out"
# 10b. An older hf. A long dry run: 20 of its lines, and how many more there
# are.
seed; : > "$S/hf.dry.long"; : > "$S/hf.old"
out=$(ai screen_ai <<< $'2\n1\nn\n\n0\n')
check "hf: long dry run cut at 20 lines, the rest counted" \
    eval 'grep -qF "    blob 18" <<< "$out" && ! grep -qF "    blob 19" <<< "$out" && grep -qF "… and 8 more lines from hf" <<< "$out"'
check "hf before 1.11: its list for people asked for and understood" \
    eval 'grep -qxF "hf cache ls --cache-dir $HFD" "$CALLS" && has K_ai_hf_prev "$out"'
# 10c. Folders named by the environment, not only the defaults.
seed
mkdir -p "$HOME/cc-cfg/projects" "$HOME/codex-h/sessions" "$HOME/torch-h/hub" "$HOME/xet-h" "$HOME/xdg/whisper"
out=$(ai 'export CLAUDE_CONFIG_DIR="$HOME/cc-cfg" CODEX_HOME="$HOME/codex-h" TORCH_HOME="$HOME/torch-h" HF_XET_CACHE="$HOME/xet-h" XDG_CACHE_HOME="$HOME/xdg"; screen_ai' <<< $'0\n')
for p in "~/cc-cfg/projects" "~/codex-h/sessions" "~/torch-h/hub" "~/xet-h" "~/xdg/whisper"; do
    check "folder from the environment shown: $p" eval 'grep -qF "$p" <<< "$out" && ! grep -qF "$p: not found" <<< "$out"'
done

# 11. hf: no, dry run fails, an ID it passes over, a list it cannot read.
seed
out=$(ai screen_ai <<< $'2\n1\nn\n\n0\n')
check "hf no: no --yes, no History" eval '! called "--yes" && [[ "$(last_rc K_it_ai)" == "" ]]'
seed; printf 1 > "$S/hf.dry.rc"
out=$(ai screen_ai <<< $'2\n1\ny\n\n0\n')
check "hf dry run fails: nothing asked, no --yes even after y" \
    eval 'has K_ai_hf_prev_fail "$out" && ! called "--yes" && [[ "$(last_rc K_it_ai)" == "" ]]'
check "hf dry run fails: no y/n question after it" \
    eval '! sed -n "/$(txt K_ai_hf_prev_fail | cut -c1-20)/,\$p" <<< "$out" | grep -qF "$(txt K_confirm | cut -c1-30)"'
seed; : > "$S/hf.keep"
out=$(ai screen_ai <<< $'2\n1\ny\n\n0\n')
check "hf passes over the ID: still listed, History rc 1" \
    eval 'grep -qF "model/org/small: still listed" <<< "$out" && [[ "$(last_rc K_it_ai)" == 1 ]]'
seed; printf 'model/x 1G\n' > "$S/hf.ls"
out=$(ai screen_ai <<< $'2\n\n0\n')
check "hf list without a header: not understood, nothing deleted" \
    eval 'grep -qF "$(printf "$(txt K_ai_odd)" "hf cache ls")" <<< "$out" && ! called "^hf cache rm model"'
seed; : > "$S/hf.old"
printf 'ID          SIZE   LAST_ACCESSED LAST_MODIFIED REFS\nmodel/org/small 400.0K 4 days ago 4 days ago main\n' > "$S/hf.ls"
out=$(ai screen_ai <<< $'2\n1\ny\n\n0\n')
check "hf list with a header but no dash line: not understood, nothing deleted" \
    eval 'grep -qF "$(printf "$(txt K_ai_odd)" "hf cache ls")" <<< "$out" && ! called "^hf cache rm model"'
seed
printf 'ID          SIZE   LAST_ACCESSED LAST_MODIFIED REFS\n----------- ------ ------------- ------------- ----\n' > "$S/hf.ls"
printf 'notanid     1.0K   4 days ago    4 days ago    main\n' >> "$S/hf.ls"
out=$(ai screen_ai <<< $'2\n1\ny\n\n0\n')
check "hf row whose ID is not type/name: not understood, nothing deleted" \
    eval 'grep -qF "$(printf "$(txt K_ai_odd)" "hf cache ls")" <<< "$out" && ! called "^hf cache rm notanid"'
seed; printf 'Usage: hf cache rm [OPTIONS]\n  --dry-run\n  --cache-dir TEXT\n' > "$S/hf.help"
out=$(ai screen_ai <<< $'2\n0\n')
check "hf rm without --yes: greyed, too old, never listed" \
    eval 'row "Hugging Face" "$out" | grep -qF "$(txt K_dc_r_old)" && ! called "^hf cache ls"'

seed; printf 'Usage: claude [options]\n  --dry-run  something else\n' > "$S/claude.help"
out=$(ai screen_ai <<< $'0\n')
check "a help that is not purge's: purge not named" eval '! grep -qF "claude purge <" <<< "$out"'

# 12. Claude Code without purge: said, not named.
seed; printf 'Usage: claude [options]\n' > "$S/claude.help"
out=$(ai screen_ai <<< $'0\n')
check "claude without purge: said, no purge command shown" \
    eval 'has K_ai_h_nopurge "$out" && ! grep -qF "claude purge <" <<< "$out"'
# 12b. No claude at all: said as a missing command, not as a version too old.
seed
mkdir -p "$CASE_OUT/f3"; cp "$FAKE/curl" "$FAKE/ollama" "$FAKE/hf" "$FAKE/launchctl" "$CASE_OUT/f3/"
out=$(ai 'PATH="$CASE_OUT/f3:/usr/bin:/bin:/usr/sbin:/sbin"; screen_ai' <<< $'0\n')
check "no claude: missing command said, not a version too old" \
    eval 'grep -qF "Missing command: claude" <<< "$out" && ! has K_ai_h_nopurge "$out" && ! grep -qF "claude purge <" <<< "$out" && ! called "^claude"'

# 12c. The lines added after review (a long dry run, hf's own figure, a
# folder read in part, no claude) in three languages at 50 and 78 columns.
for l in en vi zh; do for c in 50 78; do
    f="$CASE_OUT/late.$l.$c"
    seed; : > "$S/hf.dry.long"
    ai "COLUMNS=$c; theme_width; i18n_load $l; screen_ai" <<< $'2\n1\ny\n\n0\n' > "$f"
    seed; mkdir -p "$OLD/locked"; chmod 000 "$OLD/locked"
    ai "COLUMNS=$c; theme_width; i18n_load $l; screen_ai" <<< $'1\n1\ny\n\n0\n' >> "$f"
    chmod 700 "$OLD/locked"
    seed
    ai "PATH=\"\$CASE_OUT/f3:/usr/bin:/bin:/usr/sbin:/sbin\"; COLUMNS=$c; theme_width; i18n_load $l; screen_ai" <<< $'0\n' >> "$f"
    check "$l at $c: no line too wide" eval 'python3 tools/width.py "$c" "$f" > "$f.width" || { grep OVER "$f.width" | head -3; false; }'
    check "$l at $c: no raw key" eval '! grep -qE "(^|[^A-Za-z0-9_])K_[a-z]+_[A-Za-z0-9_]+" "$f"'
done; done

# 12b. A long ID, the folder's last repo: deleted under its whole ID (hf
# cuts it into a pipe), then hf's "No results found." read as empty.
seed; L=model/meta-llama/Meta-Llama-3.1-8B-Instruct
{ printf 'ID                                          SIZE   LAST_ACCESSED LAST_MODIFIED REFS\n'
  printf -- '------------------------------------------- ------ ------------- ------------- ----\n'
  printf '%s 400.0K 4 days ago    4 days ago    main\n' "$L"
  printf '\nFound 1 repo(s) for a total of 1 revision(s) and 400.0K on disk.\n'; } > "$S/hf.ls"
rm -rf "${CASE_OUT:?}/home/.cache/huggingface/hub/"{models--org--small,datasets--glue}; blob "$HFD/models--meta-llama--Meta-Llama-3.1-8B-Instruct/blobs/a" 400
out=$(ai screen_ai <<< $'2\n1\ny\n\n0\n')
check "hf: a long ID removed whole" eval 'grep -qxF "hf cache rm $L --yes --cache-dir $HFD" "$CALLS"'
check "hf: the last repo gone reads as done (No results found.)" eq "$(last_rc K_it_ai)" 0
check "hf before 1.11: its words for an empty folder known too" \
    eq "$(app 'ai_hf_parse "No cached repositories found."; printf "%s %s" $? ${#AI_ID[@]}' < /dev/null)" "0 0"

# 13. No text of this screen calls these folders a cache (only hf's command).
check "no K_ai_ text says cache" \
    eval '! grep -hE "^K_(ai_|it_ai)" src/i18n/en.sh src/i18n/vi.sh src/i18n/zh.sh | sed "s/hf cache [a-z]*//g" | grep -iqE "cache|bộ nhớ đệm|缓存"'
check "never saved anything" eval '[[ ! -e "$MACOPT_STATE_DIR/saved.tsv" ]]'
