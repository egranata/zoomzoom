#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export XDG_DATA_HOME
XDG_DATA_HOME=$(mktemp -d)
trap 'rm -rf -- "$XDG_DATA_HOME"' EXIT
touch "$XDG_DATA_HOME/map42-disposable"
for phase in camera gps saved far; do
    args=(--offline-cache)
    if [[ "$phase" == far ]]; then args=(); fi
    log="$XDG_DATA_HOME/$phase.log"
    timeout 90 .deps/godot --headless --path game --fixed-fps 60 \
      --script "$PWD/tests/review/map42.gd" -- --menu "${args[@]}" "$phase" |& tee "$log"
    grep -q 'MAP42 errors 0' "$log"
    if grep -qE 'ERROR:|FAIL ' "$log"; then exit 1; fi
done
