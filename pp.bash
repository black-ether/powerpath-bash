# Source this file in Bash. Listing keeps the numbered bookmarks in this shell.
if ! declare -p _pp_listing >/dev/null 2>&1; then declare -ag _pp_listing=(); fi

_pp_default_store() (
    local script=${BASH_SOURCE[0]} CDPATH=
    case $script in
        */*) builtin cd -P -- "${script%/*}/" || return 1 ;;
    esac
    printf '%s/bookmarks' "${PWD%/}"
)
_pp_checkout_store=$(_pp_default_store)

_pp_usage() {
    printf '%s\n' \
        'Usage: pp add [-g GROUP] [PATH [NAME] | NAME]' \
        '       pp add [-g GROUP] [-p PATH] [-N NAME]' \
        '       pp add [-g GROUP] -i INDEX [-N NAME]' \
        '       pp ls [-g GROUP] [-s] [--color] | pp ls -a' \
        '       pp remove INDEX | pp rename INDEX NEW_NAME' \
        'Use asd INDEX to open a bookmark from the latest pp ls.'
}

_pp_error() { printf 'pp: %s\n' "$*" >&2; }

# Each record is stored as three NUL-terminated fields. Paths and labels can
# contain whitespace, quotes, and newlines without needing shell evaluation.
_pp_read() {
    local stored_group stored_name stored_path
    [[ ! -L $db ]] || return 1
    if [[ ! -e $db ]]; then return 0; fi
    [[ -f $db && -r $db ]] || return 1
    while :; do
        IFS= read -r -d '' stored_group || { [[ -z $stored_group ]]; return; }
        IFS= read -r -d '' stored_name && IFS= read -r -d '' stored_path || return 1
        [[ -n $stored_group && -n $stored_name && $stored_path == /* ]] || return 1
        records+=("$stored_group" "$stored_name" "$stored_path")
    done < "$db"
}

_pp_write() (
    local temp= i found=-1
    umask 077
    mkdir -p -- "${db%/*}" || return 1
    if ! mkdir -- "$db.lock" 2>/dev/null; then
        _pp_error "could not lock $db; retry after the other write finishes"
        return 1
    fi
    trap 'if [[ -n $temp ]]; then rm -f -- "$temp"; fi; rmdir -- "$db.lock"' EXIT
    trap 'exit 1' HUP INT TERM
    _pp_read || { _pp_error "could not read bookmark store $db"; return 1; }

    for ((i=0; i<${#records[@]}; i+=3)); do
        if [[ ${records[i]} == "$group" && ${records[i+2]} == "$path" ]]; then
            found=$i
            break
        fi
    done
    if [[ $action == add ]]; then
        if (( found < 0 )); then
            records+=("$group" "$name" "$path")
        elif (( named )); then
            records[found+1]=$name
        else
            return 0
        fi
    elif (( found < 0 )) || [[ ${records[found+1]} != "$name" ]]; then
        _pp_error 'bookmark changed since it was listed. Run pp ls again.'
        return 1
    elif [[ $action == rename ]]; then
        records[found+1]=$new_name
    else
        unset 'records[found]' 'records[found+1]' 'records[found+2]'
    fi

    temp=$(mktemp "$db.XXXXXX") || return 1
    if (( ${#records[@]} )); then
        printf '%s\0' "${records[@]}" > "$temp" || return 1
    fi
    mv -f -- "$temp" "$db"
)

_pp_list() {
    local i index bytes listed_group row_color= reset= file_color= folder_color= entry_color= entry_reset=
    local -a groups=(default) listing=() paths=('')
    _pp_read || { _pp_error "could not read bookmark store $db"; return 1; }
    if (( all )); then
        for ((i=0; i<${#records[@]}; i+=3)); do
            for listed_group in "${groups[@]}"; do
                if [[ $listed_group == "${records[i]}" ]]; then break; fi
            done
            if [[ $listed_group != "${records[i]}" ]]; then groups+=("${records[i]}"); fi
        done
        printf '%q\n' "${groups[@]}"
        return
    fi

    if [[ -t 1 && ${TERM-} != dumb && -z ${NO_COLOR-} ]]; then
        if (( color )); then
            reset=$'\e[0m'
        else
            file_color=$'\e[32m'
            folder_color=$'\e[1;32m'
            entry_reset=$'\e[0m'
        fi
    fi
    printf 'Bookmarks (%q)\n' "$group" || return 1
    for ((i=0; i<${#records[@]}; i+=3)); do
        [[ ${records[i]} == "$group" ]] || continue
        listing+=("${records[@]:i:3}")
        path=${records[i+2]}
        paths+=("$path")
        index=$((${#paths[@]}-1))
        if [[ -n $reset ]]; then
            if (( index % 2 )); then row_color=$'\e[30;46;7m'
            else row_color=$'\e[30;106m'
            fi
        fi
        entry_color=$file_color
        if [[ -d $path ]]; then entry_color=$folder_color; fi
        printf '%s  %d  %s%q%s  %s%q%s' "$row_color" "$index" "$entry_color" "${records[i+1]}" "$entry_reset" "$entry_color" "$path" "$entry_reset" || return 1
        if (( sizes )); then
            if [[ -d $path ]]; then
                bytes=$(command du -sb -H -- "$path" 2>/dev/null) && bytes=${bytes%%$'\t'*} || bytes=
            else
                bytes=$(command stat -L -c %s -- "$path" 2>/dev/null) || bytes=
            fi
            if [[ -n $bytes ]]; then printf '  %s bytes' "$bytes" || return 1
            else printf '  (size unavailable)' || return 1
            fi
        fi
        printf '%s\n' "$reset" || return 1
    done
    if (( ${#listing[@]} == 0 )); then printf '  (empty)\n' || return 1; fi
    _pp_listing=("${listing[@]}")
    _pp_list_db=$db
    _asd_paths=("${paths[@]}")
    _asd_index_source=pp
}

pp() {
    local action=${1:-ls} group=default name= new_name= path= db index offset arg path_index=
    local all=0 sizes=0 color=0 grouped=0 named=0 explicit_path=0
    local -a args=() records=()
    if (( $# )); then shift; fi
    case $action in
        -h|--help|help) _pp_usage; return 0 ;;
        add|ls|list|remove|rename) ;;
        *) _pp_usage >&2; return 2 ;;
    esac

    if [[ ${XDG_DATA_HOME-} == /* ]]; then
        db=${XDG_DATA_HOME%/}/powerpath-bash/bookmarks
    else
        db=$_pp_checkout_store
    fi

    if [[ $action == remove || $action == rename ]]; then
        if [[ ! ${1-} =~ ^[0-9]{1,9}$ ]] ||
            { [[ $action == remove ]] && (( $# != 1 )); } ||
            { [[ $action == rename ]] && { (( $# != 2 )) || [[ -z $2 ]]; }; }; then
            _pp_usage >&2; return 2
        fi
        index=$((10#$1))
        offset=$(((index-1)*3))
        if (( index < 1 || offset >= ${#_pp_listing[@]} )) ||
            [[ ${_pp_list_db-} != "$db" || -z ${_pp_listing[offset]} ]]; then
            _pp_error 'index is unavailable. Run pp ls for the bookmark group first.'
            return 1
        fi
        group=${_pp_listing[offset]}
        name=${_pp_listing[offset+1]}
        path=${_pp_listing[offset+2]}
        new_name=${2-}
        _pp_write || return 1
        if [[ $action == rename ]]; then
            _pp_listing[offset+1]=$new_name
        else
            _pp_listing[offset]=''
            if [[ ${_asd_index_source-} == pp ]]; then _asd_paths[index]=''; fi
        fi
        return 0
    fi

    while (( $# )); do
        arg=$1
        shift
        case $arg in
            --) args+=("$@"); break ;;
            -g|-p|-N)
                [[ -n ${1-} ]] || { _pp_error "$arg needs a value"; return 2; }
                case $arg in
                    -g) group=$1; grouped=1 ;;
                    -p) path=$1; explicit_path=1 ;;
                    -N) name=$1; named=1 ;;
                esac
                shift ;;
            -i)
                if [[ $action != add || ! ${1-} =~ ^[0-9]{1,9}$ || -n $path_index ]]; then
                    _pp_usage >&2; return 2
                fi
                path_index=$((10#$1))
                shift ;;
            -a) all=1 ;;
            -s) sizes=1 ;;
            --color) color=1 ;;
            -*) _pp_usage >&2; return 2 ;;
            *) args+=("$arg") ;;
        esac
    done
    if [[ $action != add ]]; then
        if (( ${#args[@]} || explicit_path || named || (all && (grouped || sizes || color)) )); then
            _pp_usage >&2; return 2
        fi
        _pp_list
        return
    fi

    if [[ -n $path_index ]]; then
        if (( explicit_path )); then _pp_usage >&2; return 2; fi
        path=${_asd_paths[path_index]-}
        if (( path_index == 0 )) || [[ -z $path ]]; then
            _pp_error 'index is unavailable. Run asd, dsa -i, or pp ls first.'
            return 1
        fi
        explicit_path=1
    fi
    if (( all || sizes || color || ${#args[@]} + explicit_path + named > 2 )); then
        _pp_usage >&2; return 2
    fi
    if (( ${#args[@]} == 2 )); then
        path=${args[0]}; name=${args[1]}; named=1
        if [[ -z $path || -z $name ]]; then _pp_usage >&2; return 2; fi
    elif (( ${#args[@]} == 1 )); then
        if [[ -z ${args[0]} ]]; then _pp_usage >&2; return 2; fi
        if (( explicit_path )); then
            name=${args[0]}; named=1
        else
            path=${args[0]}
            if (( ! named )) && [[ $path != */* && ! -e $path && ! -L $path ]]; then
                name=$path; named=1; path=$PWD
            fi
        fi
    fi
    path=${path:-$PWD}
    if [[ ! -d $path && ! -f $path ]] ||
        ! IFS= read -r -d '' path < <(command realpath -esz -- "$path"); then
        _pp_error "expected an existing file or directory. Use -N to name the current directory."
        return 1
    fi
    if (( ! named )); then name=${path##*/}; name=${name:-/}; fi
    _pp_write
}
