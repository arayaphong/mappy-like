#!/bin/bash
set -eu
cd "$(dirname "$0")"
out=../../build/web-preview/logo-3d
mkdir -p "$out"/{exporters,utils}
cp index.html sign.js "$out/"
cp node_modules/three/{LICENSE,build/three.module.min.js} "$out/"
cp node_modules/three/examples/jsm/exporters/GLTFExporter.js "$out/exporters/"
cp node_modules/three/examples/jsm/utils/TextureUtils.js "$out/utils/"
