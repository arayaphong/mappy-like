#!/bin/bash
# Build a separate instrumented copy. The normal project never loads the probe.
# tools/defold/profile/build.sh [--1x|--2x|--4x] [android|linux] [frame|renderer]
set -euo pipefail
root=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$root"
. tools/defold/env.sh
scale=1
if [[ ${1:-} == --[124]x ]]; then scale=${1:2:1}; shift; fi
platform=${1:-android}
mode=${2:-frame}
if [[ $# -gt 2 || ! $platform =~ ^(android|linux)$ || ! $mode =~ ^(frame|renderer)$ ]]; then
    echo "Usage: $0 [--1x|--2x|--4x] [android|linux] [frame|renderer]" >&2
    exit 2
fi
out="$root/build/defold-profile"
mkdir -p "$out"
stage=$(mktemp -d "$out/project.XXXXXX")
trap 'rm -rf "$stage"' EXIT
stage_defold_project "$root" "$stage" "$scale"
probe=probe.lua
if [[ $mode == renderer ]]; then
    probe=renderer.lua
    python3 tools/defold/profile/instrument.py "$stage/main/drawlist_renderer.lua"
fi
title="Mappy D060 $mode ${scale}x"
package="com.mappylike.game.profile.d060.$mode.x$scale"
sed -i "s/^title = Mappy$/title = $title/;s/^package = com.mappylike.game$/package = $package/;s/^touch_controls = 0$/touch_controls = 1/" "$stage/game.project"
grep -Fxq "title = $title" "$stage/game.project"
grep -Fxq "package = $package" "$stage/game.project"
grep -Fxq "touch_controls = 1" "$stage/game.project"
cat "tools/defold/profile/$probe" >> "$stage/main/game.script"
printf "\nfunction on_input() return true end\n" >> "$stage/touch/touch.gui_script"
case "$platform" in
    linux)
        cd "$stage"
        bob --platform x86_64-linux --variant release --bundle-output "$out/linux" build bundle
        ;;
    android)
        engine=$(bash tools/defold/android-engine.sh)
        cp defold/debug.keystore* "$stage/" 2>/dev/null || true
        cd "$stage"
        "$DEFOLD_JAVA" -cp "$engine:$DEFOLD_DIR/bob.jar" com.dynamo.bob.Bob \
            --platform armv7-android --architectures arm64-android --bundle-format apk \
            --variant release --bundle-output "$out/android" build bundle
        ;;
esac
python3 "$root/tests/check_defold_release.py" "$stage/build/default/game.graph.json"
