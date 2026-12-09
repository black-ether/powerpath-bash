#!/usr/bin/env bash
# desc: Build the deterministic release archives into dist/
set -eu
mkdir -p dist
for component in asd dsa pp; do
    files=("$component.bash")
    if [[ $component != pp ]]; then files+=(metrics.bash); fi
    tar --mtime=@0 --owner=0 --group=0 --numeric-owner -cf - -- "${files[@]}" |
        gzip -n > "dist/$component.tar.gz"
    sha256sum "dist/$component.tar.gz" > "dist/$component.tar.gz.sha256"
done
tar --mtime=@0 --owner=0 --group=0 --numeric-owner -cf - -- \
    install.sh asd.bash dsa.bash pp.bash metrics.bash updates.bash |
    gzip -n > dist/powerpath-bash.tar.gz
sha256sum dist/powerpath-bash.tar.gz > dist/powerpath-bash.tar.gz.sha256
cp bootstrap.sh dist/
ls -l dist
