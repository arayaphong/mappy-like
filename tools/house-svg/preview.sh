#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
node tools/house-svg/build.mjs
out=build/web-preview/house
mkdir -p "$out"
cp tools/house-svg/index.html "$out/"
for file in assets/house/{beam,walls,foundation,foundation_caps,extra_tiles,roof*,credit_roof,top5_roof,bonus_stage}.svg; do
    cp "$file" "${file%.svg}.png" "$out/"
done
zip -qj "$out/house-svg.zip" assets/house/{beam,walls,foundation,foundation_caps,extra_tiles,roof*,credit_roof,top5_roof,bonus_stage}.svg
