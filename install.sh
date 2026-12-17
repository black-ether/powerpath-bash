#!/usr/bin/env bash
# Configure startup files for the current user; keep the source in this checkout.
set -euo pipefail

die() { printf 'powerpath-bash: %s\n' "$*" >&2; exit 1; }
usage() { printf 'Usage: bash ./install.sh [--dry-run] [--uninstall]\n'; }

dry_run=0
uninstall=0
for arg in "$@"; do
    case $arg in
        --dry-run) dry_run=1 ;;
        --uninstall) uninstall=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $arg" ;;
    esac
done

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    die 'Bash 4.4 or newer is required. Run this script with the Bash you intend to use.'
fi
[[ ${HOME-} == /* && -d $HOME ]] || die 'HOME must name a directory using a Bash-style absolute path.'

case $OSTYPE in
    msys*) platform='Git Bash / MSYS2 on Windows' ;;
    cygwin*) platform='Cygwin on Windows' ;;
    linux*)
        if [[ -n ${WSL_DISTRO_NAME-}${WSL_INTEROP-} ]] ||
            { IFS= read -r kernel < /proc/sys/kernel/osrelease && [[ ${kernel,,} == *microsoft* ]]; }; then
            platform='WSL'
        else
            platform='Linux'
        fi ;;
    darwin*) platform='macOS' ;;
    *) platform=$OSTYPE ;;
esac

start='# >>> powerpath-bash managed asd >>>'
finish='# <<< powerpath-bash managed asd <<<'
profiles=("$HOME/.bashrc")
login_candidates=("$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile")

if (( uninstall )); then
    profiles+=("${login_candidates[@]}")
else
    login_profile=${login_candidates[0]}
    for profile in "${login_candidates[@]}"; do
        if [[ -f $profile && -r $profile ]]; then
            login_profile=$profile
            break
        fi
    done
    profiles+=("$login_profile")

    script_path=${BASH_SOURCE[0]}
    case $script_path in
        */*) script_dir=${script_path%/*}; script_dir=${script_dir:-/} ;;
        *) script_dir=. ;;
    esac
    repo=$(CDPATH=; builtin cd -P -- "$script_dir" && printf '%s.' "$PWD") ||
        die 'could not locate the checkout.'
    for entry in "${repo%.}"/{asd,pp,dsa,metrics,updates}.bash; do
        [[ -f $entry && -r $entry ]] || die "could not read $entry"
    done
    printf -v quoted_asd '%q' "${repo%.}/asd.bash"
    printf -v quoted_pp '%q' "${repo%.}/pp.bash"
    printf -v quoted_dsa '%q' "${repo%.}/dsa.bash"
    printf -v quoted_updates '%q' "${repo%.}/updates.bash"
fi

# Copy all unmanaged bytes, including a missing final newline. Reject a
# broken or duplicated marker rather than guessing where user content starts.
without_hook() {
    local file=$1 line newline inside=0 seen=0
    while :; do
        if IFS= read -r line; then
            newline=1
        else
            newline=0
            [[ -n $line ]] || break
        fi
        case ${line%$'\r'} in
            "$start")
                (( ! inside && ! seen )) || die "ambiguous installer markers in $file"
                inside=1
                seen=1 ;;
            "$finish")
                (( inside )) || die "unmatched installer marker in $file"
                inside=0 ;;
            *)
                if (( ! inside )); then
                    printf '%s' "$line"
                    if (( newline )); then printf '\n'; fi
                fi ;;
        esac
    done < "$file"
    (( ! inside )) || die "missing installer end marker in $file"
}

render_profile() {
    local file=$1
    if (( ! uninstall )); then
        printf '%s\n' "$start" 'if [ -n "${BASH_VERSION-}" ]; then'
        printf '    case $- in\n'
        printf '        *i*)\n'
        printf '            [ ! -r %s ] || . %s\n' "$quoted_asd" "$quoted_asd"
        printf '            [ ! -r %s ] || . %s\n' "$quoted_pp" "$quoted_pp"
        printf '            [ ! -r %s ] || . %s\n' "$quoted_dsa" "$quoted_dsa"
        printf '            if [ -r %s ]; then\n' "$quoted_updates"
        printf '                . %s\n' "$quoted_updates"
        printf '                _powerpath_load_update asd\n'
        printf '                _powerpath_load_update pp\n'
        printf '                _powerpath_load_update dsa\n'
        printf '            fi ;;\n'
        printf '    esac\n'
        printf '%s\n' 'fi' "$finish"
    fi
    if [[ -f $file ]]; then without_hook "$file"; fi
}

temps=()
destinations=()
cleanup() { if (( ${#temps[@]} )); then rm -f -- "${temps[@]}"; fi; }
trap cleanup EXIT
printf 'PowerPath Bash: %s\n' "$platform"

# Prepare every edit before replacing any profile. Do not replace symlinks.
for profile in "${profiles[@]}"; do
    if (( uninstall )); then
        [[ -f $profile && -r $profile ]] || continue
        if grep -Fq -e "$start" -e "$finish" -- "$profile"; then
            :
        else
            grep_status=$?
            (( grep_status == 1 )) || die "could not inspect $profile"
            continue
        fi
    fi
    [[ ! -L $profile ]] || die "not editing symlink $profile; source the script from its target manually."
    if [[ -e $profile ]]; then
        [[ -f $profile && -r $profile && -w $profile ]] || die "not a readable, writable regular file: $profile"
        if IFS= read -r -d '' probe < "$profile"; then
            die "NUL byte in $profile; leaving it unchanged."
        fi
        unset probe
    fi
    if (( dry_run )); then
        render_profile "$profile" >/dev/null
        if (( uninstall )); then verb=Remove; else verb=Install; fi
        printf '%s managed hook: %s\n' "$verb" "$profile"
        continue
    fi
    tmp=$(umask 077; mktemp "$profile.powerpath-bash.XXXXXX")
    temps+=("$tmp")
    destinations+=("$profile")
    if [[ -f $profile ]]; then cp -p -- "$profile" "$tmp"; fi
    render_profile "$profile" > "$tmp"
done

# Shared color config for asd, dsa and pp. Created once with the defaults;
# an existing file is the user's and is never overwritten or removed.
colors_file=
if (( ! uninstall )); then
    config_home=${XDG_CONFIG_HOME-}
    if [[ $config_home != /* ]]; then config_home=$HOME/.config; fi
    colors_file=${config_home%/}/powerpath-bash/colors.conf
fi

if (( dry_run )); then
    if [[ -n $colors_file && ! -e $colors_file && ! -L $colors_file ]]; then
        printf 'Create color config: %s\n' "$colors_file"
    fi
    printf 'Dry run: no files changed.\n'
    exit 0
fi
for i in "${!temps[@]}"; do
    profile=${destinations[i]}
    if [[ -f $profile ]] && cmp -s -- "$profile" "${temps[i]}"; then
        printf 'Already up to date: %s\n' "$profile"
    else
        mv -f -- "${temps[i]}" "$profile"
        printf 'Updated: %s\n' "$profile"
    fi
done

if [[ -n $colors_file && ! -e $colors_file && ! -L $colors_file ]]; then
    mkdir -p -- "${colors_file%/*}" || die "could not create ${colors_file%/*}"
    colors_tmp=$(umask 077; mktemp "$colors_file.XXXXXX") ||
        die "could not create $colors_file"
    temps+=("$colors_tmp")
    cat > "$colors_tmp" <<'COLORS'
# PowerPath Bash colors, shared by asd, dsa and pp.
# One setting per line: file, folder and bookmark names.
# Values combine styles (bold, dim, italic, underline) with a color:
# black, red, green, yellow, blue, magenta, cyan, white, or a bright-
# variant such as bright-blue. Use none for no color, or raw ANSI codes
# such as 1;34. Invalid lines are ignored. NO_COLOR=1 disables colors.
file=green
folder=bold green
bookmark=bold green
# Optional overrides for pp ls; unset kinds use bookmark= above.
#bookmark-file=green
#bookmark-folder=bold green
COLORS
    # Link instead of move so a file created meanwhile is never replaced.
    if ln -- "$colors_tmp" "$colors_file" 2>/dev/null; then
        printf 'Created color config: %s\n' "$colors_file"
    fi
    rm -f -- "$colors_tmp"
fi

if (( uninstall )); then
    printf 'Installer-managed hooks removed. Manual startup entries were left alone.\n'
else
    printf 'Open a new Bash window and run pp, asd, or dsa. To use them in this window now:\n'
    printf '  source ~/.bashrc\n'
fi
