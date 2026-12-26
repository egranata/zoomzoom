#!/usr/bin/env bash
# Prime all native Montana strips for offline use in this user's game cache.
set -eu
cd "$(dirname "$0")/../.."
exec .deps/godot --headless --path game --script "$PWD/tests/m3_stream.gd" -- "$@"
