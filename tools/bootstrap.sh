#!/usr/bin/env bash
# Keep Godot, the export template and bindings local to this checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .deps
cd .deps
version=4.5.1-stable
commit=7d69bf214ce5f4bd2a75ce9047f606bdd536e679
fetch(){
    if ! echo "$2  $1" | sha512sum -c --status; then
        curl -fL --retry 3 "https://github.com/godotengine/godot/releases/download/$version/$1" -o "$1.partial"
        echo "$2  $1.partial" | sha512sum -c
        mv "$1.partial" "$1"
    fi
}
editor=Godot_v${version}_linux.x86_64.zip
templates=Godot_v${version}_export_templates.tpz
fetch "$editor" 5bccbed65a94b82c7c319fdb15719ee8113a6e503976cc54e16f1c61fe95f3d74e5e40b8449b5bb89ff7f424574c20af01a4f5ef08b389e4dc338b245185b0b9
fetch "$templates" 8a65c73541184fbcf1a7afedb37c9c15ed0f3babdaafe36ff47ccc515548ac84bc7563ba5b94c253e6085b121ac608b7e03d35dfc0b2c8c690a646a8755b57e5
unzip -op "$editor" "${editor%.zip}" > godot.new
chmod +x godot.new
mv godot.new godot
unzip -jo "$templates" templates/linux_release.x86_64
if [[ ! -d godot-cpp ]]; then
    git init godot-cpp
    git -C godot-cpp fetch --depth 1 https://github.com/godotengine/godot-cpp "$commit"
    git -C godot-cpp checkout --detach FETCH_HEAD
fi
[[ $(git -C godot-cpp rev-parse HEAD) == "$commit" ]] || { echo 'godot-cpp version mismatch'; exit 1; }
./godot --version
