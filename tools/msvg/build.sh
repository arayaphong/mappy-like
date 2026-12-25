#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest=../../build/web-preview/msvg
mkdir -p "$dest"
cp ../../assets/sprites/{balloon_red,balloon_goro,bell,microwave}.png "$dest"
cp index.html preview.mjs *.svg "$dest"
zip -qj -FS "$dest/Mappy-Motion.zip" *.svg

# Keep the alternate face designs separate from the animated collection.
mkdir -p "$dest/faces"
cp faces/{index.html,A.svg,B.svg,C.svg,D.svg} "$dest/faces"
zip -qj -FS "$dest/faces/Goro-faces.zip" faces/{A,B,C,D}.svg
cp faces/A{1,2,3}.svg "$dest/faces"
zip -qj -FS "$dest/faces/Goro-eyes.zip" faces/A{1,2,3}.svg
cp faces/A{4,5,6}.svg "$dest/faces"
zip -qj -FS "$dest/faces/Goro-gaze.zip" faces/A{4,5,6}.svg
cp faces/A5{a,b,c,d}.svg "$dest/faces"
zip -qj -FS "$dest/faces/Goro-cheeks.zip" faces/A5{a,b,c,d}.svg
