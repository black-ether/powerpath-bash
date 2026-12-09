#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
export XDG_DATA_HOME=$fixture/data RELEASE_FIXTURE=$fixture/release
mkdir -p "$RELEASE_FIXTURE" "$fixture/mock"
cat > "$fixture/mock/curl" <<'SH'
#!/usr/bin/env bash
asset=${!#}
while (( $# )); do
    if [[ $1 == -o ]]; then
        cp -- "$RELEASE_FIXTURE/${asset##*/}" "$2"
        exit
    fi
    shift
done
cat -- "$RELEASE_FIXTURE/${asset##*/}"
SH
chmod +x "$fixture/mock/curl"
export PATH=$fixture/mock:$PATH
cp -- "$repo/bootstrap.sh" "$RELEASE_FIXTURE/bootstrap.sh"
tar -czf "$RELEASE_FIXTURE/powerpath-bash.tar.gz" -C "$repo" \
    install.sh asd.bash dsa.bash pp.bash metrics.bash updates.bash
sha256sum "$RELEASE_FIXTURE/powerpath-bash.tar.gz" > "$RELEASE_FIXTURE/powerpath-bash.tar.gz.sha256"
(
    export HOME=$fixture/home
    mkdir -p "$HOME"
    curl -fsSL https://github.com/black-ether/powerpath-bash/releases/latest/download/bootstrap.sh | bash
    bash --noprofile --norc -ic 'source ~/.bashrc; declare -F asd dsa pp _powerpath_update' </dev/null 2>/dev/null
)
source "$repo/updates.bash"
source "$repo/asd.bash"
source "$repo/dsa.bash"
source "$repo/pp.bash"
store=$_pp_checkout_store
_asd_paths=('' /example)

for component in asd dsa pp; do
    cp -- "$repo/$component.bash" "$fixture/$component.bash"
    printf '\n_updated_%s=1\n' "$component" >> "$fixture/$component.bash"
    files=("$component.bash")
    if [[ $component != pp ]]; then
        cp -- "$repo/metrics.bash" "$fixture/metrics.bash"
        files+=(metrics.bash)
    fi
    tar -czf "$RELEASE_FIXTURE/$component.tar.gz" -C "$fixture" "${files[@]}"
    sha256sum "$RELEASE_FIXTURE/$component.tar.gz" > "$RELEASE_FIXTURE/$component.tar.gz.sha256"
done
pp --update
[[ $_updated_pp == 1 && ${_updated_asd-}${_updated_dsa-} == '' ]]
[[ $_pp_checkout_store == "$store" && ${_asd_paths[1]} == /example ]]
asd --update
[[ $_updated_asd == 1 && ${_updated_dsa-} == '' ]]
dsa --update
[[ $_updated_dsa == 1 ]]
printf 'bad archive' >> "$RELEASE_FIXTURE/dsa.tar.gz"
if dsa --update 2>/dev/null; then exit 1; fi
unset _updated_dsa
_powerpath_load_update dsa
[[ $_updated_dsa == 1 ]]
printf 'ok - independent command updates and checksum validation\n'
