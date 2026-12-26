#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
cmake -S native/extension -B build-extension -GNinja -DCMAKE_BUILD_TYPE=Release
cmake --build build-extension -j10
mkdir -p dist
.deps/godot --headless --path game --import
.deps/godot --headless --path game --export-release Linux "$PWD/dist/Drive"
