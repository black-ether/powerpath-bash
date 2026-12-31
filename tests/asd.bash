#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/asd.bash"

root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
export XDG_CONFIG_HOME=$root/config
mkdir -p "$root"/{a/one,b,c,d,e,empty,.hidden} "$root/3" "$root/-dash" \
    "$root/space dir" "$root/中文" "$root/"$'line\nbreak'
touch "$root/plain-file"
printf 'sentinel\n' > "$root/space dir/item.txt"
mkdir -p "$root/a/two"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
equal() { [[ $1 == "$2" ]] || fail "expected $(printf '%q' "$2"), got $(printf '%q' "$1")"; }
find_index() {
    local i
    for ((i=1; i<${#_asd_paths[@]}; i++)); do
        if [[ ${_asd_paths[i]} == "$1" ]]; then
            printf '%s\n' "$i"
            return
        fi
    done
    fail "missing entry: $1"
}
keep_dir() {
    local before=$PWD
    if asd "$@" >"$root/out.log" 2>"$root/err.log"; then fail "unexpected success: $*"; fi
    equal "$PWD" "$before"
}
count=0
run() {
    local label=$1
    shift
    ( builtin cd -- "$root"; "$@" )
    count=$((count + 1))
    printf 'ok %d - %s\n' "$count" "$label"
}

list_and_jump() {
    asd > /dev/null
    local idx
    idx=$(find_index "$root/a")
    asd "$idx" -sort n > /dev/null
    equal "$PWD" "$root/a"
    equal "${_asd_paths[1]}" "$root/a/one"
    equal "${_asd_paths[2]}" "$root/a/two"
}
direct_and_back() {
    asd a >/dev/null
    asd one >/dev/null
    asd .. >/dev/null
    equal "$PWD" "$root/a"
    asd - >/dev/null
    equal "$PWD" "$root/a/one"
    asd - >/dev/null
    equal "$PWD" "$root/a"
    asd - >/dev/null
    equal "$PWD" "$root"
    keep_dir -
}
unusual_names() {
    local name idx
    for name in 'space dir' '中文' $'line\nbreak'; do
        asd "$root" >/dev/null
        idx=$(find_index "$root/$name")
        asd "00$idx" >/dev/null
        equal "$PWD" "$root/$name"
    done
    asd "$root" >/dev/null
    asd ./3 >/dev/null
    equal "$PWD" "$root/3"
    asd "$root" >/dev/null
    asd -- -dash >/dev/null
    equal "$PWD" "$root/-dash"
}
invalid_selections() {
    local idx
    mkdir "$root/stale"
    asd >/dev/null
    idx=$(find_index "$root/stale")
    rmdir "$root/stale"
    keep_dir "$idx"
    keep_dir 0
    keep_dir 99999999999999999999999
    keep_dir ./missing
    keep_dir ''
}
clear_old_listing() {
    asd >/dev/null
    asd empty >"$root/empty.log"
    equal "${#_asd_paths[@]}" 1
    grep -q '(empty)' "$root/empty.log"
    keep_dir 1
}
history_bound() {
    local name
    for name in a b c d e; do asd "$root/$name" >/dev/null; done
    for name in d c b a; do
        asd - >/dev/null
        equal "$PWD" "$root/$name"
    done
    keep_dir -
}
caller_settings() {
    mkdir -p "$root/elsewhere/a"
    CDPATH=$root/elsewhere
    shopt -s dotglob failglob
    set -f
    local options=$-
    asd a > /dev/null
    equal "$PWD" "$root/a"
    equal "$CDPATH" "$root/elsewhere"
    equal "$-" "$options"
    shopt -q dotglob && shopt -q failglob || fail 'caller glob options changed'
    asd "$root" > /dev/null
    local path
    for path in "${_asd_paths[@]}"; do
        [[ $path != "$root/.hidden" ]] || fail 'hidden entry leaked into index'
    done
}
home_and_resourcing() {
    local HOME=$root
    asd '~/' >/dev/null
    equal "$PWD" "$root"
    local idx
    idx=$(find_index "$root/b")
    source "$repo/asd.bash"
    asd "$idx" >/dev/null
    equal "$PWD" "$root/b"
}

run 'list, jump, and replace the index in the same shell' list_and_jump
run 'navigate a path, parent, and back through history' direct_and_back
run 'preserve spaces, Unicode, newlines, and literal numeric/dash paths' unusual_names
run 'reject stale, zero, large, missing, and empty targets without moving' invalid_selections
run 'clear the prior index when the new directory is empty' clear_old_listing
run 'retain the four most recent directories' history_bound
run 'respect caller CDPATH and glob options without leaking hidden entries' caller_settings
run 'expand a quoted home path and keep the index across re-sourcing' home_and_resourcing

wsl_open_fallback() {
    local stub=$root/wsl-stubs
    mkdir -p "$stub"
    printf '%s\n' '#!/usr/bin/env bash' 'printf "C:\\fake\\%s\n" "${@: -1}"' > "$stub/wslpath"
    printf '%s\n' '#!/usr/bin/env bash' 'printf "%s %s\n" "$WSLENV" "$POWERPATH_ASD_OPEN_PATH" > "$WSL_OPEN_RECORD"' > "$stub/powershell.exe"
    chmod +x "$stub/wslpath" "$stub/powershell.exe"
    export WSL_OPEN_RECORD=$root/wsl-opened
    PATH=$stub:$PATH OSTYPE=linux-gnu WSL_DISTRO_NAME=Ubuntu _asd_open_file "$root/note.md" ||
        fail 'WSL open fallback failed'
    grep -Fq 'POWERPATH_ASD_OPEN_PATH' "$WSL_OPEN_RECORD" && grep -Fq 'C:' "$WSL_OPEN_RECORD" ||
        fail "WSL open did not pass a Windows path: $(cat "$WSL_OPEN_RECORD")"
}
run 'WSL default-app open falls back to powershell.exe Invoke-Item' wsl_open_fallback
cross_env_paths() {
    equal "$(WSL_DISTRO_NAME=Ubuntu _asd_translate_path /c/Users/ncode/rrg)" /mnt/c/Users/ncode/rrg
    equal "$(OSTYPE=msys _asd_translate_path /mnt/c/Users/ncode/pp.bash)" /c/Users/ncode/pp.bash
    equal "$(_asd_translate_path "$root/plain-file")" "$root/plain-file"
    equal "$(_asd_translate_path /nonexistent/plain)" /nonexistent/plain
}
run 'translate Git Bash and WSL path forms for shared bookmarks' cross_env_paths

copy_to_clipboard() {
    local stub=$root/clip-stubs
    mkdir -p "$stub"
    printf '%s\n' '#!/usr/bin/env bash' 'cat > "$CLIP_RECORD"; printf "%s\n" "$*" >> "$CLIP_RECORD"' > "$stub/xclip"
    printf '%s\n' '#!/usr/bin/env bash' 'printf "C:\\fake\\%s\n" "${@: -1}"' > "$stub/wslpath"
    printf '%s\n' '#!/usr/bin/env bash' 'printf "%s %s\n" "$WSLENV" "$POWERPATH_ASD_COPY_PATH" > "$CLIP_RECORD"' > "$stub/powershell.exe"
    chmod +x "$stub/xclip" "$stub/wslpath" "$stub/powershell.exe"
    export CLIP_RECORD=$root/clipboard
    # Linux uri-list via xclip, percent-encoded.
    PATH=$stub:$PATH OSTYPE=linux-gnu WAYLAND_DISPLAY= _asd_copy_to_clipboard "$root/space dir/item.txt" ||
        fail 'xclip copy failed'
    grep -Fq "file://$root/space%20dir/item.txt" "$CLIP_RECORD" ||
        fail "xclip uri wrong: $(cat "$CLIP_RECORD")"
    grep -Fq 'text/uri-list' "$CLIP_RECORD" || fail 'xclip target not uri-list'
    # WSL via powershell file-drop list with WSLENV forwarding.
    PATH=$stub:$PATH OSTYPE=linux-gnu WSL_DISTRO_NAME=Ubuntu _asd_copy_to_clipboard "$root/plain-file" ||
        fail 'WSL copy failed'
    grep -Fq 'POWERPATH_ASD_COPY_PATH' "$CLIP_RECORD" ||
        fail 'WSL copy missing WSLENV forwarding'
    grep -Fq 'C:' "$CLIP_RECORD" || fail 'WSL copy missing Windows path'
    # asd -c INDEX integration.
    builtin cd -- "$root"
    asd > /dev/null
    local idx
    idx=$(find_index "$root/plain-file")
    PATH=$stub:$PATH OSTYPE=linux-gnu WAYLAND_DISPLAY= asd -c "$idx" > "$root/out.log" ||
        fail 'asd -c INDEX failed'
    grep -Fq "Copied $root/plain-file" "$root/out.log" ||
        fail "asd -c did not confirm: $(cat "$root/out.log")"
    # asd -c PATH copies by path; -cp copies the path text.
    PATH=$stub:$PATH OSTYPE=linux-gnu WAYLAND_DISPLAY= asd -c ./plain-file > "$root/out.log" ||
        fail 'asd -c PATH failed'
    grep -Fq "Copied $root/plain-file" "$root/out.log" ||
        fail "asd -c PATH did not confirm: $(cat "$root/out.log")"
    PATH=$stub:$PATH OSTYPE=linux-gnu WAYLAND_DISPLAY= asd -cp ./plain-file > "$root/out.log" ||
        fail 'asd -cp PATH failed'
    grep -Fq "Copied path $root/plain-file" "$root/out.log" ||
        fail "asd -cp did not confirm: $(cat "$root/out.log")"
    grep -Fq "$root/plain-file" "$CLIP_RECORD" || fail 'asd -cp did not copy path text'
    if asd -c notanindex 2>/dev/null; then fail 'asd -c accepted missing path'; fi
}
recent_default() {
    mkdir -p "$root/recent"
    touch "$root/recent/fresh.txt" "$root/recent/NTUSER.DAT" "$root/recent/ntuser.ini"
    touch -d '2 days ago' "$root/recent/stale.txt"
    mkdir -p "$root/recent/stale-dir" "$root/recent/parent"
    touch -d '2 days ago' "$root/recent/stale-dir"
    touch "$root/recent/parent/child.txt"
    touch -d '2 days ago' "$root/recent/parent"
    asd recent > "$root/out.log"
    grep -Fq 'fresh.txt' "$root/out.log" || fail 'recent default hid fresh file'
    if grep -Fq 'stale' "$root/out.log"; then fail 'recent default showed stale entries'; fi
    if grep -Fqi 'ntuser' "$root/out.log"; then fail 'recent default showed Windows profile plumbing'; fi
    grep -Fq 'parent' "$root/out.log" || fail 'recent default hid folder with fresh child'
    equal "${#_asd_paths[@]}" 3
    asd --recent 4320 > "$root/out.log"
    grep -Fq 'stale.txt' "$root/out.log" || fail '--recent 4320 hid 2-day-old file'
    if asd --recent abc 2>/dev/null; then fail '--recent accepted non-number'; fi
    asd --all > "$root/out.log"
    grep -Fq 'stale.txt' "$root/out.log" || fail '--all hid stale file'
    grep -Fq 'stale-dir' "$root/out.log" || fail '--all hid stale dir'
    equal "${#_asd_paths[@]}" 7
}
run 'recent-only default, --all shows everything' recent_default
run 'copy file/folder to clipboard cross-platform' copy_to_clipboard
printf '1..%d\n' "$count"
