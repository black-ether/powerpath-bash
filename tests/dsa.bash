#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/dsa.bash"
source "$repo/asd.bash"
source "$repo/pp.bash"
sandbox=$(mktemp -d)
sandbox=$(cd "$sandbox" && pwd -P)  # canonical form (Git Bash /tmp vs /c/...)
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
grep -Fq 'nested bookmark' "$sandbox/actual"
asd 1 > /dev/null
[[ $PWD == "$tree/a" ]]

dsa -i -l 1 "$tree" > "$sandbox/actual"
_asd_open_file() { opened=$1; }
asd 3
[[ $opened == "$tree/a/note" ]]
pp add -i 3
dsa -i "$tree/b/leaf" > "$sandbox/actual"
if pp add -i 1 2>/dev/null; then exit 1; fi

[[ $(dsa -j "$tree/b/leaf") == '[]' ]]
[[ $(dsa -j "$tree/a/inner") == '[{"Name":"deep","FullName":"'"$tree"'/a/inner/deep","IsDirectory":true}]' ]]
[[ $(dsa -j "$tree" -l 1) == *'"Name":"note","FullName":"'"$tree"'/a/note","IsDirectory":false,"Length":0}'* ]]
dsa -j -d -i -l 1 "$tree" > "$sandbox/actual"
printf '[{"Name":"a","FullName":"%s/a","IsDirectory":true,"Index":1,"Children":[{"Name":"inner","FullName":"%s/a/inner","IsDirectory":true,"Index":2}]},{"Name":"b","FullName":"%s/b","IsDirectory":true,"Index":3,"Children":[{"Name":"leaf","FullName":"%s/b/leaf","IsDirectory":true,"Index":4}]}]\n' \
    "$tree" "$tree" "$tree" "$tree" > "$sandbox/expected"
diff -u "$sandbox/expected" "$sandbox/actual"
asd 4 > /dev/null
[[ $PWD == "$tree/b/leaf" ]]

escaped=$'quote" backslash\\ tab\t newline\n café'
[[ $(LC_ALL=C _dsa_json_string "$escaped") == '"quote\" backslash\\ tab\u0009 newline\u000a café"' ]]

printf 'four' > "$tree/z.txt"
printf 'nested data' > "$tree/a/inner/data"
dsa -s "$tree" > "$sandbox/actual"
grep -Fxq '╰── z.txt 4 B' "$sandbox/actual"
folder_json=$(dsa -j -s -d "$tree")
[[ $folder_json =~ \"Name\":\"a\"[^}]*\"Length\":([0-9]+) ]]
folder_bytes=${BASH_REMATCH[1]}
(( folder_bytes >= 11 ))
[[ $(dsa -j -s -l 1 "$tree") == *'"Length":'"$folder_bytes"',"Children":['* ]]
[[ $(dsa -s -l 1 "$tree") == *'│   ╰── note 0 B'* ]]

printf 'one\ntwo\nunterminated' > "$tree/a/inner/data"
printf 'a\r\nb\r\n' > "$tree/z.txt"
dsa --lines "$tree" > "$sandbox/actual"
grep -Fxq '├── a' "$sandbox/actual"
grep -Fxq '├── b' "$sandbox/actual"
grep -Fxq '╰── z.txt L2' "$sandbox/actual"
[[ $(dsa --lines -s "$tree") == *'╰── z.txt 6 B L2'* ]]
[[ $(dsa -j --lines "$tree") == *'"Name":"a","FullName":"'"$tree"'/a","IsDirectory":true}'* ]]
[[ $(dsa -j -s --lines -l 1 "$tree") == *'"Length":6,"Lines":2}'* ]]
[[ $(dsa -j --lines -d -l 1 "$tree") != *'"Lines":'* ]]
printf '%01536d' 0 > "$tree/z.txt"
[[ $(dsa -s "$tree") == *'╰── z.txt 1 KB'* ]]

touch "$tree/a/.hidden-note"
mkdir "$tree/a/.hidden-dir"
printf '\ntree/\n├── [1] b [0/1 | F/D]\n├── [2] a [2/2 | F/D]\n├── [3] .hidden [0/0 | F/D]\n╰── [4] z.txt\n\n' > "$sandbox/expected"
dsa -a -f -i -sp 'df, nd' "$tree" > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"
[[ ${_asd_paths[1]} == "$tree/b" && ${_asd_paths[4]} == "$tree/z.txt" ]]
[[ $(dsa -d -f "$tree") == *'a [1/1 | F/D]'* ]]
[[ $(dsa -a -d -f -j -l 1 "$tree") == *'"FileCount":2,"DirectoryCount":2,"Children":[{"Name":".hidden-dir"'* ]]
[[ $(dsa -sp s -l 1 "$tree") == *'├── note'* ]]
[[ $(dsa -sp sd "$tree/a") == *'╰── note'* ]]
touch -t 200001010000 "$tree/z.txt"
[[ $(dsa -sp dm "$tree") == $'\ntree/\n├── z.txt\n'* ]]
if dsa -sp 'n,,df' "$tree" 2>/dev/null || dsa -sp 2>/dev/null; then exit 1; fi

mkdir -p "$tree/a/cache-old/sub" "$tree/b/ignored"
touch "$tree/a/TRACE.LOG" "$tree/b/cache-old"
printf '\ntree/\n├── [1] a/\n│   ╰── [2] inner\n╰── [3] b/\n    ├── [4] cache-old\n    ╰── [5] leaf\n' > "$sandbox/expected"
dsa -i -l 1 -xf '\.(log|txt)$' -xf '^note$' -xd 'CACHE-*' -xdr '^ignored$' "$tree" > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"
[[ ${_asd_paths[5]} == "$tree/b/leaf" ]]
dsa --help > "$sandbox/actual"
dsa -h > "$sandbox/expected"
diff -u "$sandbox/expected" "$sandbox/actual"
grep -Fq -- '-xdr REGEX' "$sandbox/actual"
grep -Fq -- '-sp KEYS' "$sandbox/actual"
[[ ${_asd_paths[5]} == "$tree/b/leaf" ]]
json=$(dsa -j -a -l 2 -xf '\.log$' -xd 'cache-*' -xdr '^\.(hidden|hidden-dir)$' "$tree")
[[ $json != *'TRACE.LOG'* && $json != *'"Name":"sub"'* && $json != *'"Name":".hidden-dir"'* ]]
[[ $json == *'"Name":"cache-old"'* && $json == *'"Name":".hidden-note"'* ]]
touch "$tree/a/guide.md" "$tree/b/readme.MD"
printf '\ntree/\n├── [1] a/\n│   ╰── [2] guide.md\n╰── [3] b/\n    ╰── [4] readme.MD\n' > "$sandbox/expected"
dsa -i -l 1 -is '*.md' "$tree" > "$sandbox/actual"
diff -u "$sandbox/expected" "$sandbox/actual"
[[ ${_asd_paths[2]} == "$tree/a/guide.md" && ${_asd_paths[4]} == "$tree/b/readme.MD" ]]
[[ $(dsa -l 1 -is '*.md,*.txt' "$tree") == *'guide.md'* ]]
json=$(dsa -j -l 1 -is md "$tree")
[[ $json == *'"Name":"guide.md"'* && $json != *'TRACE.LOG'* && $json != *'"Name":"note"'* ]]
if dsa -is 2>/dev/null; then exit 1; fi
if dsa -xf '[' "$tree" 2>/dev/null || dsa -xdr '(' "$tree" 2>/dev/null ||
    dsa -xd 2>/dev/null; then exit 1; fi
# Compact clean tree, with opt-in auto filter.
compact_tree=$sandbox/compact
mkdir -p "$compact_tree/src/deep" "$compact_tree/docs" "$compact_tree/fixtures" "$compact_tree/node_modules/pkg" "$compact_tree/tmp"
printf 'x\n%.0s' {1..150} > "$compact_tree/src/main.go"
printf 'func helper() {}\n' > "$compact_tree/src/helper.go"
printf 'func testHelper() {}\n' > "$compact_tree/src/helper_test.go"
printf 'only\n' > "$compact_tree/src/deep/only.go"
printf '# Guide\n' > "$compact_tree/docs/guide.md"
printf 'sample\n' > "$compact_tree/fixtures/sample.go"
printf 'dep\n' > "$compact_tree/node_modules/pkg/index.js"
printf 'scratch\n' > "$compact_tree/tmp/scratch.txt"
for n in 1 2 3 4; do printf 'r\n' > "$compact_tree/report-$n.md"; done
printf '[package]\n' > "$compact_tree/Cargo.toml"
printf 'bin\n' > "$compact_tree/tool.exe"
compact_out=$(COLUMNS=100 dsa -c "$compact_tree")
[[ $compact_out != *'Files:'* && $compact_out != *'Top Extensions'* ]]
[[ $compact_out != *'files,'* && $compact_out != *'150L'* ]]
[[ $compact_out == *'src/'* && $compact_out == *'deep/only.go'* ]]
[[ $compact_out == *'helper.go (+1 test)'* ]]
[[ $compact_out != *'helper_test.go'* ]]
[[ $compact_out == *'docs/guide.md'* && $compact_out == *'fixtures/sample.go'* ]]
[[ $compact_out == *'node_modules/pkg/index.js'* ]]
[[ $compact_out == *'report-*.md ×4'* ]]
[[ $compact_out == *'tool.exe'* ]]
[[ $compact_out != *'auto filter'* ]]
compact_af=$(COLUMNS=100 dsa -c -af "$compact_tree")
[[ $compact_af != *'guide.md'* && $compact_af != *'sample.go'* ]]
[[ $compact_af != *'node_modules'* && $compact_af != *'scratch.txt'* ]]
[[ $compact_af != *'tool.exe'* ]]
[[ $compact_af == *'auto filter: only'*'exclude fixtures'* ]]
compact_is=$(COLUMNS=100 dsa -c -is '*.md' "$compact_tree")
[[ $compact_is == *'docs/guide.md'* && $compact_is == *'report-*.md ×4'* ]]
[[ $compact_is != *'main.go'* ]]
compact_lines=$(COLUMNS=100 dsa -c --lines "$compact_tree")
[[ $compact_lines == *'main.go 150L'* ]]
compact_capped=$(COLUMNS=100 dsa -c -l 0 "$compact_tree")
[[ $compact_capped == *'... 1 directory, 3 files'* ]]
COLUMNS=100 dsa -c -i "$compact_tree" > "$sandbox/actual"
compact_indexed=$(cat "$sandbox/actual")
[[ $compact_indexed == *'[1] docs/guide.md'* ]]
[[ ${_asd_paths[1]} == "$compact_tree/docs/guide.md" ]]
[[ $a1 == "$compact_tree/docs/guide.md" ]]
[[ $compact_indexed != *'] report-*.md'* ]]
if command -v git >/dev/null 2>&1; then
    git_tree=$sandbox/git-compact
    mkdir -p "$git_tree/target/debug" "$git_tree/src"
    printf 'target/\n' > "$git_tree/.gitignore"
    printf 'fn main() {}\n' > "$git_tree/src/main.rs"
    head -c 1536 /dev/zero > "$git_tree/target/debug/app.exe"
    head -c 1536 /dev/zero > "$git_tree/target/debug/app"
    chmod +x "$git_tree/target/debug/app"
    git -C "$git_tree" init -q
    [[ $(COLUMNS=100 dsa -c "$git_tree") != *'target'* ]]
    git_all=$(COLUMNS=100 dsa -c -a "$git_tree")
    [[ $git_all == *'target/debug/'* && $git_all == *'app.exe'* ]]
    bin_out=$(COLUMNS=100 dsa -c -a -is bin "$git_tree")
    [[ $bin_out == *'target/debug/'* && $bin_out == *'app.exe'* ]]
    [[ $bin_out != *'main.rs'* ]]
    [[ $bin_out == *'app.exe 1.5 KB'* ]]
    # Extensionless executable: only where the exec bit exists
    # (Git Bash on NTFS has none, and Windows binaries carry .exe).
    case $(uname -s) in MINGW*|MSYS*|CYGWIN*) ;; *)
    if [[ -x $git_tree/target/debug/app ]]; then
        [[ $bin_out == *'app 1.5 KB'* ]]
    fi ;;
    esac
fi
if dsa -c -j "$compact_tree" 2>/dev/null ||
    dsa -c -s "$compact_tree" 2>/dev/null || dsa -af "$compact_tree" 2>/dev/null; then exit 1; fi

# -mf/-mfd exact-name search and flag combinations.
match_tree=$sandbox/match
mkdir -p "$match_tree/a/b" "$match_tree/docs/sub" "$match_tree/src"
printf 'x\n' > "$match_tree/README.md"
printf 'y\nz\n' > "$match_tree/a/README.md"
printf 'w\n' > "$match_tree/a/b/README.md"
touch "$match_tree/readme.md" "$match_tree/docs/guide.md" \
    "$match_tree/docs/sub/deep.txt" "$match_tree/src/main.rs"
touch -d '10 minutes ago' "$match_tree/a/README.md"
out=$(dsa -mf README.md 30 2 "$match_tree")
[[ $out == *'a/'* && $out == *'b/'* && $out == *'README.md'* ]]
[[ $out != *'readme.md'* && $out != *'docs'* && $out != *'main.rs'* ]]
# Age filter drops the 10-minute-old a/README.md: only two matches.
[[ $(grep -c 'README.md' <<< "$out") == 2 ]]
out=$(dsa -mf README.md 0 2 "$match_tree")
[[ $(grep -c 'README.md' <<< "$out") == 3 ]]
out=$(dsa -mf README 0 2 "$match_tree")
out=$(dsa -mf '*EADME*' 0 2 "$match_tree")
[[ $out == *README.md* ]] || fail "dsa -mf glob pattern: $out"
[[ $(grep -c 'README.md' <<< "$out") == 3 && $out != *'readme.md'* ]]
dsa -i -mf README.md 0 2 "$match_tree" > "$sandbox/actual"
[[ $a1 == "$match_tree/a" ]]
out=$(dsa -mf README.md 0 2 -is '*.rs' "$match_tree")
[[ $out != *'README.md'* ]]
out=$(dsa -mfd docs -l 1 "$match_tree")
[[ $out == *'docs/'* && $out == *'guide.md'* && $out != *'src'* ]]
out=$(COLUMNS=100 dsa -c -mf README.md 30 2 "$match_tree")
[[ $out == *'a/b/README.md'* && $out != *'guide.md'* ]]
out=$(COLUMNS=100 dsa -c --lines -i -mf README.md 0 2 "$match_tree")
[[ $out == *'[1]'* && $out == *'2L'* ]]
out=$(COLUMNS=100 dsa -c -mfd docs "$match_tree")
[[ $out == *'docs/'* && $out == *'guide.md'* && $out != *'main.rs'* ]]
out=$(COLUMNS=100 dsa -c -af -mf README.md 0 2 "$match_tree")
[[ $out == *'README.md'* ]]
out=$(dsa -j -mf README.md 0 1 "$match_tree")
[[ $out == *'"Name":"README.md"'* && $out != *'main.rs'* ]]
out=$(dsa -mf README.md 0 1 -s --lines -f "$match_tree")
[[ $out == *'L2'* && $out == *'F/D'* ]]
if dsa -mf 2>/dev/null || dsa -mf a/b "$match_tree" 2>/dev/null; then exit 1; fi
printf 'dsa tree checks passed\n'
