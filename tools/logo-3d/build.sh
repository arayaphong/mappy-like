#!/bin/bash
set -eu
cd "$(dirname "$0")"
out=../../build/web-preview/logo-3d
mkdir -p "$out"/{exporters,utils}
cp index.html sign.js scene.js geometry.mjs "$out/"
cp node_modules/three/{LICENSE,build/three.module.min.js} "$out/"
cp node_modules/three/examples/jsm/exporters/GLTFExporter.js "$out/exporters/"
cp node_modules/three/examples/jsm/utils/TextureUtils.js "$out/utils/"
frame=../../build/defold-still/defold-title-starring-600.png
if test -f "$frame"; then
    cp "$frame" "$out/title.png"
    cp title.html title.js "$out/"
else
    echo "Run make test-defold to enable the title preview" >&2
fi
