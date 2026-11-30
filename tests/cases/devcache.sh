# kind: write
# Cleanup › Developer caches: macopt runs with a fake home folder, so npm, Go
# and Xcode DerivedData point at seeded fake stores and the runner's real
# caches, Homebrew and simulators are never touched. Clean them through the
# TUI and check each tool emptied exactly its own store.

F="$HOME/macopttest-home"
NPMC="$F/.npm/_cacache"
DD="$F/Library/Developer/Xcode/DerivedData"

scr() { perl -pe 's/\e\[[0-9;?]*[A-Za-z]//g; s/\r/\n/g' "$CASE_OUT/drive$DRIVE_N.$1.$2.log" 2>/dev/null; }
row_no() { scr "$1" "$2" | sed -nE "s#^ +([0-9]+) +$3.*#\1#p" | head -n 1; }
has() { scr "$1" "$2" | grep -Eq "$3"; }
blob() { mkdir -p "${1%/*}" && dd if=/dev/zero of="$1" bs=1048576 count="$2" 2>/dev/null; }

if [[ -e "$F" ]]; then
    printf 'skip %s already exists on this runner\n' "$F"
    exit 0
fi
mkdir -p "$F"

# Go is in the runner's tool cache, not on PATH: put the newest there.
if ! command -v go > /dev/null 2>&1; then
    gobin=""
    for g in "${RUNNER_TOOL_CACHE:-/nonexistent}"/go/*/*/bin; do
        [[ -x "$g/go" ]] && gobin="$g"
    done
    [[ -n "$gobin" ]] && export PATH="$gobin:$PATH"
fi

# What each tool would clean with this home folder; a tool that would reach
# outside it is left out (and said so).
use_npm=0; use_go=0
if command -v npm > /dev/null 2>&1; then
    c=$(cd / && HOME="$F" npm config get cache 2>/dev/null < /dev/null)
    printf '     npm cache: %s\n' "$c"
    [[ "$c" == "$F/.npm" ]] && use_npm=1
fi
if command -v go > /dev/null 2>&1; then
    GOMC=$(cd / && HOME="$F" GOTOOLCHAIN=local go env GOMODCACHE 2>/dev/null < /dev/null)
    printf '     go modcache: %s\n' "$GOMC"
    [[ "$GOMC" == "$F"/* ]] && use_go=1
fi
(( use_npm == 1 )) || printf '     npm not tested: no npm, or its cache is outside the fake home\n'
(( use_go == 1 )) || printf '     go not tested: no go, or its module cache is outside the fake home\n'

if (( use_npm == 1 )); then
    blob "$NPMC/content-v2/sha512/ab/cd/macopttest" 3
    blob "$NPMC/index-v5/ab/cd/macopttest" 1
    blob "$F/.npm/_logs/macopttest-keep.log" 1
fi
if (( use_go == 1 )); then
    blob "$GOMC/cache/download/example.com/macopttest/@v/v0.0.1.zip" 2
    blob "$GOMC/example.com/macopttest@v0.0.1/data.bin" 2
    blob "$F/go/macopttest-keep.txt" 1
fi
blob "$DD/MacoptTest-abcdefghijklmnop/Build/data.bin" 4
blob "$DD/ModuleCache.noindex/data.bin" 1

# 1. The list, in the fake home.
HOME="$F" check "list" drive en 78 <<'EOF'
key 5
key 3
expect Unavailable simulators
key 0
home
key q
EOF
n_npm=$(row_no en 78 'npm cache ')
n_go=$(row_no en 78 'Go modules ')
n_dd=$(row_no en 78 'Xcode DerivedData ')
printf '     numbers: npm=%s go=%s dd=%s\n' "$n_npm" "$n_go" "$n_dd"
check "DerivedData numbered" test -n "$n_dd"
(( use_npm == 1 )) && check "npm numbered" test -n "$n_npm"
(( use_go == 1 )) && check "go numbered" test -n "$n_go"
check "simulators: not offered without a CoreSimulator folder" test -z "$(row_no en 78 'Unavailable simulators')"
check "Homebrew: not offered without its cache folder" test -z "$(row_no en 78 'Homebrew ')"

# 2. Clean the picked ones, in Chinese at 50 columns.
pick="$n_dd"
exp=""
if (( use_npm == 1 )) && [[ -n "$n_npm" ]]; then
    pick+=" $n_npm"; exp+="expect npm cache clean --force"$'\n'
fi
if (( use_go == 1 )) && [[ -n "$n_go" ]]; then
    pick+=" $n_go"; exp+="expect go clean -modcache"$'\n'
fi
if [[ -n "$n_dd" ]]; then
    HOME="$F" check "clean" drive zh 50 <<EOF
key 5
key 3
key $pick
expect 将运行
$exp
key y
timeout 300
expect 完成
key
home
key q
EOF
fi
check "DerivedData: folder kept" test -d "$DD"
check "DerivedData: emptied" eq "$(find "$DD" -mindepth 1 | wc -l | tr -d ' ')" 0
if (( use_npm == 1 )); then
    check "npm: _cacache emptied" eq "$(find "$NPMC" -type f 2>/dev/null | wc -l | tr -d ' ')" 0
    check "npm: its log kept" test -f "$F/.npm/_logs/macopttest-keep.log"
fi
if (( use_go == 1 )); then
    check "go: module cache emptied" eq "$(find "$GOMC" -type f 2>/dev/null | wc -l | tr -d ' ')" 0
    check "go: the rest of GOPATH kept" test -f "$F/go/macopttest-keep.txt"
fi
check "history: clean rc 0" eq "$(last_rc K_it_devcache)" 0

chmod -R u+w "$F" 2>/dev/null
rm -rf "$F"
