#!/usr/bin/env bash
# Record host capability independently of successful compilation.
set -u
source /etc/os-release
echo "$PRETTY_NAME $(uname -m)"
lscpu | grep -E 'Model name|^CPU\(s\):'
lspci | grep -Ei 'vga|3d controller|display controller'
rpm -q gcc-c++ cmake ninja-build mesa-vulkan-drivers mesa-dri-drivers SDL2 sdl2-compat SDL3 || true
for cmd in godot godot4 gdalinfo osmium; do
  command -v "$cmd" || echo "$cmd unavailable"
done
if ! compgen -G '/dev/dri/renderD*' >/dev/null; then
  echo 'No DRM render device exposed'
fi
if xdpyinfo >/dev/null 2>&1; then echo 'X display reachable'; else echo 'X display unavailable'; fi
