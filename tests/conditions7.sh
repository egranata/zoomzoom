#!/usr/bin/env bash
set -eu
case "${2:-}" in day|night|transition) ;; *) echo "Use day, night or transition" >&2; exit 2 ;; esac
cd "$(dirname "$0")/.."
export XDG_DATA_HOME
XDG_DATA_HOME=$(mktemp -d)
trap 'rm -rf -- "$XDG_DATA_HOME"' EXIT
case "$1" in
  elko) test_name=m3_highway; args=(--elko) ;;
  missoula) test_name=turns; args=() ;;
  seattle)
    test_name=m35_drive
    PYTHONPATH=tests python3 -c 'import json,m35_drives;print(json.dumps(m35_drives.path("seattle")))' >"$XDG_DATA_HOME/path"
    args=(--seattle "$XDG_DATA_HOME/path") ;;
  *) exit 2 ;;
esac
timeout 1200 .deps/godot --headless --fixed-fps 10 --path game -s "$PWD/tests/$test_name.gd" -- --conditions --no-traffic "--$2" "${args[@]}"
