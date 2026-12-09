# Loaded by the installer before the three commands.
_powerpath_update_root() {
    local data_home=${XDG_DATA_HOME-}
    if [[ $data_home != /* ]]; then data_home=$HOME/.local/share; fi
    printf '%s/powerpath-bash/updates\n' "${data_home%/}"
}

_powerpath_load_update() {
    local component=$1 root revision _powerpath_pp_store=${_pp_checkout_store-}
    root=$(_powerpath_update_root)/$component
    [[ -r $root/current ]] || return 0
    IFS= read -r revision < "$root/current" || return 1
    [[ $revision =~ ^[a-f0-9]{64}$ && -r $root/$revision/$component.bash ]] || return 1
    source "$root/$revision/$component.bash"
}

_powerpath_download_update() (
    local component=$1 root=$2 stage member expected actual previous=
    local base=https://github.com/black-ether/powerpath-bash/releases/latest/download
    local -a files=("$component.bash")
    if [[ $component != pp ]]; then files+=(metrics.bash); fi
    mkdir -p -- "$root" || return 1
    stage=$(mktemp -d "$root/.download.XXXXXX") || return 1
    trap 'rm -f -- "$stage/archive" "$stage/checksum" "$stage/current" "$stage/files/$component.bash" "$stage/files/metrics.bash"; rmdir -- "$stage/files" "$stage" 2>/dev/null || :' EXIT

    command curl -fsSL --retry 2 -o "$stage/checksum" "$base/$component.tar.gz.sha256" &&
        command curl -fsSL --retry 2 -o "$stage/archive" "$base/$component.tar.gz" || return 1
    IFS=' ' read -r expected _ < "$stage/checksum" || return 1
    [[ $expected =~ ^[a-f0-9]{64}$ ]] || return 1
    actual=$(command sha256sum < "$stage/archive") || return 1
    if [[ ${actual%% *} != "$expected" ]]; then
        printf '%s: release checksum mismatch\n' "$component" >&2
        return 1
    fi
    if [[ -r $root/current ]]; then IFS= read -r previous < "$root/current" || previous=; fi
    if [[ $expected == "$previous" && -r $root/$expected/$component.bash ]]; then
        printf '%s is already up to date.\n' "$component"
        return 0
    fi

    mkdir -- "$stage/files" || return 1
    for member in "${files[@]}"; do
        command tar -xOzf "$stage/archive" -- "$member" > "$stage/files/$member" &&
            command bash -n "$stage/files/$member" || return 1
    done
    if [[ ! -d $root/$expected ]]; then
        mv -T -- "$stage/files" "$root/$expected" || [[ -r $root/$expected/$component.bash ]] || return 1
    fi
    printf '%s\n' "$expected" > "$stage/current" &&
        mv -f -- "$stage/current" "$root/current" || return 1
    printf 'Updated %s.\n' "$component"
)

_powerpath_update() {
    local component=$1
    _powerpath_download_update "$component" "$(_powerpath_update_root)/$component" &&
        _powerpath_load_update "$component"
}
