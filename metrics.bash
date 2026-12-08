# Source this file to use the native metrics helper with Bash paths.
_powerpath_metrics_binary() (
    local script=${BASH_SOURCE[0]} directory binary
    case $script in
        */*) directory=${script%/*}; directory=${directory:-/} ;;
        *) directory=. ;;
    esac
    binary=$directory/metrics/target/release/powerpath-metrics
    case $OSTYPE in
        msys*|cygwin*) binary+=.exe ;;
    esac
    [[ -x $binary ]] || return 1
    CDPATH= builtin cd -P -- "${binary%/*}" >/dev/null || return 1
    printf '%s/%s\n' "$PWD" "${binary##*/}"
)

powerpath_metrics() (
    local binary
    if ! binary=$(_powerpath_metrics_binary); then
        printf 'powerpath-metrics: build the native helper with cargo build --release --manifest-path metrics/Cargo.toml\n' >&2
        return 1
    fi
    "$binary" "$@"
)

# Write one tab-separated byte and line record per path into the caller's array.
_powerpath_measure() {
    local -n output=$1
    local show_size=$2 show_lines=$3 metrics_binary
    shift 3
    metrics_binary=$(_powerpath_metrics_binary) || metrics_binary=
    local entry bytes lines offset count mode=size i
    local -a batch=()
    if (( show_lines )); then
        if (( show_size )); then mode=entry-both; else mode=lines; fi
    fi
    # Bound the argument list for the native Windows executable.
    for ((offset=0; offset<$#; offset+=16)); do
        batch=("${@:offset+1:16}")
        count=${#batch[@]}
        if [[ $metrics_binary ]]; then
            mapfile -d '' -t batch < <(
                "$metrics_binary" "$mode" "${batch[@]}" 2>/dev/null && printf '\0'
            )
            if (( ${#batch[@]} == count + 1 )) && [[ ${batch[-1]} == '' ]]; then
                unset 'batch[-1]'
            else
                batch=()
            fi
        fi
        i=0
        for entry in "${@:offset+1:16}"; do
            bytes=
            lines=
            if [[ ${batch[i]-?} != '?' && $metrics_binary ]]; then
                bytes=${batch[i]%%$'\t'*}
                if (( show_lines )); then lines=${batch[i]#*$'\t'}; fi
            else
                if (( show_size )); then
                    if [[ -d $entry ]]; then
                        bytes=$(command du -sblH -- "$entry" 2>/dev/null) && bytes=${bytes%%$'\t'*} || bytes=?
                    else
                        bytes=$(command stat -Lc %s -- "$entry" 2>/dev/null) || bytes=?
                    fi
                fi
                if (( show_lines )) && [[ ! -d $entry ]]; then
                    if [[ -f $entry ]]; then
                        lines=$(command wc -l 2>/dev/null < "$entry") || lines=?
                    elif [[ -e $entry ]]; then
                        lines=0
                    else
                        lines=?
                    fi
                    lines=${lines//[[:space:]]/}
                fi
            fi
            output+=("$bytes"$'\t'"$lines")
            i=$((i + 1))
        done
    done
}

# Match Format-Bytes -Concise in dsa.ps1, using powers of 1024 and whole units.
_powerpath_format_size() {
    local amount=$1 unit=0
    local -a units=(B KB MB GB TB PB EB)
    if [[ ! $amount =~ ^[0-9]+$ ]]; then
        printf -v "$2" '%s' 'N/A'
        return
    fi
    while (( amount >= 1024 && unit < ${#units[@]} - 1 )); do
        amount=$((amount / 1024))
        unit=$((unit + 1))
    done
    printf -v "$2" '%s %s' "$amount" "${units[unit]}"
}
