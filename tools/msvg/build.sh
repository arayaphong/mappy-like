#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest=../../build/web-preview/msvg
mkdir -p "$dest"
cp ../../assets/sprites/{balloon_red,balloon_goro,bell,microwave}.png "$dest"
cp index.html preview.mjs *.svg "$dest"
zip -qj -FS "$dest/Mappy-Motion.zip" *.svg
