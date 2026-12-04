# Source this file in Bash. asd must run in the shell it navigates.
if ! declare -p _asd_paths >/dev/null 2>&1; then
    declare -ag _asd_paths=('')
fi
if ! declare -p _asd_history >/dev/null 2>&1; then
    declare -ag _asd_history=('')
fi

# A subshell keeps glob and locale settings out of the caller. File names
# travel as NUL-terminated records; the final empty record signals success.
_asd_read_directory() (
    local LC_ALL=C CDPATH=
    local -a names=()
    unset GLOBIGNORE GLOBSORT || return 1
    set +f
    shopt -u dotglob failglob nocaseglob
    shopt -s nullglob
    builtin cd -- "$1" >/dev/null || return 1
    [[ -r . && -x . ]] || return 1
    names=(*)
    if (( ${#names[@]} )); then
        printf '%s\0' "${names[@]}" || return 1
    fi
    printf '\0'
)

asd() {
    local target=. destination index previous=$PWD action=move
    local entry suffix base end i history_count literal=0
    local CDPATH=
    local -a names=()

    if [[ ${1-} == -- ]]; then
        literal=1
        shift
        if (( $# != 1 )); then
            printf 'Usage: asd [directory | index | -] or asd -- directory\n' >&2
            return 2
        fi
    fi
    if (( $# > 1 )); then
        printf 'Usage: asd [directory | index | -]\n' >&2
        return 2
    fi
    if (( $# )); then target=$1; fi

    if (( ! literal )); then
        case $target in
            -)
                history_count=$(( ${#_asd_history[@]} - 1 ))
                if (( history_count == 0 )); then
                    printf 'asd: no previous directory\n' >&2
                    return 1
                fi
                target=${_asd_history[history_count]}
                action=back
                ;;
            '~'|'~/'*)
                if [[ -z ${HOME-} ]]; then
                    printf 'asd: HOME is not set\n' >&2
                    return 1
                fi
                target=$HOME${target:1}
                ;;
            *[!0-9]*|'') ;;
            *)
                # Strip leading zeros and bound the value before arithmetic.
                # Numeric input is never interpreted as an array expression.
                index=${target#"${target%%[!0]*}"}
                if [[ -z $index || ${#index} -gt 9 ]] ||
                    (( index >= ${#_asd_paths[@]} )); then
                    printf 'asd: index %q is not in the latest listing; run asd\n' "$target" >&2
                    return 1
                fi
                target=${_asd_paths[index]}
                if [[ -e $target && ! -d $target ]]; then
                    printf 'asd: %q is not a directory (opening files is not implemented yet)\n' "$target" >&2
                    return 1
                fi
                ;;
        esac
    fi

    if [[ -z $target ]]; then
        printf 'asd: empty directory argument\n' >&2
        return 2
    fi
    case $target in
        /*) destination=$target ;;
        *)  destination=${PWD%/}/$target ;;
    esac

    if [[ ! -d $destination ]]; then
        printf 'asd: directory not found: %q (your listing may be stale)\n' "$target" >&2
        return 1
    fi

    if ! mapfile -d '' -t names < <(_asd_read_directory "$destination" 2>/dev/null); then
        printf 'asd: could not read directory: %q\n' "$target" >&2
        return 1
    fi
    end=$(( ${#names[@]} - 1 ))
    if (( end < 0 )) || [[ ${names[end]} != '' ]]; then
        printf 'asd: could not list directory: %q\n' "$target" >&2
        return 1
    fi
    unset 'names[end]'

    # Check that the destination can be listed before changing the caller's PWD.
    if [[ $target != . ]]; then
        builtin cd -- "$destination" >/dev/null || return 1
    fi
    if [[ $action == back ]]; then
        unset '_asd_history[history_count]'
    elif [[ $PWD != "$previous" ]]; then
        _asd_history+=("$previous")
        if (( ${#_asd_history[@]} > 5 )); then
            _asd_history=('' "${_asd_history[@]: -4}")
        fi
    fi

    _asd_paths=('')
    base=${PWD%/}
    for entry in "${names[@]}"; do
        _asd_paths+=("$base/$entry")
    done

    printf '%q\n' "$PWD"
    if (( end == 0 )); then
        printf '  (empty)\n'
    fi
    i=0
    for entry in "${names[@]}"; do
        i=$((i + 1))
        suffix=
        if [[ -d ${_asd_paths[i]} ]]; then suffix=/; fi
        printf '  %d  %q%s\n' "$i" "$entry" "$suffix"
    done
}
