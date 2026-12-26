#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
cmake -S native/extension -B build-extension -GNinja -DCMAKE_BUILD_TYPE=Release
cmake --build build-extension -j10
mkdir -p dist
.deps/godot --headless --path game --import
.deps/godot --headless --path game --export-release Linux "$PWD/dist/Drive"
mkdir -p dist/licenses
cp LICENSE THIRD_PARTY.md dist/
cp licenses/* dist/licenses/
printf 'https://github.com/egranata/zoomzoom/tree/%s\n' "$(git rev-parse HEAD 2>/dev/null || echo master)" > dist/SOURCE.txt
cp game/live/source.py dist/source.py
