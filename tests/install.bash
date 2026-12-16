#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
installer=$repo/install.sh
start='# >>> powerpath-bash managed asd >>>'
count=0

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
run() {
    local label=$1
    shift
    count=$((count + 1))
    local HOME=$sandbox/"home $count's"
    export HOME XDG_CONFIG_HOME=$HOME/.config
    mkdir "$HOME"
    (unset BASH_ENV ENV; "$@")
    printf 'ok %d - %s\n' "$count" "$label"
}
fresh_bash() {
    local mode=$1
    local command=$2
    # Without a tty, interactive Bash can warn that job control is unavailable.
    bash "$mode" "$command" </dev/null 2>"$sandbox/startup-errors"
}
both_load() {
    [[ $(fresh_bash -lic 'type -t asd') == function ]] || fail 'login shell did not load asd'
    [[ $(fresh_bash -ic 'type -t asd') == function ]] || fail 'non-login shell did not load asd'
    [[ $(fresh_bash -lic 'type -t pp') == function ]] || fail 'login shell did not load pp'
    [[ $(fresh_bash -ic 'type -t pp') == function ]] || fail 'non-login shell did not load pp'
    [[ $(fresh_bash -lic 'type -t dsa') == function ]] || fail 'login shell did not load dsa'
    [[ $(fresh_bash -ic 'type -t dsa') == function ]] || fail 'non-login shell did not load dsa'
}
installs_in_blank_home() {
    bash "$installer" | grep -q 'Open a new Bash window'
    local colors=$HOME/.config/powerpath-bash/colors.conf
    grep -qx 'file=green' "$colors" || fail 'installer did not create colors.conf defaults'
    grep -qx 'folder=bold green' "$colors" || fail 'colors.conf missing folder default'
    grep -qx 'bookmark=bold green' "$colors" || fail 'colors.conf missing bookmark default'
    both_load
    # Compare canonical forms: on Git Bash, $sandbox (/tmp/...) and
    # pwd -P (/c/Users/.../Temp/...) name the same directory differently.
    local canonical_sandbox
    canonical_sandbox=$(cd "$sandbox" && pwd -P)
    [[ $(fresh_bash -lic 'asd "'"$sandbox"'" >/dev/null && pwd -P') == "$canonical_sandbox" ]] ||
        fail 'cannot navigate in a fresh login shell'
}
keeps_existing_rc() {
    printf 'export PP_ASD_RC_SENTINEL=works\n' > "$HOME/.bashrc"
    printf '[ ! -r "$HOME/.bashrc" ] || . "$HOME/.bashrc"\nexport PP_LOGIN_SENTINEL=works\n' > "$HOME/.bash_profile"
    bash "$installer" >/dev/null
    printf 'folder=bold blue\n' > "$HOME/.config/powerpath-bash/colors.conf"
    cp "$HOME/.bashrc" "$sandbox/rc"
    cp "$HOME/.bash_profile" "$sandbox/profile"
    bash "$installer" >/dev/null
    cmp -s "$HOME/.bashrc" "$sandbox/rc" || fail 'rerun changed .bashrc'
    cmp -s "$HOME/.bash_profile" "$sandbox/profile" || fail 'rerun changed .bash_profile'
    [[ $(cat "$HOME/.config/powerpath-bash/colors.conf") == 'folder=bold blue' ]] ||
        fail 'rerun overwrote colors.conf'
    [[ $(grep -Fxc "$start" "$HOME/.bashrc") == 1 ]] || fail 'more than one managed hook'
    both_load
    [[ $(fresh_bash -lic 'printf "%s/%s" "$PP_ASD_RC_SENTINEL" "$PP_LOGIN_SENTINEL"') == works/works ]] ||
        fail 'existing startup code stopped running'
}
uses_active_login_file() {
    local file
    for file in .profile .bash_login; do
        printf 'export PP_ACTIVE="%s"\n' "$file" > "$HOME/$file"
        bash "$installer" >/dev/null
        [[ ! -e $HOME/.bash_profile ]] || fail 'shadowed an existing login file'
        [[ $(fresh_bash -lic 'printf "%s:" "$PP_ACTIVE"; type -t asd') == "$file":function ]] ||
            fail "did not use $file"
    done
    bash "$installer" --uninstall >/dev/null
    if grep -Fq -- "$start" "$HOME"/.profile "$HOME"/.bash_login; then fail 'left an inactive managed hook'; fi
}
dry_run_only() {
    bash "$installer" --dry-run >/dev/null
    [[ ! -e $HOME/.bashrc && ! -e $HOME/.bash_profile ]] || fail 'dry run created profiles'
    [[ ! -e $HOME/.config/powerpath-bash/colors.conf ]] || fail 'dry run created colors.conf'
    bash "$installer" >/dev/null
    cp "$HOME/.bashrc" "$sandbox/dry-snapshot"
    bash "$installer" --uninstall --dry-run >/dev/null
    cmp -s "$HOME/.bashrc" "$sandbox/dry-snapshot" || fail 'dry run edited .bashrc'
}
removes_only_our_hook() {
    printf '# retained\r\nexport PP_OLD=1' > "$HOME/.bashrc"
    chmod 640 "$HOME/.bashrc"
    local original_mode
    original_mode=$(stat -c '%a' "$HOME/.bashrc")
    printf '# manual: source "/another/asd.bash"\n' > "$HOME/.profile"
    cp "$HOME/.bashrc" "$sandbox/before-rc"
    cp "$HOME/.profile" "$sandbox/before-profile"
    bash "$installer" >/dev/null
    bash "$installer" --uninstall >/dev/null
    bash "$installer" --uninstall >/dev/null
    [[ -f $HOME/.config/powerpath-bash/colors.conf ]] || fail 'uninstall removed colors.conf'
    cmp -s "$HOME/.bashrc" "$sandbox/before-rc" || fail 'uninstall altered original .bashrc bytes'
    cmp -s "$HOME/.profile" "$sandbox/before-profile" || fail 'uninstall altered original .profile'
    [[ $(stat -c '%a' "$HOME/.bashrc") == "$original_mode" ]] || fail 'uninstall changed permissions'
    [[ -z $(fresh_bash -lic 'type -t asd || :') ]] || fail 'fresh login still loaded the removed hook'
}
moves_checkout() {
    local first=$sandbox/"O'Brien path" second=$sandbox/"new checkout"
    mkdir "$first" "$second"
    cp "$repo"/{install.sh,asd.bash,pp.bash,dsa.bash,metrics.bash,updates.bash} "$first/"
    cp "$repo"/{install.sh,asd.bash,pp.bash,dsa.bash,metrics.bash,updates.bash} "$second/"
    (cd "$first" && bash ./install.sh >/dev/null)
    both_load
    mv "$first/asd.bash" "$sandbox/old-asd.bash"
    mv "$first/pp.bash" "$sandbox/old-pp.bash"
    (cd "$second" && bash install.sh >/dev/null)
    both_load
    [[ $(grep -Fxc -- "$start" "$HOME/.bashrc") == 1 ]] || fail 'moving duplicated the hook'
}
refuses_unsafe_profiles() {
    printf '# untouched\n' > "$HOME/.bashrc"
    printf '%s\n' "$start" > "$HOME/.bash_profile"
    cp "$HOME/.bashrc" "$sandbox/safe-rc"
    if bash "$installer" >"$sandbox/error-log" 2>&1; then fail 'accepted an incomplete marker'; fi
    cmp -s "$HOME/.bashrc" "$sandbox/safe-rc" || fail '.bashrc was edited before preflight completed'
    rm -- "$HOME/.bash_profile"
    ln -s "$sandbox/safe-rc" "$HOME/.bash_profile"
    if bash "$installer" >"$sandbox/error-log" 2>&1; then fail 'overwrote a symlink'; fi
    [[ -L $HOME/.bash_profile ]] || fail 'symlink was replaced'
}
noninteractive_stays_clean() {
    bash "$installer" >/dev/null
    BASH_ENV="$HOME/.bashrc" bash -c 'for name in asd pp dsa; do if declare -F "$name" >/dev/null; then exit 1; fi; done' ||
        fail 'loaded PowerPath in noninteractive Bash'
}

run 'new login and regular Bash windows load asd and can navigate' installs_in_blank_home
run 'rerunning is idempotent and preserves existing startup code' keeps_existing_rc
run 'honors .profile and .bash_login without shadowing either' uses_active_login_file
run 'install and uninstall dry runs do not change files' dry_run_only
run 'uninstall preserves manual content, exact original bytes, and permissions' removes_only_our_hook
run 'can reload from a moved checkout with spaces and apostrophes' moves_checkout
run 'malformed markers and symlinks stop before any profile is changed' refuses_unsafe_profiles
run 'does not load into noninteractive Bash' noninteractive_stays_clean
printf '1..%d\n' "$count"
