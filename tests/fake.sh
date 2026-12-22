# shellcheck shell=bash
# fake.sh — for "kind: read" cases that run macopt's own functions on fake
# commands, so a change that needs root, a battery or another macOS can be
# tested on any Mac without changing it. A case sources it after lib.sh.
#
# Fake commands sit in $FAKE, first on PATH; each writes "<name> <args>" to
# $CALLS. The ones below stand for every command those functions use to
# change the Mac, and keep their state in files under CASE_OUT; a case adds
# its own with `fake`. HOME, TMPDIR and macopt's state folder are in
# CASE_OUT too, and so is every root path macopt writes (app_load).
#
# app <code> runs code in a new bash that has loaded macopt as bin/macopt
# does: never in the case's own shell, where a prompt that meets the end of
# its input quits. Give it stdin (the answers), and read what it printed,
# the fakes' state, $CALLS, saved.tsv and history.tsv afterwards.

export CASE_OUT
export HOME="$CASE_OUT/home" TMPDIR="$CASE_OUT/tmp" COLUMNS=78
export FAKE="$CASE_OUT/fake" CALLS="$CASE_OUT/calls"
mkdir -p "$HOME" "$TMPDIR" "$FAKE" "$MACOPT_STATE_DIR" "$CASE_OUT/root" || exit 1
[[ ":$PATH:" == *":$FAKE:"* ]] || export PATH="$FAKE:$PATH"

# fake <name> <bash code> — a fake command; it logs its arguments first
fake() {
    { printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >> "$CALLS"\n' "$1"; printf '%s\n' "$2"; } > "$FAKE/$1"
    chmod 755 "$FAKE/$1"
}

# called <pattern> — some fake was called with a line matching it (grep -E)
called() { grep -Eq -- "$1" "$CALLS" 2>/dev/null; }

# app_load — macopt's files as bin/macopt sources them, English, 78
# columns, no colours, and the root paths moved into CASE_OUT. Refuses to
# go on when any of them still points outside it.
app_load() {
    local f v files
    set -u
    export LC_NUMERIC=C
    MACOPT_ROOT="$PWD"; MACOPT_VERSION=dev; MACOPT_PID=$$; MACOPT_NO_CLEAR=1
    MACOPT_SYS_LOCALE=en_US.UTF-8
    MACOPT_CONFIG_DIR="$HOME/.config/macopt"; MACOPT_CONFIG="$MACOPT_CONFIG_DIR/config"
    files=$(sed -n '/^for f in core\/theme/,/; do$/p' bin/macopt | sed 's/^for f in//; s/; do$//; s/\\$//')
    [[ -n "$files" ]] || { echo "fake.sh: no file list in bin/macopt" >&2; exit 3; }
    for f in $files; do
        # shellcheck source=/dev/null
        . "src/$f.sh" || exit 3
    done
    # The same glyphs on every terminal (TERM=dumb or MACOPT_ASCII give ASCII).
    unset MACOPT_ASCII; TERM=xterm-256color
    theme_init > /dev/null
    i18n_load en
    TASK_LOG="$TMPDIR/task.log"; TASK_ERR="$TASK_LOG.err"
    : > "$TASK_LOG"; : > "$TASK_ERR"
    UPD_TMP=""; RZ_DIR=""
    CUR_G=0; CUR_ITEM=K_it_quick
    PLAT_ARCH=as; PLAT_OS=2600; PLAT_BATT=1; PLAT_LPM=1; PLAT_SMS=1
    # The header reads this Mac's load and memory: not what a case tests.
    ui_header() { :; }
    TID_DIR="$CASE_OUT/root/pam.d"; TID_MOD="$CASE_OUT/root/pam_tid.so.2"
    MF_DAEMONS="$CASE_OUT/root/LaunchDaemons"; MF_SYSCTL="$CASE_OUT/root/sysctl.conf"
    PD_LOGS="$CASE_OUT/root/log"
    CHG_DIR="$CASE_OUT/root/PrivilegedHelperTools"
    CHG_PLIST="$MF_DAEMONS/$CHG_LABEL.plist"; CHG_JS="$CHG_DIR/$CHG_LABEL.js"
    HD_DIR="$CASE_OUT/root/Overrides"
    IA_ROOT="$CASE_OUT/root"; ROSETTA_LIB="$CASE_OUT/root/oah/libRosettaRuntime"
    for v in STATE_DIR TID_DIR TID_MOD MF_DAEMONS MF_SYSCTL PD_LOGS CHG_DIR CHG_PLIST CHG_JS HD_DIR IA_ROOT ROSETTA_LIB; do
        [[ "${!v}" == "$CASE_OUT"/* ]] || { echo "fake.sh: $v is outside the case folder" >&2; exit 3; }
    done
}

app() { /bin/bash -c '. tests/fake.sh && app_load && eval "$1"' app "$1"; }

# The fakes below are made once per case; a case's own fake of the same
# name, made after, stays.
[[ -n "${FAKE_READY:-}" ]] && return 0
export FAKE_READY=1

# sudo — runs as the user, never as root. "sudo -n true" works, -v without
# a command does not (no keep-alive), "sudo -k … true" exits with
# $CASE_OUT/sudo-k.rc when that file exists. A command with a fake of its
# name runs the fake; rm, rmdir, cat, chmod, mkdir and mv run only on paths
# inside CASE_OUT; "/bin/sh -c" runs with the fakes in place of the absolute
# paths it names. Anything else is refused (exit 97), and so logged.
fake sudo '
k=0
while (( $# )); do
    case "$1" in
        -k) k=1; shift ;;
        -p|-u) shift 2 ;;
        --) shift; break ;;
        -*) shift ;;
        *) break ;;
    esac
done
(( $# > 0 )) || exit 1
if (( k == 1 )) && [[ -f "$CASE_OUT/sudo-k.rc" ]]; then exit "$(cat "$CASE_OUT/sudo-k.rc")"; fi
inside() { [[ "$1" == "$CASE_OUT"/* && "$1" != *../* ]]; }
no() { echo "fake sudo: refused $*" | tee -a "$CALLS" >&2; exit 97; }
cmd="$1"; shift
if [[ "$cmd" == /bin/sh && "${1:-}" == -c ]]; then
    s="$2"; shift 2
    for a in "$@"; do [[ "$a" != /* ]] || inside "$a" || no "$a"; done
    for f in "$FAKE"/*; do
        for d in /usr/sbin /usr/bin /sbin /bin; do p="$d/${f##*/}"; s=${s//$p/$(printf "%q" "$f")}; done
    done
    exec /bin/sh -c "$s" "$@"
fi
[[ "$cmd" == true ]] && exit 0
[[ -x "$FAKE/${cmd##*/}" ]] && exec "$FAKE/${cmd##*/}" "$@"
case "$cmd" in
    /bin/rm|/bin/rmdir|/bin/cat|/bin/chmod|/bin/mkdir|/bin/mv)
        for a in "$@"; do [[ "$a" != /* ]] || inside "$a" || no "$cmd $a"; done
        exec "$cmd" "$@" ;;
esac
no "$cmd"'

# chown — as the user it could only fail; files stay the user's
fake chown 'exit 0'

# pmset — `-g custom` from $CASE_OUT/pmset.custom ("Battery Power:", "AC
# Power:" and "UPS Power:" sections), `-g cap` from pmset.cap, `-g batt` from
# pmset.batt, `-g` from pmset.live; -a, -b and -c, also several in one call,
# change pmset.custom (the UPS only with -a), disablesleep pmset.live.
fake pmset '
f="$CASE_OUT/pmset"
case "${1:-}" in
    -g) case "${2:-}" in
            custom) cat "$f.custom" 2>/dev/null ;;
            cap)    cat "$f.cap" 2>/dev/null ;;
            batt)   cat "$f.batt" 2>/dev/null ;;
            "")     cat "$f.live" 2>/dev/null ;;
            *)      echo "pmset: unhandled argument $2"; exit 1 ;;
        esac ;;
    -a|-b|-c)
        while (( $# >= 2 )); do
            case "$1" in -a|-b|-c) s="$1"; shift ;; esac
            if [[ "$1" == disablesleep ]]; then
                printf "System-wide power settings:\n SleepDisabled\t\t%s\n" "$2" > "$f.live"; exit
            fi
            awk -v s="$s" -v k="$1" -v v="$2" "
                /^Battery Power:/ { in_s = (s != \"-c\"); print; next }
                /^AC Power:/      { in_s = (s != \"-b\"); print; next }
                /^UPS Power:/     { in_s = (s == \"-a\"); print; next }
                /^[^ ]/           { in_s = 0 }
                in_s && \$1 == k  { printf \" %-20s %s\\n\", k, v; next }
                { print }" "$f.custom" > "$f.new" && mv "$f.new" "$f.custom" || exit 1
            shift 2
        done ;;
    *) exit 1 ;;
esac'

# launchctl — `limit maxfiles` from and to $CASE_OUT/maxfiles ("soft hard");
# no service is loaded (print: 113); the rest does nothing.
fake launchctl '
case "${1:-}" in
    limit)
        if [[ "${2:-}" == maxfiles && $# -ge 4 ]]; then printf "%s %s\n" "$3" "$4" > "$CASE_OUT/maxfiles"; exit 0; fi
        read -r s h < "$CASE_OUT/maxfiles" 2>/dev/null || { s=256; h=unlimited; }
        printf "\tmaxfiles    %s            %s\n" "$s" "$h" ;;
    print) echo "Could not find service \"${2:-}\" in domain for system"; exit 113 ;;
esac
exit 0'

# sysctl — kern.maxfiles and kern.maxfilesperproc follow $CASE_OUT/maxfiles,
# hw.model reads $CASE_OUT/hw.model when it exists; other names are read
# from the real one. Nothing is written.
fake sysctl '
for a in "$@"; do [[ "$a" == -w || "$a" == *=* ]] && exit 1; done
n="${*: -1}"
read -r s h < "$CASE_OUT/maxfiles" 2>/dev/null || { s=10240; h=30720; }
case "$n" in
    kern.maxfiles) printf "%s\n" "$h" ;;
    kern.maxfilesperproc) printf "%s\n" "$s" ;;
    kern.bootsessionuuid) printf "%s\n" 00000000-1111-2222-3333-444444444444 ;;
    hw.model) if [[ -f "$CASE_OUT/hw.model" ]]; then cat "$CASE_OUT/hw.model"; else exec /usr/sbin/sysctl "$@"; fi ;;
    *) exec /usr/sbin/sysctl "$@" ;;
esac'

# osascript — only the SMC helper: "read" prints $CASE_OUT/smc ("KEY TYPE
# VALUE" lines), "normal [bclm]" sets BCLM there (100 when not given).
fake osascript '
case " $* " in
    *" read "*) cat "$CASE_OUT/smc" 2>/dev/null ;;
    *" normal "*)
        b=100; set -- $*; while (( $# )) && [[ "$1" != normal ]]; do shift; done
        [[ -n "${2:-}" ]] && b="$2"
        grep -v "^BCLM " "$CASE_OUT/smc" > "$CASE_OUT/smc.new" 2>/dev/null
        printf "BCLM ui8 %s\n" "$b" >> "$CASE_OUT/smc.new"
        mv "$CASE_OUT/smc.new" "$CASE_OUT/smc" ;;
    *) exit 1 ;;
esac'

# nvram — one file per variable in $CASE_OUT/nvram
fake nvram '
d="$CASE_OUT/nvram"; mkdir -p "$d"
case "${1:-}" in
    -d) rm -f "$d/$2" ;;
    *=*) printf "%s" "${1#*=}" > "$d/${1%%=*}" ;;
    -*|"") exit 1 ;;
    *) [[ -f "$d/$1" ]] || { echo "nvram: Error getting variable - '"'"'$1'"'"': (iokit/common) data was not found" >&2; exit 1; }
       printf "%s\t%s\n" "$1" "$(cat "$d/$1")" ;;
esac'

# defaults — one file per domain and key in $CASE_OUT/defaults; with
# -currentHost the domain's folder is host:<domain>. A domain written
# host:<domain> without -currentHost does not exist, as with the real one.
fake defaults '
h=""; [[ "${1:-}" == -currentHost ]] && { h="host:"; shift; }
[[ -z "$h" && "${2:-}" == host:* ]] && {
    if [[ -n "${3:-}" ]]; then echo "The domain/default pair of ($2, $3) does not exist"; else echo "Domain $2 does not exist"; fi >&2
    exit 1; }
d="$CASE_OUT/defaults/$h${2:-}"
case "${1:-}" in
    read)
        if [[ -z "${3:-}" ]]; then [[ -d "$d" ]] || exit 1; ls "$d"; exit 0; fi
        [[ -f "$d/$3" ]] || { echo "The domain/default pair of ($2, $3) does not exist" >&2; exit 1; }
        cat "$d/$3"; echo ;;
    write)
        mkdir -p "$d"
        case "$4:${5:-}" in
            -bool:true|-bool:YES|-bool:1) v=1 ;;
            -bool:*) v=0 ;;
            *) v="${5:-$4}" ;;
        esac
        printf "%s" "$v" > "$d/$3" ;;
    delete) [[ -f "$d/${3:-}" ]] || exit 1; rm -f "$d/$3" ;;
    *) exit 1 ;;
esac'

# killall — nothing is restarted
fake killall 'exit 0'

# tmutil — Time Machine's sticky exclusion only. addexclusion and
# removeexclusion (no -p or -v, paths inside CASE_OUT only) add or remove a
# file .fake-tm-excluded inside the folder, so a folder deleted and made
# again loses it as the real attribute does; tmutil.<verb>.rc makes the verb
# fail with that code, tmutil.<verb>.lie makes it say 0 and do nothing.
# isexcluded prints one line per path as macOS does (/System/Volumes/Data in
# front, accents decomposed): [Excluded] when the folder or one above it
# inside CASE_OUT holds the file or is listed in tm.excluded; anything when
# tmutil.isexcluded.odd exists.
fake tmutil '
v="${1:-}"; shift
inside() { [[ "$1" == "$CASE_OUT"/* && "$1" != *../* ]]; }
case "$v" in
    addexclusion|removeexclusion)
        [[ "${1:-}" == -* ]] && { echo "fake tmutil: refused $v $1" | tee -a "$CALLS" >&2; exit 97; }
        for p in "$@"; do inside "$p" || { echo "fake tmutil: refused $p" | tee -a "$CALLS" >&2; exit 97; }; done
        [[ -f "$CASE_OUT/tmutil.$v.rc" ]] && { echo "tmutil: $v failed (error 1)"; exit "$(cat "$CASE_OUT/tmutil.$v.rc")"; }
        [[ -f "$CASE_OUT/tmutil.$v.lie" ]] && exit 0
        for p in "$@"; do
            [[ -d "$p" ]] || { echo "$p: No such file or directory (error 2)"; exit 2; }
            if [[ "$v" == addexclusion ]]; then : > "$p/.fake-tm-excluded"; else rm -f "$p/.fake-tm-excluded"; fi
        done ;;
    isexcluded)
        [[ -f "$CASE_OUT/tmutil.isexcluded.odd" ]] && { echo "Unknown state"; exit 0; }
        rc=0
        for p in "$@"; do
            [[ -e "$p" ]] || { echo "$p: No such file or directory (error 2)" >&2; rc=2; continue; }
            x=Included; q="$p"
            while [[ "$q" == "$CASE_OUT"/* ]]; do
                if [[ -e "$q/.fake-tm-excluded" ]] || grep -Fxq -- "$q" "$CASE_OUT/tm.excluded" 2>/dev/null; then x=Excluded; break; fi
                q="${q%/*}"
            done
            printf "[%s]    /System/Volumes/Data%s\n" "$x" "$(printf "%s" "$p" | iconv -f UTF-8 -t UTF-8-MAC 2>/dev/null)"
        done
        exit "$rc" ;;
    *) echo "fake tmutil: unhandled $v" >&2; exit 1 ;;
esac'

# xattr — only the list form, "xattr <path>": the name of Time Machine's
# exclusion when the fake tmutil marked the folder; fails like a denied read
# when xattr.fail exists, or when the path is not there.
fake xattr '
[[ $# -eq 1 && "$1" != -* ]] || { echo "fake xattr: only the list form" >&2; exit 1; }
[[ -f "$CASE_OUT/xattr.fail" ]] && { echo "xattr: [Errno 1] Operation not permitted: $1" >&2; exit 1; }
[[ -e "$1" || -L "$1" ]] || { echo "xattr: No such file: $1" >&2; exit 1; }
echo com.apple.provenance
[[ -d "$1" && -e "$1/.fake-tm-excluded" ]] && echo com.apple.metadata:com_apple_backup_excludeItem
exit 0'
