#!/usr/bin/env bash
# Rebuild the selected Defold release from any working directory.
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: ./rebuild.sh [android|linux|web|all]
Run without a target to choose from the menu. All targets render at 4x (896x1152).
  android  ARM64 APK (release build, debug signing key)
  linux    x86-64 executable and game files
  web      Standalone mappy.html
  all      Build all three
For the first build, follow docs/setup.md and run ./rebuild-assets.sh with mappy.zip.
HELP
}

if (( $# > 1 )); then usage >&2; exit 2; fi
if (( $# == 0 )); then
    printf '1) Android APK\n2) Linux x86-64\n3) Web\n4) All\nTarget [1-4]: ' >&2
    read -r target || exit 2
else
    target=$1
fi
case "${target,,}" in
    -h|--help) usage; exit 0 ;;
    1|android) platforms=(arm64-android) ;;
    2|linux)   platforms=(x86_64-linux) ;;
    3|web)     platforms=(wasm-web) ;;
    4|all)     platforms=(arm64-android x86_64-linux wasm-web) ;;
    *) echo "Unknown target: $target" >&2; usage >&2; exit 2 ;;
esac

cd -- "$(dirname -- "$0")"
echo "Rebuilding Defold release for ${platforms[*]}"
exec tools/defold/bundle.sh --rebuild "${platforms[@]}"
