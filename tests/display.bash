#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/asd.bash"
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
mkdir "$root"/{bin,case}
export OPEN_LOG="$root/open.log" DU_LOG="$root/du.log"
export XDG_CONFIG_HOME="$root/config"
export REAL_DU="$(command -v du)"
unset WSL_DISTRO_NAME WSL_INTEROP
for opener in xdg-open open wslview; do
    cat > "$root/bin/$opener" <<'OPENER'
#!/usr/bin/env bash
[[ ${OPEN_FAIL:-0} == 0 ]] || exit 4
printf '%s\0' "$@" > "$OPEN_LOG"
OPENER
done
cat > "$root/bin/du" <<'DU'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$DU_LOG"
exec "$REAL_DU" "$@"
DU
cat > "$root/bin/cygpath" <<'CYG'
#!/usr/bin/env bash
[[ $# == 2 && $1 == -aw ]] || exit 2
printf 'C:\\fixture\\%s\n' "${2##*/}"
CYG
cat > "$root/bin/powershell.exe" <<'PS'
#!/usr/bin/env bash
[[ ${*: -1} == *'Invoke-Item -LiteralPath $env:POWERPATH_ASD_OPEN_PATH'* ]] || exit 2
printf '%s\0' "$POWERPATH_ASD_OPEN_PATH" > "$OPEN_LOG"
PS
chmod +x "$root/bin/"*
export PATH="$root/bin:$PATH"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
equal() { [[ $1 == "$2" ]] || fail "expected $(printf '%q' "$2"), got $(printf '%q' "$1")"; }
count=0
run() {
    local label=$1
    shift
    count=$((count+1))
    local fixture="$root/case/$count"
    mkdir "$fixture"
    ( builtin cd "$fixture"; "$@" )
    printf 'ok %d - %s\n' "$count" "$label"
}
verify_index() {
    local i line
    for ((i=1; i<${#_asd_paths[@]}; i++)); do
        local name=${_asd_paths[i]##*/} suffix=
        if [[ -d ${_asd_paths[i]} ]]; then suffix=/; fi
        printf -v line '  %d  %q%s' "$i" "$name" "$suffix"
        grep -Fxq -- "$line" "$root/list" || fail "wrong displayed number for $name"
    done
}
fixed_columns() {
    local -a cells=('1  alpha' '2  b/' '3  c')
    equal "$(_asd_print_columns 3 10 "${cells[@]}")" '1  alpha  2  b/     3  c'
    equal "$(_asd_print_columns 3 10 $'\e[36m1\e[0m  \e[32malpha\e[0m' $'2  \e[1;32mb\e[0m\e[90m/\e[0m' '3  c')" \
        $'\e[36m1\e[0m  \e[32malpha\e[0m  2  \e[1;32mb\e[0m\e[90m/\e[0m     3  c'
    equal "$(_asd_print_columns 2 10 "${cells[@]}")" $'1  alpha  3  c\n2  b/'
    if _asd_print_columns 2 7 "${cells[@]}"; then fail 'columns exceeded the available width'; fi
    # Custom colors.conf sequences strip generically, not just defaults.
    equal "$(_asd_print_columns 2 10 $'\e[1;35m1  alpha\e[0m' '2  b/')" \
        $'\e[1;35m1  alpha\e[0m  2  b/'
    # Width is measured in Bash: CJK/emoji count 2, combining marks 0.
    local width
    _asd_visual_width $'1  \xe6\x96\x87\xe4\xbb\xb6.txt' width; equal "$width" 11
    _asd_visual_width $'a\xf0\x9f\x98\x80b' width; equal "$width" 4
    _asd_visual_width $'e\xcc\x81x' width; equal "$width" 2
    _asd_visual_width 'plain-ascii' width; equal "$width" 11
    # -f layout: full names in ls-style variable-width columns.
    local -a full_cells=('1  averylongname' '2  b' '3  c' '4  d')
    local -a cell_lengths=(16 4 4 4)
    equal "$(_asd_print_full_columns 22 "${full_cells[@]}")" \
        $'1  averylongname  3  c\n2  b              4  d'
    equal "$(_asd_print_full_columns 10 "${full_cells[@]}")" \
        $'1  averylongname\n2  b\n3  c\n4  d'
}
modified_default() {
    touch a-old z-new
    mkdir m-middle
    touch -m -d '2026-01-01 00:00:00.100 UTC' a-old
    touch -m -d '2026-01-01 00:00:00.200 UTC' m-middle
    touch -m -d '2026-01-01 00:00:00.300 UTC' z-new
    asd --all >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/z-new"
    equal "${_asd_paths[2]}" "$PWD/m-middle"
    verify_index
    asd --all -sort dm >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/a-old"
    asd --all -sort nd >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/z-new"
    asd --all -sort n >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/a-old"
}
access_and_type() {
    mkdir a-dir
    touch 'A.Z' 'B.a' 'no-ext' $'C.weird\text'
    touch -a -d '2026-01-02 01:00 UTC' 'A.Z'
    touch -a -d '2026-01-01 01:00 UTC' 'B.a' no-ext $'C.weird\text' a-dir
    asd -sort lad >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/A.Z"
    asd -sort la >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/B.a"
    asd -sort t >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/a-dir"
    equal "${_asd_paths[2]}" "$PWD/no-ext"
    equal "${_asd_paths[3]}" "$PWD/B.a"
    equal "${_asd_paths[4]}" "$PWD/"$'C.weird\text'
    verify_index
}
filters_and_hidden() {
    mkdir .hdir z-dir
    touch .hfile a-file
    asd -df 0 -sort n >"$root/list"
    equal "${#_asd_paths[@]}" 2
    equal "${_asd_paths[1]}" "$PWD/z-dir"
    asd -a -sort n >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/.hdir"
    equal "${_asd_paths[2]}" "$PWD/z-dir"
    verify_index
    ASD_SOURCE="$repo/asd.bash" bash --noprofile --norc -c '
        source "$ASD_SOURCE"
        asd -sort n >/dev/null
        [[ ${#_asd_paths[@]} == 2 && ${_asd_paths[1]} == "$PWD/z-dir" ]]'
    asd -df 1 -dd 0 -sort n >"$root/list"
    equal "${#_asd_paths[@]}" 2
    equal "${_asd_paths[1]}" "$PWD/a-file"
    asd -dd 1 -sort n >"$root/list"
    equal "${#_asd_paths[@]}" 3
}
opens_exact_file() {
    local before=$PWD path file=$'a file\nwith "quotes".txt'
    touch -- "$file"
    mkdir 'z dir'
    asd --all -sort n >"$root/list"
    verify_index
    OSTYPE=linux-gnu asd 1 >/dev/null
    IFS= read -r -d '' path < "$OPEN_LOG"
    equal "$path" "$before/$file"
    equal "$PWD" "$before"
    equal "${_asd_paths[1]}" "$before/$file"
    if OPEN_FAIL=1 OSTYPE=linux-gnu asd 1 >/dev/null 2>&1; then fail 'opener failure returned success'; fi
    equal "$PWD" "$before"
    asd 2 >/dev/null
    equal "$PWD" "$before/z dir"
}
windows_dispatch() {
    local path
    touch "Jojo's [note].txt"
    asd -sort n >/dev/null
    OSTYPE=msys asd 1 >/dev/null
    IFS= read -r -d '' path < "$OPEN_LOG"
    equal "$path" "C:\\fixture\\Jojo's [note].txt"
}
sizes_opt_in() {
    mkdir z-big
    printf '%05000d' 0 > z-big/content
    printf 'x' > a-small
    : > "$DU_LOG"
    asd >"$root/list"
    [[ ! -s $DU_LOG ]] || fail 'default listing called du'
    if grep -q 'Folder size:' "$root/list"; then fail 'default listing printed size'; fi
    asd -sort s >"$root/list"
    equal "${_asd_paths[1]}" "$PWD/z-big"
    [[ -s $DU_LOG ]] || fail 'size sort did not measure directories'
    : > "$DU_LOG"
    asd -s >"$root/list"
    [[ -s $DU_LOG ]] || fail 'size summary did not measure directory'
    grep -Eq 'Folder size: [0-9]+ KB' "$root/list" || fail 'missing size summary'
    grep -Eq 'a-small 1 B$' "$root/list" || fail 'missing file size'
    grep -Eq 'z-big/ [0-9]+ KB$' "$root/list" || fail 'missing directory size'

    printf 'one\ntwo\nlast' > z-big/content
    : > "$DU_LOG"
    asd --lines >"$root/list"
    [[ ! -s $DU_LOG ]] || fail 'line-only listing called du'
    grep -Eq 'z-big/$' "$root/list" || fail 'folder showed a line count'
    grep -Eq 'a-small L0$' "$root/list" || fail 'missing file line count'
    asd -s --lines >"$root/list"
    grep -Eq 'a-small 1 B L0$' "$root/list" || fail 'missing combined metrics'
}
creation_unknown_last() {
    mkdir "$PWD/mock-bin"
    local real_stat
    real_stat=$(command -v stat)
    cat > mock-bin/stat <<'STAT'
#!/usr/bin/env bash
case $* in
    *%w*./a-unknown) printf '%s\n' - ;;
    *%w*./b-old) printf '%s\n' '2025-01-01 00:00:00.000000000 +0000' ;;
    *%w*./c-new) printf '%s\n' '2026-01-01 00:00:00.000000000 +0000' ;;
    *) exec "$REAL_STAT" "$@" ;;
esac
STAT
    chmod +x mock-bin/stat
    touch a-unknown b-old c-new
    REAL_STAT="$real_stat" PATH="$PWD/mock-bin:$PATH" asd -dd 0 -sort dcd >"$root/list" 2>"$root/warn"
    equal "${_asd_paths[1]}" "$PWD/c-new"
    equal "${_asd_paths[3]}" "$PWD/a-unknown"
    grep -q 'creation time unavailable' "$root/warn" || fail 'unknown times not reported'
    asd -dd 1 -sort n >/dev/null
}
timestamp_batching() {
    local i real_stat name
    mkdir mock-bin
    real_stat=$(command -v stat)
    cat > mock-bin/stat <<'STAT'
#!/usr/bin/env bash
printf 'stat\n' >> "$STAT_LOG"
exec "$REAL_STAT" "$@"
STAT
    chmod +x mock-bin/stat
    for ((i=0; i<130; i++)); do
        printf -v name 'file-%03d' "$i"
        : > "$name"
    done
    # Large timestamp listings go through find+sort+cut when GNU find
    # -printf is available: no stat at all. Without it (e.g. BusyBox
    # find in the Bash 4.4 Alpine image) they fall back to glob+stat.
    local gnu_find=0
    if command find . -maxdepth 0 -printf '' >/dev/null 2>&1; then gnu_find=1; fi
    : > "$root/stat.log"
    REAL_STAT="$real_stat" STAT_LOG="$root/stat.log" PATH="$PWD/mock-bin:$PATH" asd >"$root/list"
    equal "${#_asd_paths[@]}" 132
    if (( gnu_find )); then
        equal "$(grep -c '^stat$' "$root/stat.log" || true)" 1
    fi
    verify_index
    # A broken symlink is listed last, still without stat.
    ln -s missing-target broken-link
    : > "$root/stat.log"
    REAL_STAT="$real_stat" STAT_LOG="$root/stat.log" PATH="$PWD/mock-bin:$PATH" asd >"$root/list"
    equal "${#_asd_paths[@]}" 133
    equal "${_asd_paths[132]}" "$PWD/broken-link"
    if (( gnu_find )); then
        equal "$(grep -c '^stat$' "$root/stat.log" || true)" 1
    fi
    verify_index
    # A symlink loop makes find fail; the listing must fall back to the
    # glob+stat path and still show every entry, loops last.
    ln -s loop2 loop1
    ln -s loop1 loop2
    : > "$root/stat.log"
    REAL_STAT="$real_stat" STAT_LOG="$root/stat.log" PATH="$PWD/mock-bin:$PATH" asd >"$root/list"
    equal "${#_asd_paths[@]}" 135
    equal "${_asd_paths[134]}" "$PWD/loop2"
    local stat_calls
    stat_calls=$(grep -c '^stat$' "$root/stat.log")
    (( stat_calls >= 1 && stat_calls <= 20 )) ||
        fail "loop fallback caused $stat_calls stat calls"
    verify_index
}
isolate_type() {
    touch a.md B.MD c.txt
    mkdir docs.md
    asd -is '*.md' >"$root/list"
    equal "${#_asd_paths[@]}" 4
    verify_index
    asd -is md >"$root/list"
    equal "${#_asd_paths[@]}" 4
    asd -is '*.md' -is '*.txt' >"$root/list"
    equal "${#_asd_paths[@]}" 5
    asd -is '*.md, *.txt' >"$root/list"
    equal "${#_asd_paths[@]}" 5
    asd -is 'md,txt' >"$root/list"
    equal "${#_asd_paths[@]}" 5
    # Unquoted -is *.md expands to filenames; isolate the extension.
    asd -is *.md >"$root/list"
    equal "${#_asd_paths[@]}" 4
    if asd -is 2>/dev/null; then fail '-is without pattern succeeded'; fi
}
match_exact_name() {
    mkdir -p a/b docs .git
    touch README.md a/README.md a/b/README.md lower.md .git/README.md
    touch -d '10 minutes ago' a/README.md
    touch -d '5 seconds ago' a/b/README.md
    asd -mf README.md >"$root/list"
    equal "${#_asd_paths[@]}" 2
    equal "${_asd_paths[1]}" "$PWD/README.md"
    asd -mf README.md 30 2 >"$root/list"
    equal "${#_asd_paths[@]}" 3
    equal "$a1" "$PWD/README.md"
    equal "$a2" "$PWD/a/b/README.md"
    grep -q 'a/b/README.md' "$root/list" || fail '-mf depth search missed nested file'
    # Case-sensitive: LOWER.md must not match lower.md (a separate
    # name, since Windows filesystems fold README/readme together).
    asd -mf LOWER.md >"$root/list"
    equal "${#_asd_paths[@]}" 1
    asd -mf lower >"$root/list"
    equal "${#_asd_paths[@]}" 2
    # Stem match: -mf README finds README.md at any depth, case kept.
    asd -mf README 0 2 >"$root/list"
    equal "${#_asd_paths[@]}" 4
    asd -mf READM 0 2 >"$root/list"
    equal "${#_asd_paths[@]}" 1
    asd -mfd docs >"$root/list"
    equal "${#_asd_paths[@]}" 2
    asd -mfd README.md >"$root/list"
    equal "${#_asd_paths[@]}" 1
    if asd -mf 2>/dev/null; then fail '-mf without name succeeded'; fi
    if asd -mf README.md x 2>/dev/null; then fail '-mf bad seconds succeeded'; fi
    if asd -mf a/b 2>/dev/null; then fail '-mf path name succeeded'; fi
}
invalid_flags_do_not_move() {
    local before=$PWD
    mkdir dir
    if asd dir -sort wrong >/dev/null 2>&1; then fail 'invalid sort succeeded'; fi
    equal "$PWD" "$before"
    if asd dir -df 2 >/dev/null 2>&1; then fail 'invalid filter succeeded'; fi
    equal "$PWD" "$before"
}

run 'fixed column slots align ANSI text and indices read downward' fixed_columns
run 'default is last modified newest first, including subsecond differences' modified_default
run 'access and extension sorting preserve displayed indices' access_and_type
run 'hidden entries and saved file/directory filters work across sessions' filters_and_hidden
run 'opening a file uses exactly the displayed path and does not cd' opens_exact_file
run 'Git Bash delegates an exact Windows path to the native opener (mocked)' windows_dispatch
run 'plain listings avoid recursive sizing; -s and -sort s opt in' sizes_opt_in
run 'creation-time sort reports unknown timestamps and puts them last' creation_unknown_last
run 'large timestamp listing uses find, falls back on symlink loops' timestamp_batching
run '-is isolates a file type, quoted or shell-expanded' isolate_type
run '-mf/-mfd exact-name search with age and depth' match_exact_name
run 'invalid options leave the working directory unchanged' invalid_flags_do_not_move
printf '1..%d\n' "$count"
