#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
export XDG_DATA_HOME
XDG_DATA_HOME=$(mktemp -d)
trap 'rm -rf -- "$XDG_DATA_HOME"' EXIT
for mode in --save --reload; do
  timeout 240 .deps/godot --headless --fixed-fps 60 --path game -s "$PWD/tests/m6_matrix.gd" -- --menu --offline-cache "$mode"
done
