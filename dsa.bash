#!/usr/bin/env bash
_dsa_tree() {
    local directory=$1 indent=$2 depth=$3 directories_only=$4
    local entry name prefix continuation suffix label i
    local -a entries=()

    for entry in "$directory"/*; do
        if (( ! directories_only )) || [[ -d $entry ]]; then
            entries+=("$entry")
        fi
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
    for i in "${!entries[@]}"; do
        entry=${entries[i]}
        name=${entry##*/}
        if [[ $name == *[[:cntrl:]]* ]]; then printf -v name '%q' "$name"; fi
        if (( i == ${#entries[@]} - 1 )); then
            prefix='╰── '
            continuation='    '
        else
            prefix='├── '
            continuation='│   '
        fi
        suffix=
        if (( depth > 0 )) && [[ -d $entry ]]; then suffix=/; fi
        label=
        if (( show_index )); then
            printf -v label '[%d] ' "${#indexed_paths[@]}"
            indexed_paths+=("${PWD%/}/${entry#./}")
        fi
        printf '%s%s%s%s%s\n' "$indent" "$prefix" "$label" "$name" "$suffix" || return 1
        if [[ $suffix && ! -L $entry ]]; then
            _dsa_tree "$entry" "$indent$continuation" "$((depth - 1))" "$directories_only" || return 1
        fi
    done
}

_dsa_list() (
    local target=. have_target=0 directories_only=0 literal=0 depth=0 root show_index=0
    local CDPATH= LC_ALL=C
    local -a indexed_paths=('')
    while (( $# )); do
        if (( ! literal )); then
            case $1 in
                -d) directories_only=1; shift; continue ;;
                -i) show_index=1; shift; continue ;;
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
                -*) printf 'dsa: unknown option %q (usage: dsa [-d] [-i] [-l level] [path])\n' "$1" >&2; return 2 ;;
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

    if [[ -z $target ]] || ! builtin cd -P -- "${target/#-/./-}" >/dev/null 2>&1 ||
        [[ ! -r . || ! -x . ]]; then
        printf 'dsa: cannot list directory %q\n' "$target" >&2
        return 1
    fi

    unset GLOBIGNORE GLOBSORT || return 1
    set +f
    shopt -u dotglob failglob
    shopt -s nullglob
    root=${PWD##*/}
    if [[ $root == *[[:cntrl:]]* ]]; then printf -v root '%q' "$root"; fi
    printf '\n%s/\n' "$root" || return 1
    _dsa_tree . '' "$depth" "$directories_only" || return 1
    if (( depth == 0 )); then printf '\n' || return 1; fi
    if (( show_index )); then printf '%s\0' "${indexed_paths[@]}" >&3 || return 1; fi
)

# Keep traversal in a subshell and publish paths only after a complete listing.
dsa() {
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
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    dsa "$@"
fi
