#!/usr/bin/env bash
# Verify checksums and that each archive contains its expected members.
set -eu
for archive in dist/asd.tar.gz dist/dsa.tar.gz dist/pp.tar.gz \
        dist/powerpath-bash.tar.gz; do
    sha256sum -c "$archive.sha256" >/dev/null
done
tar -tzf dist/pp.tar.gz | grep -qx 'pp.bash'
tar -tzf dist/asd.tar.gz | grep -qx 'asd.bash'
tar -tzf dist/asd.tar.gz | grep -qx 'metrics.bash'
for member in install.sh asd.bash dsa.bash pp.bash metrics.bash updates.bash; do
    tar -tzf dist/powerpath-bash.tar.gz | grep -qx "$member"
done
printf 'release archives verified\n'
