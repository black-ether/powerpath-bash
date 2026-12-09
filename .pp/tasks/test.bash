#!/usr/bin/env bash
# desc: Run the full regression suite (all tests/*.bash)
set -u
status=0
for suite in tests/*.bash; do
    printf '== %s\n' "$suite"
    bash "$suite" || status=1
done
exit "$status"
