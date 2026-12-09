#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export XDG_DATA_HOME=$sandbox/data XDG_CONFIG_HOME=$sandbox/config
source "$repo/asd.bash"
source "$repo/pp.bash"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
view=$sandbox/view
mkdir -p "$sandbox/current" "$sandbox/work space/child"
cd "$sandbox/current"
printf 'test' > notes.txt
pp add
pp add project
pp add notes.txt
pp add -g work "$sandbox/work space" 'work area'
pp add -g work -p "$sandbox/work space/child"
if pp add -p missing 2>/dev/null; then fail 'accepted a nonexistent explicit path'; fi
[[ $(pp ls -a) == $'default\nwork' ]] || fail 'group catalog'
[[ $(pp ls -g empty) == $'Bookmarks · empty\n\n  (empty)' ]] || fail 'empty group display'
pp ls -s > "$view"
grep -Fq '1  project' "$view" || fail 'current directory label'
grep -Fq '4 bytes' "$view" || fail 'file size'
grep -Eq '^  #  Name +Path +Size$' "$view" || fail 'missing aligned size header'
HOME=$sandbox pp ls -g work > "$view"
grep -Fq '~/work space/' "$view" || fail 'home path or directory suffix'
[[ ${_asd_paths[1]} == "$sandbox/work space" ]] || fail 'display path leaked into the shared index'
_pp_shorten '/some/long/folder/notes.md' 16 rendered
[[ $rendered == *'…'*notes.md ]] || fail 'shortened path lost the filename'

pp ls -g work > "$view"
asd 1 > /dev/null
[[ $PWD == "$sandbox/work space" ]] || fail 'bookmark did not change the caller directory'
asd 1 > /dev/null
[[ $PWD == "$sandbox/work space/child" ]] || fail 'asd directory listing did not replace navigation indices'
pp rename 1 workspace
pp remove 2
pp ls -g work > "$view"
grep -Fq '1  workspace' "$view" || fail 'rename did not use the last bookmark listing'
if grep -Fq '2  child' "$view"; then fail 'removed bookmark still listed'; fi

bash -c 'source "$1"; pp ls > /dev/null; pp rename 1 updated' bash "$repo/pp.bash"
pp ls > "$view"
grep -Fq '1  updated' "$view" || fail 'bookmarks did not persist across shells'
bash -c 'source "$1"; pp ls > /dev/null; pp rename 1 changed' bash "$repo/pp.bash"
if pp remove 1 2>/dev/null; then fail 'removed a bookmark changed in another shell'; fi

pp ls > "$view"
_asd_open_file() { opened=$1; }
asd 2
[[ $opened == "$sandbox/current/notes.txt" ]] || fail 'did not open the bookmarked file'
pp remove 2
if asd 2 > /dev/null 2>&1; then fail 'asd accepted a removed bookmark'; fi

label=$'a tab\tand a newline\n'
pp add -g unusual -N "$label"
pp ls -g unusual > "$view"
printf -v quoted '%q' "$label"
grep -Fq -- "$quoted" "$view" || fail 'label did not round-trip'

mkdir "$sandbox/test checkout"
cp "$repo/pp.bash" "$sandbox/test checkout/pp.bash"
(
    unset XDG_DATA_HOME
    cd "$sandbox/test checkout"
    source pp.bash
    cd "$sandbox/current"
    pp add -N local
    [[ -f "$sandbox/test checkout/bookmarks" ]] || fail 'default store is not beside pp.bash'
    pp ls > "$view"
    grep -Fq '1  local' "$view" || fail 'could not read the checkout store'
)
printf 'ok - path bookmarks and shared asd indices\n'
