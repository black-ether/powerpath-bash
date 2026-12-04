#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/asd.bash"

root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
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
    asd "$idx" > /dev/null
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
    keep_dir "$(find_index "$root/plain-file")"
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
run 'reject stale, zero, large, missing, file, and empty targets without moving' invalid_selections
run 'clear the prior index when the new directory is empty' clear_old_listing
run 'retain the four most recent directories' history_bound
run 'respect caller CDPATH and glob options without leaking hidden entries' caller_settings
run 'expand a quoted home path and keep the index across re-sourcing' home_and_resourcing
printf '1..%d\n' "$count"
