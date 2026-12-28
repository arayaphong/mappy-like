#!/usr/bin/env bash
# Rebuild the selected Defold release from any working directory.
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: ./rebuild.sh [android|linux|web|all] [--2x|--4x]
Run without a target to choose from the menu. Default render scale is 1x.
  android  ARM64 APK (release build, debug signing key)
  linux    x86-64 executable and game files
  web      Standalone mappy.html
  all      Build all three
For the first build, follow docs/setup.md and run ./rebuild-assets.sh with mappy.zip.
HELP
}

target=
scale=()
for arg in "$@"; do
    case "$arg" in
        -h|--help) usage; exit 0 ;;
        --2x|--4x)
            if (( ${#scale[@]} )); then usage >&2; exit 2; fi
            scale=("$arg") ;;
        -*|'') echo "Unknown argument: $arg" >&2; usage >&2; exit 2 ;;
        *)
            if [[ -n $target ]]; then usage >&2; exit 2; fi
            target=$arg ;;
    esac
done

if [[ -z $target ]]; then
    printf '1) Android APK\n2) Linux x86-64\n3) Web\n4) All\nTarget [1-4]: ' >&2
    read -r target || exit 2
fi
case "${target,,}" in
    1|android) platforms=(arm64-android) ;;
    2|linux)   platforms=(x86_64-linux) ;;
    3|web)     platforms=(wasm-web) ;;
    4|all)     platforms=(arm64-android x86_64-linux wasm-web) ;;
    *) echo "Unknown target: $target" >&2; usage >&2; exit 2 ;;
esac

cd -- "$(dirname -- "$0")"
echo "Rebuilding Defold release for ${platforms[*]}"
exec tools/defold/bundle.sh --rebuild "${scale[@]}" "${platforms[@]}"
