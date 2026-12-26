#!/usr/bin/env bash
# Usage: tests/saved_trips.sh [--jackpot|--meridian /path/to/primed-XDG_DATA_HOME]
set -euo pipefail
cd "$(dirname "$0")/.."
export XDG_DATA_HOME
XDG_DATA_HOME=$(mktemp -d)
trap 'rm -rf -- "$XDG_DATA_HOME"' EXIT
args=()
if (( $# )); then
    [[ "$1" == --jackpot || "$1" == --meridian ]] && [[ -d "$2/godot" ]] || exit 2
    cp -r "$2/godot" "$XDG_DATA_HOME/"
    args=("$1" --offline-cache)
fi

run_saved_trip() {
    timeout 240 .deps/godot --headless --path game --fixed-fps 60 \
        --script "$PWD/tests/saved_trips.gd" -- --menu "$@"
}

run_saved_trip "${args[@]}"
# Neither the current tile links nor the geocoder cache should be needed.
find "$XDG_DATA_HOME" -type f \( -name 'world4_*.json' -o -name 'places.json' \) -delete
run_saved_trip --offline-cache --reopen "${args[@]}"
python3 - <<'PY'
import json
import os
from pathlib import Path

index, = Path(os.environ['XDG_DATA_HOME']).rglob('trips.json')
route, = json.loads(index.read_text().split('\n', 1)[1])['saved']
(index.parent / (route + '.bin')).write_bytes(b'broken')
PY
run_saved_trip --offline-cache --reopen --broken
