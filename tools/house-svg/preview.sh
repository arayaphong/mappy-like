#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
node tools/house-svg/build.mjs
out=build/web-preview/house
mkdir -p "$out"
cp tools/house-svg/index.html "$out/"
sheets=(build/art/house/{beam,walls,foundation,foundation_caps,extra_tiles,roof*,credit_roof,top5_roof,bonus_stage}.svg)
for file in "${sheets[@]}"; do
    name=${file##*/}
    cp "$file" "assets/local/reference/house/${name%.svg}.png" "$out/"
done
zip -qj -FS "$out/house-svg.zip" "${sheets[@]}"
