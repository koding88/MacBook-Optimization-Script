# kind: read
# Cleanup › Developer caches, the Homebrew, pnpm, uv, bun, Hugging Face and
# Docker rows, on fake commands: what opening the screen asks, what each row
# runs (each tool's own prune, never Docker's volumes, containers or tagged
# images), when a row is greyed out, and that "n" runs nothing. The real
# docker, uv, bun and hf are never run: each has a fake first on PATH.
# What this shell inherits must not move a folder or an engine.
unset DOCKER_HOST DOCKER_CONTEXT BUILDX_BUILDER HF_HOME HF_HUB_CACHE \
    HUGGINGFACE_HUB_CACHE XDG_CACHE_HOME BUN_INSTALL_CACHE_DIR BUN_INSTALL
. tests/fake.sh

S="$CASE_OUT/st"
mkdir -p "$S"
UVD="$HOME/.cache/uv d'ơn 缓存"
BUND="$HOME/.bun/install/cache"
HFD="$HOME/.cache/huggingface/hub"
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1024 count="$2" 2>/dev/null; }

fake uv '
case "$1 $2" in
    "cache dir")   printf "%s\n" "$UVD" ;;
    "cache prune") rm -f "${CASE_OUT:?}/home/.cache/uv "*/old.bin; exit "$(cat "$S/uv.rc" 2>/dev/null || echo 0)" ;;
    *) exit 2 ;;
esac'
fake bun '
case "$*" in
    --version)        cat "$S/bun.ver" ;;
    "pm cache")       printf "%s\n" "$BUND" ;;
    "pm cache prune") rm -f "${CASE_OUT:?}/home/.bun/install/cache/old.tgz" ;;
    *) exit 2 ;;
esac'
# hf finds its folder as huggingface_hub documents it, unless --cache-dir
fake hf '
printf "%s\n" "hf-env HF_HUB_DISABLE_UPDATE_CHECK=${HF_HUB_DISABLE_UPDATE_CHECK:-}" >> "$CALLS"
d="${HF_HUB_CACHE:-${HUGGINGFACE_HUB_CACHE:-${HF_HOME:-${XDG_CACHE_HOME:-$HOME/.cache}/huggingface}/hub}}"
case "$1 $2 $3" in
    "cache prune --help") cat "$S/hf.help"; exit "$(cat "$S/hf.rc" 2>/dev/null || echo 0)" ;;
    "cache prune --yes")
        [[ "${4:-}" == --cache-dir ]] && d="$5"
        rm -f "${CASE_OUT:?}/${d#"$CASE_OUT"/}/models--x--y/blobs/old" ;;
    *) exit 2 ;;
esac'
fake docker '
printf "%s\n" "docker-env BUILDX_BUILDER=${BUILDX_BUILDER:-}" >> "$CALLS"
[[ "$1" == --context ]] && shift 2
case "$*" in
    "context inspect --format {{.Endpoints.docker.Host}}")
        [[ -f "$S/dk.noctx" ]] && { echo "unknown command: docker context" >&2; exit 125; }
        cat "$S/dk.host" ;;
    "context show") cat "$S/dk.ctx" ;;
    "system df --format {{.Type}}\t{{.Size}}\t{{.Reclaimable}}")
        [[ -f "$S/dk.sleep" ]] && exec sleep "$(cat "$S/dk.sleep")"
        cat "$S/dk.df" || exit 1 ;;
    "images -q --filter dangling=true") cat "$S/dk.ids"
        # dk.next / dk.host.next: "docker context use" in another terminal,
        # after the list and before y
        [[ -f "$S/dk.next" ]] && mv "$S/dk.next" "$S/dk.ctx"
        [[ -f "$S/dk.host.next" ]] && mv "$S/dk.host.next" "$S/dk.host"
        # dk.busy: no answer to "system df" from then until the prune is done
        [[ -f "$S/dk.busy" ]] && rm -f "${CASE_OUT:?}/st/"{dk.busy,dk.df}
        exit 0 ;;
    "builder prune -f --filter until=168h")
        [[ -f "$S/dk.lost" ]] && { rm -f "${CASE_OUT:?}/st/dk.df"; exit 0; }
        printf "Images\t5.5GB\t2.2GB (40%%)\nBuild Cache\t0B\t0B\n" > "$S/dk.df" ;;
    "image prune -f")
        [[ -f "$S/dk.lost" ]] && exit 0
        printf "Images\t3.3GB\t0B (0%%)\nBuild Cache\t0B\t0B\n" > "$S/dk.df"; : > "$S/dk.ids" ;;
    *) exit 3 ;;
esac'
export S UVD BUND HFD

seed() {
    rm -rf "${CASE_OUT:?}/home/.cache" "${CASE_OUT:?}/home/.bun"
    blob "$UVD/old.bin" 300; blob "$UVD/keep.bin" 100
    blob "$BUND/old.tgz" 200; blob "$BUND/links/keep" 50
    blob "$HFD/models--x--y/blobs/old" 400; blob "$HFD/models--x--y/blobs/keep" 100
    printf '1.4.5\n' > "$S/bun.ver"
    printf 'Usage: hf cache prune [OPTIONS]\n  --dry-run  Preview\n  --yes\n  --cache-dir TEXT\n' > "$S/hf.help"
    rm -f "${CASE_OUT:?}/st/"{hf.rc,uv.rc,dk.sleep,dk.lost,dk.noctx,dk.next,dk.host.next}
    printf 'unix:///Users/someone/.colima/default/docker.sock\n' > "$S/dk.host"
    printf 'colima-test\n' > "$S/dk.ctx"
    printf 'Images\t5.5GB\t2.2GB (40%%)\nContainers\t12.5MB\t0B (0%%)\nLocal Volumes\t2.25GB\t400MB (17%%)\nBuild Cache\t1.5GB\t1.2GB\n' > "$S/dk.df"
    printf 'aaaaaaaaaaaa\nbbbbbbbbbbbb\n' > "$S/dk.ids"
    : > "$CALLS"
}
dev() { app "CUR_G=4; CUR_ITEM=K_it_devcache; $1"; }
txt() { app "t $1" < /dev/null; }
flat() { tr '\n' ' ' <<< "$1" | tr -s ' '; }
# no <row name> <screen> — the number a row has on the screen; empty when greyed
no() { sed -nE "s/^ +\[?([0-9]+)\]? +$1( .*)?\$/\1/p" <<< "$2" | head -n 1; }
# row <row name> <screen> — that row's line (numbered or greyed out)
row() { grep -E "^ +[^ ]+ +$1  " <<< "$2" | head -n 1; }
# pick <row id>... — opens the list, picks those rows (if offered), says y
pick() {
    dev "dc_read; dc_draw; CL_PICK=()
        for i in \"\${!DC_SEL[@]}\"; do
            [[ ' $* ' == *\" \${DC_IDS[DC_SEL[i]]} \"* ]] && CL_PICK[\${#CL_PICK[@]}]=\$i
        done; (( \${#CL_PICK[@]} == 0 )) || dc_clean" <<< $'y\n\n'
}

# 1. Opening the screen asks, and removes nothing.
seed
out=$(dev screen_devcache <<< $'0\n')
n_uv=$(no "uv cache" "$out"); n_bun=$(no "bun cache" "$out")
n_hf=$(no "Hugging Face cache" "$out"); n_dk=$(no "Docker" "$out")
printf '     numbers: uv=%s bun=%s hf=%s docker=%s\n' "$n_uv" "$n_bun" "$n_hf" "$n_dk"
check "uv numbered" test -n "$n_uv"
check "bun numbered" test -n "$n_bun"
check "Hugging Face numbered" test -n "$n_hf"
check "Docker numbered" test -n "$n_dk"
check "uv: its own folder, with an apostrophe, Vietnamese and Chinese" \
    eval 'grep -qF "~/.cache/uv d'"'"'ơn 缓存" <<< "$out"'
# The build cache's Reclaimable column (1.2 GB), not its Size (1.5 GB).
check "Docker: the context, build cache and untagged images shown" \
    eval 'grep -qF "colima-test" <<< "$out" && grep -qF "Untagged images: 2; build cache that may go: up to 1.2 GB." <<< "$out"'
check "opening: the commands each row runs are shown" \
    eval 'grep -qF "uv cache prune" <<< "$out" && grep -qF "bun pm cache prune" <<< "$out" && grep -qF "hf cache prune --yes" <<< "$out" && grep -qF "docker --context colima-test builder prune -f --filter until=168h; docker --context colima-test image prune -f" <<< "$(flat "$out")"'
check "opening: nothing pruned" eval '! grep -E "prune( -f| --yes|\$)" "$CALLS"'
check "opening: files still there" eval '[[ -f "$UVD/old.bin" && -f "$BUND/old.tgz" && -f "$HFD/models--x--y/blobs/old" ]]'
check "opening: Docker note reworded (no 'left to you' for all of Docker)" \
    eval 'grep -qF "only its build cache unused for 7 days and untagged images" <<< "$out"'

# 2. "n" runs nothing and leaves no History line.
seed
out=$(dev screen_devcache <<< "$n_uv $n_bun $n_hf $n_dk"$'\nn\n0\n')
check "no: nothing pruned" eval '! grep -E "prune( -f| --yes|\$)" "$CALLS"'
check "no: no History line" eq "$(last_rc K_it_devcache)" ""
check "no: says Docker cannot be undone before the question" \
    eval 'grep -qF "It cannot be undone." <<< "$out"'
check "no: a prune row's store is not called deleted for good" \
    eval '! grep -qF "will be deleted for good" <<< "$out" && grep -qF "3 items; their stores hold" <<< "$out"'

# 3. Yes: each tool's own command, exactly.
seed
out=$(dev screen_devcache <<< "$n_uv $n_bun $n_hf $n_dk"$'\ny\n\n0\n')
check "uv cache prune, without --force" eval 'grep -qx "uv cache prune" "$CALLS"'
check "bun pm cache prune, never rm" eval 'grep -qx "bun pm cache prune" "$CALLS" && ! grep -q "bun pm cache rm" "$CALLS"'
check "hf cache prune --yes, in the folder it showed" \
    eval 'grep -qx "hf cache prune --yes --cache-dir $HFD" "$CALLS" && [[ ! -e "$HFD/models--x--y/blobs/old" && -f "$HFD/models--x--y/blobs/keep" ]]'
check "hf: never its update check" \
    eval 'grep -q "^hf-env" "$CALLS" && ! grep "^hf-env" "$CALLS" | grep -qvx "hf-env HF_HUB_DISABLE_UPDATE_CHECK=1"'
check "docker builder prune: 7 days, the context's builder, pinned to the context read" \
    eval 'grep -qx "docker --context colima-test builder prune -f --filter until=168h" "$CALLS" && grep -A1 -x "docker --context colima-test builder prune -f --filter until=168h" "$CALLS" | grep -qx "docker-env BUILDX_BUILDER=colima-test"'
check "docker image prune -f, never -a, pinned to the context read" eval 'grep -qx "docker --context colima-test image prune -f" "$CALLS"'
check "docker: every engine call after the context is read is pinned" \
    eval '! grep -E "^docker " "$CALLS" | grep -vE "^docker (--context colima-test |context (inspect|show))"'
check "never volumes, containers, system prune or -a" \
    eval '! grep -E "^docker .*(volume|container|system prune| -a( |\$)|--all)" "$CALLS"'
check "uv: old entry gone, the rest kept" eval '[[ ! -e "$UVD/old.bin" && -f "$UVD/keep.bin" ]]'
check "bun: old package gone, global store kept" eval '[[ ! -e "$BUND/old.tgz" && -f "$BUND/links/keep" ]]'
check "Docker measured again after: 7.0 GB -> 3.3 GB" eval 'grep -qF "7.0 GB → 3.3 GB" <<< "$out"'
check "History: rc 0" eq "$(last_rc K_it_devcache)" 0

# 3b. Hugging Face's folder from XDG_CACHE_HOME, then from the old
# HUGGINGFACE_HUB_CACHE: shown, measured and pruned there, not in ~/.cache.
for v in "XDG_CACHE_HOME=$HOME/xdg|$HOME/xdg/huggingface/hub" "HUGGINGFACE_HUB_CACHE=$HOME/old hub|$HOME/old hub"; do
    seed; d=${v#*|}; e=${v%%|*}; blob "$d/models--x--y/blobs/old" 900
    out=$(dev "export ${e%%=*}=$(printf '%q' "${e#*=}"); screen_devcache" <<< "$n_hf"$'\ny\n\n0\n')
    check "${e%%=*}: the row shows that folder" eval 'row "Hugging Face cache" "$out" | grep -qF "· ~/${d#$HOME/}"'
    check "${e%%=*}: pruned there, ~/.cache left alone" \
        eval '[[ ! -e "$d/models--x--y/blobs/old" && -f "$HFD/models--x--y/blobs/old" ]] && grep -qxF "hf cache prune --yes --cache-dir $d" "$CALLS"'
done
seed; printf 'Usage: hf cache prune [OPTIONS]\n  --dry-run\n  --yes\n' > "$S/hf.help"
out=$(dev screen_devcache <<< $'0\n')
check "hf without --cache-dir: greyed, too old" eval 'row "Hugging Face cache" "$out" | grep -qF "version too old"'
seed; printf 'Usage: hf cache prune [OPTIONS]\n  --dry-run\n  --cache-dir TEXT\n' > "$S/hf.help"
out=$(dev screen_devcache <<< $'0\n')
check "hf without --yes: greyed, too old" eval 'row "Hugging Face cache" "$out" | grep -qF "version too old"'

# 3c. Docker: a context name that is not a plain word is not passed on;
# when it cannot be measured after, the card does not count it as freed.
seed; printf 'my ctx\n' > "$S/dk.ctx"
out=$(dev screen_devcache <<< "$n_dk"$'\ny\n\n0\n')
check "Docker context with a space: no BUILDX_BUILDER, no --context" \
    eval 'grep -A1 -x "docker builder prune -f --filter until=168h" "$CALLS" | grep -qx "docker-env BUILDX_BUILDER=" && ! called "^docker --context"'
check "Docker context with a space: the commands shown have no --context either" \
    eval 'grep -qF "\$ docker builder prune -f --filter until=168h; docker image prune -f" <<< "$(flat "$out")"'
# The context changes after the list and before y ("docker context use"
# elsewhere): to another local one, or to a remote engine. Nothing pruned.
for v in "dk.next|other-ctx" "dk.host.next|ssh://someone@192.0.2.1"; do
    seed; printf '%s\n' "${v#*|}" > "$S/${v%%|*}"
    out=$(dev screen_devcache <<< "$n_dk"$'\ny\n\n0\n')
    check "context changed before y (${v%%|*}): skipped, said, nothing pruned" \
        eval 'grep -qF "Docker skipped: its current context or engine changed" <<< "$out" && ! called "^docker .*prune"'
done
seed; : > "$S/dk.lost"
out=$(dev screen_devcache <<< "$n_dk"$'\ny\n\n0\n')
check "Docker not measured after: shown as ?, not claimed, said" \
    eval 'grep -qF "7.0 GB → ?" <<< "$out" && ! grep -qF "Freed 7.0 GB" <<< "$out" && grep -qF "could not be measured" <<< "$out"'
# Measured only after: what is left there does not eat up what uv freed. uv
# fails here, and what could not be measured is said all the same.
seed; : > "$S/dk.busy"; printf 2 > "$S/uv.rc"
out=$(pick uv docker)
check "Docker not measured before: shown as ?, only uv's part counted" \
    eval 'grep -qF "? → 3.3 GB" <<< "$out" && grep -F "Freed 307.2 KB." <<< "$out" || { grep -F Freed <<< "$out"; false; }'
check "a failed run too says what could not be measured" eval 'grep -qF "could not be measured" <<< "$out"'

# 4. A failing prune is reported, not hidden.
seed; printf 2 > "$S/uv.rc"
out=$(dev screen_devcache <<< "$n_uv"$'\ny\n\n0\n')
check "uv fails: History rc 2" eq "$(last_rc K_it_devcache)" 2

# 5. Greyed out, with the reason.
seed; printf '1.3.14\n' > "$S/bun.ver"
printf 'Usage: hf cache prune [OPTIONS]\n' > "$S/hf.help"
printf 'tcp://192.0.2.1:2375\n' > "$S/dk.host"
out=$(dev screen_devcache <<< $'0\n')
check "bun 1.3: greyed, too old" eval 'row "bun cache" "$out" | grep -qF "version too old"'
check "bun 1.3: not asked for its cache, never pruned" eval '! grep -q "^bun pm" "$CALLS"'
check "hf without --dry-run: greyed, too old" eval 'row "Hugging Face cache" "$out" | grep -qF "version too old"'
check "Docker on a remote engine: greyed, not measured" \
    eval 'row "Docker" "$out" | grep -qF "its engine is not on this Mac" && ! called "^docker (--context [^ ]+ )?system df"'
# "bun pm cache prune" came with 1.4.4.
check "bun: too old before 1.4.4, each part compared as a number" \
    eq "$(app 'for v in 1.3.14 1.4.3 1.4.4 1.4.10 1.10.0 2.0.0; do echo "$v" > "$S/bun.ver"; dc_bun_new && printf "%s ok " "$v" || printf "%s old " "$v"; done' < /dev/null)" \
    "1.3.14 old 1.4.3 old 1.4.4 ok 1.4.10 ok 1.10.0 ok 2.0.0 ok "
# A docker CLI without contexts (or one whose context inspect fails): not
# called remote, not measured.
seed; : > "$S/dk.noctx"
out=$(dev screen_devcache <<< $'0\n')
check "context inspect fails (125): greyed as not understood, not 'not on this Mac'" \
    eval 'row "Docker" "$out" | grep -qF "$(txt K_dc_r_odd)" && ! row "Docker" "$out" | grep -qF "$(txt K_dc_r_remote)" && ! called "^docker (--context [^ ]+ )?system df"'
seed
out=$(dev 'export DOCKER_HOST=tcp://192.0.2.1:2375; screen_devcache' <<< $'0\n')
check "DOCKER_HOST tcp:// over a unix:// context: greyed, docker not asked" \
    eval 'row "Docker" "$out" | grep -qF "its engine is not on this Mac" && ! called "^docker (system|builder|image|images|context) "'
# The engine answers after 60 s, long past the limit of 10: a Mac busy with
# other cases may take seconds to open the screen, but not that long.
seed; printf 60 > "$S/dk.sleep"
start=$SECONDS
out=$(dev screen_devcache <<< $'0\n')
check "engine that does not answer in 10 s: greyed" eval 'row "Docker" "$out" | grep -qF "engine off or not answering"'
check "engine that does not answer: the screen does not wait for it" test $(( SECONDS - start )) -lt 40
seed; printf 'Images\t5.5GB\n' > "$S/dk.df"; printf 1 > "$S/hf.rc"
out=$(dev screen_devcache <<< $'0\n')
check "docker system df not understood: greyed, said so" eval 'row "Docker" "$out" | grep -qF "$(txt K_dc_r_odd)"'
check "hf --help fails: greyed" eval 'row "Hugging Face cache" "$out" | grep -qF "version too old"'
seed; printf 'Images\t5.5GB\t2.2GB (40%%)\nContainers\t1MB\t0B (0%%)\n' > "$S/dk.df"
out=$(dev screen_devcache <<< $'0\n')
check "docker system df without a Build Cache line: greyed, said so" eval 'row "Docker" "$out" | grep -qF "$(txt K_dc_r_odd)"'
seed; rm -f "${CASE_OUT:?}/st/dk.df"
out=$(dev screen_devcache <<< $'0\n')
check "engine down: greyed" eval 'row "Docker" "$out" | grep -qF "engine off or not answering"'
seed; printf 'Images\t5.5GB\t0B (0%%)\nBuild Cache\t0B\t0B\n' > "$S/dk.df"; : > "$S/dk.ids"
out=$(dev screen_devcache <<< $'0\n')
check "Docker with nothing to remove: greyed" eval 'row "Docker" "$out" | grep -qF "$(txt K_dc_r_none)"'
seed; rm -rf "${CASE_OUT:?}/home/.cache/huggingface"
out=$(dev 'PATH="$FAKE:/usr/bin:/bin:/usr/sbin:/sbin"; rm -f "${CASE_OUT:?}/fake/uv"; screen_devcache' <<< $'0\n')
check "uv missing: greyed, names the command" eval 'row "uv cache" "$out" | grep -qF "Missing command: uv"'
check "Hugging Face cache folder missing: greyed" eval 'row "Hugging Face cache" "$out" | grep -qF "$(txt K_dc_r_none)"'
fake uv '
case "$1 $2" in
    "cache dir")   printf "%s\n" "$UVD" ;;
    "cache prune") rm -f "${CASE_OUT:?}/home/.cache/uv "*/old.bin; exit "$(cat "$S/uv.rc" 2>/dev/null || echo 0)" ;;
    *) exit 2 ;;
esac'

# 5b. Homebrew. Since 4.3.0 "brew cleanup" also uninstalls the formulae that
# nothing needs any more, unless HOMEBREW_NO_AUTOREMOVE is set: set for Quick
# optimize's dry run and for the cleanup, so only what the texts say goes.
BRD="$HOME/Library/Caches/Homebrew"; BRC="$HOME/homebrew/Cellar"
export BRD BRC
fake brew '
printf "%s\n" "brew-env HOMEBREW_NO_AUTOREMOVE=${HOMEBREW_NO_AUTOREMOVE:-}" >> "$CALLS"
case "$*" in
    --cache) printf "%s\n" "$BRD" ;;
    "cleanup --prune=30 --dry-run")
        printf "Would remove: /opt/homebrew/Cellar/wget/1.0 (3 files, 4MB)\n"
        printf "==> This operation would free approximately 4MB of disk space.\n" ;;
    "cleanup --prune=30") rm -rf "${CASE_OUT:?}/home/homebrew/Cellar/wget/1.0" ;;
    *) exit 2 ;;
esac'
# noauto <brew arguments> — brew was called so, with autoremove off
noauto() { eq "$(grep -A1 -x "brew $1" "$CALLS" | grep "^brew-env")" "brew-env HOMEBREW_NO_AUTOREMOVE=1"; }
seed; blob "$BRD/wget--1.1.tar.gz" 100; blob "$BRC/wget/1.0/bin/wget" 4000; blob "$BRC/wget/1.1/bin/wget" 4000
check "Quick optimize: brew's dry run read" eq "$(app qo_brew_free < /dev/null)" "about 4MB"
check "Quick optimize: brew's dry run without autoremove" noauto "cleanup --prune=30 --dry-run"
out=$(pick brew)
check "brew cleanup: run without autoremove" noauto "cleanup --prune=30"
check "brew cleanup: the command shown says so" \
    eval 'grep -qF "\$ HOMEBREW_NO_AUTOREMOVE=1 brew cleanup --prune=30" <<< "$out"'
# Old versions go from the Cellar; only the download cache is measured.
check "brew cleanup: the card says the Cellar is not measured" \
    eval '[[ ! -e "$BRC/wget/1.0" ]] && grep -qF "Freed 0 B. $(txt K_dc_cellar | cut -c1-30)" <<< "$out" || { grep -A2 -F Freed <<< "$out"; false; }'

# 5c. pnpm 9, 10 and 11 make a temp file in the folder they work in, so from
# "/" they fail (226); pnpm 10 may also download the version a package.json
# in the home folder names, unless switching versions is off.
PND="$HOME/Library/pnpm/store/v10"
export PND
fake pnpm '
d="$PWD"; [[ "$1" == --dir ]] && { d="$2"; shift 2; }
[[ -w "$d" ]] || { echo "EROFS: read-only file system" >&2; exit 226; }
[[ "${npm_config_manage_package_manager_versions:-}" == false ]] || { echo pnpm-would-download >> "$CALLS"; exit 1; }
case "$*" in
    "store path")  printf "%s\n" "$PND" ;;
    "store prune") rm -f "${CASE_OUT:?}/home/Library/pnpm/store/v10/old" ;;
    *) exit 2 ;;
esac'
seed; blob "$PND/old" 700
out=$(pick pnpm)
check "pnpm: its store found and offered" \
    eval 'row "pnpm store" "$out" | grep -F "716.8 KB · ~/Library/pnpm/store/v10" || { row "pnpm store" "$out"; false; }'
check "pnpm store prune: ran, what went measured" \
    eval '[[ ! -e "$PND/old" ]] && grep -qF "Freed 716.8 KB" <<< "$out"'
check "pnpm: never downloads another version" eval '! called pnpm-would-download'

# 6. Quick optimize asks only the tools it can offer: not pnpm and Go (a big
# store takes seconds to measure), nor any of the newer rows.
fake go 'printf "%s\n" "$HOME/go/pkg/mod"'
seed
out=$(app 'CUR_G=4; CUR_ITEM=K_it_devcache; QO_CHOSEN=(); QO_SLOW=""; QO_ID=(); qo_scan_dev; printf "%s\n" "${QO_SUB[0]}"' < /dev/null)
check "Quick optimize: Homebrew offered" eval 'grep -qx "Homebrew · about 4MB" <<< "$out"'
check "Quick optimize: pnpm, go, uv, bun, hf and docker never run" eval '! grep -E "^(pnpm|go|uv|bun|hf|docker) " "$CALLS"'

# 7. Helpers: Docker's sizes, and a time limit that holds.
check "dc_si_kb: GB, kB, B, refused" \
    eq "$(app 'dc_si_kb 5.5GB; printf " "; dc_si_kb 2.5kB; printf " "; dc_si_kb 0B; printf " "; dc_si_kb 1.2XB || printf bad' < /dev/null)" "5371093 2 0 bad"
start=$SECONDS
check "dc_in_limit: stops a command that hangs (124)" \
    eq "$(app 'dc_in_limit 1 sleep 20; printf "%s" $?' < /dev/null)" 124
check "dc_in_limit: does not wait for it" test $(( SECONDS - start )) -lt 15
# A command that leaves a child holding its output: the child goes when the
# command ends.
start=$SECONDS
out=$(app 'x=$(dc_in_limit 1 sh -c "sleep 43 & echo hi"); printf "%s %s" "$x" $?' < /dev/null)
check "dc_in_limit: a child left holding the output is cut off" eval '(( SECONDS - start < 25 ))'
check "dc_in_limit: its output and status kept" eq "$out" "hi 0"

# 9. Quick optimize's two slow questions (brew's dry run, simctl's list) are
# cut off at QO_DEV_LIMIT, a brew that ignores TERM included: the row is
# left out of the plan instead of the screen waiting.
fake brew 'trap "" TERM; sleep 41'
fake xcrun 'sleep 42 & wait'
t0=$SECONDS
out=$(app 'QO_DEV_LIMIT=2; qo_brew_free && echo "brew row"; s=$(qo_sim_n); printf "sim[%s]\n" "$s"' < /dev/null)
el=$(( SECONDS - t0 ))
printf '     %s s: %s\n' "$el" "$(flat "$out")"
check "Quick optimize: a hung brew and simctl are cut off" eval '(( el < 30 ))'
check "Quick optimize: neither row offered then" eq "$out" "sim[]"
# ... and the plan says which did not answer, and where to find it: a brew
# whose cache answers and whose dry run hangs.
mkdir -p "$HOME/Library/Caches/Homebrew"
fake brew 'case "$*" in --cache) echo "$HOME/Library/Caches/Homebrew" ;; *) trap "" TERM; sleep 41 ;; esac'
out=$(app 'QO_DEV_LIMIT=2; QO_CONF=0; QO_CHOSEN=(); QO_SLOW=""; QO_ID=(); CUR_G=4; CUR_ITEM=K_it_devcache; qo_scan_dev; qo_chosen_note' < /dev/null)
printf '     %s\n' "$(flat "$out")"
check "Quick optimize: the plan names a row that did not answer" \
    eval 'grep -qF "Homebrew did not answer within 2 s" <<< "$out" && grep -qF "Developer caches." <<< "$out"'
rm -f "${CASE_OUT:?}/fake/"{brew,xcrun}
