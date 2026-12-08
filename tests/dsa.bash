#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/dsa.bash"
source "$repo/asd.bash"
source "$repo/pp.bash"
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
tree=$sandbox/tree
export XDG_DATA_HOME=$sandbox/data XDG_CONFIG_HOME=$sandbox/config
mkdir -p "$tree"/{a/inner/deep,b/leaf,.hidden}
touch "$tree"/{a/note,z.txt}

printf '\ntree/\n├── a\n╰── b\n\n' > "$sandbox/expected"
dsa "$tree" -d > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"

printf '\ntree/\n├── a/\n│   ├── inner\n│   ╰── note\n├── b/\n│   ╰── leaf\n╰── z.txt\n' > "$sandbox/expected"
bash "$repo/dsa.bash" -l 1 "$tree" > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"

printf '\ntree/\n├── a/\n│   ╰── inner/\n│       ╰── deep\n╰── b/\n    ╰── leaf/\n' > "$sandbox/expected"
dsa -d -l 002 "$tree" > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"

if dsa -l -1 "$tree" 2>/dev/null || dsa -l 2x "$tree" 2>/dev/null ||
    dsa -l 2147483648 "$tree" 2>/dev/null || dsa -l 2>/dev/null; then
    printf 'dsa accepted an invalid level\n' >&2
    exit 1
fi

pp add -p "$tree/b" -N old
pp ls > "$sandbox/actual"
before=$PWD
printf '\ntree/\n├── [1] a/\n│   ╰── [2] inner\n╰── [3] b/\n    ╰── [4] leaf\n' > "$sandbox/expected"
dsa -d -i -l 1 "$tree" > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"
[[ $PWD == "$before" ]]
dsa "$tree" > "$sandbox/actual"
if dsa -i "$tree/missing" 2>/dev/null; then exit 1; fi
pp remove 1
pp add -g tree -i 1
pp add -g tree -i 4 -N 'nested bookmark'
asd 4 > /dev/null
[[ $PWD == "$tree/b/leaf" ]]
pp ls -g tree > "$sandbox/actual"
grep -Fq 'nested\ bookmark' "$sandbox/actual"
asd 1 > /dev/null
[[ $PWD == "$tree/a" ]]

dsa -i -l 1 "$tree" > "$sandbox/actual"
_asd_open_file() { opened=$1; }
asd 3
[[ $opened == "$tree/a/note" ]]
pp add -i 3
dsa -i "$tree/b/leaf" > "$sandbox/actual"
if pp add -i 1 2>/dev/null; then exit 1; fi
printf 'dsa tree checks passed\n'
