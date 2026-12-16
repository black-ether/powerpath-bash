#!/usr/bin/env bash
case ${BASH_SOURCE[0]} in
    /*) _dsa_source=${BASH_SOURCE[0]} ;;
    *) _dsa_source=$PWD/${BASH_SOURCE[0]} ;;
esac

_dsa_help() {
    cat <<'HELP'
Usage
  dsa [OPTIONS] [PATH]
  dsa [OPTIONS] -- PATH

List a directory as a tree. PATH defaults to the current directory.

Listing options
  -a             Include dot-prefixed entries.
  -d             List directories only.
  -l LEVEL       Descend LEVEL levels below the immediate entries.
                 The default, 0, lists only immediate entries.
  -i             Number entries in display order. In the same shell, use
                 asd INDEX to open an entry, pp add -i INDEX to bookmark
                 it, or $aINDEX as its path in any command: rm "$a3".
  -j             Output a JSON array instead of a tree. Combine with -i
                 to include an Index field and share the numbered paths.
  -f             Show immediate folder counts as [files/directories | F/D].
  -is PATTERN    Show only entries whose name matches PATTERN, e.g.
                 -is '*.md' (quote it), -is .md, or -is md, plus the
                 folders leading to them. Repeat to isolate several
                 types, or pass a comma list: -is '*.md,*.py'.
                 Matching is case-insensitive.
  -s             Show file sizes and recursive folder sizes.
  --lines        Show file newline counts as L<number>, like wc -l.
  -h, --help     Show this help.
  --update       Update and reload dsa from the latest release.
  --             Treat subsequent arguments as literal paths.

Sorting
  -sp KEYS       Apply comma-separated sort keys at each level. Name
                 ascending is the default and breaks ties.

  n, name / nd   Name ascending / descending
  df / ff        Directories first / files first
  s / sd         Size ascending / descending
  dm / dmd       Modified time oldest / newest first
  dc / dcd       Creation time oldest / newest first, where available
  la / lad       Access time oldest / newest first
  fp / fpd       Full path ascending / descending
  t / td         Extension ascending / descending

Exclusions
  -xf REGEX      Exclude files by name.
  -xd GLOB       Exclude directories by name using a shell glob.
  -xdr REGEX     Exclude directories by name using a regex.

  Quote patterns and repeat flags to supply multiple patterns. Matching
  is case-insensitive and applies at every depth. Regexes use Bash
  extended syntax. Excluded directories are skipped during traversal.
  Folder counts and sizes measure folder contents before exclusions.

Examples
  dsa -a -d -l 2 -f
  dsa -l 2 -is '*.md'
  dsa -i -sp df,nd ./project
  dsa -s --lines -xf '\.log$' -xd 'node_modules' ./project
  dsa -j -l 1 -xdr '^cache-[0-9]+$'

Set NO_COLOR=1 for plain terminal output. JSON and redirected output
are plain automatically. File and folder colors come from
~/.config/powerpath-bash/colors.conf (file=green, folder=bold green);
see the README Colors section.
HELP
}

# File, folder and bookmark colors are shared by asd, dsa and pp through
# ${XDG_CONFIG_HOME:-~/.config}/powerpath-bash/colors.conf, for example:
#   file=green
#   folder=bold green
#   bookmark=bold green
# Each component carries its own copy of this loader because components
# update independently. Invalid lines are ignored, keeping the default.
_dsa_color_style() {
    local value=${1,,} word code codes=
    local -a words=()
    value=${value//,/ }
    read -r -a words <<< "$value"
    for word in "${words[@]}"; do
        case $word in
            bold) code=1 ;;
            dim) code=2 ;;
            italic) code=3 ;;
            underline) code=4 ;;
            black) code=30 ;;
            red) code=31 ;;
            green) code=32 ;;
            yellow) code=33 ;;
            blue) code=34 ;;
            magenta) code=35 ;;
            cyan) code=36 ;;
            white) code=37 ;;
            bright-black|gray|grey) code=90 ;;
            bright-red) code=91 ;;
            bright-green) code=92 ;;
            bright-yellow) code=93 ;;
            bright-blue) code=94 ;;
            bright-magenta) code=95 ;;
            bright-cyan) code=96 ;;
            bright-white) code=97 ;;
            none|default) continue ;;
            [0-9]*)
                [[ $word =~ ^[0-9]+(;[0-9]+)*$ ]] || return 1
                code=$word ;;
            *) return 1 ;;
        esac
        codes+=${codes:+;}$code
    done
    if [[ -n $codes ]]; then
        printf -v "$2" $'\e[%sm' "$codes"
    else
        printf -v "$2" '%s' ''
    fi
}

# Assigns the caller's color variables (Bash dynamic scoping) from
# colors.conf. A missing or unreadable file leaves the defaults alone.
_dsa_load_colors() {
    local config line key value style
    if [[ ${XDG_CONFIG_HOME-} == /* ]]; then
        config=${XDG_CONFIG_HOME%/}/powerpath-bash/colors.conf
    elif [[ ${HOME-} == /* ]]; then
        config=${HOME%/}/.config/powerpath-bash/colors.conf
    else
        return 0
    fi
    [[ -f $config && -r $config ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        line=${line#$'\xef\xbb\xbf'}
        line=${line#"${line%%[![:space:]]*}"}
        case $line in ''|'#'*|*=*) ;; *) continue ;; esac
        key=${line%%=*}
        value=${line#*=}
        value=${value%%#*}
        key=${key%"${key##*[![:space:]]}"}
        key=${key,,}
        value=${value#"${value%%[![:space:]]*}"}
        value=${value%"${value##*[![:space:]]}"}
        case $key in
            file|folder)
                if _dsa_color_style "$value" style; then
                    printf -v "${key}_color" '%s' "$style"
                fi ;;
        esac
    done < "$config"
}


# Publish the latest listing as $a1, $a2, ... so any command can use an
# entry by number, e.g. rm "$a3". Bash cannot set the caller's $3, and
# variable names cannot start with a digit, hence the a. Variables past
# the end of a shorter new listing are unset, so a stale $a5 can never
# point at an entry from a previous listing. Each component carries its
# own copy because components update independently.
_dsa_publish_index_vars() {
    local i count=$((${#_asd_paths[@]} - 1))
    if (( count < 0 )); then count=0; fi
    for ((i = count + 1; i <= ${_asd_index_var_count:-0}; i++)); do
        unset "a$i" 2>/dev/null || :
    done
    for ((i = 1; i <= count; i++)); do
        printf -v "a$i" '%s' "${_asd_paths[i]}" 2>/dev/null || :
    done
    declare -g _asd_index_var_count=$count
}

_dsa_json_string() {
    local value=$1 before escaped
    value=${value//\\/\\\\}
    value=${value//\"/\\\"}
    printf '"' || return 1
    while [[ $value == *[[:cntrl:]]* ]]; do
        before=${value%%[[:cntrl:]]*}
        value=${value#"$before"}
        printf -v escaped '\\u%04x' "'${value:0:1}"
        printf '%s%s' "$before" "$escaped" || return 1
        value=${value:1}
    done
    printf '%s"' "$value"
}

# Sort positions so paths with tabs or newlines never enter the sort fields.
# -is PATTERN isolates entries whose name matches a glob, case-insensitively:
# '*.md', '.md' and 'md' all mean Markdown files. A dotted word without
# glob characters ('README.md') matches that exact name. Repeat -is to
# isolate several types. Patterns live in the caller's isolate_patterns.
_dsa_isolate_add() {
    local raw=${1,,} pattern added=0
    local -a parts=()
    IFS=, read -r -a parts <<< "$raw"
    for pattern in "${parts[@]}"; do
        pattern=${pattern#"${pattern%%[![:blank:]]*}"}
        pattern=${pattern%"${pattern##*[![:blank:]]}"}
        if [[ -z $pattern ]]; then continue; fi
        case $pattern in
            *[*?[]*) isolate_patterns+=("$pattern") ;;
            .*) isolate_patterns+=("*$pattern") ;;
            *.*) isolate_patterns+=("$pattern") ;;
            *) isolate_patterns+=("$pattern" "*.$pattern") ;;
        esac
        added=1
    done
    (( added ))
}

_dsa_isolate_match() {
    local name=${1,,} pattern
    for pattern in "${isolate_patterns[@]}"; do
        if [[ $name == $pattern ]]; then return 0; fi
    done
    return 1
}

# True when a directory subtree (within the levels the tree will show)
# contains an entry matching an -is pattern, so ancestor folders of
# isolated entries stay visible. Uses the caller's exclusion arrays,
# directories_only and isolate_cache (Bash dynamic scoping).
_dsa_isolate_has_match() {
    local directory=$1 depth=$2 entry name pattern
    local key="$depth:${#directory}:$directory"
    if [[ -v isolate_cache[$key] ]]; then return "${isolate_cache[$key]}"; fi
    if (( depth <= 0 )); then
        isolate_cache[$key]=1
        return 1
    fi
    for entry in "$directory"/*; do
        name=${entry##*/}
        if [[ -d $entry ]]; then
            for pattern in "${excluded_dir_globs[@]}"; do
                if [[ $name == $pattern ]]; then continue 2; fi
            done
            for pattern in "${excluded_dir_regexes[@]}"; do
                if [[ $name =~ $pattern ]]; then continue 2; fi
            done
            if _dsa_isolate_match "$name"; then
                isolate_cache[$key]=0
                return 0
            fi
            if [[ ! -L $entry ]] && _dsa_isolate_has_match "$entry" "$((depth - 1))"; then
                isolate_cache[$key]=0
                return 0
            fi
        else
            if (( directories_only )); then continue; fi
            for pattern in "${excluded_file_regexes[@]}"; do
                if [[ $name =~ $pattern ]]; then continue 2; fi
            done
            if _dsa_isolate_match "$name"; then
                isolate_cache[$key]=0
                return 0
            fi
        fi
    done
    isolate_cache[$key]=1
    return 1
}

_dsa_sort_positions() {
    local position entry name key value record field modified accessed created times
    local -a options=()
    field=1
    for key in "${sort_keys[@]}"; do
        field=$((field + 1))
        case $key in
            nd|fpd|df|sd) options+=("-k$field,${field}nr") ;;
            n|name|fp|ff|s) options+=("-k$field,${field}n") ;;
            dmd|lad|dcd|td) options+=("-k$field,${field}r") ;;
            *) options+=("-k$field,$field") ;;
        esac
    done
    {
        for position in "${!entries[@]}"; do
            entry=${entries[position]}
            name=${entry##*/}
            if (( sort_times )); then
                times=$(TZ=UTC0 command stat -L -c $'%y\t%x\t%w' -- "$entry" 2>/dev/null) || times=
                IFS=$'\t' read -r modified accessed created <<< "$times"
            fi
            record=$position
            for key in "${sort_keys[@]}"; do
                case $key in
                    n|name|nd|fp|fpd) value=$position ;;
                    df|ff) value=0; if [[ -d $entry ]]; then value=1; fi ;;
                    s|sd)
                        value=${measurements[position]%%$'\t'*}
                        if [[ $value == '?' ]]; then value=-1; fi ;;
                    dm|dmd) value=$modified ;;
                    la|lad) value=$accessed ;;
                    dc|dcd) value=$created ;;
                    t|td)
                        value=
                        if [[ -f $entry && $name == *.* && ${name%.*} ]]; then
                            value=${name##*.}
                            value=${value,,}
                            if [[ $value == *[[:cntrl:]]* ]]; then printf -v value '%q' "$value"; fi
                        fi ;;
                esac
                record+=$'\t'$value
            done
            printf '%s\0' "$record"
        done
    } | LC_ALL=C command sort -z -s -t $'\t' "${options[@]}"
}

_dsa_tree() {
    local directory=$1 indent=$2 depth=$3 directories_only=$4
    local entry name prefix continuation suffix label i full_name index is_directory descend length lines metrics_label entry_color
    local row child file_count dir_count record pattern
    local -a entries=() measurements=() order=()

    for entry in "$directory"/*; do
        name=${entry##*/}
        if [[ -d $entry ]]; then
            for pattern in "${excluded_dir_globs[@]}"; do
                if [[ $name == $pattern ]]; then continue 2; fi
            done
            for pattern in "${excluded_dir_regexes[@]}"; do
                if [[ $name =~ $pattern ]]; then continue 2; fi
            done
            if (( ${#isolate_patterns[@]} )) && ! _dsa_isolate_match "$name"; then
                if [[ -L $entry ]] || ! _dsa_isolate_has_match "$entry" "$depth"; then
                    continue
                fi
            fi
        else
            if (( directories_only )); then continue; fi
            for pattern in "${excluded_file_regexes[@]}"; do
                if [[ $name =~ $pattern ]]; then continue 2; fi
            done
            if (( ${#isolate_patterns[@]} )) && ! _dsa_isolate_match "$name"; then
                continue
            fi
        fi
        entries+=("$entry")
    done
    if (( ${#entries[@]} > 1 )); then
        mapfile -d '' -t entries < <(
            printf '%s\0' "${entries[@]}" | LC_ALL=C command sort -zf && printf '\0'
        )
        if (( ${#entries[@]} == 0 )) || [[ ${entries[-1]} != '' ]]; then
            printf 'dsa: could not sort directory entries\n' >&2
            return 1
        fi
        unset 'entries[-1]'
    fi
    if (( show_size || show_lines || sort_size )); then
        _powerpath_measure measurements "$((show_size || sort_size))" "$show_lines" "${entries[@]}"
    fi
    order=("${!entries[@]}")
    if (( ${#sort_keys[@]} && ${#entries[@]} > 1 )); then
        mapfile -d '' -t order < <(_dsa_sort_positions && printf '\0')
        if (( ${#order[@]} != ${#entries[@]} + 1 )) || [[ ${order[-1]} != '' ]]; then
            printf 'dsa: could not sort directory entries\n' >&2
            return 1
        fi
        unset 'order[-1]'
    fi
    if (( show_json )); then printf '[' || return 1; fi
    for row in "${!order[@]}"; do
        record=${order[row]}
        i=${record%%$'\t'*}
        entry=${entries[i]}
        name=${entry##*/}
        full_name=${PWD%/}/${entry#./}
        is_directory=false
        descend=0
        if [[ -d $entry ]]; then
            is_directory=true
            if (( depth > 0 )) && [[ ! -L $entry ]]; then descend=1; fi
        fi
        label=
        if (( show_index )); then
            index=${#indexed_paths[@]}
            printf -v label '[%d] ' "$index"
            indexed_paths+=("$full_name")
        fi
        length=
        if (( show_size )); then length=${measurements[i]%%$'\t'*}; fi
        if (( show_lines )); then lines=${measurements[i]#*$'\t'}; fi
        if (( show_counts )) && [[ $is_directory == true ]]; then
            file_count=0
            dir_count=0
            for child in "$entry"/*; do
                if [[ -d $child ]]; then
                    dir_count=$((dir_count + 1))
                elif [[ -f $child || -L $child ]]; then
                    file_count=$((file_count + 1))
                fi
            done
        fi
        if (( show_json )); then
            if (( row > 0 )); then printf ',' || return 1; fi
            printf '{"Name":' && _dsa_json_string "$name" &&
                printf ',"FullName":' && _dsa_json_string "$full_name" &&
                printf ',"IsDirectory":%s' "$is_directory" || return 1
            if (( show_index )); then printf ',"Index":%d' "$index" || return 1; fi
            if (( show_counts )) && [[ $is_directory == true ]]; then
                printf ',"FileCount":%d,"DirectoryCount":%d' "$file_count" "$dir_count" || return 1
            fi
            if [[ $is_directory == false && ! $length ]]; then
                length=$(command stat -c %s -- "$entry" 2>/dev/null) || length=?
            fi
            if [[ $length ]]; then
                if [[ $length == '?' ]]; then length=null; fi
                printf ',"Length":%s' "$length" || return 1
            fi
            if (( show_lines )) && [[ $is_directory == false ]]; then
                if [[ $lines == '?' ]]; then lines=null; fi
                printf ',"Lines":%s' "$lines" || return 1
            fi
            if (( descend )); then
                printf ',"Children":' &&
                    _dsa_tree "$entry" '' "$((depth - 1))" "$directories_only" || return 1
            fi
            printf '}' || return 1
            continue
        fi
        if [[ $name == *[[:cntrl:]]* ]]; then printf -v name '%q' "$name"; fi
        if (( row == ${#entries[@]} - 1 )); then
            prefix='╰── '
            continuation='    '
        else
            prefix='├── '
            continuation='│   '
        fi
        suffix=
        entry_color=$file_color
        if [[ $is_directory == true ]]; then
            entry_color=$folder_color
            if (( depth > 0 )); then suffix=/; fi
        fi
        metrics_label=
        if (( show_counts )) && [[ $is_directory == true ]]; then
            metrics_label=" [$file_count/$dir_count | F/D]"
        fi
        if (( show_size )); then
            _powerpath_format_size "$length" length
            metrics_label+=" $length"
        fi
        if (( show_lines )) && [[ $is_directory == false ]]; then
            if [[ $lines == '?' ]]; then metrics_label+=' L?'; else metrics_label+=" L$lines"; fi
        fi
        printf '%s%s%s%s%s%s' "$indent" "$prefix" "$label" "$entry_color" "$name" "$reset" || return 1
        if [[ $suffix || $metrics_label ]]; then
            printf '%s%s%s%s' "$gray" "$suffix" "$metrics_label" "$reset" || return 1
        fi
        printf '\n' || return 1
        if (( descend )); then
            _dsa_tree "$entry" "$indent$continuation" "$((depth - 1))" "$directories_only" || return 1
        fi
    done
    if (( show_json )); then printf ']'; fi
}

_dsa_list() (
    local target=. have_target=0 directories_only=0 literal=0 depth=0 root show_index=0 show_json=0
    local show_size=0 show_lines=0 metrics_module file_color= folder_color= gray= reset=
    local show_hidden=0 show_counts=0 sort_size=0 sort_times=0 sort_arg key pattern ext
    local CDPATH= LC_ALL=C
    local -a indexed_paths=('') sort_keys=() keys=()
    local -a excluded_file_regexes=() excluded_dir_globs=() excluded_dir_regexes=()
    local -a isolate_patterns=()
    local -A isolate_cache=()
    while (( $# )); do
        if (( ! literal )); then
            case $1 in
                -h|--help) _dsa_help; return ;;
                -a) show_hidden=1; shift; continue ;;
                -d) directories_only=1; shift; continue ;;
                -f) show_counts=1; shift; continue ;;
                -i) show_index=1; shift; continue ;;
                -j) show_json=1; shift; continue ;;
                -s) show_size=1; shift; continue ;;
                --lines) show_lines=1; shift; continue ;;
                -is)
                    pattern=${2-}
                    if [[ ! $pattern ]]; then
                        printf 'dsa: -is expects a pattern, e.g. -is %s\n' "'*.md'" >&2
                        return 2
                    fi
                    ext=${pattern##*.}
                    if [[ $pattern != *[*?[]* && $pattern == *.* && -e $pattern &&
                          -n ${3-} && -e ${3-} && ${3,,} == *."${ext,,}" ]]; then
                        # Unquoted -is *.md expanded by the shell into
                        # filenames: isolate that extension, consume them.
                        isolate_patterns+=("*.${ext,,}")
                        shift 2
                        while (( $# )) && [[ -e $1 && ${1,,} == *."${ext,,}" ]]; do shift; done
                        continue
                    fi
                    if ! _dsa_isolate_add "$pattern"; then
                        printf 'dsa: -is expects a pattern, e.g. -is %s\n' "'*.md,*.py'" >&2
                        return 2
                    fi
                    shift 2
                    continue ;;
                -xf|-xd|-xdr)
                    pattern=${2-}
                    if [[ ! $pattern ]]; then
                        printf 'dsa: %s expects an exclusion pattern\n' "$1" >&2
                        return 2
                    fi
                    if [[ $1 != -xd ]]; then
                        if [[ '' =~ $pattern ]]; then
                            :
                        elif (( $? == 2 )); then
                            printf 'dsa: invalid regular expression for %s: %q\n' "$1" "$pattern" >&2
                            return 2
                        fi
                    fi
                    case $1 in
                        -xf) excluded_file_regexes+=("$pattern") ;;
                        -xd) excluded_dir_globs+=("$pattern") ;;
                        -xdr) excluded_dir_regexes+=("$pattern") ;;
                    esac
                    shift 2
                    continue ;;
                -sp)
                    sort_arg=${2-}
                    if [[ ! $sort_arg || $sort_arg == *, || $sort_arg == *$'\n'* ]]; then
                        printf 'dsa: -sp expects comma-separated sort keys\n' >&2
                        return 2
                    fi
                    IFS=, read -r -a keys <<< "$sort_arg"
                    for key in "${keys[@]}"; do
                        key=${key#"${key%%[![:blank:]]*}"}
                        key=${key%"${key##*[![:blank:]]}"}
                        key=${key,,}
                        case $key in
                            s|sd) sort_size=1 ;;
                            dm|dmd|dc|dcd|la|lad) sort_times=1 ;;
                            n|name|nd|df|ff|fp|fpd|t|td) ;;
                            *) printf 'dsa: unknown sort key %q\n' "$key" >&2; return 2 ;;
                        esac
                        sort_keys+=("$key")
                    done
                    shift 2
                    continue ;;
                -l)
                    depth=${2-}
                    if [[ ! $depth =~ ^[0-9]+$ ]]; then
                        printf 'dsa: -l expects a nonnegative integer\n' >&2
                        return 2
                    fi
                    depth=${depth#"${depth%%[!0]*}"}
                    depth=${depth:-0}
                    if (( ${#depth} > 10 || depth > 2147483647 )); then
                        printf 'dsa: -l maximum is 2147483647\n' >&2
                        return 2
                    fi
                    shift 2
                    continue ;;
                --) literal=1; shift; continue ;;
                -*) printf 'dsa: unknown option %q. See dsa --help.\n' "$1" >&2; return 2 ;;
            esac
        fi
        if (( have_target )); then
            printf 'dsa: expected one directory path\n' >&2
            return 2
        fi
        target=$1
        have_target=1
        shift
    done

    if (( show_size || show_lines || sort_size )); then
        metrics_module=${_dsa_source%/*}/metrics.bash
        if ! source "$metrics_module"; then
            printf 'dsa: could not load %q\n' "$metrics_module" >&2
            return 1
        fi
    fi
    if [[ -z $target ]] || ! builtin cd -P -- "${target/#-/./-}" >/dev/null 2>&1 ||
        [[ ! -r . || ! -x . ]]; then
        printf 'dsa: cannot list directory %q\n' "$target" >&2
        return 1
    fi

    unset GLOBIGNORE GLOBSORT || return 1
    set +f
    shopt -u dotglob failglob
    shopt -s nullglob nocasematch
    if (( show_hidden )); then shopt -s dotglob; fi
    if (( ! show_json )); then
        if [[ -t 1 && ${TERM-} != dumb && -z ${NO_COLOR-} ]]; then
            file_color=$'\e[32m'
            folder_color=$'\e[1;32m'
            _dsa_load_colors
            gray=$'\e[90m'
            reset=$'\e[0m'
        fi
        root=${PWD##*/}
        if [[ $root == *[[:cntrl:]]* ]]; then printf -v root '%q' "$root"; fi
        printf '\n%s%s%s%s/%s\n' "$folder_color" "$root" "$reset" "$gray" "$reset" || return 1
    fi
    _dsa_tree . '' "$depth" "$directories_only" || return 1
    if (( show_json || depth == 0 )); then printf '\n' || return 1; fi
    if (( show_index )); then printf '%s\0' "${indexed_paths[@]}" >&3 || return 1; fi
)

# Keep traversal in a subshell and publish paths only after a complete listing.
dsa() {
    if [[ ${1-} == --update && $# == 1 ]]; then
        if declare -F _powerpath_update >/dev/null; then _powerpath_update dsa; return; fi
        printf 'dsa: run install.sh and reload Bash to enable updates\n' >&2
        return 1
    fi
    local status
    local -a records=()
    {
        mapfile -d '' -t records < <(
            status=0
            _dsa_list "$@" 3>&1 >&4 || status=$?
            printf '%s\0' "$status"
        ) || return 1
    } 4>&1
    (( ${#records[@]} )) || return 1
    status=${records[-1]}
    [[ $status == 0 ]] || return "$status"
    unset 'records[-1]'
    if (( ${#records[@]} )); then
        _asd_paths=("${records[@]}")
        _asd_index_source=dsa
        _dsa_publish_index_vars
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    dsa "$@"
fi
