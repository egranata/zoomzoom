#!/usr/bin/env bash
# Optional arguments are the Elko–Jackpot and Boise–Meridian cache homes.
set -euo pipefail
cd "$(dirname "$0")/../.."
base=$(mktemp -d)
trap 'rm -rf -- "$base"' EXIT
export REVIEW_TMP=1
run_review() {
    local test=$1 phase=$2
    timeout 150 .deps/godot --headless --path game --fixed-fps 60 \
        --script "$PWD/tests/review/saved_$test.gd" -- --menu --offline-cache "$phase" \
        |& tee "$base/$test-$phase.log"
    if grep -qE 'ERROR:|FAIL ' "$base/$test-$phase.log"; then exit 1; fi
}
export XDG_DATA_HOME="$base/sea"
run_review ui save
run_review ui resume
run_review damage verify
if (( $# == 0 )); then exit 0; fi
[[ $# == 2 ]] || exit 2
for test in rebase reroute; do
    export XDG_DATA_HOME="$base/$test"
    mkdir "$XDG_DATA_HOME"
    cp -r "$1/godot" "$XDG_DATA_HOME/"
    shift
    run_review "$test" save
    find "$XDG_DATA_HOME" -type f -name 'world4_*.json' -delete
    run_review "$test" resume
done
