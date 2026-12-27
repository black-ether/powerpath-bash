# Source this file in Bash. Listing keeps the numbered bookmarks in this shell.
if ! declare -p _pp_listing >/dev/null 2>&1; then declare -ag _pp_listing=(); fi

_pp_default_store() (
    local script=${BASH_SOURCE[0]} CDPATH=
    case $script in
        */*) builtin cd -P -- "${script%/*}/" || return 1 ;;
    esac
    printf '%s/bookmarks' "${PWD%/}"
)
_pp_checkout_store=${_powerpath_pp_store:-$(_pp_default_store)}

_pp_usage() {
    printf '%s\n' \
        'Usage: pp add [-g GROUP] [PATH [NAME] | NAME]' \
        '       pp add [-g GROUP] [-p PATH] [-N NAME]' \
        '       pp add [-g GROUP] -i INDEX [-N NAME]' \
        '       pp add [-g GROUP] INDEX NAME    (same as -i INDEX -N NAME)' \
        '       pp add [-g GROUP] -N NAME -c BASH_COMMAND' \
        '       pp commands [-g GROUP] | pp show [-g GROUP] NAME' \
        '       pp run [--source] [-g GROUP] NAME [ARG ...]' \
        '       pp task list [--json] | pp task run [--json] NAME [ARG ...]' \
        '       pp ls [-g GROUP] [-s] [--color] | pp ls -a' \
        '       pp remove INDEX | pp rename INDEX NEW_NAME' \
        '       pp --update    Update and reload pp from the latest release.' \
        'Use asd INDEX to open a bookmark from the latest pp ls.' \
        'After pp ls, $aINDEX is that bookmark path for any command: rm "$a3".' \
        'Bookmark colors: ~/.config/powerpath-bash/colors.conf (bookmark=, bookmark-file=, bookmark-folder=).' \
        'Set NO_COLOR=1 for plain terminal output.'
}

_pp_error() { printf 'pp: %s\n' "$*" >&2; }

# File, folder and bookmark colors are shared by asd, dsa and pp through
# ${XDG_CONFIG_HOME:-~/.config}/powerpath-bash/colors.conf, for example:
#   file=green
#   folder=bold green
#   bookmark=bold green
#   bookmark-file=green
#   bookmark-folder=bold green
# Each component carries its own copy of this loader because components
# update independently. Invalid lines are ignored, keeping the default.
_pp_color_style() {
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
_pp_load_colors() {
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
            bookmark)
                if _pp_color_style "$value" style; then
                    printf -v name_color '%s' "$style"
                fi ;;
            bookmark-file)
                if _pp_color_style "$value" style; then
                    printf -v bookmark_file_color '%s' "$style"
                    printf -v bookmark_file_set '%s' 1
                fi ;;
            bookmark-folder)
                if _pp_color_style "$value" style; then
                    printf -v bookmark_folder_color '%s' "$style"
                    printf -v bookmark_folder_set '%s' 1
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
_pp_publish_index_vars() {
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

_pp_command_name() {
    local LC_ALL=C
    if [[ ! $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]]; then
        _pp_error "command ${2:-names} must start with a letter or digit and may contain letters, digits, dots, underscores, and hyphens"
        return 2
    fi
}

_pp_command_directory() {
    if [[ $1 == default ]]; then
        printf '%s.commands\n' "$db"
    else
        printf '%s.commands/.groups/%s\n' "$db" "$1"
    fi
}

_pp_save_command() (
    local label=$1 script=$2 directory temporary
    _pp_command_name "$label" || return
    directory=$(_pp_command_directory "$group")
    command bash -n -c "$script" || return 2
    umask 077
    mkdir -p -- "$directory" || return 1
    temporary=$(mktemp "$directory/.command.XXXXXX") || return 1
    trap 'rm -f -- "$temporary"' EXIT
    printf '%s\n' "$script" > "$temporary" &&
        mv -fT -- "$temporary" "$directory/$label"
)

_pp_list_commands() (
    local bookmark directory
    directory=$(_pp_command_directory "$group")
    unset GLOBIGNORE GLOBSORT || return 1
    set +f
    shopt -u dotglob failglob
    shopt -s nullglob
    for bookmark in "$directory"/*; do
        if [[ -f $bookmark && ! -L $bookmark ]]; then printf '%s\n' "${bookmark##*/}" || return 1; fi
    done
)

_pp_json_string() {
    local LC_ALL=C value=$1 before escape
    value=${value//\\/\\\\}
    value=${value//\"/\\\"}
    printf '"'
    while [[ $value == *[[:cntrl:]]* ]]; do
        before=${value%%[[:cntrl:]]*}
        value=${value#"$before"}
        printf -v escape '\\u%04x' "'${value:0:1}"
        printf '%s%s' "$before" "$escape"
        value=${value:1}
    done
    printf '%s"' "$value"
}

# Print the nearest ancestor (including the current directory) containing a
# .pp/tasks directory. Refuses symlinked .pp or .pp/tasks so task definitions
# and logs cannot be redirected outside the project tree.
_pp_task_project() {
    local project CDPATH=
    project=$(builtin pwd -P) || return 1
    while [[ ! -d $project/.pp/tasks ]]; do
        if [[ $project == / ]]; then
            _pp_error 'no project with a .pp/tasks directory found'
            return 1
        fi
        project=${project%/*}
        project=${project:-/}
    done
    if [[ -L $project/.pp || -L $project/.pp/tasks ]]; then
        _pp_error "refusing symlinked .pp or .pp/tasks in $project"
        return 2
    fi
    printf '%s\n' "$project"
}

# Append the declared outputs of $1 (a task definition prefix) to the
# caller's `outputs` array, setting the caller's `task_error` on failure.
# A present but unreadable or invalid outputs file
# is a configuration error: declared verification is never silently skipped.
_pp_task_read_outputs() {
    local definition=$1 output
    if [[ ! -e $definition.outputs && ! -L $definition.outputs ]]; then
        return 0
    fi
    if [[ ! -f $definition.outputs || ! -r $definition.outputs ]]; then
        task_error="outputs file is not a readable file: $definition.outputs"
        return 2
    fi
    while IFS= read -r output || [[ $output ]]; do
        output=${output%$'\r'}
        if [[ ! $output || $output == \#* ]]; then continue; fi
        if [[ $output == /* || /$output/ == */../* ||
              $output == . || $output == ./ || $output == */. ]]; then
            task_error="output must be a project-relative path: $output"
            return 2
        fi
        outputs+=("$output")
    done < "$definition.outputs" || {
        task_error="could not read outputs file: $definition.outputs"
        return 2
    }
}

# A present but malformed check script is a configuration error, detected
# before the task runs, for the same reason as in _pp_task_read_outputs.
_pp_task_validate_check() {
    local definition=$1
    if [[ ! -e $definition.check.bash && ! -L $definition.check.bash ]]; then
        return 0
    fi
    if [[ ! -f $definition.check.bash || ! -r $definition.check.bash ]]; then
        task_error="check script is not a readable file: $definition.check.bash"
        return 2
    fi
}

# Create .pp/runs and the log file for task $1, setting the caller's `log`.
# Logging failure is reported independently of task failure and prevents the
# task from running. A .gitignore is created with the runs directory so logs
# do not pollute git status; failing to write it only warns.
_pp_task_prepare_log() {
    local task=$1
    if [[ -L .pp/runs ]]; then
        _pp_error 'refusing symlinked .pp/runs'
        return 2
    fi
    if [[ -e .pp/runs && ! -d .pp/runs ]]; then
        _pp_error '.pp/runs exists and is not a directory'
        return 2
    fi
    if [[ ! -d .pp/runs ]]; then
        mkdir -p -- .pp/runs || {
            _pp_error 'could not create .pp/runs; task not run'
            return 1
        }
    fi
    if [[ -L .pp/runs ]]; then
        _pp_error 'refusing symlinked .pp/runs'
        return 2
    fi
    if [[ ! -e .pp/runs/.gitignore && ! -L .pp/runs/.gitignore ]]; then
        (set -C; printf '*\n' > .pp/runs/.gitignore) 2>/dev/null ||
            _pp_error 'warning: could not write .pp/runs/.gitignore'
    fi
    log=$(mktemp ".pp/runs/$task.XXXXXX") || {
        _pp_error 'could not create task log in .pp/runs; task not run'
        return 1
    }
}

_pp_task_usage() {
    printf '%s\n' \
        'Usage: pp task list [--json]' \
        '       pp task run [--json] [--stream | --quiet] NAME [ARG ...]' \
        '       pp task run [--json] --oneshot [--] COMMAND [ARG ...]' \
        '       pp task [--json] [--list]            (concise form)' \
        '       pp task [--json] [--stream | --quiet] [--] NAME [ARG ...]' \
        '       pp task --help' \
        '' \
        'Run a verified project action from .pp/tasks/ in the nearest' \
        'ancestor directory that has one. Discovery never executes' \
        'task code.' \
        '' \
        'Examples:' \
        '  pp task list' \
        '  pp task list --json' \
        '  pp task run build' \
        '  pp task run --json build' \
        '  pp task run build --release   (arguments pass through)' \
        '  pp task run --json --oneshot cargo test   (ad-hoc, no task file)' \
        'Tasks named list or run: pp task run list / pp task run run.' \
        '' \
        'Task files for a task named build:' \
        '  .pp/tasks/build.bash        script, run from the project root' \
        '  .pp/tasks/build.outputs     optional paths that must exist after' \
        '  .pp/tasks/build.check.bash  optional verification script' \
        '' \
        'Add a description with a comment in the first 20 lines:' \
        '  # desc: Build the release binary' \
        '' \
        'Flags are recognised only before NAME; arguments after NAME pass' \
        'through untouched. --json with no NAME prints task discovery as' \
        'JSON; with a NAME it prints the run report as JSON and the task' \
        'reads stdin from /dev/null. Output is captured to a log in' \
        '.pp/runs/ and summarised; on a terminal it also streams live.' \
        '--stream forces live output, --quiet forces captured-only;' \
        'conflicting presentation flags are rejected.' \
        '' \
        'Declared outputs must resolve inside the project; symlink' \
        'escapes are rejected. Reports separate execution, verification,' \
        'and observed output changes. This is containment validation,' \
        'not sandboxing.' \
        '' \
        'Exit codes: 0 success; the task or check exit code on failure;' \
        '1 for a missing output, unknown task, no project, or log failure;' \
        '2 for usage and configuration errors.'
}

# Print the `# desc:` description from the first 20 lines of task file $1,
# or return 1 when none is declared. Reads a bounded prefix only and never
# executes the file.
_pp_task_description() {
    local file=$1 line description count=0
    [[ -f $file && -r $file ]] || return 1
    while (( count < 20 )) && { IFS= read -r line || [[ $line ]]; }; do
        count=$((count + 1))
        line=${line%$'\r'}
        if [[ $line =~ ^#[[:space:]]*desc:[[:space:]]*(.*)$ ]]; then
            description=${BASH_REMATCH[1]}
            while [[ $description == *[[:space:]] ]]; do
                description=${description%?}
            done
            description=${description//[[:cntrl:]]/ }
            description=${description:0:200}
            [[ $description ]] || return 1
            printf '%s\n' "$description"
            return 0
        fi
    done < "$file"
    return 1
}

# Fill the caller's `names` array with the project's task names, sorted.
# Check scripts and files whose names are not valid task names are excluded.
# Runs inside the _pp_task subshell, so glob options do not leak.
_pp_task_names() {
    local file name
    local -a found=()
    unset GLOBIGNORE GLOBSORT || return 1
    set +f
    shopt -u dotglob failglob
    shopt -s nullglob
    for file in .pp/tasks/*.bash; do
        name=${file##*/}
        name=${name%.bash}
        if [[ ${name,,} == *.check ]]; then continue; fi
        _pp_command_name "$name" 2>/dev/null || continue
        found+=("$name")
    done
    names=()
    if (( ${#found[@]} )); then
        while IFS= read -r name; do names+=("$name"); done \
            < <(printf '%s\n' "${found[@]}" | LC_ALL=C sort)
    fi
}

# List the tasks of the project in the current directory. $1 is 1 for JSON
# discovery, 0 for the human listing. Never executes task code; a malformed
# task is reported in its own entry instead of blocking the others.
_pp_task_list() {
    local json=$1 project=$2 name definition description task_error error
    local has_check outputs_json delimiter= i width=0 marker
    local -a names=() outputs=()
    _pp_task_names || return 1
    if (( json )); then
        printf '{"schema":1,"project":'
        _pp_json_string "$project"
        printf ',"tasks":['
    elif (( ${#names[@]} == 0 )); then
        printf 'No tasks in %s/.pp/tasks\n' "${project%/}"
        return 0
    else
        for name in "${names[@]}"; do
            if (( ${#name} > width )); then width=${#name}; fi
        done
    fi
    for name in "${names[@]}"; do
        definition=.pp/tasks/$name
        error=
        description=$(_pp_task_description "$definition.bash") || description=
        if [[ ! -f $definition.bash || ! -r $definition.bash ]]; then
            error="task script is not a readable file: $definition.bash"
        fi
        has_check=0
        if [[ -e $definition.check.bash || -L $definition.check.bash ]]; then
            has_check=1
            task_error=
            if ! _pp_task_validate_check "$definition"; then
                error=${error:+$error; }$task_error
            fi
        fi
        outputs=()
        task_error=
        if _pp_task_read_outputs "$definition"; then
            outputs_json='['
            local output_delimiter=
            for i in "${!outputs[@]}"; do
                outputs_json+=$output_delimiter
                outputs_json+=$( _pp_json_string "${outputs[i]}" )
                output_delimiter=,
            done
            outputs_json+=']'
        else
            outputs_json=null
            error=${error:+$error; }$task_error
        fi
        if (( json )); then
            printf '%s{"name":' "$delimiter"
            _pp_json_string "$name"
            printf ',"description":'
            if [[ $description ]]; then
                _pp_json_string "$description"
            else
                printf 'null'
            fi
            printf ',"has_check":%s,"outputs":%s,"error":' \
                "$([[ $has_check == 1 ]] && printf true || printf false)" \
                "$outputs_json"
            if [[ $error ]]; then _pp_json_string "$error"; else printf 'null'; fi
            printf '}'
            delimiter=,
        else
            printf '%-*s' "$width" "$name"
            if [[ $description ]]; then printf '  %s' "$description"; fi
            if (( has_check )); then printf '  [check]'; fi
            if [[ $outputs_json == null ]]; then
                printf '  [outputs: invalid]'
            elif (( ${#outputs[@]} )); then
                printf '  [outputs: %d]' "${#outputs[@]}"
            fi
            if [[ $error ]]; then printf '  [error: %s]' "$error"; fi
            printf '\n'
        fi
    done
    if (( json )); then printf ']}\n'; fi
}

# Run task/check script $1 with the remaining arguments, honouring the
# caller's presentation mode. Sets the caller's `run_status` to the script's
# exit code and `log_error` when streamed logging (tee) fails; the two are
# captured independently so a logging failure never masks the script status.
_pp_task_exec() {
    local script=$1
    shift
    local -a statuses=()
    run_status=0
    if (( stream )); then
        if (( json )); then
            command bash -- "$script" "$@" </dev/null 2>&1 | tee -a -- "$log"
        else
            command bash -- "$script" "$@" 2>&1 | tee -a -- "$log"
        fi
        statuses=("${PIPESTATUS[@]}")
        run_status=${statuses[0]}
        # tee terminated by the same interrupt signal as the task is the
        # expected Ctrl-C path, not a logging failure.
        if (( statuses[1] != 0 && statuses[1] != interrupted )); then
            log_error="output logging failed (tee exited ${statuses[1]}); log may be incomplete"
        fi
    elif (( json )); then
        command bash -- "$script" "$@" </dev/null >> "$log" 2>&1 ||
            run_status=$?
    else
        command bash -- "$script" "$@" >> "$log" 2>&1 || run_status=$?
    fi
}

# Set the caller's `log_tail` to a bounded diagnostic from the log: at most
# the last 20 lines and at most 4096 bytes, truncation marked, control
# characters (other than tab/newline) stripped so JSON stays valid. The log
# file itself is never altered.
_pp_task_log_tail() {
    local LC_ALL=C raw size truncated=0
    log_tail=
    size=$(wc -c < "$log" 2>/dev/null) || return 0
    size=${size//[[:space:]]/}
    raw=$(tail -c 16384 -- "$log" 2>/dev/null | tail -n 20) || return 0
    if (( size > 16384 )); then truncated=1; fi
    if (( ${#raw} > 4096 )); then
        raw=${raw: -4096}
        truncated=1
        if [[ $raw == *$'\n'* ]]; then
            raw=${raw#*$'\n'}
        else
            while [[ $raw == [$'\x80'-$'\xbf']* ]]; do raw=${raw:1}; done
        fi
    elif (( truncated )) && [[ $raw == *$'\n'* ]]; then
        raw=${raw#*$'\n'}
    fi
    if (( truncated )); then raw="[truncated]"$'\n'"$raw"; fi
    log_tail=$(printf '%s' "$raw" | tr -d '\000-\010\013-\037\177')
}

# Resolve declared output $1 against the caller's `project`, setting
# `resolved_path` and `output_is_symlink` (1 when any path component is a
# symlink). Intermediate and final symlinks are followed lexically so a
# broken symlink still resolves to where it points. This validates
# containment of declared outputs; it is not sandboxing.
_pp_task_resolve_output() {
    local output=$1 part target current=$project
    local -a parts=()
    output_is_symlink=0
    IFS=/ read -r -a parts <<< "$output"
    for part in "${parts[@]}"; do
        if [[ -z $part || $part == . ]]; then continue; fi
        current=$current/$part
        if [[ -L $current ]]; then
            output_is_symlink=1
            target=$(readlink -- "$current") || return 1
            if [[ $target == /* ]]; then
                current=$target
            else
                current=${current%/*}/$target
            fi
            current=$(realpath -m -- "$current") || return 1
        fi
    done
    resolved_path=$(realpath -m -- "$current") || return 1
    if [[ -e $resolved_path ]]; then
        resolved_path=$(realpath -- "$resolved_path") || return 1
    fi
}

# True when the caller's `resolved_path` is the project or inside it.
_pp_task_contained() {
    [[ $project == / || $resolved_path == "$project" ||
       $resolved_path == "$project"/* ]]
}

# Set `now_ms` to epoch milliseconds, or empty when no usable clock.
_pp_task_now_ms() {
    local raw
    now_ms=
    raw=$(date +%s%N 2>/dev/null) || return 0
    case $raw in
        *[!0-9]*|'') ;;
        *) now_ms=$((raw / 1000000)); return 0 ;;
    esac
    raw=$(date +%s 2>/dev/null) || return 0
    case $raw in
        *[!0-9]*|'') ;;
        *) now_ms=$((raw * 1000)) ;;
    esac
}

# Snapshot the caller's validated `resolved_path` into snap_* variables.
# Measuring the resolved target (not the declared path) keeps size, mtime,
# type, and hashing consistent for symlinked outputs: `stat` on a symlink
# measures the link itself and would bypass the hashing cap.
# `snap_contained` must say whether the output resolves inside the project;
# external files are never read. Regular files up to 16 MiB are hashed with
# SHA-256; directories are never recursively hashed and non-regular files
# are never read, so those observations are metadata-only.
_pp_task_snapshot() {
    local stat_out size mtime hash
    snap_exists=0 snap_type=missing snap_size=null snap_mtime=null
    snap_hash= snap_hash_status=missing
    if [[ ! -e $resolved_path ]]; then return 0; fi
    snap_exists=1
    if (( ! snap_contained )); then
        # Never stat, read, or hash an external file for the receipt.
        snap_type=other
        snap_hash_status=omitted_containment
        return 0
    fi
    if [[ -d $resolved_path ]]; then
        snap_type=directory
        snap_hash_status=omitted_type
    elif [[ -f $resolved_path ]]; then
        snap_type=file
    else
        snap_type=other
        snap_hash_status=omitted_type
    fi
    stat_out=$(stat -c '%s %Y' -- "$resolved_path" 2>/dev/null) || stat_out=
    read -r size mtime <<< "$stat_out"
    case $size in ''|*[!0-9]*) ;; *) [[ $snap_type == directory ]] || snap_size=$size ;; esac
    case $mtime in ''|*[!0-9-]*) ;; *) snap_mtime=$mtime ;; esac
    if [[ $snap_type == file ]]; then
        if (( ! snap_contained )); then
            snap_hash_status=omitted_containment
            snap_size=null snap_mtime=null
        elif [[ $snap_size == null ]]; then
            # Unknown size (stat failed) must not bypass the hashing cap.
            snap_hash_status=unavailable
        elif (( snap_size > 16777216 )); then
            snap_hash_status=omitted_size
        else
            # Hash through stdin: sha256sum escapes backslash/newline
            # filenames in its output, corrupting the parsed digest.
            hash=$(sha256sum < "$resolved_path" 2>/dev/null) || hash=
            hash=${hash%% *}
            case $hash in
                *[!0-9a-f]*|'') snap_hash_status=unavailable ;;
                *) if (( ${#hash} == 64 )); then
                       snap_hash=$hash
                       snap_hash_status=hashed
                   else
                       snap_hash_status=unavailable
                   fi ;;
            esac
        fi
    fi
}

# Print one declared-output receipt entry (index $1) as JSON, using the
# caller's snapshot/containment arrays. Shared by the flat `outputs` list
# and the `observation` axis so the two cannot drift.
_pp_task_json_output() {
    local i=$1
    printf '{"path":'
    _pp_json_string "${outputs[i]}"
    printf ',"status":"%s","symlink":%s,"resolved":' "${checks[i]}" \
        "$([[ ${output_symlink[i]} == 1 ]] && printf true || printf false)"
    _pp_json_string "${output_resolved[i]}"
    printf ',"containment":"%s","change":"%s","basis":"%s"' \
        "${output_containment[i]}" "${output_change[i]}" "${output_basis[i]}"
    printf ',"type_before":"%s","type_after":"%s"' \
        "${before_type[i]}" "${after_type[i]}"
    printf ',"size_before":%s,"size_after":%s' \
        "${before_size[i]}" "${after_size[i]}"
    printf ',"mtime_before":%s,"mtime_after":%s' \
        "${before_mtime[i]}" "${after_mtime[i]}"
    printf ',"sha256_before":'
    if [[ ${before_hash[i]} ]]; then _pp_json_string "${before_hash[i]}"; else printf 'null'; fi
    printf ',"sha256_after":'
    if [[ ${after_hash[i]} ]]; then _pp_json_string "${after_hash[i]}"; else printf 'null'; fi
    printf ',"hash_status_before":"%s","hash_status_after":"%s"}' \
        "${before_hash_status[i]}" "${after_hash_status[i]}"
}

_pp_task() (
    local json=0 list=0 help=0 stream=-1 explicit= oneshot=0 task project definition output log
    local revision dirty=null started_at= duration_ms=null now_ms= start_ms=
    local run_status=0 interrupted=0 log_error= log_tail=
    local task_status=0 check_status=null result=0 i delimiter= CDPATH=
    local task_error= available= has_check=0 check_unavailable= check_hash= check_word= outputs_word= containment_word=
    local resolved_path= output_is_symlink=0 containment_failed=0
    local -a outputs=() checks=() names=()
    local -a output_symlink=() output_resolved=() output_containment=()
    local snap_exists snap_type snap_size snap_mtime snap_hash snap_hash_status
    local snap_contained=1 change basis
    local -a before_exists=() before_type=() before_size=() before_mtime=()
    local -a before_hash=() before_hash_status=()
    local -a after_exists=() after_type=() after_size=() after_mtime=()
    local -a after_hash=() after_hash_status=() output_change=() output_basis=()
    # Explicit grammar: `pp task list [--json]` and
    # `pp task run [--json] NAME [ARG ...]`. The concise forms (`pp task`,
    # `pp task NAME`) keep working. Tasks actually named `list` or `run`
    # are run unambiguously with `pp task run list` / `pp task run run`
    # (or `pp task -- list`); bare `pp task list` always lists.
    if [[ ${1-} == list ]]; then
        explicit=list
        list=1
        shift
    elif [[ ${1-} == run ]]; then
        explicit=run
        shift
    fi
    while (( $# )); do
        case $1 in
            --json) json=1; shift ;;
            --oneshot) oneshot=1; shift ;;
            --list) list=1; shift ;;
            --stream)
                if (( stream == 0 )); then
                    _pp_error 'conflicting pp task options: --stream and --quiet'
                    return 2
                fi
                stream=1; shift ;;
            --quiet)
                if (( stream == 1 )); then
                    _pp_error 'conflicting pp task options: --stream and --quiet'
                    return 2
                fi
                stream=0; shift ;;
            -h|--help) help=1; shift ;;
            --) shift; break ;;
            --*)
                _pp_error "unknown pp task option: $1"
                _pp_task_usage >&2
                return 2 ;;
            *) break ;;
        esac
    done
    if (( help )); then _pp_task_usage; return 0; fi
    if (( stream == 1 && json )); then
        _pp_error 'conflicting pp task options: --stream and --json'
        return 2
    fi
    if (( stream < 0 )); then
        if [[ -t 1 ]] && (( ! json )); then stream=1; else stream=0; fi
    fi
    if [[ $explicit == list ]] && (( $# )); then
        _pp_error "pp task list takes no task name; to run a task named '$1': pp task run $1"
        return 2
    fi
    if [[ $explicit == run ]] && (( list )); then
        _pp_error 'pp task run does not take --list; to list tasks: pp task list'
        return 2
    fi
    if [[ $explicit == run ]] && (( $# == 0 )); then
        _pp_error 'pp task run requires a task name; example: pp task run build'
        return 2
    fi
    if (( oneshot )); then
        if (( list )); then
            _pp_error 'pp task --oneshot does not take --list'
            return 2
        fi
        if (( $# == 0 )); then
            _pp_error 'pp task run --oneshot requires a command; example: pp task run --oneshot cargo test'
            return 2
        fi
    fi
    if (( ! oneshot )) && { (( list )) || (( $# == 0 )); }; then
        project=$(_pp_task_project) || return
        builtin cd -- "$project" || return 1
        _pp_task_list "$json" "$project"
        return
    fi
    if (( oneshot )); then
        # Ad-hoc command with the same receipt/log discipline, no
        # .pp/tasks definition needed. Runs in the current directory
        # (paths are as typed); project is the git root or cwd, used
        # for the receipt and .pp/runs log location.
        task=oneshot
        project=$(command git rev-parse --show-toplevel 2>/dev/null) ||
            project=$(builtin pwd -P)
        definition=$(mktemp "${TMPDIR:-/tmp}/pp-oneshot.XXXXXX") || return 1
        printf 'exec "$@"\n' > "$definition.bash" || return 1
        rm -f -- "$definition"
    else
    task=$1
    shift
    _pp_command_name "$task" || return
    if [[ ${task,,} == *.check ]]; then
        _pp_error "task names ending in .check are reserved for verification scripts: $task"
        return 2
    fi

    project=$(_pp_task_project) || return
    builtin cd -- "$project" || return 1
    definition=.pp/tasks/$task
    fi
    if (( ! oneshot )) && [[ ! -f $definition.bash || ! -r $definition.bash ]]; then
        _pp_task_names
        if (( ${#names[@]} )); then
            local IFS=', '
            available=${names[*]}
            unset IFS
        else
            available=none
        fi
        _pp_error "unknown project task: $task (available: $available); list tasks with: pp task list; run one with: pp task run NAME"
        return 1
    fi
    task_error=
    _pp_task_validate_check "$definition" || { _pp_error "$task_error"; return 2; }
    if [[ -f $definition.check.bash ]]; then
        has_check=1
        check_hash=$(sha256sum < "$definition.check.bash" 2>/dev/null) || check_hash=
        check_hash=${check_hash%% *}
    fi
    task_error=
    _pp_task_read_outputs "$definition" || { _pp_error "$task_error"; return 2; }
    for output in "${outputs[@]}"; do
        if ! _pp_task_resolve_output "$output" || ! _pp_task_contained; then
            _pp_error "declared output resolves outside the project: $output -> $resolved_path"
            return 2
        fi
    done
    for output in "${outputs[@]}"; do
        _pp_task_resolve_output "$output"
        snap_contained=1
        _pp_task_snapshot
        before_exists+=("$snap_exists") before_type+=("$snap_type")
        before_size+=("$snap_size") before_mtime+=("$snap_mtime")
        before_hash+=("$snap_hash") before_hash_status+=("$snap_hash_status")
    done
    # Starting Git state is captured before any run artifacts exist, so
    # the run does not dirty its own receipt.
    revision=$(command git rev-parse --verify HEAD 2>/dev/null) || revision=
    if command git rev-parse --git-dir >/dev/null 2>&1; then
        local git_status
        if git_status=$(command git status --porcelain=v1 \
                --untracked-files=normal 2>/dev/null); then
            if [[ $git_status ]]; then dirty=true; else dirty=false; fi
        fi
    fi
    started_at=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) || started_at=
    _pp_task_now_ms
    start_ms=$now_ms
    if (( oneshot )); then
        local _oneshot_cwd=$PWD
        builtin cd -- "$project" || return 1
        _pp_task_prepare_log "$task" || return
        log=$project/$log
        builtin cd -- "$_oneshot_cwd" || return 1
    else
        _pp_task_prepare_log "$task" || return
        log=$project/$log
    fi
    trap 'interrupted=130' INT
    trap 'interrupted=143' TERM
    _pp_task_exec "$definition.bash" "$@"
    if (( oneshot )); then rm -f -- "$definition.bash"; fi
    task_status=$run_status
    result=$task_status
    if (( interrupted && result == 0 )); then result=$interrupted; fi
    if (( task_status == 0 && ! interrupted && has_check )); then
        # Declared verification must not silently disappear or become
        # invalid during the run and still allow a successful result.
        task_error=
        local check_hash_now=
        if [[ -f $definition.check.bash ]]; then
            check_hash_now=$(sha256sum < "$definition.check.bash" 2>/dev/null) ||
                check_hash_now=
            check_hash_now=${check_hash_now%% *}
        fi
        if [[ ! -f $definition.check.bash ]] ||
           ! _pp_task_validate_check "$definition"; then
            check_unavailable=${task_error:-"check script disappeared during the run: $definition.check.bash"}
            result=1
        elif [[ $check_hash && $check_hash_now != "$check_hash" ]]; then
            check_unavailable="check script changed during the run: $definition.check.bash"
            result=1
        else
            _pp_task_exec "$definition.check.bash" "$@"
            check_status=$run_status
            result=$check_status
            if (( interrupted && result == 0 )); then result=$interrupted; fi
        fi
    fi
    trap - INT TERM
    _pp_task_now_ms
    if [[ $start_ms && $now_ms ]] && (( now_ms >= start_ms )); then
        duration_ms=$((now_ms - start_ms))
    fi
    for output in "${outputs[@]}"; do
        if _pp_task_resolve_output "$output" && _pp_task_contained; then
            output_containment+=(passed)
        else
            output_containment+=(failed)
            containment_failed=1
            if (( result == 0 )); then result=1; fi
        fi
        output_symlink+=("$output_is_symlink")
        output_resolved+=("$resolved_path")
        if [[ ${output_containment[${#output_containment[@]}-1]} == passed ]]; then
            snap_contained=1
        else
            snap_contained=0
        fi
        _pp_task_snapshot
        after_exists+=("$snap_exists") after_type+=("$snap_type")
        after_size+=("$snap_size") after_mtime+=("$snap_mtime")
        after_hash+=("$snap_hash") after_hash_status+=("$snap_hash_status")
        i=$((${#after_exists[@]} - 1))
        if (( ! before_exists[i] && after_exists[i] )); then
            change=created
        elif (( before_exists[i] && ! after_exists[i] )); then
            change=removed
        elif (( ! before_exists[i] && ! after_exists[i] )); then
            change=missing
        elif [[ ${before_type[i]} != "${after_type[i]}" ]]; then
            change=modified
        elif [[ ${before_hash[i]} && ${after_hash[i]} ]]; then
            if [[ ${before_hash[i]} == "${after_hash[i]}" ]]; then
                change=unchanged
            else
                change=modified
            fi
        elif [[ ${before_size[i]} != "${after_size[i]}" ||
                ${before_mtime[i]} != "${after_mtime[i]}" ]]; then
            change=modified
        elif [[ ${before_hash_status[i]} == unavailable ||
                ${after_hash_status[i]} == unavailable ]]; then
            change=indeterminate
        else
            change=unchanged
        fi
        if [[ ${before_hash_status[i]} == hashed &&
              ${after_hash_status[i]} == hashed ]] ||
           { [[ $change == created || $change == removed ]] &&
             [[ ${before_hash_status[i]} == hashed ||
                ${after_hash_status[i]} == hashed ]]; }; then
            basis=sha256
        elif (( before_exists[i] || after_exists[i] )); then
            basis=metadata
        else
            basis=none
        fi
        output_change+=("$change")
        output_basis+=("$basis")
        if [[ -e ./$output ]]; then
            checks+=(passed)
        else
            checks+=(missing)
            if (( result == 0 )); then result=1; fi
        fi
    done
    if (( result == 0 )) && [[ $log_error ]]; then result=1; fi
    if [[ $log_error ]]; then _pp_error "warning: $log_error"; fi
    if (( result != 0 )); then _pp_task_log_tail; fi
    if (( ! has_check )); then
        check_word=absent
    elif [[ $check_unavailable ]]; then
        check_word=unavailable
    elif [[ $check_status == null ]]; then
        check_word=skipped
    elif (( check_status == 0 )); then
        check_word=passed
    else
        check_word=failed
    fi
    if (( ${#outputs[@]} == 0 )); then
        outputs_word=none
        containment_word=none
    else
        outputs_word=passed
        containment_word=passed
        for i in "${!outputs[@]}"; do
            if [[ ${checks[i]} != passed ]]; then outputs_word=failed; fi
            if [[ ${output_containment[i]} != passed ]]; then
                outputs_word=failed
                containment_word=failed
            fi
        done
    fi

    if (( json )); then
        printf '{"schema":1,"task":'
        _pp_json_string "$task"
        printf ',"project":'
        _pp_json_string "$project"
        printf ',"revision":'
        if [[ $revision ]]; then _pp_json_string "$revision"; else printf 'null'; fi
        printf ',"dirty":%s,"started_at":' "$dirty"
        if [[ $started_at ]]; then _pp_json_string "$started_at"; else printf 'null'; fi
        printf ',"duration_ms":%s' "$duration_ms"
        printf ',"exit_code":%d,"task_exit_code":%d,"check_exit_code":%s' "$result" "$task_status" "$check_status"
        printf ',"log":'
        _pp_json_string "$log"
        printf ',"log_error":'
        if [[ $log_error ]]; then _pp_json_string "$log_error"; else printf 'null'; fi
        printf ',"log_tail":'
        if (( result != 0 )); then _pp_json_string "$log_tail"; else printf 'null'; fi
        printf ',"outputs":['
        delimiter=
        for i in "${!outputs[@]}"; do
            printf '%s' "$delimiter"
            _pp_task_json_output "$i"
            delimiter=,
        done
        printf '],"execution":{"task_exit_code":%d,"duration_ms":%s,"revision":' \
            "$task_status" "$duration_ms"
        if [[ $revision ]]; then _pp_json_string "$revision"; else printf 'null'; fi
        printf ',"dirty":%s,"started_at":' "$dirty"
        if [[ $started_at ]]; then _pp_json_string "$started_at"; else printf 'null'; fi
        printf ',"log":'
        _pp_json_string "$log"
        printf ',"log_error":'
        if [[ $log_error ]]; then _pp_json_string "$log_error"; else printf 'null'; fi
        printf '},"verification":{"check_status":"%s","check_exit_code":%s' \
            "$check_word" "$check_status"
        printf ',"outputs_status":"%s","containment_status":"%s"}' \
            "$outputs_word" "$containment_word"
        printf ',"observation":{"outputs":['
        delimiter=
        for i in "${!outputs[@]}"; do
            printf '%s' "$delimiter"
            _pp_task_json_output "$i"
            delimiter=,
        done
        printf ']}}\n'
    else
        printf '%s exited %d' "$task" "$task_status"
        if [[ $duration_ms != null ]]; then
            if (( duration_ms >= 1000 )); then
                printf ' in %d.%ds' $((duration_ms / 1000)) \
                    $(((duration_ms % 1000) / 100))
            else
                printf ' in %dms' "$duration_ms"
            fi
        fi
        printf '\n'
        if [[ $revision ]]; then
            printf '  Revision  %s' "${revision:0:12}"
            if [[ $dirty == true ]]; then printf ' (dirty)'; fi
            printf '\n'
        fi
        if [[ $check_status != null ]]; then
            printf '  Verification script exited %d\n' "$check_status"
        elif [[ $check_word == unavailable ]]; then
            printf '  Verification script unavailable: %s\n' "$check_unavailable"
        elif [[ $check_word == skipped ]]; then
            printf '  Verification script skipped\n'
        fi
        for i in "${!outputs[@]}"; do
            printf '  %s  %q  [%s]' "${checks[i]}" "${outputs[i]}" \
                "${output_change[i]}"
            if [[ ${output_symlink[i]} == 1 ]]; then
                printf ' -> %s' "${output_resolved[i]}"
            fi
            if [[ ${output_containment[i]} == failed ]]; then
                printf '  [containment failed]'
            fi
            printf '\n'
        done
        # Surface result lines (test counts etc.) so a quiet success
        # still carries the numbers an agent would otherwise dig
        # into the log for. Bounded: last 3 matching lines.
        local _key_lines
        _key_lines=$(command grep -aE 'test result:|^[0-9]+ (passed|failed)|tests? (passed|failed)|^error(\[|:)|FAILED|BUILD (SUCCESS|FAILED)' -- "$log" 2>/dev/null | command tail -n 3 || true)
        if [[ $_key_lines ]]; then
            while IFS= read -r output; do
                printf '  Result  %s\n' "$output"
            done <<< "$_key_lines"
        fi
        printf '  Log  %s\n' "$log"
        if [[ $log_error ]]; then printf '  Log error  %s\n' "$log_error"; fi
        if (( result != 0 )) && [[ $log_tail ]]; then
            printf '  Last log lines:\n'
            while IFS= read -r output; do
                printf '    %s\n' "$output"
            done <<< "$log_tail"
        fi
    fi
    return "$result"
)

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

# Display width without spawning wc per name (that dominated listings
# with CJK filenames, especially in Git Bash). Wide ranges follow the
# usual wcwidth table; combining and zero-_vw_width marks count as 0.
_pp_width() {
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

_pp_shorten() {
    local value=$1 limit=$2 left right shown columns tail keep ending
    keep=$((limit - 1))
    if (( keep >= ${#value} )); then keep=$((${#value} - 1)); fi
    tail=$((keep * 2 / 3))
    if [[ $value == */* ]]; then
        ending=${value%/}
        ending=${ending##*/}
        if [[ $value == */ ]]; then ending+=/; fi
        if (( ${#ending} > tail && ${#ending} <= keep )); then tail=${#ending}; fi
    fi
    left=${value:0:keep-tail}
    right=${value:${#value}-tail}
    while :; do
        shown=$left…$right
        _pp_width "$shown" columns
        if (( columns <= limit )); then break; fi
        if [[ $left ]]; then left=${left:0:-1}; else right=${right:1}; fi
    done
    printf -v "$3" '%s' "$shown"
}

_pp_list() {
    local i index bytes listed_group label shown_path size directory
    local row_color= reset= name_color= gray= name_reset= terminal_width=
    local bookmark_file_color= bookmark_folder_color= bookmark_file_set= bookmark_folder_set=
    local label_columns path_columns size_columns name_width=4 path_width=4 size_width=4 index_width
    local name_limit path_limit available
    local home=${HOME-}
    home=${home%/}
    local -a groups=(default) listing=() paths=('') labels=() shown_paths=() shown_sizes=()
    local -a label_widths=() path_widths=() directories=()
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

    if [[ -t 1 && ${TERM-} != dumb ]]; then
        terminal_width=${COLUMNS-}
        if [[ ! $terminal_width =~ ^[1-9][0-9]{0,4}$ ]]; then
            terminal_width=$(command tput cols 2>/dev/null) || terminal_width=
        fi
        if [[ -z ${NO_COLOR-} ]]; then
            reset=$'\e[0m'
            gray=$'\e[90m'
            name_color=$'\e[1;32m'
            name_reset=$reset
            _pp_load_colors
            # bookmark-file / bookmark-folder override bookmark for
            # that kind of entry; unset kinds keep the bookmark color.
            if [[ ! $bookmark_file_set ]]; then bookmark_file_color=$name_color; fi
            if [[ ! $bookmark_folder_set ]]; then bookmark_folder_color=$name_color; fi
            if (( color )); then
                name_color=$'\e[1m'
                bookmark_file_color=$name_color
                bookmark_folder_color=$name_color
                name_reset=$'\e[22m'
            fi
        fi
    fi
    if [[ $group == *[[:cntrl:]]* ]]; then printf -v label '%q' "$group"; else label=$group; fi
    printf 'Bookmarks · %s\n\n' "$label" || return 1
    for ((i=0; i<${#records[@]}; i+=3)); do
        [[ ${records[i]} == "$group" ]] || continue
        listing+=("${records[@]:i:3}")
        path=${records[i+2]}
        paths+=("$path")
        label=${records[i+1]}
        shown_path=$path
        if [[ $home == /* && ( $path == "$home" || $path == "$home/"* ) ]]; then
            shown_path="~${path#"$home"}"
        fi
        directory=0
        if [[ -d $path ]]; then
            directory=1
            if [[ $shown_path != */ ]]; then shown_path+=/; fi
        fi
        if [[ $label == *[[:cntrl:]]* ]]; then printf -v label '%q' "$label"; fi
        if [[ $shown_path == *[[:cntrl:]]* ]]; then printf -v shown_path '%q' "$shown_path"; fi
        _pp_width "$label" label_columns
        _pp_width "$shown_path" path_columns
        labels+=("$label")
        directories+=("$directory")
        shown_paths+=("$shown_path")
        label_widths+=("$label_columns")
        path_widths+=("$path_columns")
        if (( label_columns > name_width )); then name_width=$label_columns; fi
        if (( path_columns > path_width )); then path_width=$path_columns; fi
        if (( sizes )); then
            if (( directory )); then
                bytes=$(command du -sb -H -- "$path" 2>/dev/null) && bytes=${bytes%%$'\t'*} || bytes=
            else
                bytes=$(command stat -L -c %s -- "$path" 2>/dev/null) || bytes=
            fi
            if [[ $bytes ]]; then size="$bytes bytes"; else size=N/A; fi
            shown_sizes+=("$size")
            size_columns=${#size}
            if (( size_columns > size_width )); then size_width=$size_columns; fi
        fi
    done
    if (( ${#listing[@]} == 0 )); then
        printf '  (empty)\n' || return 1
    else
        index=$((${#paths[@]} - 1))
        index_width=${#index}
        if [[ $terminal_width =~ ^[1-9][0-9]{0,4}$ ]]; then
            available=$((terminal_width - index_width - 6))
            if (( sizes )); then available=$((available - size_width - 2)); fi
            if (( available >= 12 && name_width + path_width > available )); then
                name_limit=$((available / 2))
                if (( name_width > name_limit )); then name_width=$name_limit; fi
                path_limit=$((available - name_width))
                if (( path_width > path_limit )); then path_width=$path_limit; fi
            fi
        fi
        printf '  %*s  %-*s  %s' "$index_width" '#' "$name_width" Name Path || return 1
        if (( sizes )); then printf '%*s  %*s' "$((path_width - 4))" '' "$size_width" Size || return 1; fi
        printf '\n' || return 1

        for i in "${!labels[@]}"; do
            index=$((i + 1))
            label=${labels[i]}
            shown_path=${shown_paths[i]}
            label_columns=${label_widths[i]}
            path_columns=${path_widths[i]}
            if (( label_columns > name_width )); then
                _pp_shorten "$label" "$name_width" label
                _pp_width "$label" label_columns
            fi
            if (( path_columns > path_width )); then
                _pp_shorten "$shown_path" "$path_width" shown_path
                _pp_width "$shown_path" path_columns
            fi
            if (( color )) && [[ $reset ]]; then
                if (( index % 2 )); then row_color=$'\e[36;40m'; else row_color=$'\e[30;106m'; fi
            fi
            if (( directories[i] )); then name_color=$bookmark_folder_color
            else name_color=$bookmark_file_color; fi
            printf '%s  %s%*d  %s%s%s%*s  %s%s' "$row_color" "$gray" "$index_width" "$index" \
                "$name_color" "$label" "$name_reset" "$((name_width - label_columns))" '' "$gray" "$shown_path" || return 1
            if (( sizes )); then
                printf '%*s  %*s' "$((path_width - path_columns))" '' "$size_width" "${shown_sizes[i]}" || return 1
            fi
            printf '%s\n' "$reset" || return 1
        done
    fi
    _pp_listing=("${listing[@]}")
    _pp_list_db=$db
    _asd_paths=("${paths[@]}")
    _asd_index_source=pp
    _pp_publish_index_vars
}

# Completion report for `pp run`, mirroring the PowerShell version:
# elapsed time, success/failure, and the snippet that ran. Printed
# to stderr only on a terminal, so piped output stays clean.
_pp_run_feedback() {
    local _pp_name=$1 _pp_path=$2 _pp_status=$3 _pp_elapsed_us=$4
    local _pp_secs _pp_line
    [[ -t 2 ]] || return 0
    printf -v _pp_secs '%d.%03d' \
        $((_pp_elapsed_us / 1000000)) $(((_pp_elapsed_us % 1000000) / 1000))
    printf 'Processing complete for command list [%s] in %ss !\n' \
        "$_pp_name" "$_pp_secs" >&2
    if (( _pp_status == 0 )); then
        printf '(1 Succeeded, 0 Failed / 1 processed)\n\n' >&2
        printf '🟢 #1 (%ss) >\n' "$_pp_secs" >&2
    else
        printf '(0 Succeeded, 1 Failed / 1 processed)\n\n' >&2
        printf '🔴 #1 (%ss, exit %d) >\n' "$_pp_secs" "$_pp_status" >&2
    fi
    while IFS= read -r _pp_line || [[ $_pp_line ]]; do
        printf '    %s\n' "$_pp_line" >&2
    done < "$_pp_path"
}

pp() {
    if [[ ${1-} == --update && $# == 1 ]]; then
        if declare -F _powerpath_update >/dev/null; then _powerpath_update pp; return; fi
        printf 'pp: run install.sh and reload Bash to enable updates\n' >&2
        return 1
    fi
    local action=${1:-ls} group=default name= new_name= path= db index offset arg path_index= command_text=
    local all=0 sizes=0 color=0 grouped=0 named=0 explicit_path=0 source_run=0
    local -a args=() records=()
    if (( $# )); then shift; fi
    case $action in
        -h|--help|help) _pp_usage; return 0 ;;
        task) _pp_task "$@"; return ;;
        add|ls|list|remove|rename|commands|run|show) ;;
        *) _pp_usage >&2; return 2 ;;
    esac

    if [[ ${XDG_DATA_HOME-} == /* ]]; then
        db=${XDG_DATA_HOME%/}/powerpath-bash/bookmarks
    else
        db=$_pp_checkout_store
    fi

    if [[ $action == commands || $action == run || $action == show ]]; then
        while (( $# )); do
            case $1 in
                -g)
                    _pp_command_name "${2-}" 'group names' || return
                    group=$2
                    shift 2 ;;
                --source)
                    if [[ $action != run ]]; then _pp_usage >&2; return 2; fi
                    source_run=1
                    shift ;;
                *) break ;;
            esac
        done
    fi
    case $action in
        commands)
            if (( $# != 0 )); then _pp_usage >&2; return 2; fi
            _pp_list_commands
            return ;;
        show)
            if (( $# != 1 )); then _pp_usage >&2; return 2; fi
            _pp_command_name "$1" || return
            path=$(_pp_command_directory "$group")/$1
            if [[ ! -f $path || ! -r $path || -L $path ]]; then
                _pp_error "unknown command bookmark: $1"
                return 1
            fi
            command cat -- "$path"
            return ;;
        run)
            if (( $# == 0 )); then _pp_usage >&2; return 2; fi
            _pp_command_name "$1" || return
            path=$(_pp_command_directory "$group")/$1
            if [[ ! -f $path || ! -r $path || -L $path ]]; then
                _pp_error "unknown command bookmark: $1"
                return 1
            fi
            local _pp_run_name=$1 _pp_run_path=$path _pp_run_status=0
            local _pp_run_start=0
            if [[ -v EPOCHREALTIME ]]; then
                _pp_run_start=${EPOCHREALTIME//[.,]/}
            fi
            shift
            if (( source_run )); then
                # Run in this shell, so exports and cd persist --
                # the PowerShell pp run behaviour for snippets
                # like setting proxy environment variables.
                source "$_pp_run_path" "$@" || _pp_run_status=$?
            else
                command bash -- "$_pp_run_path" "$@" || _pp_run_status=$?
            fi
            local _pp_run_elapsed=0
            if [[ -v EPOCHREALTIME ]]; then
                _pp_run_elapsed=$((${EPOCHREALTIME//[.,]/} - _pp_run_start))
            fi
            _pp_run_feedback "$_pp_run_name" "$_pp_run_path" \
                "$_pp_run_status" "$_pp_run_elapsed"
            if (( ! source_run )) && command grep -Eq \
                '(^|[;&|[:space:]])(export|unset|alias|unalias|cd|pushd|popd)([[:space:]]|$)' \
                -- "$_pp_run_path" 2>/dev/null; then
                printf 'note: %s ran in a child shell, so its export/cd/alias changes did not affect this session — use pp run --source %s to apply them here\n' \
                    "$_pp_run_name" "$_pp_run_name" >&2
            fi
            return "$_pp_run_status" ;;
    esac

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
            if [[ ${_asd_index_source-} == pp ]]; then
                _asd_paths[index]=''
                unset "a$index"
            fi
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
            -c)
                if [[ $action != add || -z ${1-} || -n $command_text ]]; then
                    _pp_usage >&2; return 2
                fi
                command_text=$1
                shift ;;
            -a) all=1 ;;
            -s) sizes=1 ;;
            --color) color=1 ;;
            -*) _pp_usage >&2; return 2 ;;
            *) args+=("$arg") ;;
        esac
    done
    if [[ $command_text ]]; then
        if [[ ! $name || $path_index ]] || (( all || sizes || color || explicit_path || ${#args[@]} )); then
            _pp_usage >&2; return 2
        fi
        _pp_command_name "$group" 'group names' || return
        _pp_save_command "$name" "$command_text"
        return
    fi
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
        # Shorthand: pp add INDEX NAME == pp add -i INDEX -N NAME, using
        # the latest asd/dsa -i/pp ls listing. A literal existing path
        # named like a number keeps its old meaning and wins.
        if [[ $path =~ ^[0-9]{1,9}$ ]] && (( ! explicit_path )) &&
            [[ ! -e $path && ! -L $path ]]; then
            path_index=$((10#$path))
            path=${_asd_paths[path_index]-}
            if (( path_index == 0 )) || [[ -z $path ]]; then
                _pp_error 'index is unavailable. Run asd, dsa -i, or pp ls first.'
                return 1
            fi
            explicit_path=1
        fi
    elif (( ${#args[@]} == 1 )); then
        if [[ -z ${args[0]} ]]; then _pp_usage >&2; return 2; fi
        if (( explicit_path )); then
            name=${args[0]}; named=1
        elif (( named )) && [[ ${args[0]} =~ ^[0-9]{1,9}$ ]] &&
            [[ ! -e ${args[0]} && ! -L ${args[0]} ]]; then
            # pp add INDEX -N NAME, same shorthand as pp add INDEX NAME.
            path_index=$((10#${args[0]}))
            path=${_asd_paths[path_index]-}
            if (( path_index == 0 )) || [[ -z $path ]]; then
                _pp_error 'index is unavailable. Run asd, dsa -i, or pp ls first.'
                return 1
            fi
            explicit_path=1
        else
            path=${args[0]}
            if (( ! named )) && [[ $path != */* && ! -e $path && ! -L $path ]]; then
                name=$path; named=1; path=$PWD
            fi
        fi
    fi
    path=${path:-$PWD}
    # Bookmarks/listings from Git Bash vs WSL use /c/... vs /mnt/c/...;
    # translate to this environment's form when asd provides the helper.
    if declare -F _asd_translate_path >/dev/null; then
        path=$(_asd_translate_path "$path")
    fi
    if [[ ! -d $path && ! -f $path ]] ||
        ! IFS= read -r -d '' path < <(command realpath -esz -- "$path"); then
        _pp_error "expected an existing file or directory. Use -N to name the current directory."
        return 1
    fi
    if (( ! named )); then name=${path##*/}; name=${name:-/}; fi
    _pp_write
}
