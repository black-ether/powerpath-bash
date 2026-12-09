#!/usr/bin/env bash
set -euo pipefail

base=https://github.com/black-ether/powerpath-bash/releases/latest/download
data_home=${XDG_DATA_HOME-}
if [[ $data_home != /* ]]; then data_home=$HOME/.local/share; fi
root=${data_home%/}/powerpath-bash
destination=$root/install
files=(install.sh asd.bash dsa.bash pp.bash metrics.bash updates.bash)

if [[ -d $destination ]]; then
    bash "$destination/install.sh"
    exit
fi

mkdir -p -- "$root"
stage=$(mktemp -d "$root/.install.XXXXXX")
cleanup() {
    local file
    for file in "${files[@]}"; do rm -f -- "$stage/files/$file"; done
    rm -f -- "$stage/bundle" "$stage/checksum"
    rmdir -- "$stage/files" "$stage" 2>/dev/null || :
}
trap cleanup EXIT

curl -fsSL --retry 2 -o "$stage/checksum" "$base/powerpath-bash.tar.gz.sha256"
curl -fsSL --retry 2 -o "$stage/bundle" "$base/powerpath-bash.tar.gz"
IFS=' ' read -r expected _ < "$stage/checksum"
actual=$(sha256sum < "$stage/bundle")
if [[ ! $expected =~ ^[a-f0-9]{64}$ || ${actual%% *} != "$expected" ]]; then
    printf 'powerpath-bash: release checksum mismatch\n' >&2
    exit 1
fi

mkdir -- "$stage/files"
for file in "${files[@]}"; do
    tar -xOzf "$stage/bundle" -- "$file" > "$stage/files/$file"
    bash -n "$stage/files/$file"
done
mv -T -- "$stage/files" "$destination"
bash "$destination/install.sh"
