# Source this file in Bash. asd must run in the shell it navigates.
case ${BASH_SOURCE[0]} in
    /*) _asd_source=${BASH_SOURCE[0]} ;;
    *) _asd_source=$PWD/${BASH_SOURCE[0]} ;;
esac

if ! declare -p _asd_paths >/dev/null 2>&1; then declare -ag _asd_paths=(''); fi
if ! declare -p _asd_history >/dev/null 2>&1; then declare -ag _asd_history=(''); fi

_asd_usage() {
    printf '%s\n' 'Usage: asd [OPTIONS] [DIRECTORY | INDEX | -]' 'Run asd --help for options and examples.'
}

_asd_help() {
    cat <<'HELP'
Usage
  asd [OPTIONS] [DIRECTORY | INDEX | -]
  asd [OPTIONS] -- DIRECTORY

List a directory as numbered entries. With no target, list the current
directory. A directory target changes the current shell's directory.
By default only entries modified in the last 18 hours are shown;
--all shows every entry.

Navigation
  INDEX          Enter the directory or open the file at that number.
                 Uses the latest numbered listing from asd, dsa -i, or pp ls.
  -              Return to the previous directory in asd history.
  $aINDEX        Path of entry INDEX from the latest listing, usable by
                 any command: rm "$a3" (quote it; names may have spaces).
  -- DIRECTORY   Treat DIRECTORY as a literal path, even if it looks like
                 an index or an option.

Listing options
  -c INDEX|PATH  Copy the file or folder at INDEX, or at PATH, to
                 the clipboard (paste into Explorer/Finder/file
                 manager): asd -c 3, asd -c ./file.txt
  -cp INDEX|PATH Copy the path itself as text instead:
                 asd -cp 3, asd -cp ./file.txt
  -a             Include dot-prefixed entries for this listing.
  --all, -all    Show all entries, not only those modified in the
                 last 18 hours (the default).
  --recent MINUTES
                 Widen (or narrow) the window: show entries modified
                 in the last MINUTES minutes, e.g. --recent 2880
                 for two days, --recent 60 for the last hour.
  -f, --full     Show full names, arranged in ls-style variable-width
                 columns using the whole terminal width.
  -is PATTERN    Show only entries whose name matches PATTERN, e.g.
                 -is '*.md' (quote it), -is .md, or -is md. Repeat to
                 isolate several types, or pass a comma list:
                 -is '*.md,*.py'. Matching is case-insensitive.
                 '-is bin' isolates binaries: exe/dll/so/dylib/bin
                 plus extensionless executable files (Linux/macOS).
  -mf NAME [SECONDS [DEPTH]]
                 Find files named NAME or NAME.<ext> (case-sensitive
                 stem, so -mf README finds README.md) in the
                 current directory, modified within SECONDS (0 or
                 omitted = any age), searching DEPTH levels down
                 (0 or omitted = current directory only). Newest
                 first, numbered like a listing: asd -mf README.md 30 2
                 A NAME with glob characters matches as a pattern:
                 asd -mf '*1f767*' 0 3 finds names containing 1f767.
  -mfd NAME [SECONDS [DEPTH]]
                 Same, for folders: asd -mfd docs 60 1
  -df 0|1        Hide or show files. This setting persists across sessions.
  -dd 0|1        Hide or show directories. This setting persists across sessions.
  -sort MODE     Change the sort order for this listing.
  -s             Show entry sizes and the current folder's apparent size.
  --lines        Show file newline counts as L<number>, like wc -l.
  -h, --help     Show this help.
  --update       Update and reload asd from the latest release.

Sort modes
  n / nd         Name ascending / descending
  dm / dmd       Modified time oldest / newest first (default is dmd)
  la / lad       Access time oldest / newest first
  dc / dcd       Creation time oldest / newest first, where available
  s              Apparent size, largest first
  t              Directories first, then files by extension

Examples
  asd ..
  asd 3
  asd -c 3
  asd -c ./file.txt
  asd -cp 3
  asd -- 3
  asd -a -sort n ./project
  asd -f
  asd -is '*.md'
  asd -s --lines
  asd -df 1 -dd 1

Terminal listings use columns. Set NO_COLOR=1 for plain terminal output.
Redirected listings use one entry per line without color.
File and folder colors come from ~/.config/powerpath-bash/colors.conf
(file=green, folder=bold green); see the README Colors section.
HELP
}

# File, folder and bookmark colors are shared by asd, dsa and pp through
# ${XDG_CONFIG_HOME:-~/.config}/powerpath-bash/colors.conf, for example:
#   file=green
#   folder=bold green
#   bookmark=bold green
# Each component carries its own copy of this loader because components
# update independently. Invalid lines are ignored, keeping the default.
_asd_color_style() {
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
_asd_load_colors() {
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
                if _asd_color_style "$value" style; then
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
_asd_publish_index_vars() {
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

_asd_du_bytes() {
    local raw
    raw=$(command du -sb -- "$1") || return 1
    printf '%s' "${raw%%$'\t'*}"
}

# -is PATTERN isolates entries whose name matches a glob, case-insensitively:
# '*.md', '.md' and 'md' all mean Markdown files. A dotted word without
# glob characters ('README.md') matches that exact name. Repeat -is to
# isolate several types. '-is bin' is special: binary artifacts by
# extension (exe, dll, so, dylib, bin) plus extensionless executable
# files, which is how Linux/macOS binaries appear. Patterns live in
# the caller's isolate_patterns.
_asd_isolate_add() {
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

_asd_isolate_match() {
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

# Split newline-framed output into an array without mapfile: reading a
# pipe with mapfile costs ~45ms per 1000 lines here (byte-at-a-time),
# while capture + word splitting is a few ms. Only for data whose lines
# are known non-empty and newline-free (timestamps, rank records) --
# never raw filenames. Globbing is disabled during the split.
_asd_split_lines() {
    local IFS=$'\n' restore_glob=0
    local -n _asd_split_out=$2
    case $- in *f*) restore_glob=1 ;; esac
    set -f
    _asd_split_out=($1)
    if (( ! restore_glob )); then set +f; fi
}

# Fill timestamps[start..start+count) with one stat process. A failed
# batch (e.g. one broken symlink) splits in half and retries, so a single
# bad entry cannot force per-item stat spawns for the whole directory.
# Uses the caller's paths/timestamps arrays (Bash dynamic scoping).
_asd_rank_stat() {
    local fmt=$1 start=$2 count=$3 half j data
    local -a chunk=()
    data=$(TZ=UTC0 command stat -L -c "$fmt" -- "${paths[@]:start:count}" 2>/dev/null)
    _asd_split_lines "$data" chunk
    if (( ${#chunk[@]} == count )); then
        for ((j = 0; j < count; j++)); do timestamps[start + j]=${chunk[j]}; done
        return 0
    fi
    if (( count == 1 )); then
        timestamps[start]=$(TZ=UTC0 command stat -L -c "$fmt" -- "${paths[start]}" 2>/dev/null) ||
            timestamps[start]=
        return 0
    fi
    half=$((count / 2))
    _asd_rank_stat "$fmt" "$start" "$half"
    _asd_rank_stat "$fmt" "$((start + half))" "$((count - half))"
}

# We sort only metadata and positions, never raw filenames, so rank
# records are safely newline-framed whatever the names contain.
_asd_rank() (
    set -o pipefail
    local mode=$1 i=0 item key= fmt= missing ext hex j byte
    local sort_key=-k2,2 start length jcount reverse=0 numeric=0
    local -a paths=() timestamps=() missings=() keys=() order=() stat_index=() stat_times=()
    shift
    case $mode in
        dm) fmt=%y ;; dmd) fmt=%y; sort_key=-k2,2r; reverse=1 ;;
        la) fmt=%x ;; lad) fmt=%x; sort_key=-k2,2r; reverse=1 ;;
        dc) fmt=%w ;; dcd) fmt=%w; sort_key=-k2,2r; reverse=1 ;;
        s) sort_key=-k2,2nr; reverse=1; numeric=1 ;;
    esac
    if [[ -n $fmt || $mode == s ]]; then
        # Broken symlinks and loops have no target to stat; leave their
        # timestamp empty (listed last) instead of failing whole batches.
        i=0
        for item in "$@"; do
            timestamps+=('')
            if [[ -e ./$item ]]; then
                paths+=("./$item")
                stat_index+=("$i")
            fi
            i=$((i + 1))
        done
        i=0
        # Batch by command-line length, not count: spawning stat is the
        # expensive part, especially in Git Bash, but Windows command
        # lines must stay well under the ~32k limit.
        stat_times=("${timestamps[@]}")
        timestamps=()
        start=0
        while (( start < ${#paths[@]} )); do
            length=0 jcount=0
            while (( start + jcount < ${#paths[@]} )); do
                if (( jcount && length + ${#paths[start + jcount]} + 3 > 6000 )); then break; fi
                length=$((length + ${#paths[start + jcount]} + 3))
                jcount=$((jcount + 1))
            done
            _asd_rank_stat "${fmt:-%s}" "$start" "$jcount"
            start=$((start + jcount))
        done
        for ((j = 0; j < ${#paths[@]}; j++)); do
            stat_times[stat_index[j]]=${timestamps[j]}
        done
        timestamps=("${stat_times[@]}")
    fi
    for item in "$@"; do
        missing=0; key=
        case $mode in
            s)
                if [[ -d ./$item && ! -L ./$item ]]; then
                    key=$(_asd_du_bytes "./$item" 2>/dev/null) || key=
                else
                    key=${timestamps[i]}
                fi ;;
            t)
                if [[ ! -d ./$item ]]; then
                    missing=1
                    if [[ $item == *.* && -n ${item%.*} ]]; then
                        ext=${item##*.}; ext=${ext,,}; hex=
                        for ((j=0; j<${#ext}; j++)); do
                            printf -v byte '%02x' "'${ext:j:1}"
                            hex+=$byte
                        done
                        key=$hex
                    fi
                fi ;;
            *)
                key=${timestamps[i]} ;;
        esac
        if [[ $mode != t && ( -z $key || $key == - ) ]]; then missing=1; key=0; fi
        missings+=("$missing")
        keys+=("$key")
        i=$((i+1))
    done
    if (( ${#keys[@]} <= 64 )); then
        # Insertion sort in Bash: spawning sort costs more than this for
        # small listings, especially in Git Bash. Stable, like sort -s.
        local cur prev
        for ((i = 0; i < ${#keys[@]}; i++)); do
            cur=$i
            j=$((i - 1))
            while (( j >= 0 )); do
                prev=${order[j]}
                if (( missings[prev] < missings[cur] )); then break; fi
                if (( missings[prev] == missings[cur] )); then
                    if (( numeric )); then
                        if (( keys[prev] >= keys[cur] )); then break; fi
                    elif (( reverse )); then
                        if [[ ! ${keys[prev]} < ${keys[cur]} ]]; then break; fi
                    else
                        if [[ ! ${keys[prev]} > ${keys[cur]} ]]; then break; fi
                    fi
                fi
                order[j + 1]=$prev
                j=$((j - 1))
            done
            order[j + 1]=$cur
        done
        for i in "${order[@]}"; do
            printf '%d\t%s\t%d\n' "${missings[i]}" "${keys[i]}" "$i"
        done
    else
        for ((i = 0; i < ${#keys[@]}; i++)); do
            printf '%d\t%s\t%d\n' "${missings[i]}" "${keys[i]}" "$i"
        done | LC_ALL=C command sort -s -t $'\t' -k1,1n "$sort_key"
    fi
)

# The first record is the optional size; the last empty record confirms
# collection completed. An incomplete read cannot overwrite shell state.
_asd_read_directory() (
    set -o pipefail
    local LC_ALL=C CDPATH=
    local dest=$1 hidden=$2 files=$3 dirs=$4 mode=$5 sizes=$6
    local -a names=() ranked=() all=() found=() find_args=()
    local item record i size= missing_time=0 data find_fmt= find_key=
    unset GLOBIGNORE GLOBSORT || return 1
    set +f
    shopt -u dotglob failglob nocaseglob
    shopt -s nullglob
    if (( hidden )); then shopt -s dotglob; fi
    builtin cd -- "$dest" >/dev/null || return 1
    [[ -r . && -x . ]] || return 1
    all=(*)
    case $mode in
        dm) find_fmt='0\t%T@\t%f\0'; find_key=-k2,2n ;;
        dmd) find_fmt='0\t%T@\t%f\0'; find_key=-k2,2nr ;;
        la) find_fmt='0\t%A@\t%f\0'; find_key=-k2,2n ;;
        lad) find_fmt='0\t%A@\t%f\0'; find_key=-k2,2nr ;;
    esac
    if [[ -n $find_fmt ]] && (( ${#all[@]} > 64 )); then
        # Large timestamp-sorted listing: one find process emits
        # missing-flag, epoch time and name per entry; sort orders them
        # (name breaks ties, matching glob order) and cut strips the
        # metadata, leaving NUL-framed names. cut is GNU coreutils like
        # stat/sort (sed -z is not); where GNU find -printf is missing
        # (e.g. BusyBox) the pipeline fails quietly and falls back below.
        # Broken symlinks are the -type l entries under -L and sort last,
        # as with stat -L.
        # Output is buffered and sentinel-checked: if find fails (e.g.
        # a symlink loop), fall through to the glob+stat path below.
        find_args=(-L . -maxdepth 1 -mindepth 1)
        if (( ! hidden )); then find_args+=('!' -name '.*'); fi
        if (( dirs && ! files )); then find_args+=(-type d); fi
        if (( files && ! dirs )); then find_args+=('!' -type d); fi
        mapfile -d '' -t found < <(
            command find "${find_args[@]}" \
                \( \( -type l -printf '1\t0\t%f\0' \) -o \( -printf "$find_fmt" \) \) 2>/dev/null |
                LC_ALL=C command sort -z -t $'\t' -k1,1n "$find_key" -k3 |
                command cut -z -f3- 2>/dev/null &&
                printf '\0'
        )
        if (( ${#found[@]} )) && [[ ${found[${#found[@]}-1]} == '' ]]; then
            unset 'found[${#found[@]}-1]'
            if (( sizes )); then size=$(_asd_du_bytes . 2>/dev/null) || size=?; fi
            printf '%s\0' "$size" || return 1
            if (( ${#found[@]} )); then printf '%s\0' "${found[@]}" || return 1; fi
            printf '\0'
            return 0
        fi
    fi
    for item in "${all[@]}"; do
        if [[ -d ./$item ]]; then
            if (( dirs )); then names+=("$item"); fi
        elif (( files )); then names+=("$item")
        fi
    done
    if (( sizes )); then size=$(_asd_du_bytes . 2>/dev/null) || size=?; fi
    printf '%s\0' "$size" || return 1
    if (( ${#names[@]} )); then
        case $mode in
            n) printf '%s\0' "${names[@]}" || return 1 ;;
            nd) for ((i=${#names[@]}-1; i>=0; i--)); do printf '%s\0' "${names[i]}" || return 1; done ;;
            *)
                data=$(_asd_rank "$mode" "${names[@]}") || return 1
                _asd_split_lines "$data" ranked
                if (( ${#ranked[@]} != ${#names[@]} )); then return 1; fi
                for record in "${ranked[@]}"; do
                    i=${record##*$'\t'}
                    printf '%s\0' "${names[i]}" || return 1
                    if [[ $mode == dc || $mode == dcd ]] && [[ $record == $'1\t'* ]]; then missing_time=1; fi
                done
                if (( missing_time )); then printf 'asd: creation time unavailable for some entries; listed last\n' >&2; fi ;;
        esac
    fi
    printf '\0'
)

_asd_save_filters() (
    local file=$1 files=$2 dirs=$3 temp=
    [[ ! -L $file && ( ! -e $file || -f $file ) ]] || return 1
    umask 077
    mkdir -p -- "${file%/*}" || return 1
    temp=$(mktemp "$file.XXXXXX") || return 1
    trap 'rm -f -- "$temp"' EXIT
    printf 'files=%s\ndirectories=%s\n' "$files" "$dirs" > "$temp" &&
        mv -f -- "$temp" "$file"
)

# Bookmarks shared between Git Bash and WSL store paths in the other
# environment's form (/c/Users/... vs /mnt/c/Users/...). Translate a
# nonexistent path to this environment's form so asd INDEX still works.
_asd_translate_path() {
    local path=$1
    if [[ -e $path || -L $path ]]; then printf '%s' "$path"; return; fi
    if [[ -n ${WSL_DISTRO_NAME-}${WSL_INTEROP-} && $path =~ ^/([a-zA-Z])/(.*)$ ]]; then
        printf '/mnt/%s/%s' "${BASH_REMATCH[1],,}" "${BASH_REMATCH[2]}"
    elif [[ $OSTYPE == msys* || $OSTYPE == cygwin* ]] && [[ $path =~ ^/mnt/([a-zA-Z])/(.*)$ ]]; then
        printf '/%s/%s' "${BASH_REMATCH[1],,}" "${BASH_REMATCH[2]}"
    else
        printf '%s' "$path"
    fi
}

_asd_open_file() {
    local file=$1 win
    case $OSTYPE in
        msys*|cygwin*)
            win=$(command cygpath -aw "$file") || return 1
            POWERPATH_ASD_OPEN_PATH=$win command powershell.exe -NoProfile -NonInteractive -Command \
                'try { Invoke-Item -LiteralPath $env:POWERPATH_ASD_OPEN_PATH -ErrorAction Stop } catch { Write-Error $_; exit 1 }' ;;
        darwin*) command open "$file" ;;
        *)
            if [[ -n ${WSL_DISTRO_NAME-}${WSL_INTEROP-} ]]; then
                # WSL: open with the Windows default application, like
                # PowerShell. wslview (wslu) is not always installed and
                # xdg-open usually is not either, so fall back to
                # powershell.exe Invoke-Item with the Windows path.
                if command -v wslview >/dev/null; then
                    command wslview "$file"
                elif command -v wslpath >/dev/null && command -v powershell.exe >/dev/null; then
                    win=$(command wslpath -aw "$file") || return 1
                    # WSL only forwards environment variables named in
                    # WSLENV to Windows processes.
                    WSLENV="POWERPATH_ASD_OPEN_PATH${WSLENV:+:$WSLENV}" \
                    POWERPATH_ASD_OPEN_PATH=$win command powershell.exe -NoProfile -NonInteractive -Command \
                        'try { Invoke-Item -LiteralPath $env:POWERPATH_ASD_OPEN_PATH -ErrorAction Stop } catch { Write-Error $_; exit 1 }'
                elif command -v explorer.exe >/dev/null; then
                    # explorer.exe exits nonzero even on success.
                    command explorer.exe "$(command wslpath -aw "$file" 2>/dev/null || printf '%s' "$file")" || true
                else
                    command xdg-open "$file"
                fi
            else
                command xdg-open "$file"
            fi ;;
    esac
}

# Copy a file or folder itself to the system clipboard (paste into
# Explorer/Finder/file manager), detecting the platform clipboard tool.
_asd_copy_to_clipboard() {
    local path=$1 win uri byte i char
    case $OSTYPE in
        msys*|cygwin*)
            win=$(command cygpath -aw "$path") || return 1
            POWERPATH_ASD_COPY_PATH=$win command powershell.exe -NoProfile -NonInteractive -STA -Command \
                'try { Add-Type -AssemblyName System.Windows.Forms; $f = New-Object System.Collections.Specialized.StringCollection; [void]$f.Add($env:POWERPATH_ASD_COPY_PATH); [System.Windows.Forms.Clipboard]::SetFileDropList($f) } catch { Write-Error $_; exit 1 }'
            return ;;
        darwin*)
            POWERPATH_ASD_COPY_PATH=$path command osascript \
                -e 'set the clipboard to POSIX file (system attribute "POWERPATH_ASD_COPY_PATH")' >/dev/null
            return ;;
    esac
    if [[ -n ${WSL_DISTRO_NAME-}${WSL_INTEROP-} ]] && command -v powershell.exe >/dev/null; then
        win=$(command wslpath -aw "$path") || return 1
        WSLENV="POWERPATH_ASD_COPY_PATH${WSLENV:+:$WSLENV}" \
        POWERPATH_ASD_COPY_PATH=$win command powershell.exe -NoProfile -NonInteractive -STA -Command \
            'try { Add-Type -AssemblyName System.Windows.Forms; $f = New-Object System.Collections.Specialized.StringCollection; [void]$f.Add($env:POWERPATH_ASD_COPY_PATH); [System.Windows.Forms.Clipboard]::SetFileDropList($f) } catch { Write-Error $_; exit 1 }'
        return
    fi
    # Linux: text/uri-list with a percent-encoded file:// URI.
    uri=file://
    local LC_ALL=C
    for ((i=0; i<${#path}; i++)); do
        char=${path:i:1}
        case $char in
            [A-Za-z0-9/._~-]) uri+=$char ;;
            *) printf -v byte '%%%02X' "'$char"; uri+=$byte ;;
        esac
    done
    if [[ -n ${WAYLAND_DISPLAY-} ]] && command -v wl-copy >/dev/null; then
        printf '%s\r\n' "$uri" | command wl-copy --type text/uri-list
    elif command -v xclip >/dev/null; then
        printf '%s\r\n' "$uri" | command xclip -selection clipboard -t text/uri-list
    elif command -v xsel >/dev/null; then
        printf '%s\r\n' "$uri" | command xsel --clipboard --input
    else
        printf 'asd: no clipboard tool found (install wl-copy or xclip)\n' >&2
        return 1
    fi
}

# Copy a path as plain text to the clipboard (paste into a shell,
# editor, or address bar). Native path form on Windows/WSL.
_asd_copy_path_text() {
    local path=$1 win
    case $OSTYPE in
        msys*|cygwin*)
            win=$(command cygpath -aw "$path") || return 1
            POWERPATH_ASD_COPY_PATH=$win command powershell.exe -NoProfile -NonInteractive -STA -Command \
                'try { Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.Clipboard]::SetText($env:POWERPATH_ASD_COPY_PATH) } catch { Write-Error $_; exit 1 }'
            return ;;
        darwin*)
            printf '%s' "$path" | command pbcopy
            return ;;
    esac
    if [[ -n ${WSL_DISTRO_NAME-}${WSL_INTEROP-} ]] && command -v powershell.exe >/dev/null; then
        win=$(command wslpath -aw "$path") || return 1
        WSLENV="POWERPATH_ASD_COPY_PATH${WSLENV:+:$WSLENV}" \
        POWERPATH_ASD_COPY_PATH=$win command powershell.exe -NoProfile -NonInteractive -STA -Command \
            'try { Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.Clipboard]::SetText($env:POWERPATH_ASD_COPY_PATH) } catch { Write-Error $_; exit 1 }'
        return
    fi
    if [[ -n ${WAYLAND_DISPLAY-} ]] && command -v wl-copy >/dev/null; then
        printf '%s' "$path" | command wl-copy
    elif command -v xclip >/dev/null; then
        printf '%s' "$path" | command xclip -selection clipboard
    elif command -v xsel >/dev/null; then
        printf '%s' "$path" | command xsel --clipboard --input
    else
        printf 'asd: no clipboard tool found (install wl-copy or xclip)\n' >&2
        return 1
    fi
}

_asd_pad='                    '

# Display width without spawning wc per name (that dominated listings
# with CJK filenames, especially in Git Bash). Wide ranges follow the
# usual wcwidth table; combining and zero-_vw_width marks count as 0.
_asd_visual_width() {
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

# Uses the caller's cell_lengths array when it matches the cell count
# (asd measures each name once while building cells). Otherwise strips
# ANSI color sequences generically -- any colors.conf value, not just
# the defaults -- and measures what remains.
_asd_print_columns() {
    local columns=$1 slot=$2
    shift 2
    local count=$# rows row i cell visible rest cells_wide
    local -a cells=("$@") lengths=()
    if (( count == 0 )); then return 0; fi
    rows=$(((count + columns - 1) / columns))
    if declare -p cell_lengths >/dev/null 2>&1 && (( ${#cell_lengths[@]} == count )); then
        lengths=("${cell_lengths[@]}")
        if (( columns > 1 )); then
            for cells_wide in "${lengths[@]}"; do
                if (( cells_wide > slot )); then return 1; fi
            done
        fi
    else
        for cell in "$@"; do
            visible=$cell
            while [[ $visible == *$'\e['* ]]; do
                rest=${visible#*$'\e['}
                visible=${visible%%$'\e['*}${rest#*m}
            done
            _asd_visual_width "$visible" cells_wide
            if (( columns > 1 && cells_wide > slot )); then return 1; fi
            lengths+=("$cells_wide")
        done
    fi
    for ((row=0; row<rows; row++)); do
        for ((i=row; i<count; i+=rows)); do
            printf '%s' "${cells[i]}"
            if (( i + rows < count )); then
                printf '%*s' "$((slot - lengths[i]))" ''
            fi
        done
        printf '\n'
    done
}

# ls-style layout for -f: full names, as many variable-width columns as
# fit the terminal, filled top to bottom. Uses the caller's
# cell_lengths; falls back to measuring stripped cells like
# _asd_print_columns when they do not match.
_asd_print_full_columns() {
    local width=$1
    shift
    local count=$# cols rows actual row col i total min_len len
    local cell visible rest cells_wide
    local -a cells=("$@") lengths=() col_widths=()
    if (( count == 0 )); then return 0; fi
    if declare -p cell_lengths >/dev/null 2>&1 && (( ${#cell_lengths[@]} == count )); then
        lengths=("${cell_lengths[@]}")
    else
        for cell in "$@"; do
            visible=$cell
            while [[ $visible == *$'\e['* ]]; do
                rest=${visible#*$'\e['}
                visible=${visible%%$'\e['*}${rest#*m}
            done
            _asd_visual_width "$visible" cells_wide
            lengths+=("$cells_wide")
        done
    fi
    if [[ ! $width =~ ^[1-9][0-9]*$ ]]; then width=0; fi
    min_len=${lengths[0]}
    for len in "${lengths[@]}"; do
        if (( len < min_len )); then min_len=$len; fi
    done
    cols=$count
    if (( width > 0 )); then
        cols=$(((width + 2) / (min_len + 2)))
        if (( cols > count )); then cols=$count; fi
        if (( cols < 1 )); then cols=1; fi
    else
        cols=1
    fi
    while (( cols > 1 )); do
        rows=$(((count + cols - 1) / cols))
        actual=$(((count + rows - 1) / rows))
        col_widths=()
        total=0
        for ((col = 0; col < actual; col++)); do
            len=0
            for ((row = 0; row < rows; row++)); do
                i=$((col * rows + row))
                if (( i < count && lengths[i] > len )); then len=${lengths[i]}; fi
            done
            col_widths+=("$len")
            total=$((total + len))
        done
        total=$((total + 2 * (actual - 1)))
        if (( total <= width )); then break; fi
        cols=$((cols - 1))
    done
    if (( cols == 1 )); then
        rows=$count
        actual=1
        col_widths=("${lengths[0]}")
    fi
    for ((row = 0; row < rows; row++)); do
        for ((col = 0; col < actual; col++)); do
            i=$((col * rows + row))
            if (( i >= count )); then break; fi
            printf '%s' "${cells[i]}"
            if (( col + 1 < actual && i + rows < count )); then
                printf '%*s' "$((col_widths[col] - lengths[i] + 2))" ''
            fi
        done
        printf '\n'
    done
}

# Exact-name search: asd -mf NAME [SECONDS [DEPTH]] for files,
# -mfd for folders. Case-sensitive basename match under the current
# directory; SECONDS keeps only entries modified within that many
# seconds (0 or omitted = any age), DEPTH searches that many levels
# down (0 or omitted = current directory only). Results are a
# numbered listing, newest first, so asd INDEX and $aINDEX work.
_asd_match_search() {
    local kind=$1 name=${2-} seconds=${3:-0} depth=${4:-0}
    local type=f label=file
    if [[ $kind == -mfd ]]; then type=d; label=folder; fi
    if [[ -z $name || $name == */* ]]; then
        printf 'asd: %s expects an exact %s name, e.g. asd %s README.md 30 2\n' \
            "$kind" "$label" "$kind" >&2
        return 2
    fi
    if [[ $seconds == *[!0-9]* || $depth == *[!0-9]* ]]; then
        printf 'asd: %s seconds and depth must be whole numbers, e.g. asd %s %s 30 2\n' \
            "$kind" "$kind" "$name" >&2
        return 2
    fi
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
    local -a find_args=(. -maxdepth $((depth + 1))
        -name .git -type d -prune -o
        "${name_args[@]}")
    find_args+=(-print0)
    local -a found=() records=()
    mapfile -d '' -t found < <(command find "${find_args[@]}" 2>/dev/null)
    # Age and ordering from stat (GNU coreutils is a stated
    # requirement); find -printf/-newermt are not portable to
    # BusyBox find. Matches are few, so per-match stat is fine.
    local now mtime found_path
    printf -v now '%(%s)T' -1
    for found_path in "${found[@]}"; do
        if [[ $type == f ]]; then
            [[ -f $found_path ]] || continue
        else
            [[ -d $found_path ]] || continue
        fi
        mtime=$(command stat -c %Y -- "$found_path" 2>/dev/null) || continue
        if (( seconds > 0 && now - mtime > seconds )); then continue; fi
        records+=("$mtime"$'\t'"$found_path")
    done
    # Insertion sort, newest first, path breaks ties; in Bash so
    # newline-bearing names survive (matches are few).
    local -a sorted=()
    local record inserted
    for record in "${records[@]}"; do
        inserted=0
        local -a next_sorted=()
        for found_path in "${sorted[@]}"; do
            if (( ! inserted )) && { (( ${record%%$'\t'*} > ${found_path%%$'\t'*} )) ||
                { (( ${record%%$'\t'*} == ${found_path%%$'\t'*} )) &&
                  [[ ${record#*$'\t'} < ${found_path#*$'\t'} ]]; }; }; then
                next_sorted+=("$record")
                inserted=1
            fi
            next_sorted+=("$found_path")
        done
        if (( ! inserted )); then next_sorted+=("$record"); fi
        sorted=("${next_sorted[@]}")
    done
    records=("${sorted[@]}")
    _asd_paths=('')
    _asd_index_source=asd
    local base=${PWD%/} record rel age i=0
    local file_color= folder_color= index_color= gray= reset= color=
    if [[ -t 1 && ${TERM-} != dumb && -z ${NO_COLOR-} ]]; then
        file_color=$'\e[32m'
        folder_color=$'\e[1;32m'
        _asd_load_colors
        index_color=$'\e[36m'
        gray=$'\e[90m'
        reset=$'\e[0m'
    fi
    if [[ $type == d ]]; then color=$folder_color; else color=$file_color; fi
    if (( ${#records[@]} == 0 )); then
        _asd_publish_index_vars
        printf '  (empty)\n'
        return 0
    fi
    for record in "${records[@]}"; do
        rel=${record#*$'\t'}
        rel=${rel#./}
        age=$((now - ${record%%$'\t'*}))
        if (( age < 0 )); then age=0; fi
        i=$((i + 1))
        _asd_paths+=("$base/$rel")
        if [[ $rel == *[[:cntrl:]]* ]]; then printf -v rel '%q' "$rel"; fi
        printf '  %s%d%s  %s%s%s%s  %s(%ds ago)%s\n' \
            "$index_color" "$i" "$reset" "$color" "$rel" \
            "$([[ $type == d ]] && printf /)" "$reset" \
            "$gray" "$age" "$reset"
    done
    _asd_publish_index_vars
}

asd() {
    if [[ ${1-} == -mf || ${1-} == -mfd ]]; then
        if (( $# > 4 )); then
            printf 'asd: usage: asd %s NAME [SECONDS [DEPTH]]\n' "$1" >&2
            return 2
        fi
        _asd_match_search "$@"
        return
    fi
    if [[ ${1-} == --update && $# == 1 ]]; then
        if declare -F _powerpath_update >/dev/null; then _powerpath_update asd; return; fi
        printf 'asd: run install.sh and reload Bash to enable updates\n' >&2
        return 1
    fi
    local target=. destination index previous=$PWD action=move have_target=0 literal=0
    local entry suffix base end i history_count size= key value config= cell width= pattern ext
    local bytes lines metrics_label metrics_module file_color= folder_color= gray= reset= entry_color
    local terminal=0 columns=1 slot=0 index_width index_color= display_name name_limit name_width folder_count=0
    local show_hidden=0 show_all=0 show_minutes=1080 hidden_old=0 show_size=0 show_lines=0 copy_mode=0 copy_path=0 full=0 sort_mode=dmd files=1 dirs=1 files_option= dirs_option=
    local CDPATH=
    local -a entries=() records=() cells=() cell_lengths=() measurements=() isolate_patterns=() filtered=()

    while (( $# )); do
        case $1 in
            --)
                shift
                if (( have_target || $# != 1 )); then _asd_usage >&2; return 2; fi
                target=$1; literal=1; break ;;
            -h|--help) _asd_help; return ;;
            -a) show_hidden=1 ;;
            --all|-all) show_all=1 ;;
            --recent)
                case ${2-} in
                    ''|*[!0-9]*|0) printf 'asd: --recent expects minutes, e.g. --recent 2880\n' >&2; return 2 ;;
                    *) show_minutes=$2 ;;
                esac
                shift ;;
            -f|--full) full=1 ;;
            -is)
                if [[ -z ${2-} ]]; then
                    printf 'asd: -is expects a pattern, e.g. -is %s\n' "'*.md'" >&2
                    return 2
                fi
                pattern=$2
                ext=${pattern##*.}
                if [[ $pattern != *[*?[]* && $pattern == *.* && -e $pattern &&
                      -n ${3-} && -e ${3-} && ${3,,} == *."${ext,,}" ]]; then
                    # Unquoted -is *.md: the shell expanded the glob into
                    # filenames. Isolate that extension and consume them.
                    isolate_patterns+=("*.${ext,,}")
                    shift 2
                    while (( $# )) && [[ -e $1 && ${1,,} == *."${ext,,}" ]]; do shift; done
                    continue
                fi
                if ! _asd_isolate_add "$pattern"; then
                    printf 'asd: -is expects a pattern, e.g. -is %s\n' "'*.md,*.py'" >&2
                    return 2
                fi
                shift 2
                continue ;;
            -c) copy_mode=1 ;;
            -cp|--copy-path) copy_mode=1; copy_path=1 ;;
            -s) show_size=1 ;;
            --lines) show_lines=1 ;;
            -df|-dd)
                if [[ ${2-} != 0 && ${2-} != 1 ]]; then
                    printf 'asd: %s expects 0 or 1\n' "$1" >&2; return 2
                fi
                if [[ $1 == -df ]]; then files_option=$2; else dirs_option=$2; fi
                shift ;;
            -sort)
                case ${2-} in
                    n|nd|dm|dmd|la|lad|dc|dcd|s|t) sort_mode=$2 ;;
                    *) printf 'asd: invalid sort mode: %q\n' "${2-}" >&2; return 2 ;;
                esac
                shift ;;
            -) if (( have_target )); then _asd_usage >&2; return 2; fi; target=$1; have_target=1 ;;
            -*) printf 'asd: unknown option %q (use -- for a literal path)\n' "$1" >&2; return 2 ;;
            *) if (( have_target )); then _asd_usage >&2; return 2; fi; target=$1; have_target=1 ;;
        esac
        shift
    done

    if (( copy_mode && ! have_target )); then
        printf 'asd: -c expects an INDEX or a path, e.g. asd -c 1 or asd -c ./file.txt\n' >&2
        return 2
    fi

    if [[ ${XDG_CONFIG_HOME-} == /* ]]; then
        config=$XDG_CONFIG_HOME/powerpath-bash/asd.conf
    elif [[ ${HOME-} == /* ]]; then
        config=$HOME/.config/powerpath-bash/asd.conf
    fi
    if [[ -n $config && -f $config && -r $config ]]; then
        while IFS='=' read -r key value || [[ -n $key ]]; do
            case $key/$value in
                files/0|files/1) files=$value ;;
                directories/0|directories/1) dirs=$value ;;
            esac
        done < "$config"
    fi
    if [[ -n $files_option ]]; then files=$files_option; fi
    if [[ -n $dirs_option ]]; then dirs=$dirs_option; fi

    if (( ! literal )); then
        case $target in
            -)
                history_count=$((${#_asd_history[@]} - 1))
                if (( history_count == 0 )); then printf 'asd: no previous directory\n' >&2; return 1; fi
                target=${_asd_history[history_count]}
                action=back ;;
            '~'|'~/'*)
                if [[ -z ${HOME-} ]]; then printf 'asd: HOME is not set\n' >&2; return 1; fi
                target=$HOME${target:1} ;;
            *[!0-9]*|'') ;;
            *)
                index=${target#"${target%%[!0]*}"}
                if [[ -z $index || ${#index} -gt 9 ]] || (( index >= ${#_asd_paths[@]} )); then
                    printf 'asd: index %q is not in the latest listing; run asd, dsa -i, or pp ls\n' "$target" >&2
                    return 1
                fi
                target=$(_asd_translate_path "${_asd_paths[index]}")
                if (( copy_mode )); then
                    if [[ ! -e $target && ! -L $target ]]; then
                        printf 'asd: not found: %q (your listing may be stale)\n' "$target" >&2
                        return 1
                    fi
                    if (( copy_path )); then
                        if ! _asd_copy_path_text "$target"; then
                            printf 'asd: could not copy path %q to the clipboard\n' "$target" >&2
                            return 1
                        fi
                        printf 'Copied path %s\n' "$target"
                    else
                        if ! _asd_copy_to_clipboard "$target"; then
                            printf 'asd: could not copy %q to the clipboard\n' "$target" >&2
                            return 1
                        fi
                        printf 'Copied %s\n' "$target"
                    fi
                    return 0
                fi
                if [[ -f $target ]]; then
                    if ! _asd_open_file "$target"; then
                        printf 'asd: could not open %q with the default application\n' "$target" >&2
                        return 1
                    fi
                    return 0
                fi ;;
        esac
    fi

    if [[ -z $target ]]; then printf 'asd: empty directory argument\n' >&2; return 2; fi
    case $target in /*) destination=$(_asd_translate_path "$target") ;; *) destination=${PWD%/}/$target ;; esac
    if (( copy_mode )); then
        # asd -c PATH copies that file/folder; -cp copies its path text.
        # Normalise ./ and ../ segments via the parent directory.
        # Logical (-L), not physical: cd -P resolves symlinks, so on
        # Git Bash /tmp/... would come back as /c/Users/.../Temp/...
        # and -cp would copy a path the user never typed.
        local _copy_dir
        _copy_dir=$(builtin cd -L -- "${destination%/*}" 2>/dev/null && printf '%s' "$PWD") &&
            destination=$_copy_dir/${destination##*/}
        if [[ ! -e $destination && ! -L $destination ]]; then
            printf 'asd: not found: %q\n' "$target" >&2
            return 1
        fi
        if (( copy_path )); then
            if ! _asd_copy_path_text "$destination"; then
                printf 'asd: could not copy path %q to the clipboard\n' "$destination" >&2
                return 1
            fi
            printf 'Copied path %s\n' "$destination"
        else
            if ! _asd_copy_to_clipboard "$destination"; then
                printf 'asd: could not copy %q to the clipboard\n' "$destination" >&2
                return 1
            fi
            printf 'Copied %s\n' "$destination"
        fi
        return 0
    fi
    if [[ ! -d $destination ]]; then
        printf 'asd: directory not found: %q (your listing may be stale)\n' "$target" >&2
        return 1
    fi

    if (( show_size || show_lines )); then
        metrics_module=${_asd_source%/*}/metrics.bash
        if ! source "$metrics_module"; then
            printf 'asd: could not load %q\n' "$metrics_module" >&2
            return 1
        fi
    fi
    mapfile -d '' -t records < <(_asd_read_directory "$destination" "$show_hidden" "$files" "$dirs" "$sort_mode" "$show_size") || return 1
    end=$((${#records[@]} - 1))
    if (( end < 1 )) || [[ ${records[end]} != '' ]]; then
        printf 'asd: could not list directory: %q\n' "$target" >&2; return 1
    fi
    size=${records[0]}
    entries=("${records[@]:1:end-1}")
    if (( ${#isolate_patterns[@]} )); then
        filtered=()
        for entry in "${entries[@]}"; do
            if _asd_isolate_match "$entry" "$destination/$entry"; then filtered+=("$entry"); fi
        done
        entries=("${filtered[@]}")
    fi
    if (( ! show_all && ${#entries[@]} )); then
        local now cutoff mtime i hit
        local -a mtimes=() full_paths=() stale_dirs=()
        local -A fresh_parent=()
        now=$(command date +%s)
        cutoff=$((now - show_minutes * 60))
        for entry in "${entries[@]}"; do full_paths+=("$destination/$entry"); done
        # One batched stat for the whole listing.
        mapfile -t mtimes < <(command stat -c %Y -- "${full_paths[@]}" 2>/dev/null)
        # Folder age counts immediate children too: working inside
        # scripts/gevh makes scripts/ recent even though scripts/
        # itself was not touched. One find over every stale folder,
        # depth 1; each hit names its parent.
        for ((i=0; i<${#entries[@]}; i++)); do
            mtime=${mtimes[i]:-$now}
            if (( mtime < cutoff )) && [[ -d ${full_paths[i]} ]]; then
                stale_dirs+=("${full_paths[i]}")
            fi
        done
        if (( ${#stale_dirs[@]} )); then
            while IFS= read -r -d '' hit; do
                fresh_parent[${hit%/*}]=1
            done < <(command find "${stale_dirs[@]}" -mindepth 1 -maxdepth 1 \
                -newermt "@$cutoff" -print0 2>/dev/null)
        fi
        filtered=()
        for ((i=0; i<${#entries[@]}; i++)); do
            case ${entries[i]} in
                # Windows profile plumbing, rewritten by the OS itself;
                # noise in a recent listing. --all still shows them.
                NTUSER.DAT|NTUSER.DAT\{*\}*|ntuser.ini)
                    hidden_old=$((hidden_old + 1)); continue ;;
            esac
            mtime=${mtimes[i]:-$now}
            if (( mtime >= cutoff )) || [[ -n ${fresh_parent[${full_paths[i]}]-} ]]; then
                filtered+=("${entries[i]}")
            else
                hidden_old=$((hidden_old + 1))
            fi
        done
        entries=("${filtered[@]}")
    fi
    if [[ -n $files_option || -n $dirs_option ]]; then
        if [[ -z $config ]] || ! _asd_save_filters "$config" "$files" "$dirs"; then
            printf 'asd: could not save display filters: %q\n' "$config" >&2; return 1
        fi
    fi

    if [[ $target != . ]]; then builtin cd -- "$destination" >/dev/null || return 1; fi
    if [[ $action == back ]]; then
        unset '_asd_history[history_count]'
    elif [[ $PWD != "$previous" ]]; then
        _asd_history+=("$previous")
        if (( ${#_asd_history[@]} > 5 )); then _asd_history=('' "${_asd_history[@]: -4}"); fi
    fi

    _asd_paths=('')
    _asd_index_source=asd
    base=${PWD%/}
    for entry in "${entries[@]}"; do _asd_paths+=("$base/$entry"); done
    _asd_publish_index_vars
    if (( show_size || show_lines )); then
        _powerpath_measure measurements "$show_size" "$show_lines" "${_asd_paths[@]:1}"
    fi

    if [[ -t 1 && ${TERM-} != dumb ]]; then
        terminal=1
        if [[ -z ${NO_COLOR-} ]]; then
            file_color=$'\e[32m'
            folder_color=$'\e[1;32m'
            _asd_load_colors
            index_color=$'\e[36m'
            gray=$'\e[90m'
            reset=$'\e[0m'
        fi
        width=${COLUMNS-}
        if [[ ! $width =~ ^[1-9][0-9]{0,8}$ ]]; then
            width=$(command tput cols 2>/dev/null) || width=
        fi
        if [[ $width =~ ^[1-9][0-9]{0,8}$ ]]; then
            if (( ! full && width > 120 )); then width=120; fi
            columns=$((width / 10))
            if (( columns > 4 )); then columns=4; fi
            if (( columns < 1 )); then columns=1; fi
            slot=$((width / columns))
        fi
    fi
    i=${#entries[@]}
    index_width=${#i}
    if (( terminal )) && [[ $PWD != *[[:cntrl:]]* ]]; then
        printf '%s%s%s\n\n' "$gray" "$PWD" "$reset"
    else
        printf '%s%q%s\n' "$gray" "$PWD" "$reset"
    fi
    if (( ${#entries[@]} == 0 )); then
        if (( hidden_old )); then
            printf '  (nothing modified in the last %d minutes; %d older, asd --all to show)\n' "$show_minutes" "$hidden_old"
        else
            printf '  (empty)\n'
        fi
    fi
    i=0
    for entry in "${entries[@]}"; do
        i=$((i + 1))
        suffix=
        entry_color=$file_color
        if [[ -d ${_asd_paths[i]} ]]; then
            suffix=/
            entry_color=$folder_color
            folder_count=$((folder_count + 1))
        fi
        metrics_label=
        if (( show_size )); then
            bytes=${measurements[i-1]%%$'\t'*}
            _powerpath_format_size "$bytes" metrics_label
            metrics_label=" $metrics_label"
        fi
        if (( show_lines )) && [[ ! $suffix ]]; then
            lines=${measurements[i-1]#*$'\t'}
            if [[ $lines == '?' ]]; then metrics_label+=' L?'; else metrics_label+=" L$lines"; fi
        fi
        if (( terminal )); then
            display_name=$entry
            if [[ $entry == *[[:cntrl:]]* ]]; then printf -v display_name '%q' "$entry"; fi
            name_limit=$((slot - index_width - 2 - ${#suffix} - ${#metrics_label}))
            _asd_visual_width "$display_name" name_width
            if (( ! full && name_limit >= 3 && name_width > name_limit )); then
                display_name=${display_name:0:name_limit-2}
                _asd_visual_width "$display_name" name_width
                while (( name_width > name_limit - 2 )); do
                    display_name=${display_name:0:-1}
                    _asd_visual_width "$display_name" name_width
                done
                display_name+=..
                name_width=$((name_width + 2))
            fi
            cell="$index_color$i${_asd_pad:0:index_width-${#i}}$reset $entry_color$display_name$reset"
            cell_lengths+=("$((index_width + 1 + name_width + ${#suffix} + ${#metrics_label}))")
        else
            printf -v cell '%d  %s%q%s' "$i" "$entry_color" "$entry" "$reset"
        fi
        if [[ $suffix || $metrics_label ]]; then
            cell+="$gray$suffix$metrics_label$reset"
        fi
        cells+=("$cell")
    done
    if (( terminal && full )); then
        if (( ${#cells[@]} )); then _asd_print_full_columns "$width" "${cells[@]}"; fi
    elif (( ! terminal )) || ! _asd_print_columns "$columns" "$slot" "${cells[@]}"; then
        if (( ${#cells[@]} )); then printf '  %s\n' "${cells[@]}"; fi
    fi
    if (( terminal )); then
        printf '\n%s%d Files, %d Folders%s\n' "$gray" "$((${#entries[@]} - folder_count))" "$folder_count" "$reset"
        if (( hidden_old )); then
            printf '%s%d older hidden (asd --all to show)%s\n' "$gray" "$hidden_old" "$reset"
        fi
    fi
    if (( show_size )); then
        if [[ $size == '?' ]]; then printf '  Folder size: %sunavailable%s\n' "$gray" "$reset"
        else
            _powerpath_format_size "$size" size
            printf '  Folder size: %s%s%s (apparent)\n' "$gray" "$size" "$reset"
        fi
    fi
}
