#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
for stage in store ui; do
    export XDG_DATA_HOME="$tmp/$stage"
    mkdir "$XDG_DATA_HOME"
    touch "$XDG_DATA_HOME/pack43-fixture"
    timeout 90 .deps/godot --headless --path game --fixed-fps 60 \
        --script "$PWD/tests/review/pack43_$stage.gd" -- --menu --offline-cache |& tee "$tmp/$stage.log"
    grep -q 'audit failures 0' "$tmp/$stage.log"
    if grep -Eq 'ERROR:|FAIL ' "$tmp/$stage.log"; then exit 1; fi
done
