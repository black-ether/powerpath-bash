#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
sandbox=$(mktemp -d)
sandbox=$(cd "$sandbox" && pwd -P)
trap 'rm -rf -- "$sandbox"' EXIT
export XDG_DATA_HOME=$sandbox/data XDG_CONFIG_HOME=$sandbox/config
mkdir -p "$sandbox/tree/adir" "$sandbox/tree/empty" "$sandbox/one"
touch "$sandbox/tree/b file.txt" "$sandbox/tree/c.txt" "$sandbox/one/only.txt"
source "$repo/asd.bash"
source "$repo/dsa.bash"
source "$repo/pp.bash"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
equal() { [[ $1 == "$2" ]] || fail "expected $(printf '%q' "$2"), got $(printf '%q' "$1")"; }

# asd publishes $a1.. in listing order, spaces intact.
asd -sort n "$sandbox/tree" >/dev/null
equal "$a1" "$sandbox/tree/adir"
equal "$a2" "$sandbox/tree/b file.txt"
equal "$a3" "$sandbox/tree/c.txt"
equal "$a4" "$sandbox/tree/empty"
printf 'ok - asd publishes $aINDEX variables\n'

# A shorter listing unsets the stale tail.
asd -sort n "$sandbox/one" >/dev/null
equal "$a1" "$sandbox/one/only.txt"
[[ -z ${a2+x} && -z ${a3+x} && -z ${a4+x} ]] || fail 'stale index variables survived'
printf 'ok - shorter listing clears stale variables\n'

# dsa -i republishes; plain dsa leaves the listing (and variables) alone.
dsa -i -l 1 "$sandbox/tree" >/dev/null
equal "$a1" "$sandbox/tree/adir"
before=$a2
dsa "$sandbox/one" >/dev/null
equal "$a2" "$before"
printf 'ok - dsa -i publishes, plain dsa does not\n'

# pp ls publishes bookmark paths; pp remove unsets that index only.
pp add -p "$sandbox/tree/c.txt" -N cfile
pp add -p "$sandbox/tree/adir" -N adir
pp ls >/dev/null
equal "$a1" "$sandbox/tree/c.txt"
equal "$a2" "$sandbox/tree/adir"
pp remove 1
[[ -z ${a1+x} ]] || fail 'pp remove left $a1 set'
equal "$a2" "$sandbox/tree/adir"
printf 'ok - pp ls publishes and pp remove unsets\n'

# An empty listing clears everything, and rm "$aN" removes the entry.
asd "$sandbox/tree/empty" >/dev/null
[[ -z ${a1+x} && -z ${a2+x} ]] || fail 'empty listing left variables set'
asd -sort n "$sandbox/tree" >/dev/null
rm "$a2"
[[ ! -e "$sandbox/tree/b file.txt" ]] || fail 'rm "$a2" did not remove the spaced file'
printf 'ok - empty listing clears and rm "$aN" works\n'
