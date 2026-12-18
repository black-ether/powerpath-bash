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
  -c, --compact  Clean concise whole-repo tree: directories first,
                 single-child directory chains flattened onto one
                 line (metrics/src/main.rs), each directory's files
                 packed into a column grid, runs of similarly named
                 files collapsed (report-*.md x7), and test files
                 folded into the file they test (helper.go
                 (+1 test)). No counts, sizes or summary header.
                 Inside a git repo the file list is git's (tracked
                 + untracked, .gitignore respected); elsewhere it
                 is a plain walk. Dot-directories are included;
                 -a also includes gitignored files (target/ and
                 friends), which are otherwise left out.
                 Unlimited depth by default; -l LEVEL caps it and
                 hidden levels are summarised. Combine with
                 --lines for line counts (dark gray, bold white
                 over 3000 lines), or -i to number entries in
                 display order (collapsed runs and folded tests
                 get no number). Cannot combine with -j, -f,
                 -s or -sp.
  -af, --auto-filter
                 With -c: codemap-style auto filter. Skips temp,
                 fixture, cache, target, node_modules, vendor,
                 __pycache__ and similar build/dependency/noise
                 directories, keeps the top code extensions plus
                 recognised source extensions, and drops bulk
                 binary assets, saying so in a footer. An explicit
                 -is replaces the extension part.
  -is PATTERN    Show only entries whose name matches PATTERN, e.g.
                 -is '*.md' (quote it), -is .md, or -is md, plus the
                 folders leading to them. Repeat to isolate several
                 types, or pass a comma list: -is '*.md,*.py'.
                 Matching is case-insensitive. '-is bin' isolates
                 binaries: exe/dll/so/dylib/bin plus extensionless
                 executable files (Linux/macOS).
  -mf NAME [SECONDS [DEPTH]]
                 Show only files named NAME or NAME.<ext>
                 (case-sensitive stem, -mf README finds README.md),
                 modified within SECONDS (0 or omitted = any age),
                 searching DEPTH levels down (0 or omitted = current
                 directory only), plus the folders leading to them:
                 dsa -mf README.md 30 2; glob NAMEs match as patterns:
                 dsa -mf '*1f767*' 0 3. The search depth also sets
                 the display depth unless -l caps it. Combines with
                 -c, -i, -j, -is, -af, --lines and exclusions.
  -mfd NAME [SECONDS [DEPTH]]
                 Same, for folders; a matched folder shows its
                 contents within the display depth.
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
  dsa -c ./project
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
# isolate several types. '-is bin' is special: binary artifacts by
# extension (exe, dll, so, dylib, bin) plus extensionless executable
# files, which is how Linux/macOS binaries appear. Patterns live in
# the caller's isolate_patterns.
_dsa_isolate_add() {
    local raw=${1,,} pattern added=0
    local -a parts=()
    IFS=, read -r -a parts <<< "$raw"
    for pattern in "${parts[@]}"; do
        pattern=${pattern#"${pattern%%[![:blank:]]*}"}
        pattern=${pattern%"${pattern##*[![:blank:]]}"}
        if [[ -z $pattern ]]; then continue; fi
        case $pattern in
            bin) isolate_patterns+=('@bin') ;;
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
    local name=${1,,} path=${2-} pattern
    for pattern in "${isolate_patterns[@]}"; do
        if [[ $pattern == '@bin' ]]; then
            case $name in
                *.exe|*.dll|*.so|*.dylib|*.bin) return 0 ;;
                *.*) ;;
                *) if [[ -n $path && -f $path && -x $path ]]; then return 0; fi ;;
            esac
        elif [[ $name == $pattern ]]; then
            return 0
        fi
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
            if _dsa_isolate_match "$name" "$entry" &&
                _dsa_match_visible "${entry#./}"; then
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
            if _dsa_isolate_match "$name" "$entry" &&
                _dsa_match_visible "${entry#./}"; then
                isolate_cache[$key]=0
                return 0
            fi
        fi
    done
    isolate_cache[$key]=1
    return 1
}

# -mf/-mfd exact-name search, as in asd: case-sensitive basename,
# optional age in seconds and search depth. Matches are collected
# once into the caller's match_paths / match_ancestors /
# matched_dirs sets (relative paths, no ./ prefix); an entry is
# visible when it is a match, an ancestor of a match, or inside a
# matched folder. Combines with -is/-af/exclusions as an AND filter.
_dsa_match_collect() {
    local spec type name seconds depth rel ancestor
    local -a find_args=() found=()
    for spec in "${match_specs[@]}"; do
        IFS=$'\t' read -r type name seconds depth <<< "$spec"
        local -a name_args=()
        if [[ $name == *[*?[]* ]]; then
            # Glob pattern: match the whole name as written,
            # e.g. -mf '*1f767*' finds names containing 1f767.
            name_args=(-name "$name")
        else
            local name_esc=$name
            name_esc=${name_esc//\\/\\\\}
            name_esc=${name_esc//\*/\\*}
            name_esc=${name_esc//\?/\\?}
            name_esc=${name_esc//\[/\\[}
            name_args=(\( -name "$name_esc" -o -name "$name_esc.*" \))
        fi
        find_args=(. -maxdepth $((depth + 1))
            -name .git -type d -prune -o
                "${name_args[@]}")
        find_args+=(-print0)
        mapfile -d '' -t found < <(command find "${find_args[@]}" 2>/dev/null)
        local now mtime
        printf -v now '%(%s)T' -1
        for rel in "${found[@]}"; do
            rel=${rel#./}
            [[ $rel && $rel != . ]] || continue
            if [[ $type == f ]]; then
                [[ -f $rel ]] || continue
            else
                [[ -d $rel ]] || continue
            fi
            if (( seconds > 0 )); then
                mtime=$(command stat -c %Y -- "$rel" 2>/dev/null) || continue
                if (( now - mtime > seconds )); then continue; fi
            fi
            match_paths["$rel"]=1
            if [[ $type == d ]]; then matched_dirs["$rel"]=1; fi
            ancestor=$rel
            while [[ $ancestor == */* ]]; do
                ancestor=${ancestor%/*}
                match_ancestors["$ancestor"]=1
            done
        done
    done
}

_dsa_match_visible() {
    local rel=$1 ancestor
    (( ${#match_specs[@]} )) || return 0
    if [[ ${match_paths["$rel"]+x} || ${match_ancestors["$rel"]+x} ]]; then
        return 0
    fi
    ancestor=$rel
    while [[ $ancestor == */* ]]; do
        ancestor=${ancestor%/*}
        if [[ ${matched_dirs["$ancestor"]+x} ]]; then return 0; fi
    done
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
            if ! _dsa_match_visible "${entry#./}"; then continue; fi
            if (( ${#isolate_patterns[@]} )) && ! _dsa_isolate_match "$name" "$entry"; then
                if [[ -L $entry ]] || ! _dsa_isolate_has_match "$entry" "$depth"; then
                    continue
                fi
            fi
        else
            if (( directories_only )); then continue; fi
            for pattern in "${excluded_file_regexes[@]}"; do
                if [[ $name =~ $pattern ]]; then continue 2; fi
            done
            if ! _dsa_match_visible "${entry#./}"; then continue; fi
            if (( ${#isolate_patterns[@]} )) && ! _dsa_isolate_match "$name" "$entry"; then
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

# Compact repo tree (-c), modelled on codemap's orientation tree
# (JordanCoin/codemap render/tree_compact.go) but kept clean, per Jo:
# no header panel, counts, sizes or line counts unless --lines asks.
# Directories first, single-child directory chains flattened onto one
# line, each directory's files packed into a column grid, runs of
# similarly named siblings collapsed to a pattern, test files folded
# into the file they test. Codemap's auto filter (cmd/config.go) is
# opt-in via -af. Import/hub markers are codemap's dependency graph,
# not part of the tree shape, and are deliberately not reproduced.

_dsa_visual_width() {
    local _vw_value=$1 _vw_i _vw_char _vw_cp _vw_width=0
    if [[ $_vw_value != *[!$'\x20'-$'\x7e']* ]]; then
        printf -v "$2" '%d' "${#_vw_value}"
        return 0
    fi
    case ${LC_ALL:-${LC_CTYPE:-${LANG-}}} in
        *[Uu][Tt][Ff]*) ;;
        *) local LC_ALL=C.UTF-8 ;;
    esac
    for ((_vw_i = 0; _vw_i < ${#_vw_value}; _vw_i++)); do
        _vw_char=${_vw_value:_vw_i:1}
        case $_vw_char in
            [$'\x20'-$'\x7e']) _vw_width=$((_vw_width + 1)); continue ;;
        esac
        printf -v _vw_cp '%d' "'$_vw_char"
        if (( _vw_cp >= 0x1100 && _vw_cp <= 0x115F || _vw_cp >= 0x2E80 && _vw_cp <= 0xA4CF ||
              _vw_cp >= 0xAC00 && _vw_cp <= 0xD7A3 || _vw_cp >= 0xF900 && _vw_cp <= 0xFAFF ||
              _vw_cp >= 0xFE10 && _vw_cp <= 0xFE19 || _vw_cp >= 0xFE30 && _vw_cp <= 0xFE6F ||
              _vw_cp >= 0xFF00 && _vw_cp <= 0xFF60 || _vw_cp >= 0xFFE0 && _vw_cp <= 0xFFE6 ||
              _vw_cp >= 0x1F300 && _vw_cp <= 0x1F64F || _vw_cp >= 0x1F900 && _vw_cp <= 0x1F9FF ||
              _vw_cp >= 0x20000 )); then
            _vw_width=$((_vw_width + 2))
        elif (( _vw_cp < 0x20 || _vw_cp >= 0x300 && _vw_cp <= 0x36F ||
                _vw_cp >= 0x200B && _vw_cp <= 0x200F || _vw_cp >= 0xFE00 && _vw_cp <= 0xFE0F )); then
            :
        else
            _vw_width=$((_vw_width + 1))
        fi
    done
    printf -v "$2" '%d' "$_vw_width"
}

# Directory names codemap never scans, whatever the ignore rules say.
_dsa_compact_ignored_dir() {
    case $1 in
        .git|node_modules|vendor|.codemap|.docmap|testdata|Pods|build|\
        DerivedData|.idea|.vscode|__pycache__|.DS_Store|venv|.venv|.env|\
        .pytest_cache|.mypy_cache|.ruff_cache|.coverage|htmlcov|.tox|\
        dist|.next|.nuxt|target|.gradle|.cargo|.dart_tool|\
        .grammar-build|grammars|tmp|temp|.tmp|cache|.cache) return 0 ;;
    esac
    return 1
}

# runKey: replace every digit-bearing alphanumeric token of the stem
# with "*", keeping a leading word of 2+ letters (file12 -> file*).
# Sets _rk_key and _rk_varied in the caller.
_dsa_compact_run_key() {
    local name=$1 stem ext= token= char i
    if [[ $name == *.* && ${name%.*} ]]; then
        stem=${name%.*}
        ext=.${name##*.}
    else
        stem=$name
    fi
    _rk_key=
    _rk_varied=0
    # Fast paths for the common shapes; the character loop below is
    # the general case.
    if [[ $stem != *[0-9]* ]]; then
        _rk_key=$stem$ext
        return 0
    fi
    if [[ $stem =~ ^([A-Za-z]{2,})[0-9]+$ ]]; then
        _rk_varied=1
        _rk_key=${BASH_REMATCH[1]}'*'$ext
        return 0
    fi
    if [[ $stem =~ ^[A-Za-z0-9]+$ ]]; then
        _rk_varied=1
        _rk_key='*'$ext
        return 0
    fi
    for ((i = 0; i <= ${#stem}; i++)); do
        char=${stem:i:1}
        if [[ $char == [A-Za-z0-9] ]]; then
            token+=$char
            continue
        fi
        if [[ $token ]]; then
            if [[ $token == *[0-9]* ]]; then
                _rk_varied=1
                if [[ $token =~ ^([A-Za-z]{2,})[0-9]+$ ]]; then
                    _rk_key+=${BASH_REMATCH[1]}'*'
                else
                    _rk_key+='*'
                fi
            else
                _rk_key+=$token
            fi
            token=
        fi
        _rk_key+=$char
    done
    while [[ $_rk_key =~ \*([-_.:]\*)+ ]]; do
        _rk_key=${_rk_key/"${BASH_REMATCH[0]}"/'*'}
    done
    _rk_key+=$ext
}

# Test-file conventions codemap folds: Go x_test.go / x_more_test.go,
# JS/TS x.test.ts / x.spec.tsx, Python test_x.py / x_test.py.
# $1 name, $2.. sibling names. Sets _ts_subject (may be empty) and
# returns 0 when the name is a test file at all.
_dsa_compact_test_subject() {
    local name=$1 stem ext candidate
    shift
    _ts_subject=
    case $name in
        *_test.go)
            stem=${name%_test.go}
            while [[ $stem ]]; do
                for candidate in "$@"; do
                    if [[ $candidate == "$stem.go" ]]; then
                        _ts_subject=$candidate
                        return 0
                    fi
                done
                [[ $stem == *_* ]] || break
                stem=${stem%_*}
                [[ $stem ]] || break
            done
            return 0 ;;
        test_*.py)
            stem=${name#test_}
            stem=${stem%.py}
            [[ $stem ]] || return 1
            for candidate in "$@"; do
                if [[ $candidate == "$stem.py" ]]; then _ts_subject=$candidate; break; fi
            done
            return 0 ;;
        *_test.py)
            stem=${name%_test.py}
            [[ $stem ]] || return 1
            for candidate in "$@"; do
                if [[ $candidate == "$stem.py" ]]; then _ts_subject=$candidate; break; fi
            done
            return 0 ;;
        *.test.*|*.spec.*)
            ext=.${name##*.}
            stem=${name%"$ext"}
            stem=${stem%.test}
            stem=${stem%.spec}
            [[ $stem && $stem != "$name" ]] || return 1
            for candidate in "$@"; do
                if [[ $candidate == "$stem$ext" ]]; then
                    _ts_subject=$candidate
                    return 0
                fi
            done
            for ext in .ts .tsx .js .jsx .mjs .cjs; do
                for candidate in "$@"; do
                    if [[ $candidate == "$stem$ext" ]]; then
                        _ts_subject=$candidate
                        return 0
                    fi
                done
            done
            return 0 ;;
    esac
    return 1
}

# Print one directory's files as a column grid, codemap style: uniform
# column width (widest label + 1), column-major order, entries too wide
# for a column on their own row, and up to a tenth of the longest names
# allowed to be outliers so one long name cannot flatten the grid.
# $1 prefix, $2.. file node ids. Uses the caller's c_* node arrays.
_dsa_compact_grid() {
    local prefix=$1
    shift
    local -a ids=("$@") names=() labels=() widths=() items=() suffixes=() suffix_colors=()
    local id name label width i j key count orphans=0 parent_name
    local -A tests_of=() run_members=() run_emitted=() key_of=()
    local -a kept=()
    for id in "${ids[@]}"; do names+=("${c_name[id]}"); done
    parent_name=${c_name[${c_parent[${ids[0]}]}]}
    local folded=0
    local -A subject_of=()
    for i in "${!ids[@]}"; do
        case ${names[i]} in
            *_test.go|test_*.py|*_test.py|*.test.*|*.spec.*) ;;
            *) continue ;;
        esac
        if _dsa_compact_test_subject "${names[i]}" "${names[@]}"; then
            subject_of[${ids[i]}]=$_ts_subject
            if [[ $_ts_subject ]]; then
                tests_of[$_ts_subject]=$(( ${tests_of[$_ts_subject]:-0} + 1 ))
                folded=$((folded + 1))
            else
                orphans=$((orphans + 1))
            fi
        fi
    done
    # A tests directory lists unmatched tests by name instead of
    # counting them as orphans.
    local list_orphans=0
    case $parent_name in
        test|tests|__tests__|spec|specs) list_orphans=1 ;;
    esac
    if (( folded == 0 )); then list_orphans=1; fi
    for i in "${!ids[@]}"; do
        if [[ -v subject_of[${ids[i]}] ]]; then
            if [[ ! ${subject_of[${ids[i]}]} ]] && (( list_orphans )); then
                kept+=("${ids[i]}")
            fi
        else
            kept+=("${ids[i]}")
        fi
    done
    if (( list_orphans )); then orphans=0; fi
    for id in "${kept[@]}"; do
        name=${c_name[id]}
        if (( ${tests_of[$name]:-0} == 0 )); then
            _dsa_compact_run_key "$name"
            if (( _rk_varied )); then
                key_of[$id]=$_rk_key
                run_members[$_rk_key]=$(( ${run_members[$_rk_key]:-0} + 1 ))
            fi
        fi
    done
    for id in "${kept[@]}"; do
        name=${c_name[id]}
        if [[ -v key_of[$id] ]] && (( run_members[${key_of[$id]}] >= 4 )); then
            key=${key_of[$id]}
            if [[ ! -v run_emitted[$key] ]]; then
                run_emitted[$key]=1
                label="$key ×${run_members[$key]}"
                if [[ $label == *[[:cntrl:]]* ]]; then printf -v label '%q' "$label"; fi
                items+=("$label")
                suffixes+=('')
                suffix_colors+=('')
            fi
            continue
        fi
        label=$name
        if [[ $label == *[[:cntrl:]]* ]]; then printf -v label '%q' "$label"; fi
        _dsa_compact_index "$id"
        label=$_ci_label$label
        local suffix= suffix_color=$gray
        if (( show_lines )) && [[ -v c_lines[$id] ]]; then
            suffix=" ${c_lines[id]}L"
            if (( c_lines[id] > 3000 )); then suffix_color=$bold_white; fi
        fi
        _dsa_bin_suffix "$id"
        suffix+=$_bin_suffix
        count=${tests_of[$name]:-0}
        if (( count == 1 )); then
            suffix+=' (+1 test)'
        elif (( count > 1 )); then
            suffix+=" (+$count tests)"
        fi
        items+=("$label")
        suffixes+=("$suffix")
        suffix_colors+=("$suffix_color")
    done
    if (( orphans == 1 )); then
        items+=('+1 other test')
        suffixes+=('')
        suffix_colors+=('')
    elif (( orphans > 1 )); then
        items+=("+$orphans other tests")
        suffixes+=('')
        suffix_colors+=('')
    fi
    (( ${#items[@]} )) || return 0
    for i in "${!items[@]}"; do
        _dsa_visual_width "${items[i]}${suffixes[i]}" width
        widths+=("$width")
    done
    local available=$((c_width - ${#prefix} - 4))
    if (( available < 40 )); then available=40; fi
    # Column width: widest + 1, with codemap's outlier allowance.
    local -a sorted_widths=()
    local max_width=0
    for width in "${widths[@]}"; do
        if (( width > max_width )); then max_width=$width; fi
    done
    local col_width=$((max_width + 1)) limit k
    if (( ${#widths[@]} >= 5 && available / col_width < 2 )); then
        mapfile -t sorted_widths < <(printf '%s\n' "${widths[@]}" | command sort -rn)
        limit=$(( ${#sorted_widths[@]} / 10 ))
        if (( limit < 1 )); then limit=1; fi
        for ((k = 1; k <= limit; k++)); do
            if (( available / (sorted_widths[k] + 1) >= 2 )); then
                col_width=$((sorted_widths[k] + 1))
                break
            fi
        done
    fi
    local cols=$((available / col_width))
    if (( cols < 1 )); then cols=1; fi
    if (( cols > ${#items[@]} )); then cols=${#items[@]}; fi
    local row=0 lead cell pad
    _dsa_compact_grid_row() {
        if (( row == 0 )); then lead="$prefix╰── "; else lead="$prefix    "; fi
        printf '%s' "$lead"
        local c
        for c in "$@"; do
            printf '%s%s%s' "$file_color" "${items[c]}" "$reset"
            if [[ ${suffixes[c]} ]]; then
                printf '%s%s%s' "${suffix_colors[c]}" "${suffixes[c]}" "$reset"
            fi
            pad=$((col_width - widths[c]))
            if (( pad > 0 )); then printf '%*s' "$pad" ''; fi
        done
        printf '\n'
        row=$((row + 1))
    }
    if (( max_width < col_width )); then
        local rows=$(( (${#items[@]} + cols - 1) / cols )) r col idx
        local -a cells=()
        for ((r = 0; r < rows; r++)); do
            cells=()
            for ((col = 0; col < cols; col++)); do
                idx=$((col * rows + r))
                if (( idx < ${#items[@]} )); then cells+=("$idx"); fi
            done
            _dsa_compact_grid_row "${cells[@]}"
        done
    else
        local -a cells=()
        for i in "${!items[@]}"; do
            if (( widths[i] >= col_width )); then
                if (( ${#cells[@]} )); then
                    _dsa_compact_grid_row "${cells[@]}"
                    cells=()
                fi
                _dsa_compact_grid_row "$i"
                continue
            fi
            cells+=("$i")
            if (( ${#cells[@]} == cols )); then
                _dsa_compact_grid_row "${cells[@]}"
                cells=()
            fi
        done
        if (( ${#cells[@]} )); then _dsa_compact_grid_row "${cells[@]}"; fi
    fi
}

# Assign the next shared index to a compact node; sets _ci_label.
_dsa_compact_index() {
    _ci_label=
    if (( show_index )); then
        printf -v _ci_label '[%d] ' "${#indexed_paths[@]}"
        indexed_paths+=("${PWD%/}/${c_path[$1]}")
    fi
}

# Recursive compact renderer. $1 node id, $2 prefix, $3 level of this
# node's children (root children are level 0). c_depth < 0 = unlimited.
# With '-is bin', binaries carry their size as a gray suffix
# (gev 8.4 MB); nothing else gets one. Sets _bin_suffix.
_dsa_bin_suffix() {
    _bin_suffix=
    (( bin_isolated )) || return 0
    local -a saved_patterns=("${isolate_patterns[@]}")
    isolate_patterns=('@bin')
    if _dsa_isolate_match "${c_name[$1]}" "${c_path[$1]}"; then
        local bytes=${c_size[$1]:-0} unit=0 whole tenth
        local -a units=(B KB MB GB TB)
        while (( bytes >= 1024 && unit < ${#units[@]} - 1 )); do
            bytes=$((bytes / 1024)); unit=$((unit + 1))
        done
        if (( unit == 0 )); then
            _bin_suffix=" ${c_size[$1]:-0} B"
        else
            whole=$(( ${c_size[$1]:-0} / (1024 ** unit) ))
            tenth=$(( (${c_size[$1]:-0} % (1024 ** unit)) * 10 / (1024 ** unit) ))
            _bin_suffix=" $whole.$tenth ${units[unit]}"
        fi
    fi
    isolate_patterns=("${saved_patterns[@]}")
}

_dsa_compact_render() {
    local node=$1 prefix=$2 level=$3
    local -a dirs=() files=() kids=()
    local id i connector continuation merged current stats size_label
    local -a child_ids=()
    read -r -a child_ids <<< "${c_kids[node]}"
    for id in "${child_ids[@]}"; do
        if (( c_is_file[id] )); then files+=("$id"); else dirs+=("$id"); fi
    done
    if (( directories_only )); then files=(); fi
    for i in "${!dirs[@]}"; do
        id=${dirs[i]}
        if (( i == ${#dirs[@]} - 1 && ${#files[@]} == 0 )); then
            connector='╰── '
            continuation='    '
        else
            connector='├── '
            continuation='│   '
        fi
        # Flatten single-child directory chains onto one line.
        merged=${c_name[id]}
        current=$id
        while :; do
            kids=(${c_kids[current]})
            if (( ${#kids[@]} == 1 )) && (( ! c_is_file[${kids[0]}] )); then
                current=${kids[0]}
                merged+=/${c_name[current]}
            else
                break
            fi
        done
        kids=(${c_kids[current]})
        if (( ! directories_only && ${#kids[@]} == 1 && c_is_file[${kids[0]}] )); then
            # A directory holding exactly one file is one line.
            local file_id=${kids[0]} label=${c_name[${kids[0]}]}
            if [[ $label == *[[:cntrl:]]* ]]; then printf -v label '%q' "$label"; fi
            if [[ $merged == *[[:cntrl:]]* ]]; then printf -v merged '%q' "$merged"; fi
            local suffix= suffix_color=$gray
            if (( show_lines )) && [[ -v c_lines[$file_id] ]]; then
                suffix=" ${c_lines[file_id]}L"
                if (( c_lines[file_id] > 3000 )); then suffix_color=$bold_white; fi
            fi
            _dsa_bin_suffix "$file_id"
            suffix+=$_bin_suffix
            _dsa_compact_index "$file_id"
            printf '%s%s%s%s%s/%s%s%s%s' "$prefix" "$connector" "$_ci_label" \
                "$folder_color" "$merged" "$reset" "$file_color" "$label" "$reset"
            if [[ $suffix ]]; then
                printf '%s%s%s' "$suffix_color" "$suffix" "$reset"
            fi
            printf '\n'
            continue
        fi
        local shown=$merged
        if [[ $shown == *[[:cntrl:]]* ]]; then printf -v shown '%q' "$shown"; fi
        _dsa_compact_index "$current"
        printf '%s%s%s%s%s/%s\n' "$prefix" "$connector" "$_ci_label" \
            "$folder_color" "$shown" "$reset"
        if (( c_depth >= 0 && level >= c_depth )); then
            # Depth cap: summarise what is hidden, unless every child is
            # a one-line single-file chain, which costs no depth.
            local hidden_dirs=0 hidden_files=0 all_chains=1 probe
            local -a probe_kids=()
            for kid in "${kids[@]}"; do
                if (( c_is_file[kid] )); then
                    hidden_files=$((hidden_files + 1))
                    all_chains=0
                else
                    hidden_dirs=$((hidden_dirs + 1))
                    probe=$kid
                    while :; do
                        probe_kids=(${c_kids[probe]})
                        if (( ${#probe_kids[@]} == 1 )) && (( ! c_is_file[${probe_kids[0]}] )); then
                            probe=${probe_kids[0]}
                        else
                            break
                        fi
                    done
                    probe_kids=(${c_kids[probe]})
                    if (( directories_only || ${#probe_kids[@]} != 1 || ! c_is_file[${probe_kids[0]}] )); then
                        all_chains=0
                    fi
                fi
            done
            if (( all_chains && ${#kids[@]} )); then
                _dsa_compact_render "$current" "$prefix$continuation" "$((level + 1))"
            elif (( hidden_dirs || hidden_files )); then
                local parts=
                if (( hidden_dirs == 1 )); then parts='1 directory'
                elif (( hidden_dirs > 1 )); then parts="$hidden_dirs directories"; fi
                if (( hidden_files == 1 )); then parts+="${parts:+, }1 file"
                elif (( hidden_files > 1 )); then parts+="${parts:+, }$hidden_files files"; fi
                printf '%s%s╰── %s... %s%s\n' "$prefix" "$continuation" \
                    "$gray" "$parts" "$reset"
            fi
        else
            _dsa_compact_render "$current" "$prefix$continuation" "$((level + 1))"
        fi
    done
    if (( ${#files[@]} )); then
        _dsa_compact_grid "$prefix" "${files[@]}"
    fi
}

_dsa_compact() {
    local -a rel_paths=() sizes=() line_counts=()
    local path name part i id parent_id
    # File list: git's view inside a repo (tracked + untracked,
    # gitignore respected; -a also includes gitignored files such as
    # target/), else a plain walk.
    if command -v git >/dev/null 2>&1 &&
        [[ $(command git rev-parse --is-inside-work-tree 2>/dev/null) == true ]]; then
        local -a git_list_args=(ls-files -z --cached --others)
        if (( ! show_hidden )); then git_list_args+=(--exclude-standard); fi
        mapfile -d '' -t rel_paths < <(
            command git "${git_list_args[@]}" -- . 2>/dev/null |
                command sort -zf
        )
    else
        local -a prune=(-name .git -o)
        if (( auto_filter )); then
            for name in node_modules vendor .codemap .docmap testdata Pods \
                build DerivedData .idea .vscode __pycache__ .DS_Store venv \
                .venv .env .pytest_cache .mypy_cache .ruff_cache .coverage \
                htmlcov .tox dist .next .nuxt target .gradle .cargo \
                .dart_tool .grammar-build grammars tmp temp .tmp cache \
                .cache; do
                prune+=(-name "$name" -o)
            done
        fi
        unset 'prune[-1]'
        mapfile -d '' -t rel_paths < <(
            command find . \( "${prune[@]}" \) -prune -o \
                \( -type f -o -type l \) -print0 2>/dev/null |
                command sort -zf
        )
        for i in "${!rel_paths[@]}"; do rel_paths[i]=${rel_paths[i]#./}; done
    fi
    # Apply exclusions / isolation and drop vanished entries.
    local -a kept_paths=() parts=()
    local skip pattern
    local need_parts=0
    if (( auto_filter || ${#excluded_dir_globs[@]} || ${#excluded_dir_regexes[@]} )); then
        need_parts=1
    fi
    for path in "${rel_paths[@]}"; do
        [[ $path ]] || continue
        [[ -e $path || -L $path ]] || continue
        skip=0
        if (( need_parts )); then
            IFS=/ read -r -a parts <<< "$path"
        else
            parts=("${path##*/}")
        fi
        for ((i = 0; i < ${#parts[@]} - 1; i++)); do
            part=${parts[i]}
            if (( auto_filter )) && _dsa_compact_ignored_dir "$part"; then skip=1; break; fi
            for pattern in "${excluded_dir_globs[@]}"; do
                if [[ $part == $pattern ]]; then skip=1; break 2; fi
            done
            for pattern in "${excluded_dir_regexes[@]}"; do
                if [[ $part =~ $pattern ]]; then skip=1; break 2; fi
            done
        done
        if (( skip )); then continue; fi
        name=${parts[-1]}
        for pattern in "${excluded_file_regexes[@]}"; do
            if [[ $name =~ $pattern ]]; then skip=1; break; fi
        done
        if (( skip )); then continue; fi
        if ! _dsa_match_visible "$path"; then continue; fi
        if (( ${#isolate_patterns[@]} )) && ! _dsa_isolate_match "$name" "$path"; then
            continue
        fi
        kept_paths+=("$path")
    done
    rel_paths=("${kept_paths[@]}")
    # Codemap's auto filter: keep the top five code extensions plus
    # every recognised source extension, drop noise directories
    # (fixtures, coverage, ...) and bulk binary assets. -a disables it
    # and shows all types; an explicit -is replaces it.
    local auto_note=
    if (( auto_filter && ! ${#isolate_patterns[@]} && ! ${#match_specs[@]} && ${#rel_paths[@]} )); then
        local -A code_ext_counts=() only_exts=() noise_ext_counts=()
        local -a noise_dirs_found=()
        local ext_lower
        for path in "${rel_paths[@]}"; do
            name=${path##*/}
            ext_lower=
            if [[ $name == *.* ]]; then ext_lower=${name##*.}; ext_lower=${ext_lower,,}; fi
            case $ext_lower in
                ''|md|txt|json|lock|sum|mod|csv|xml|svg|png|jpg|jpeg|gif|                ico|woff|woff2|ttf|eot|map|license|log|jsonl|pid|tmp|bak|                out|cache|swp|gitignore|gitattributes|editorconfig|otf|                pdf|mp3|mp4|zip|exe|dll|so|dylib|o|obj|a|lib|pdb) ;;
                *) code_ext_counts[$ext_lower]=$(( ${code_ext_counts[$ext_lower]:-0} + 1 )) ;;
            esac
            case $ext_lower in
                png|jpg|gif|pdf|otf|ttf|mp3|mp4|zip)
                    noise_ext_counts[$ext_lower]=$(( ${noise_ext_counts[$ext_lower]:-0} + 1 )) ;;
            esac
            IFS=/ read -r -a parts <<< "$path"
            for ((i = 0; i < ${#parts[@]} - 1 && i < 2; i++)); do
                case ${parts[i]} in
                    Carthage|coverage|fixtures|__snapshots__|.xcassets)
                        case " ${noise_dirs_found[*]} " in
                            *" ${parts[i]} "*) ;;
                            *) noise_dirs_found+=("${parts[i]}") ;;
                        esac ;;
                esac
            done
        done
        if (( ${#code_ext_counts[@]} )); then
            local -a ext_rows=()
            for ext_lower in "${!code_ext_counts[@]}"; do
                ext_rows+=("${code_ext_counts[$ext_lower]}"$'\t'"$ext_lower")
            done
            mapfile -t ext_rows < <(
                printf '%s\n' "${ext_rows[@]}" |
                    LC_ALL=C command sort -t $'\t' -k1,1nr -k2,2
            )
            for i in "${!ext_rows[@]}"; do
                ext_lower=${ext_rows[i]#*$'\t'}
                case $ext_lower in
                    go|py|js|jsx|mjs|cjs|ts|tsx|mts|cts|rs|rb|c|h|cpp|hpp|                    cc|java|swift|dart|sh|bash|bats|kt|kts|cs|php|lua|                    scala|sc|ex|exs|sol|cue) only_exts[$ext_lower]=1 ;;
                    *) if (( i < 5 )); then only_exts[$ext_lower]=1; fi ;;
                esac
            done
        fi
        local -a noise_exts_found=()
        for ext_lower in "${!noise_ext_counts[@]}"; do
            if (( noise_ext_counts[$ext_lower] >= 10 )); then
                noise_exts_found+=(".$ext_lower")
            fi
        done
        if (( ${#only_exts[@]} || ${#noise_dirs_found[@]} || ${#noise_exts_found[@]} )); then
            local -a filtered=()
            for path in "${rel_paths[@]}"; do
                name=${path##*/}
                ext_lower=
                if [[ $name == *.* ]]; then ext_lower=${name##*.}; ext_lower=${ext_lower,,}; fi
                if (( ${#only_exts[@]} )) && [[ ! -v only_exts[$ext_lower] ]]; then
                    continue
                fi
                skip=0
                IFS=/ read -r -a parts <<< "$path"
                for ((i = 0; i < ${#parts[@]} - 1; i++)); do
                    for pattern in "${noise_dirs_found[@]}"; do
                        if [[ ${parts[i]} == "$pattern" ]]; then skip=1; break 2; fi
                    done
                done
                if (( skip )); then continue; fi
                filtered+=("$path")
            done
            if (( ${#filtered[@]} < ${#rel_paths[@]} )); then
                auto_note='auto filter:'
                if (( ${#only_exts[@]} )); then
                    local -a only_list=()
                    mapfile -t only_list < <(printf '%s\n' "${!only_exts[@]}" | LC_ALL=C command sort)
                    auto_note+=' only '
                    for i in "${!only_list[@]}"; do
                        if (( i )); then auto_note+=','; fi
                        auto_note+=${only_list[i]}
                    done
                fi
                if (( ${#noise_dirs_found[@]} || ${#noise_exts_found[@]} )); then
                    local -a exclude_list=("${noise_dirs_found[@]}" "${noise_exts_found[@]}")
                    auto_note+=' exclude '
                    for i in "${!exclude_list[@]}"; do
                        if (( i )); then auto_note+=','; fi
                        auto_note+=${exclude_list[i]}
                    done
                fi
                auto_note+='; drop -af to show everything'
            fi
            rel_paths=("${filtered[@]}")
        fi
    fi
    local bin_isolated=0 pattern
    for pattern in "${isolate_patterns[@]}"; do
        if [[ $pattern == '@bin' ]]; then bin_isolated=1; fi
    done
    if (( ! show_lines )); then
        # '-is bin' shows each binary's size; stat only the binaries.
        if (( bin_isolated )); then
            for i in "${!rel_paths[@]}"; do
                if _dsa_isolate_match "${rel_paths[i]##*/}" "${rel_paths[i]}"; then
                    sizes[i]=$(command stat -c %s -- "${rel_paths[i]}" 2>/dev/null || printf 0)
                fi
            done
        fi
    fi
    # Line counts only with --lines: sizes in batched stat calls to
    # bound wc to files up to 2MB, counts in batched wc calls.
    if (( show_lines )); then
    local -a batch=()
    local offset budget
    for ((offset = 0; offset < ${#rel_paths[@]}; )); do
        batch=()
        budget=0
        while (( offset + ${#batch[@]} < ${#rel_paths[@]} && budget < 6000 )); do
            batch+=("${rel_paths[offset + ${#batch[@]}]}")
            budget=$((budget + ${#batch[-1]} + 1))
        done
        local -a got=()
        mapfile -t got < <(command stat -c %s -- "${batch[@]}" 2>/dev/null)
        if (( ${#got[@]} == ${#batch[@]} )); then
            sizes+=("${got[@]}")
        else
            for path in "${batch[@]}"; do sizes+=(0); done
        fi
        offset=$((offset + ${#batch[@]}))
    done
    for i in "${!rel_paths[@]}"; do line_counts[i]=0; done
    local -a countable=() countable_idx=()
    for i in "${!rel_paths[@]}"; do
        if [[ -f ${rel_paths[i]} ]] && (( sizes[i] <= 2097152 )); then
            countable+=("${rel_paths[i]}")
            countable_idx+=("$i")
        fi
    done
    for ((offset = 0; offset < ${#countable[@]}; )); do
        batch=()
        budget=0
        while (( offset + ${#batch[@]} < ${#countable[@]} && budget < 6000 )); do
            batch+=("${countable[offset + ${#batch[@]}]}")
            budget=$((budget + ${#batch[-1]} + 1))
        done
        local -a got=()
        mapfile -t got < <(command wc -l -- "${batch[@]}" 2>/dev/null)
        # wc adds a total line when given more than one file.
        if (( ${#batch[@]} > 1 && ${#got[@]} == ${#batch[@]} + 1 )); then
            unset 'got[-1]'
        fi
        if (( ${#got[@]} == ${#batch[@]} )); then
            for i in "${!batch[@]}"; do
                local n=${got[i]#"${got[i]%%[![:space:]]*}"}
                n=${n%%[!0-9]*}
                if [[ $n =~ ^[0-9]+$ ]]; then
                    line_counts[${countable_idx[offset + i]}]=$n
                fi
            done
        fi
        offset=$((offset + ${#batch[@]}))
    done
    fi
    # Build the node tree. Parents are created before children, so a
    # reverse pass accumulates counts and sizes.
    local -a c_name=("${PWD##*/}") c_parent=(-1) c_is_file=(0) c_kids=('') c_path=('')
    local -a c_size=(0) c_lines=(0)
    local -A dir_id=()
    dir_id[.]=0
    local dir_path ext
    local prev_dir=$'\x01' prev_parent=0
    for i in "${!rel_paths[@]}"; do
        path=${rel_paths[i]}
        # Sorted paths share directories with their neighbours:
        # reuse the parent instead of re-walking components.
        if [[ $path == */* ]]; then
            dir_path=${path%/*}
        else
            dir_path=
        fi
        if [[ $dir_path == "$prev_dir" ]]; then
            parent_id=$prev_parent
            name=${path##*/}
            c_name+=("$name")
            c_path+=("$path")
            c_parent+=("$parent_id")
            c_is_file+=(1)
            c_kids+=('')
            c_size+=("${sizes[i]:-0}")
            c_lines+=("${line_counts[i]:-0}")
            c_kids[parent_id]+="${c_kids[parent_id]:+ }$(( ${#c_name[@]} - 1 ))"
            continue
        fi
        IFS=/ read -r -a parts <<< "$path"
        parent_id=0
        dir_path=
        for ((id = 0; id < ${#parts[@]} - 1; id++)); do
            part=${parts[id]}
            dir_path=${dir_path:+$dir_path/}$part
            if [[ -v dir_id[$dir_path] ]]; then
                parent_id=${dir_id[$dir_path]}
            else
                c_name+=("$part")
                c_path+=("$dir_path")
                c_parent+=("$parent_id")
                c_is_file+=(0)
                c_kids+=('')
                c_size+=(0)
                c_lines+=(0)
                c_kids[parent_id]+="${c_kids[parent_id]:+ }$(( ${#c_name[@]} - 1 ))"
                parent_id=$(( ${#c_name[@]} - 1 ))
                dir_id[$dir_path]=$parent_id
            fi
        done
        name=${parts[-1]}
        c_name+=("$name")
        c_path+=("$path")
        c_parent+=("$parent_id")
        c_is_file+=(1)
        c_kids+=('')
        c_size+=("${sizes[i]:-0}")
        c_lines+=("${line_counts[i]:-0}")
        c_kids[parent_id]+="${c_kids[parent_id]:+ }$(( ${#c_name[@]} - 1 ))"
        if [[ $path == */* ]]; then prev_dir=${path%/*}; else prev_dir=; fi
        prev_parent=$parent_id
    done
    local c_width=${COLUMNS:-0}
    if (( c_width <= 0 )); then
        c_width=$(command tput cols 2>/dev/null) || c_width=80
        [[ $c_width =~ ^[0-9]+$ ]] || c_width=80
    fi
    local root_name=${c_name[0]} shown_root=${c_name[0]}
    if [[ $shown_root == *[[:cntrl:]]* ]]; then printf -v shown_root '%q' "$shown_root"; fi
    printf '\n%s%s%s%s/%s\n' "$folder_color" "$shown_root" "$reset" "$gray" "$reset"
    local c_depth=-1
    if (( depth_given )); then c_depth=$depth; fi
    _dsa_compact_render 0 '' 0
    if [[ $auto_note ]]; then
        printf '%s%s%s\n' "$gray" "$auto_note" "$reset"
    fi
}

_dsa_list() (
    local target=. have_target=0 directories_only=0 literal=0 depth=0 root show_index=0 show_json=0
    local show_size=0 show_lines=0 metrics_module file_color= folder_color= gray= reset=
    local show_hidden=0 show_counts=0 sort_size=0 sort_times=0 sort_arg key pattern ext
    local compact=0 depth_given=0 auto_filter=0 bold_white=
    local CDPATH= LC_ALL=C
    local -a indexed_paths=('') sort_keys=() keys=()
    local -a excluded_file_regexes=() excluded_dir_globs=() excluded_dir_regexes=()
    local -a isolate_patterns=() match_specs=()
    local -A isolate_cache=() match_paths=() match_ancestors=() matched_dirs=()
    local match_depth_max=0
    while (( $# )); do
        if (( ! literal )); then
            case $1 in
                -h|--help) _dsa_help; return ;;
                -a) show_hidden=1; shift; continue ;;
                -c|--compact) compact=1; shift; continue ;;
                -af|--auto-filter) auto_filter=1; shift; continue ;;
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
                -mf|-mfd)
                    local match_kind=$1 match_name=${2-} match_seconds=0 match_depth=0
                    if [[ -z $match_name || $match_name == */* ]]; then
                        printf 'dsa: %s expects an exact name, e.g. dsa %s README.md 30 2\n' \
                            "$match_kind" "$match_kind" >&2
                        return 2
                    fi
                    shift 2
                    if [[ ${1-} =~ ^[0-9]+$ ]]; then
                        match_seconds=$1; shift
                        if [[ ${1-} =~ ^[0-9]+$ ]]; then
                            match_depth=$1; shift
                        fi
                    fi
                    if [[ $match_kind == -mf ]]; then match_kind=f; else match_kind=d; fi
                    match_specs+=("$match_kind"$'\t'"$match_name"$'\t'"$match_seconds"$'\t'"$match_depth")
                    if (( match_depth > match_depth_max )); then
                        match_depth_max=$match_depth
                    fi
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
                    depth_given=1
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

    if (( ${#match_specs[@]} )); then
        _dsa_match_collect
        # A search depth implies showing that deep, unless -l caps it.
        if (( ! depth_given && match_depth_max > depth )); then
            depth=$match_depth_max
        fi
    fi
    if (( compact )); then
        if (( show_json )); then
            printf 'dsa: -c cannot combine with -j\n' >&2
            return 2
        fi
        if (( show_counts || show_size || ${#sort_keys[@]} )); then
            printf 'dsa: -c is a clean tree, directories first; use --lines for line counts\n' >&2
            return 2
        fi
    elif (( auto_filter )); then
        printf 'dsa: -af only applies with -c\n' >&2
        return 2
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
            bold_white=$'\e[1;37m'
            reset=$'\e[0m'
        fi
        if (( ! compact )); then
            root=${PWD##*/}
            if [[ $root == *[[:cntrl:]]* ]]; then printf -v root '%q' "$root"; fi
            printf '\n%s%s%s%s/%s\n' "$folder_color" "$root" "$reset" "$gray" "$reset" || return 1
        fi
    fi
    if (( compact )); then
        _dsa_compact || return 1
        if (( show_index )); then printf '%s\0' "${indexed_paths[@]}" >&3 || return 1; fi
        return 0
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
