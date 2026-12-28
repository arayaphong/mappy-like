#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest=../../build/web-preview/logo-neon
mkdir -p "$dest"
node --input-type=module - "$dest" <<'JS'
import { writeFileSync } from 'node:fs'
import { artwork } from '../../assets/svg/neon.mjs'
for(const k of 'abcd'){
  writeFileSync(process.argv[2]+'/'+k+'.svg',artwork(k))
  writeFileSync(process.argv[2]+'/'+k+'-plain.svg',artwork(k,false))
}
JS
cp index.html preview.mjs "$dest/"
cp ../../build/defold-still/defold-title-starring-600.png "$dest/title.png"
cp ../../build/defold-still/defold-title-sign-1210.png "$dest/cast.png"
python3 - "$dest" <<'PY'
from pathlib import Path
from sys import argv
from zipfile import ZipFile, ZIP_DEFLATED
root = Path(argv[1])
with ZipFile(root / "Mappy-Neon.zip", "w", compression=ZIP_DEFLATED) as bundle:
    for key in "abcd":
        for suffix in ("", "-plain"):
            bundle.write(root / f"{key}{suffix}.svg", f"Mappy-{key.upper()}{suffix}.svg")
PY
