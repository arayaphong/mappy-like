#!/bin/bash
# Build a separate instrumented copy. The normal project never loads the probe.
set -euo pipefail
root=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$root"
. tools/defold/env.sh
python3 tools/defold/sync-assets.py --quiet
out="$root/build/defold-profile"
mkdir -p "$out"
stage=$(mktemp -d "$out/project.XXXXXX")
trap 'rm -rf "$stage"' EXIT
cp -r defold/{game.project,android,generated,icon,input,main,mappy,render,touch,vendor} "$stage/"
case "${2:-frame}" in
    frame) id=017; probe=probe.lua ;;
    renderer)
        id=019; probe=renderer.lua
        python3 tools/defold/profile/instrument.py "$stage/main/drawlist_renderer.lua"
        ;;
    *) echo 'Expected frame or renderer' >&2; exit 2 ;;
esac
sed -i "s/^title = Mappy$/title = Mappy D$id/;s/^package = com.mappylike.game$/package = com.mappylike.game.profile.d$id/;s/^touch_controls = 0$/touch_controls = 1/" "$stage/game.project"
grep -Fxq "package = com.mappylike.game.profile.d$id" "$stage/game.project"
cat "tools/defold/profile/$probe" >> "$stage/main/game.script"
printf "\nfunction on_input() return true end\n" >> "$stage/touch/touch.gui_script"
case "${1:-android}" in
    linux)
        cd "$stage"
        bob --platform x86_64-linux --variant release --archive --bundle-output "$out/linux" build bundle
        ;;
    android)
        engine=$(bash tools/defold/android-engine.sh)
        cp defold/debug.keystore* "$stage/" 2>/dev/null || true
        cd "$stage"
        "$DEFOLD_JAVA" -cp "$engine:$DEFOLD_DIR/bob.jar" com.dynamo.bob.Bob \
            --platform armv7-android --architectures arm64-android --bundle-format apk \
            --variant release --archive --bundle-output "$out/android" build bundle
        ;;
    *) echo 'Expected linux or android' >&2; exit 2 ;;
esac
