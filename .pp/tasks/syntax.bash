#!/usr/bin/env bash
# desc: Syntax-check every shell script in the repository
set -u
status=0
for script in ./*.bash tests/*.bash .pp/tasks/*.bash; do
    bash -n "$script" || status=1
done
exit "$status"
