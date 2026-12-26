#!/bin/bash
# Bundle the Defold game into programs that run without the Defold tools:
#   tools/defold/bundle.sh [--2x|--4x] [PLATFORM...]     default: x86_64-linux x86_64-win32 x86_64-macos arm64-macos
# wasm-web makes the web version, and also mappy.html: the whole game in one page that runs by
# opening it (tools/defold/web-page.py).
# arm64-android makes an APK for phones and tablets (64-bit ARM), signed with a debug key that bob
# makes at the first run: good for trying the game, not for a store.
# Each bundle goes to build/defold-bundle/PLATFORM/ (outside Git: it holds the game's assets).
# The game's data files are inside the bundle (custom_resources), so it runs from any folder.
# bob.jar carries the engine of every platform, so this needs no network, except that the Android
# engine with the vibration extension is compiled by Defold's server the first time
# (tools/defold/android-engine.sh).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/tools/defold/env.sh"
if [ -z "$DEFOLD_JAVA" ] || [ ! -f "$DEFOLD_DIR/bob.jar" ]; then
    echo "Defold toolchain missing: run bash tools/defold/setup-defold.sh" >&2
    exit 2
fi
prepare_defold_project "$ROOT" "${1:-}"
if [[ ${1:-} == --[24]x ]]; then shift; fi
platforms=("$@")
[ ${#platforms[@]} -gt 0 ] || platforms=(x86_64-linux x86_64-win32 x86_64-macos arm64-macos)
cd "$DEFOLD_PROJECT"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
for platform in "${platforms[@]}"; do
    case "$platform" in
        ''|*/*|.|..|project) echo "Invalid bundle platform: $platform" >&2; exit 2 ;;
    esac
    out="$DEFOLD_BUNDLES/$platform"
    rm -rf "$out"
    mkdir -p "$out"
    # Bob names every Android build by the platform armv7-android; the architecture says which one.
    target=$platform extra=()
    if [ "$platform" = arm64-android ]; then
        target=armv7-android extra=(--bundle-format apk)
        engine=$(bash "$ROOT/tools/defold/android-engine.sh")
        # Bob takes the engine from its class path, where ours comes before the one in bob.jar.
        bob() { "$DEFOLD_JAVA" -cp "$engine:$DEFOLD_DIR/bob.jar" com.dynamo.bob.Bob "$@"; }
    else
        . "$ROOT/tools/defold/env.sh"
    fi
    # A build folder of its own, so the bundle never mixes with build/default (the tests' build).
    if ! bob --platform "$target" --architectures "$platform" "${extra[@]}" --variant release --archive \
            --output "build/bundle-$platform" --bundle-output "$out" build bundle >"$log" 2>&1; then
        grep -E "ERROR|WARNING|Exception" "$log" >&2 || cat "$log" >&2
        exit 1
    fi
    python3 "$ROOT/tests/check_defold_release.py" "build/bundle-$platform/game.graph.json"
    echo "bundle: $platform -> ${out#"$ROOT"/}"
    if [ "$platform" = wasm-web ]; then python3 "$ROOT/tools/defold/web-page.py" "$out/Mappy" "$out/mappy.html"; fi
done
