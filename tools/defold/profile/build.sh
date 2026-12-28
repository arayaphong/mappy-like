#!/bin/bash
# Build a separate instrumented copy. The normal project never loads the probe.
# tools/defold/profile/build.sh [android|linux] [frame|renderer]
set -euo pipefail
platform=${1-android}
mode=${2-frame}
if [[ $# -gt 2 || ! $platform =~ ^(android|linux)$ || ! $mode =~ ^(frame|renderer)$ ]]; then
    echo "Usage: $0 [android|linux] [frame|renderer]" >&2
    exit 2
fi
root=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$root"
. tools/defold/env.sh
out="$root/build/defold-profile"
mkdir -p "$out"
stage=$(mktemp -d "$out/project.XXXXXX")
trap 'rm -rf "$stage"' EXIT
stage_defold_project "$root" "$stage"
probe=probe.lua
if [[ $mode == renderer ]]; then probe=renderer.lua; fi
title="Mappy D060 $mode 4x"
package="com.mappylike.game.profile.d060.$mode.x4"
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
